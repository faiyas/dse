import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/services/directorate_godown_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_godown_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Directorate Godown (Buffer Reserve) Service Tests', () {
    late DirectorateGodownService godownService;
    late Database db;
    final int ay2027 = 801;
    final int ay2028 = 802;

    setUp(() async {
      godownService = DirectorateGodownService();
      db = await DatabaseHelper.instance.database;

      await db.insert('academic_years', {
        'id': ay2027,
        'name': '2027-2028',
        'is_active': 1,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await db.insert('academic_years', {
        'id': ay2028,
        'name': '2028-2029',
        'is_active': 0,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await DatabaseHelper.instance.ensureDirectorateGodownSchemaPublic();
    });

    test('Manual Buffer entry, mid-year stock deduction with notes, and session rollover', () async {
      final now = DateTime.now().toIso8601String();

      // 1. Insert a godown buffer record for Shortsize Ruled Notebook
      final stockId = await db.insert('directorate_godown_stocks', {
        'academic_year_id': ay2027,
        'scheme_type': 'NOTEBOOK',
        'item_id': 101,
        'item_code': 'E_SHORTRULE1',
        'item_name': 'SHORTSIZE RULED 120P',
        'class_name': 'Classes I to V',
        'subject': 'General',
        'region_name': 'Puducherry',
        'zone_name': 'Zone I',
        'previous_godown_stock': 0.0,
        'report_buffer_qty': 7808.0,
        'manual_addition_qty': 0.0,
        'sanctioned_buffer_qty': 7808.0,
        'is_buffer_manual_override': 0,
        'total_available_qty': 7808.0,
        'issued_qty': 0.0,
        'current_balance_qty': 7808.0,
        'notes': 'Statutory 3% contingency buffer',
        'created_at': now,
        'updated_at': now,
      });

      // 2. Fetch and verify initial state
      var stocks = await godownService.getGodownStocks(ay2027, schemeType: 'NOTEBOOK');
      expect(stocks.length, equals(1));
      expect(stocks.first.reportBufferQty, equals(7808.0));
      expect(stocks.first.manualAdditionQty, equals(0.0));
      expect(stocks.first.currentBalanceQty, equals(7808.0));
      expect(stocks.first.isBufferManualOverride, isFalse);

      // 3. Officer enters separate manual addition (e.g. 192 additional surplus copies)
      await godownService.updateManualAddition(
        stockId: stockId,
        manualAdditionQty: 192.0,
        notes: 'Director approval order for additional 192 reserve buffer units',
      );

      stocks = await godownService.getGodownStocks(ay2027, schemeType: 'NOTEBOOK');
      expect(stocks.first.reportBufferQty, equals(7808.0), reason: 'Report buffer must not be overwritten');
      expect(stocks.first.manualAdditionQty, equals(192.0));
      expect(stocks.first.totalAvailableQty, equals(8000.0), reason: '7808 + 192 = 8000');
      expect(stocks.first.currentBalanceQty, equals(8000.0));
      expect(stocks.first.isBufferManualOverride, isTrue);

      // 4. Officer issues 250 units to a school mid-year with notes
      final issueSuccess = await godownService.issueGodownStock(
        stockId: stockId,
        quantity: 250.0,
        recipientType: 'School',
        recipientName: 'Govt High School, Ariyankuppam',
        issueDate: '2027-09-15',
        notes: 'Emergency enrollment requisition approved by Director',
      );

      expect(issueSuccess, isTrue);

      // 5. Verify updated stock balances
      stocks = await godownService.getGodownStocks(ay2027, schemeType: 'NOTEBOOK');
      expect(stocks.first.issuedQty, equals(250.0));
      expect(stocks.first.currentBalanceQty, equals(7750.0)); // 8000 - 250 = 7750

      // 6. Verify audit transaction log
      final txns = await godownService.getTransactionsForStock(stockId);
      expect(txns.length, equals(1));
      expect(txns.first.quantity, equals(250.0));
      expect(txns.first.recipientName, equals('Govt High School, Ariyankuppam'));
      expect(txns.first.notes, contains('Emergency enrollment requisition'));

      // 7. Verify overdraw prevention: Attempting to issue more than available balance fails
      final overdrawSuccess = await godownService.issueGodownStock(
        stockId: stockId,
        quantity: 10000.0, // > 7750
        recipientType: 'School',
        recipientName: 'Invalid School',
        issueDate: '2027-09-20',
      );
      expect(overdrawSuccess, isFalse);

      // 8. Session Rollover: Remaining unexhausted 7750 units carried forward to 2028-2029
      final rolledCount = await godownService.rolloverToNextAcademicYear(ay2027, ay2028);
      expect(rolledCount, equals(1));

      final nextYearStocks = await godownService.getGodownStocks(ay2028, schemeType: 'NOTEBOOK');
      expect(nextYearStocks.length, equals(1));
      expect(nextYearStocks.first.previousGodownStock, equals(7750.0), reason: 'Must carry forward as Previous Godown Stock');
      expect(nextYearStocks.first.totalAvailableQty, equals(7750.0));
      expect(nextYearStocks.first.currentBalanceQty, equals(7750.0));
    });

    test('Exercise and Cursive Notebook separate tabs filtering', () async {
      final now = DateTime.now().toIso8601String();

      // Insert an Exercise Notebook
      await db.insert('directorate_godown_stocks', {
        'academic_year_id': ay2027,
        'scheme_type': 'EXERCISE_NOTEBOOK',
        'item_id': 201,
        'item_code': 'EX_LONG_192',
        'item_name': 'LONG NOTEBOOK UNRULED 192P',
        'class_name': 'Classes VI to VIII',
        'subject': 'Exercise Notebook',
        'region_name': 'Puducherry',
        'previous_godown_stock': 0.0,
        'report_buffer_qty': 1200.0,
        'manual_addition_qty': 50.0,
        'sanctioned_buffer_qty': 1200.0,
        'total_available_qty': 1250.0,
        'issued_qty': 0.0,
        'current_balance_qty': 1250.0,
        'created_at': now,
        'updated_at': now,
      });

      // Insert a Cursive Notebook
      await db.insert('directorate_godown_stocks', {
        'academic_year_id': ay2027,
        'scheme_type': 'CURSIVE_NOTEBOOK',
        'item_id': 301,
        'item_code': 'CUR_ENG_4L',
        'item_name': 'CURSIVE ENGLISH 4-LINE 80P',
        'class_name': 'Classes I to V',
        'subject': 'Cursive Notebook',
        'region_name': 'Puducherry',
        'previous_godown_stock': 0.0,
        'report_buffer_qty': 800.0,
        'manual_addition_qty': 0.0,
        'sanctioned_buffer_qty': 800.0,
        'total_available_qty': 800.0,
        'issued_qty': 0.0,
        'current_balance_qty': 800.0,
        'created_at': now,
        'updated_at': now,
      });

      // Query Exercise
      final exerciseStocks = await godownService.getGodownStocks(ay2027, schemeType: 'EXERCISE_NOTEBOOK');
      expect(exerciseStocks.any((s) => s.itemCode == 'EX_LONG_192'), isTrue);
      expect(exerciseStocks.any((s) => s.itemCode == 'CUR_ENG_4L'), isFalse);

      // Query Cursive
      final cursiveStocks = await godownService.getGodownStocks(ay2027, schemeType: 'CURSIVE_NOTEBOOK');
      expect(cursiveStocks.any((s) => s.itemCode == 'CUR_ENG_4L'), isTrue);
      expect(cursiveStocks.any((s) => s.itemCode == 'EX_LONG_192'), isFalse);

      // Summary checks
      final exSummary = await godownService.getSummary(ay2027, schemeType: 'EXERCISE_NOTEBOOK');
      expect(exSummary.totalAvailable, greaterThanOrEqualTo(1250.0));

      final curSummary = await godownService.getSummary(ay2027, schemeType: 'CURSIVE_NOTEBOOK');
      expect(curSummary.totalAvailable, greaterThanOrEqualTo(800.0));
    });
  });
}
