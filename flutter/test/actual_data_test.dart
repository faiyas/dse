import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/budget_repository.dart';
import 'package:dse_procurement/repositories/actual_budget_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/actual_student_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';
import 'package:dse_procurement/repositories/actual_textbook_repository.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_actual_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.database;
  });

  group('Actual Data Isolation Tests', () {
    test('Student Census Isolation: Actual vs Estimation', () async {
      final ayRepo = AcademicYearRepository();
      final activeAy = await ayRepo.getActiveAcademicYear();
      expect(activeAy, isNotNull);
      final ayId = activeAy!.id;

      final db = await DatabaseHelper.instance.database;
      final schools = await db.query('schools');
      int schoolId;
      if (schools.isEmpty) {
        final regId = await db.insert('regions', {
          'name': 'Test Reg',
          'code': 'TR1_ACT',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        final zoneId = await db.insert('zones', {
          'region_id': regId,
          'name': 'Test Zone',
          'code': 'TZ1_ACT',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        schoolId = await db.insert('schools', {
          'zone_id': zoneId,
          'name': 'Model School Act',
          'udise_code': '33010100999_ACT',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
      } else {
        schoolId = schools.first['id'] as int;
      }

      final classLevels = await db.query('class_levels');
      final classId = classLevels.first['id'] as int;

      final estStudentRepo = StudentRepository();
      final actStudentRepo = ActualStudentRepository();

      // 1. Enter Estimation: 100 boys, 100 girls
      await estStudentRepo.saveStudentCountsMatrix(
        schoolId: schoolId,
        academicYearId: ayId,
        rows: [
          StudentCountRow(
            schoolId: schoolId,
            academicYearId: ayId,
            classLevelId: classId,
            className: classLevels.first['name'] as String,
            boysCount: 100,
            girlsCount: 100,
          ),
        ],
      );

      // 2. Enter Actual: 94 boys, 92 girls
      await actStudentRepo.saveStudentCount(
        schoolId: schoolId,
        academicYearId: ayId,
        classLevelId: classId,
        boysCount: 94,
        girlsCount: 92,
      );

      // 3. Verify Estimation remains exactly 100, 100
      final estCounts = await estStudentRepo.getStudentCountsForSchool(
        schoolId: schoolId,
        academicYearId: ayId,
      );
      final estRow = estCounts.where((r) => r.classLevelId == classId).first;
      expect(estRow.boysCount, 100);
      expect(estRow.girlsCount, 100);
      expect(estRow.totalStudents, 200);

      // 4. Verify Actual is 94, 92
      final actCounts = await actStudentRepo.getStudentCountsForSchoolAndYear(
        schoolId: schoolId,
        academicYearId: ayId,
      );
      final actRow = actCounts.where((r) => r.classLevelId == classId).first;
      expect(actRow.boysCount, 94);
      expect(actRow.girlsCount, 92);
      expect(actRow.totalCount, 186);
    });

    test('Budget Isolation: Actual vs Estimation', () async {
      final ayRepo = AcademicYearRepository();
      final activeAy = await ayRepo.getActiveAcademicYear();
      final ayId = activeAy!.id;

      final estBudgetRepo = BudgetRepository();
      final actBudgetRepo = ActualBudgetRepository();

      // Set Estimation Budget: ₹50,00,000 across heads
      await estBudgetRepo.saveBudgetAllocations(
        academicYearId: ayId,
        clothBudget: 1000000.0,
        stitchingBudget: 1000000.0,
        ncertBooks: 1000000.0,
        samacheerBooks: 1000000.0,
        ncertNotes: 500000.0,
        samacheerNotes: 500000.0,
      );

      // Set Actual Budget: ₹48,00,000 across heads
      await actBudgetRepo.saveBudgetAllocations(
        academicYearId: ayId,
        clothBudget: 950000.0,
        stitchingBudget: 950000.0,
        ncertBooks: 950000.0,
        samacheerBooks: 950000.0,
        ncertNotes: 500000.0,
        samacheerNotes: 500000.0,
      );

      // Check Estimation
      final estBudget = await estBudgetRepo.getBudgetForAcademicYear(ayId);
      expect(estBudget!.totalAllocation, 5000000.0);
      expect(estBudget.clothBudget, 1000000.0);

      // Check Actual
      final actBudget = await actBudgetRepo.getBudgetForAcademicYear(ayId);
      expect(actBudget!.totalActualBudget, 4800000.0);
      expect(actBudget.clothBudget, 950000.0);
    });

    test('Textbook Price & Distribution Isolation', () async {
      final ayRepo = AcademicYearRepository();
      final activeAy = await ayRepo.getActiveAcademicYear();
      final ayId = activeAy!.id;

      final db = await DatabaseHelper.instance.database;
      final textbooks = await db.query('textbooks');
      int tbId;
      if (textbooks.isEmpty) {
        tbId = await db.insert('textbooks', {
          'name': 'Tamil Book 6 Act',
          'code': 'TB-TAM-6-ACT',
          'syllabus': 'Samacheer',
          'class_level_id': 1,
          'subject': 'Tamil',
          'medium': 'Tamil',
          'rate': 50.0,
          'total_stock': 100,
        });
      } else {
        tbId = textbooks.first['id'] as int;
      }

      final estTbRepo = TextbookRepository();
      final actTbRepo = ActualTextbookRepository();

      // Overwrite actual price to ₹55 for this academic year
      await actTbRepo.setActualBookPrice(
        academicYearId: ayId,
        textbookId: tbId,
        actualRate: 55.0,
      );

      final actPrice = await actTbRepo.getActualBookPrice(
        academicYearId: ayId,
        textbookId: tbId,
      );
      expect(actPrice, 55.0);

      // Ensure master standard rate in textbooks table remains untouched
      final allBooks = await estTbRepo.getTextbooks();
      final tbStandard = allBooks.where((t) => t.id == tbId).first;
      expect(tbStandard.rate, 50.0);
    });
  });
}
