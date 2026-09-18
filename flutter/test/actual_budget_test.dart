import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/actual_budget_repository.dart';
import 'package:dse_procurement/repositories/actual_uniform_repository.dart';
import 'package:dse_procurement/services/actual_budget_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_budget_test_').path;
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

  group('Actual Budget & Over-Run Excess Calculation Tests', () {
    test('Budget Over-Run Excess Calculation: Sanctioned ₹10,00,000 vs Actual ₹11,50,000', () async {
      final db = await DatabaseHelper.instance.database;
      final actBudgetRepo = ActualBudgetRepository();
      final actUniformRepo = ActualUniformRepository();
      final actBudgetService = ActualBudgetService();

      final now = DateTime.now().toIso8601String();
      final testAyId = await db.insert('academic_years', {
        'name': '2026-2027-BudgetTest',
        'is_active': 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });

      final regId = await db.insert('regions', {
        'name': 'Budget Region',
        'code': 'BR1',
        'created_at': now,
        'updated_at': now,
      });

      final zoneId = await db.insert('zones', {
        'region_id': regId,
        'name': 'Budget Zone',
        'code': 'BZ1',
        'created_at': now,
        'updated_at': now,
      });

      final schoolId = await db.insert('schools', {
        'zone_id': zoneId,
        'name': 'Budget School',
        'udise_code': '33010100666',
        'created_at': now,
        'updated_at': now,
      });

      // 1. Set Sanctioned Actual Budget = ₹10,00,000 (Cloth = 500,000, Stitching = 500,000)
      await actBudgetRepo.saveBudgetAllocations(
        academicYearId: testAyId,
        clothBudget: 500000.0,
        stitchingBudget: 500000.0,
        ncertBooks: 0.0,
        samacheerBooks: 0.0,
        ncertNotes: 0.0,
        samacheerNotes: 0.0,
      );

      // 2. Add Uniform items & record actual distributions amounting to ₹11,50,000
      final uItemId = await db.insert('uniform_items', {
        'name': 'Test Pant Item',
        'code': 'UI-PANT-TST',
        'unit': 'Meters',
      });

      await actUniformRepo.saveActualDistribution(
        academicYearId: testAyId,
        schoolId: schoolId,
        uniformItemId: uItemId,
        targetQty: 1000,
        oldStock: 0,
        receivedQty: 1000,
        distributedQty: 1000,
        actualClothCost: 600000.0, // Exceeds 500k cloth budget by 100k
        actualStitchingCost: 550000.0, // Exceeds 500k stitching budget by 50k
      );

      // 3. Compute Budget Report
      final report = await actBudgetService.getBudgetSummary(testAyId);

      expect(report.totalAllocatedBudget, 1000000.0);
      expect(report.totalActualExpenditure, 1150000.0);
      expect(report.isOverallExceeded, true);
      expect(report.remainingBudget, 0.0);
      expect(report.excessBudget, 150000.0); // Exactly ₹1,50,000 over-run!

      final clothMod = report.moduleBreakdowns.where((m) => m.moduleName == 'Uniform Cloth').first;
      expect(clothMod.isExceeded, true);
      expect(clothMod.excess, 100000.0);

      final stitchMod = report.moduleBreakdowns.where((m) => m.moduleName == 'Stitching / Tailoring').first;
      expect(stitchMod.isExceeded, true);
      expect(stitchMod.excess, 50000.0);
    });
  });
}
