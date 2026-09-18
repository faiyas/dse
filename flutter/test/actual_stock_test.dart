import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/actual_stock_repository.dart';
import 'package:dse_procurement/repositories/actual_textbook_repository.dart';
import 'package:dse_procurement/services/actual_stock_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_stock_test_').path;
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

  group('Actual Stock & Calculation Formulas Tests', () {
    test('Actual Stock Formula: Opening + Received - Distributed = Closing Stock', () async {
      final db = await DatabaseHelper.instance.database;
      final stockRepo = ActualStockRepository();
      final actTbRepo = ActualTextbookRepository();
      final stockService = ActualStockService();

      // Create a test session
      final now = DateTime.now().toIso8601String();
      final testAyId = await db.insert('academic_years', {
        'name': '2026-2027-StockTest',
        'is_active': 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });

      final regId = await db.insert('regions', {
        'name': 'Stock Region',
        'code': 'SR1',
        'created_at': now,
        'updated_at': now,
      });

      final zoneId = await db.insert('zones', {
        'region_id': regId,
        'name': 'Stock Zone',
        'code': 'SZ1',
        'created_at': now,
        'updated_at': now,
      });

      final schoolId = await db.insert('schools', {
        'zone_id': zoneId,
        'name': 'Stock School',
        'udise_code': '33010100888',
        'created_at': now,
        'updated_at': now,
      });

      // Create a test textbook
      final tbId = await db.insert('textbooks', {
        'name': 'Mathematics Class 6',
        'code': 'TB-MATH-6-ST',
        'syllabus': 'NCERT',
        'class_level_id': 1,
        'subject': 'Maths',
        'medium': 'English',
        'rate': 60.0,
        'total_stock': 0,
      });

      // 1. Record Opening Stock = 100 via stock ledger
      await stockRepo.recordStockTransaction(
        academicYearId: testAyId,
        materialType: 'NCERT_BOOK',
        itemId: tbId,
        transactionType: 'OPENING_CARRY_FORWARD',
        quantity: 100,
        balanceAfter: 100,
        stockSource: 'CARRIED_FORWARD',
      );

      // 2. School distribution: Received = 450, Distributed = 430
      await actTbRepo.saveActualDistribution(
        academicYearId: testAyId,
        schoolId: schoolId,
        textbookId: tbId,
        scBeneficiaries: 200,
        oebcBeneficiaries: 230,
        oldStock: 0,
        receivedQuantity: 450,
        distributedQuantity: 430,
        actualRate: 60.0,
      );

      // 3. Compute Stock Summary
      final summary = await stockService.calculateActualStockSummary(testAyId);
      final item = summary.where((i) => i.itemId == tbId && i.materialType == 'NCERT_BOOK').first;

      expect(item.openingStock, 100);
      expect(item.receivedQuantity, 450);
      expect(item.distributedQuantity, 430);
      // 100 + 450 - 430 = 120
      expect(item.closingStock, 120);
      expect(item.excessStock, 120);
      expect(item.shortage, 0);
    });
  });
}
