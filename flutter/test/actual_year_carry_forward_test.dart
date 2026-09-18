import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/actual_stock_repository.dart';
import 'package:dse_procurement/repositories/actual_textbook_repository.dart';
import 'package:dse_procurement/repositories/actual_student_repository.dart';
import 'package:dse_procurement/repositories/actual_budget_repository.dart';
import 'package:dse_procurement/repositories/actual_year_closure_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_cf_test_').path;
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

  group('Academic Year Stock Carry-Forward Integration Tests (Prompt Scenario 39)', () {
    test('Independent Stock Carry-Forward for Estimation & Actual', () async {
      final db = await DatabaseHelper.instance.database;
      final ayRepo = AcademicYearRepository();
      final stockRepo = ActualStockRepository();
      final actTbRepo = ActualTextbookRepository();
      final estTbRepo = TextbookRepository();
      final closureRepo = ActualYearClosureRepository();
      final studentRepo = ActualStudentRepository();
      final budgetRepo = ActualBudgetRepository();

      // Step 1: Create or Setup Session "2026-2027-CF"
      final now = DateTime.now().toIso8601String();
      final ay1Id = await db.insert('academic_years', {
        'name': '2026-2027-CF',
        'is_active': 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });
      await ayRepo.setActiveAcademicYear(ay1Id);

      final regId = await db.insert('regions', {
        'name': 'CF Region',
        'code': 'CFR1',
        'created_at': now,
        'updated_at': now,
      });

      final zoneId = await db.insert('zones', {
        'region_id': regId,
        'name': 'CF Zone',
        'code': 'CFZ1',
        'created_at': now,
        'updated_at': now,
      });

      final schoolId = await db.insert('schools', {
        'zone_id': zoneId,
        'name': 'CF School',
        'udise_code': '33010100777',
        'created_at': now,
        'updated_at': now,
      });

      // Create a test book
      final tbId = await db.insert('textbooks', {
        'name': 'Science Class 6',
        'code': 'TB-SCI-6-CF',
        'syllabus': 'NCERT',
        'class_level_id': 1,
        'subject': 'Science',
        'medium': 'English',
        'rate': 50.0,
        'total_stock': 600, // Warehouse has 100 opening + 500 estimation procurement
      });

      // 1A. ESTIMATION (2026-2027):
      // Total Stock = 600 (100 opening + 500 procurement), Distribution = 400 -> Leftover = 200
      await db.insert('textbook_distributions', {
        'academic_year_id': ay1Id,
        'school_id': schoolId,
        'textbook_id': tbId,
        'sc_beneficiaries': 200,
        'oebc_beneficiaries': 200,
        'old_stock': 0,
        'distributed_quantity': 400,
      });

      // 1B. ACTUAL (2026-2027):
      // Opening = 100, Received = 450, Distributed = 430 -> Closing = 120
      await stockRepo.recordStockTransaction(
        academicYearId: ay1Id,
        materialType: 'NCERT_BOOK',
        itemId: tbId,
        transactionType: 'OPENING_CARRY_FORWARD',
        quantity: 100,
        balanceAfter: 100,
        stockSource: 'MANUAL',
      );

      await actTbRepo.saveActualDistribution(
        academicYearId: ay1Id,
        schoolId: schoolId,
        textbookId: tbId,
        scBeneficiaries: 200,
        oebcBeneficiaries: 230,
        oldStock: 0,
        receivedQuantity: 450,
        distributedQuantity: 430,
        actualRate: 55.0,
      );

      // Record actual students & budget for 2026-2027
      await studentRepo.saveStudentCount(
        schoolId: schoolId,
        academicYearId: ay1Id,
        classLevelId: 1,
        boysCount: 50,
        girlsCount: 50,
      );
      await budgetRepo.saveBudgetAllocations(
        academicYearId: ay1Id,
        clothBudget: 50000.0,
        stitchingBudget: 50000.0,
        ncertBooks: 50000.0,
        samacheerBooks: 50000.0,
        ncertNotes: 25000.0,
        samacheerNotes: 25000.0,
      );

      // Finalize 2026-2027 Actual
      await closureRepo.updateClosureStatus(
        academicYearId: ay1Id,
        status: 'FINALIZED',
        closedBy: 'Auditor',
      );

      // Step 2: Create new session "2027-2028-CF"
      final ay2Id = await ayRepo.addAcademicYear(
        '2027-2028-CF',
        '2027-06-01',
        '2028-05-31',
      );

      // Step 3: Verify 2027-2028 ESTIMATION Opening Stock = 200
      final allBooks = await estTbRepo.getTextbooks();
      final tbAfter = allBooks.where((t) => t.id == tbId).first;
      expect(tbAfter.totalStock, 200);

      // Step 4: Verify 2027-2028 ACTUAL Opening Stock = 120
      final actOpening2028 = await stockRepo.getOpeningStockForItem(
        academicYearId: ay2Id,
        materialType: 'NCERT_BOOK',
        itemId: tbId,
      );
      expect(actOpening2028, 120);

      // Verify audit transaction record
      final txs = await stockRepo.getTransactionsForYear(
        academicYearId: ay2Id,
        materialType: 'NCERT_BOOK',
        itemId: tbId,
      );
      expect(txs.isNotEmpty, true);
      expect(txs.first.stockSource, 'CARRIED_FORWARD');
      expect(txs.first.sourceAcademicYearId, ay1Id);
      expect(txs.first.quantity, 120);

      // Step 5: Verify fresh start for 2027-2028 Student Census and Budgets
      final students2028 = await studentRepo.getTotalActualStudents(ay2Id);
      expect(students2028, 0); // Fresh start!

      final budget2028 = await budgetRepo.getBudgetForAcademicYear(ay2Id);
      expect(budget2028!.totalActualBudget, 0.0); // Fresh baseline!

      // Step 6: Verify Switching Academic Years does NOT duplicate carry-forward
      await ayRepo.setActiveAcademicYear(ay1Id);
      await ayRepo.setActiveAcademicYear(ay2Id);

      final txsAfterSwitch = await stockRepo.getTransactionsForYear(
        academicYearId: ay2Id,
        materialType: 'NCERT_BOOK',
        itemId: tbId,
      );
      expect(txsAfterSwitch.length, 1); // Exactly 1 opening transaction, no duplicates!
    });
  });
}
