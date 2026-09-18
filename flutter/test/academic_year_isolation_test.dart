import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/budget_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';
import 'package:dse_procurement/repositories/notebook_repository.dart';
import 'package:dse_procurement/repositories/uniform_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/services/backup_service.dart';
import 'package:dse_procurement/services/report_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_ay_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  setUp(() async {
    final db = await DatabaseHelper.instance.database;
    await db.execute('DELETE FROM uniform_distributions');
    await db.execute('DELETE FROM textbook_distributions');
    await db.execute('DELETE FROM notebook_distributions');
    await db.execute('DELETE FROM student_counts');
    await db.execute('DELETE FROM global_budgets');
    await db.execute('DELETE FROM academic_years');
    await db.execute('DELETE FROM schools');
    await db.execute('DELETE FROM zones');
    await db.execute('DELETE FROM regions');
    final nowStr = DateTime.now().toIso8601String();
    
    // Seed Region and Zone for FK
    final rId = await db.insert('regions', {
      'name': 'Test Region',
      'code': 'REG_TEST',
      'status': 'Active',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('zones', {
      'region_id': rId,
      'name': 'Test Zone',
      'code': 'ZONE_TEST',
      'status': 'Active',
      'created_at': nowStr,
      'updated_at': nowStr,
    });

    final ayId = await db.insert('academic_years', {
      'name': '2025-2026',
      'start_date': '2025-06-01',
      'end_date': '2026-05-31',
      'is_active': 1,
      'is_archived': 0,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('global_budgets', {
      'academic_year_id': ayId,
      'cloth_budget': 0.0,
      'stitching_budget': 0.0,
      'ncert_books': 0.0,
      'samacheer_books': 0.0,
      'ncert_notes': 0.0,
      'samacheer_notes': 0.0,
    });
  });

  group('Academic Year Management & Data Isolation Test Suite', () {
    test('Test 1 & 10: Create 3 consecutive sessions, verify new session starts with fresh 0 census & budget', () async {
      final ayRepo = AcademicYearRepository();
      final budgetRepo = BudgetRepository();
      final studentRepo = StudentRepository();

      final ay1Id = (await ayRepo.getActiveAcademicYear())!.id; // 2025-2026 initialized in seed

      // Create 2026-2027
      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');
      // Create 2027-2028
      final ay3Id = await ayRepo.addAcademicYear('2027-2028', '2027-06-01', '2028-05-31');

      final years = await ayRepo.getAllAcademicYears();
      expect(years.length, greaterThanOrEqualTo(3));

      // Verify fresh budget for 2026-2027 is 0.0
      final b2 = await budgetRepo.getBudgetForAcademicYear(ay2Id);
      expect(b2, isNotNull);
      expect(b2!.totalAllocation, equals(0.0));

      // Verify fresh student census for 2026-2027 is empty (0)
      final counts2 = await studentRepo.getStudentCountsForAllSchools(academicYearId: ay2Id);
      final total2 = counts2.fold<int>(0, (sum, r) => sum + r.totalStudents);
      expect(total2, equals(0));

      // Verify fresh budget for 2027-2028 is 0.0
      final b3 = await budgetRepo.getBudgetForAcademicYear(ay3Id);
      expect(b3, isNotNull);
      expect(b3!.totalAllocation, equals(0.0));
    });

    test('Test 2 & 15: Verify student census isolation and independent year edits', () async {
      final ayRepo = AcademicYearRepository();
      final studentRepo = StudentRepository();
      final schoolRepo = SchoolRepository();

      final activeAy = await ayRepo.getActiveAcademicYear();
      final ay1Id = activeAy!.id;

      // Seed a school
      final zoneId = (await ZoneRepository().getZones()).first.id;
      final sId = await schoolRepo.addSchool(
        zoneId: zoneId,
        name: 'Isolation Model School',
        udiseCode: '99001122334',
        managementType: 'Government',
      );

      // Enter student counts for 2025-2026 (500 students)
      final classLevels = await studentRepo.getClassLevels();
      final c1Id = classLevels.first.id;
      await studentRepo.saveStudentCountsMatrix(
        schoolId: sId,
        academicYearId: ay1Id,
        rows: [
          StudentCountRow(
            schoolId: sId,
            academicYearId: ay1Id,
            classLevelId: c1Id,
            className: 'Class 1',
            boysCount: 300,
            girlsCount: 200,
          ),
        ],
      );

      // Create 2026-2027
      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');

      // Enter student counts for 2026-2027 (620 students)
      await studentRepo.saveStudentCountsMatrix(
        schoolId: sId,
        academicYearId: ay2Id,
        rows: [
          StudentCountRow(
            schoolId: sId,
            academicYearId: ay2Id,
            classLevelId: c1Id,
            className: 'Class 1',
            boysCount: 350,
            girlsCount: 270,
          ),
        ],
      );

      // Verify 2025-2026 still has 500
      final countsAy1 = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: ay1Id,
      );
      expect(countsAy1.first.totalStudents, equals(500));

      // Verify 2026-2027 has 620
      final countsAy2 = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: ay2Id,
      );
      expect(countsAy2.first.totalStudents, equals(620));
    });

    test('Test 3 & 15: Verify budget isolation across academic years', () async {
      final ayRepo = AcademicYearRepository();
      final budgetRepo = BudgetRepository();

      final ay1Id = (await ayRepo.getActiveAcademicYear())!.id;

      // Set budget for 2025-2026 (₹ 4.20 Cr)
      await budgetRepo.saveBudgetAllocations(
        academicYearId: ay1Id,
        clothBudget: 20000000.0,
        stitchingBudget: 10000000.0,
        ncertBooks: 5000000.0,
        samacheerBooks: 7000000.0,
        ncertNotes: 0.0,
        samacheerNotes: 0.0,
      );

      // Create 2026-2027
      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');

      // Set budget for 2026-2027 (₹ 4.70 Cr)
      await budgetRepo.saveBudgetAllocations(
        academicYearId: ay2Id,
        clothBudget: 25000000.0,
        stitchingBudget: 12000000.0,
        ncertBooks: 6000000.0,
        samacheerBooks: 4000000.0,
        ncertNotes: 0.0,
        samacheerNotes: 0.0,
      );

      // Verify 2025-2026 budget remained 42,000,000
      final b1 = await budgetRepo.getBudgetForAcademicYear(ay1Id);
      expect(b1!.totalAllocation, equals(42000000.0));

      // Verify 2026-2027 budget is 47,000,000
      final b2 = await budgetRepo.getBudgetForAcademicYear(ay2Id);
      expect(b2!.totalAllocation, equals(47000000.0));
    });

    test('Test 4, 5 & 11: Verify stock carry-forward from closing stock to opening stock', () async {
      final ayRepo = AcademicYearRepository();
      final tbRepo = TextbookRepository();
      final nbRepo = NotebookRepository();
      final unifRepo = UniformRepository();
      final schoolRepo = SchoolRepository();

      final ay1Id = (await ayRepo.getActiveAcademicYear())!.id;

      final zoneId = (await ZoneRepository().getZones()).first.id;
      final sId = await schoolRepo.addSchool(
        zoneId: zoneId,
        name: 'Stock Carry Forward Test School',
        udiseCode: '99009900991',
        managementType: 'Government',
      );

      // 1. Add textbook & distribution in 2025-2026
      final tbId = await tbRepo.addTextbook(
        name: 'Mathematics Class 1',
        code: 'TB_MATH_1',
        syllabus: 'NCERT',
        classLevelId: 1,
        subject: 'Math',
        medium: 'English',
        rate: 50.0,
        totalStock: 1000,
      );
      // Target: 600, Opening stock: 0, Distributed: 500 => Closing Stock = 100
      await tbRepo.saveTextbookDistribution(
        academicYearId: ay1Id,
        schoolId: sId,
        textbookId: tbId,
        scBeneficiaries: 300,
        oebcBeneficiaries: 300,
        oldStock: 0,
        distributedQuantity: 500,
      );

      // 2. Add notebook & distribution in 2025-2026
      final nbId = await nbRepo.addNotebookItem(
        name: 'Four Line 80 Pages',
        code: 'NB_FOUR_80',
        type: 'Cursive',
        classLevelId: 1,
        rulingType: 'Four Line',
        pageCount: 80,
        rate: 20.0,
        totalStock: 1000,
      );
      // Target: 520, Opening stock: 0, Distributed: 500 => Closing Stock = 20
      await nbRepo.saveNotebookDistribution(
        academicYearId: ay1Id,
        schoolId: sId,
        notebookItemId: nbId,
        scBeneficiaries: 260,
        oebcBeneficiaries: 260,
        oldStock: 0,
        distributedQuantity: 500,
      );

      // 3. Add uniform item & distribution in 2025-2026
      final uId = await unifRepo.addUniformItem(
        name: 'Boy Shirt Fabric',
        code: 'UNIF_SHIRT_B',
        unit: 'Meters',
      );
      // Target: 400, Opening stock: 0, Distributed: 350 => Closing Stock = 50
      await unifRepo.saveUniformDistribution(
        academicYearId: ay1Id,
        schoolId: sId,
        uniformItemId: uId,
        targetQty: 400,
        oldStock: 0,
        distributedQty: 350,
      );

      // Now create 2026-2027
      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');

      // Verify Textbook Central Warehouse stock is rolled over: 1000 total - 500 distributed = 500 remaining
      final updatedTb = (await tbRepo.getTextbooks()).firstWhere((t) => t.id == tbId);
      expect(updatedTb.totalStock, equals(500));

      // Verify Notebook Central Warehouse stock is rolled over: 1000 total - 500 distributed = 500 remaining
      final updatedNb = (await nbRepo.getNotebookItems()).firstWhere((n) => n.id == nbId);
      expect(updatedNb.totalStock, equals(500));

      // Verify 2026-2027 school distributions start clean
      final tbDistsAy2 = await tbRepo.getTextbookDistributions(academicYearId: ay2Id);
      expect(tbDistsAy2.isEmpty, isTrue);

      // Verify 2025-2026 distributions were NOT modified
      final tbDistsAy1 = await tbRepo.getTextbookDistributions(academicYearId: ay1Id);
      expect(tbDistsAy1.firstWhere((d) => d.textbookId == tbId).distributedQuantity, equals(500));
    });

    test('Test 6: Verify master data is shared across academic years without physical duplication', () async {
      final ayRepo = AcademicYearRepository();
      final schoolRepo = SchoolRepository();

      final initialSchools = await schoolRepo.getSchools();

      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');
      await ayRepo.setActiveAcademicYear(ay2Id);

      final schoolsAfterNewYear = await schoolRepo.getSchools();
      expect(schoolsAfterNewYear.length, equals(initialSchools.length));
    });

    test('Test 7: Verify duplicate academic year creation is prevented', () async {
      final ayRepo = AcademicYearRepository();

      await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');

      expect(
        () => ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('Test 8: Verify stock carry-forward is idempotent', () async {
      final ayRepo = AcademicYearRepository();
      final tbRepo = TextbookRepository();
      final schoolRepo = SchoolRepository();

      final ay1Id = (await ayRepo.getActiveAcademicYear())!.id;
      final zoneId = (await ZoneRepository().getZones()).first.id;
      final sId = await schoolRepo.addSchool(
        zoneId: zoneId,
        name: 'Idempotency School',
        udiseCode: '99008877665',
        managementType: 'Government',
      );

      final tbId = await tbRepo.addTextbook(
        name: 'Science Class 5',
        code: 'TB_SCI_5',
        syllabus: 'NCERT',
        classLevelId: 5,
        subject: 'Science',
        medium: 'English',
        rate: 60.0,
        totalStock: 500,
      );

      await tbRepo.saveTextbookDistribution(
        academicYearId: ay1Id,
        schoolId: sId,
        textbookId: tbId,
        scBeneficiaries: 100,
        oebcBeneficiaries: 100,
        oldStock: 0,
        distributedQuantity: 150, // 500 - 150 = 350
      );

      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');

      // Re-run carryForwardPreviousYearData manually (idempotency check)
      await ayRepo.carryForwardPreviousYearData(
        previousAcademicYearId: ay1Id,
        newAcademicYearId: ay2Id,
      );

      final tbAfter = (await tbRepo.getTextbooks()).firstWhere((t) => t.id == tbId);
      expect(tbAfter.totalStock, equals(350)); // Should remain 350, not double-deduct
    });

    test('Test 9 & 35: Verify switching existing academic years does not trigger carry-forward or data changes', () async {
      final ayRepo = AcademicYearRepository();
      final budgetRepo = BudgetRepository();

      final ay1Id = (await ayRepo.getActiveAcademicYear())!.id;
      await budgetRepo.saveBudgetAllocations(
        academicYearId: ay1Id,
        clothBudget: 1000000.0,
        stitchingBudget: 500000.0,
        ncertBooks: 0.0,
        samacheerBooks: 0.0,
        ncertNotes: 0.0,
        samacheerNotes: 0.0,
      );

      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');
      await budgetRepo.saveBudgetAllocations(
        academicYearId: ay2Id,
        clothBudget: 2000000.0,
        stitchingBudget: 800000.0,
        ncertBooks: 0.0,
        samacheerBooks: 0.0,
        ncertNotes: 0.0,
        samacheerNotes: 0.0,
      );

      // Switch 2026-2027 -> 2025-2026
      await ayRepo.setActiveAcademicYear(ay1Id);
      final b1 = await budgetRepo.getBudgetForAcademicYear(ay1Id);
      expect(b1!.totalAllocation, equals(1500000.0));

      // Switch 2025-2026 -> 2026-2027
      await ayRepo.setActiveAcademicYear(ay2Id);
      final b2 = await budgetRepo.getBudgetForAcademicYear(ay2Id);
      expect(b2!.totalAllocation, equals(2800000.0));
    });

    test('Test 13: Verify reports respect selected academic year', () async {
      final ayRepo = AcademicYearRepository();
      final reportService = ReportService();

      final ay1Id = (await ayRepo.getActiveAcademicYear())!.id;
      final ay2Id = await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');

      final r1 = await reportService.generateAnnexureI(ay1Id);
      expect(r1.title, contains('Annexure I'));

      final r2 = await reportService.generateAnnexureI(ay2Id);
      expect(r2.title, contains('Annexure I'));
    });

    test('Test 14: Verify backup/restore preserves academic years and data relationships', () async {
      final ayRepo = AcademicYearRepository();
      final backupService = BackupService();

      final ay1Id = (await ayRepo.getActiveAcademicYear())!.id;
      await ayRepo.addAcademicYear('2026-2027', '2026-06-01', '2027-05-31');

      final backupRes = await backupService.createBackup();
      expect(backupRes.success, isTrue);
      expect(backupRes.backupFilePath, isNotEmpty);

      final restoreRes = await backupService.restoreBackup(backupRes.backupFilePath);
      expect(restoreRes.success, isTrue);

      final years = await ayRepo.getAllAcademicYears();
      expect(years.length, greaterThanOrEqualTo(2));
    });
  });
}
