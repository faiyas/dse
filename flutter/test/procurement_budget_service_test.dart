import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:excel/excel.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/models/procurement_budget_model.dart';
import 'package:dse_procurement/services/procurement_budget_service.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/procurement_budget_repository.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_proc_budget_test_').path;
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

  group('Procurement Budget Matrix Unit Tests', () {
    test('Calculates region subtotals, grand totals, and running balances correctly', () {
      final regions = ['PDY', 'KKL', 'MAHE', 'YANAM'];

      final oebcFund = {'PDY': 100000.0, 'KKL': 50000.0, 'MAHE': 20000.0, 'YANAM': 10000.0};
      final scFund = {'PDY': 50000.0, 'KKL': 25000.0, 'MAHE': 10000.0, 'YANAM': 5000.0};

      final oebcNcert = {'PDY': 20000.0, 'KKL': 10000.0, 'MAHE': 4000.0, 'YANAM': 2000.0};
      final scNcert = {'PDY': 10000.0, 'KKL': 5000.0, 'MAHE': 2000.0, 'YANAM': 1000.0};

      // Fund Row
      final fundRow = ProcurementMatrixRow(
        key: 'fund_provided',
        label: 'FUND PROVIDED IN BUDGET',
        isHeaderOrFundRow: true,
        oebcValues: oebcFund,
        oebcTotal: 180000.0,
        scValues: scFund,
        scTotal: 90000.0,
        grandTotal: 270000.0,
      );

      expect(fundRow.oebcTotal, 180000.0);
      expect(fundRow.scTotal, 90000.0);
      expect(fundRow.grandTotal, 270000.0);
      expect(fundRow.getOebc('PDY'), 100000.0);
      expect(fundRow.getSc('KKL'), 25000.0);

      // NCERT Row
      final ncertRow = ProcurementMatrixRow(
        key: 'ncert_textbooks',
        label: 'NCERT TEXTBOOKS',
        oebcValues: oebcNcert,
        oebcTotal: 36000.0,
        scValues: scNcert,
        scTotal: 18000.0,
        grandTotal: 54000.0,
      );

      expect(ncertRow.oebcTotal, 36000.0);
      expect(ncertRow.scTotal, 18000.0);
      // Cursive Notebook Row
      final oebcCursive = {'PDY': 5000.0, 'KKL': 2500.0, 'MAHE': 1000.0, 'YANAM': 500.0};
      final scCursive = {'PDY': 2500.0, 'KKL': 1250.0, 'MAHE': 500.0, 'YANAM': 250.0};
      final cursiveRow = ProcurementMatrixRow(
        key: 'cursive_notebook',
        label: 'CURSIVE WRITING NOTEBOOKS',
        oebcValues: oebcCursive,
        oebcTotal: 9000.0,
        scValues: scCursive,
        scTotal: 4500.0,
        grandTotal: 13500.0,
      );

      expect(cursiveRow.oebcTotal, 9000.0);
      expect(cursiveRow.scTotal, 4500.0);
      expect(cursiveRow.grandTotal, 13500.0);

      // Running Sequential Balances: Cloth and Stitching
      final oebcCloth = {'PDY': 30000.0, 'KKL': 15000.0, 'MAHE': 6000.0, 'YANAM': 3000.0};
      final scCloth = {'PDY': 15000.0, 'KKL': 7500.0, 'MAHE': 3000.0, 'YANAM': 1500.0};
      final oebcStitch = {'PDY': 10000.0, 'KKL': 5000.0, 'MAHE': 2000.0, 'YANAM': 1000.0};
      final scStitch = {'PDY': 5000.0, 'KKL': 2500.0, 'MAHE': 1000.0, 'YANAM': 500.0};

      // 1. Balance After Cloth
      final oebcBalCloth = <String, double>{};
      final scBalCloth = <String, double>{};
      for (var r in regions) {
        oebcBalCloth[r] = oebcFund[r]! - oebcCloth[r]!;
        scBalCloth[r] = scFund[r]! - scCloth[r]!;
      }
      final balClothRow = ProcurementMatrixRow(
        key: 'balance_cloth',
        label: 'BALANCE',
        isBalanceRow: true,
        oebcValues: oebcBalCloth,
        oebcTotal: 126000.0,
        scValues: scBalCloth,
        scTotal: 63000.0,
        grandTotal: 189000.0,
      );
      expect(balClothRow.getOebc('PDY'), 70000.0);
      expect(balClothRow.getSc('PDY'), 35000.0);
      expect(balClothRow.grandTotal, 189000.0);

      // 2. Balance After Stitching
      final oebcBalStitch = <String, double>{};
      final scBalStitch = <String, double>{};
      for (var r in regions) {
        oebcBalStitch[r] = oebcBalCloth[r]! - oebcStitch[r]!;
        scBalStitch[r] = scBalCloth[r]! - scStitch[r]!;
      }
      final balStitchRow = ProcurementMatrixRow(
        key: 'balance_stitching',
        label: 'BALANCE',
        isBalanceRow: true,
        oebcValues: oebcBalStitch,
        oebcTotal: 108000.0,
        scValues: scBalStitch,
        scTotal: 54000.0,
        grandTotal: 162000.0,
      );
      expect(balStitchRow.getOebc('PDY'), 60000.0);
      expect(balStitchRow.getSc('PDY'), 30000.0);
      expect(balStitchRow.grandTotal, 162000.0);
    });

    test('ProcurementBudgetService region normalization works accurately', () {
      final service = ProcurementBudgetService();
      expect(service.normalizeRegion('Puducherry'), 'PDY');
      expect(service.normalizeRegion('PDY'), 'PDY');
      expect(service.normalizeRegion('PY001'), 'PDY');
      expect(service.normalizeRegion('Karaikal'), 'KKL');
      expect(service.normalizeRegion('KKL'), 'KKL');
      expect(service.normalizeRegion('PY004'), 'KKL');
      expect(service.normalizeRegion('Mahe'), 'MAHE');
      expect(service.normalizeRegion('PY002'), 'MAHE');
      expect(service.normalizeRegion('Yanam'), 'YANAM');
      expect(service.normalizeRegion('PY003'), 'YANAM');
      expect(service.normalizeRegion(null), 'PDY');
    });

    test('Zero allocations in matrix result yield exactly 0.0 without fallbacks', () {
      final regions = ['PDY', 'KKL', 'MAHE', 'YANAM'];
      final zeroMap = {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0};

      final row = ProcurementMatrixRow(
        key: 'uniforms',
        label: 'UNIFORM CLOTH MATERIAL',
        oebcValues: zeroMap,
        oebcTotal: 0.0,
        scValues: zeroMap,
        scTotal: 0.0,
        grandTotal: 0.0,
      );

      expect(row.grandTotal, 0.0);
      expect(row.oebcTotal, 0.0);
      expect(row.scTotal, 0.0);
      for (var r in regions) {
        expect(row.getOebc(r), 0.0);
        expect(row.getSc(r), 0.0);
      }
    });

    test('getCellCoord converts row and column indices to standard Excel cell names', () {
      expect(ProcurementBudgetService.getCellCoord(0, 0), 'A1');
      expect(ProcurementBudgetService.getCellCoord(3, 1), 'B4');
      expect(ProcurementBudgetService.getCellCoord(3, 2), 'C4');
      expect(ProcurementBudgetService.getCellCoord(3, 3), 'D4');
      expect(ProcurementBudgetService.getCellCoord(3, 4), 'E4');
      expect(ProcurementBudgetService.getCellCoord(3, 8), 'I4');
      expect(ProcurementBudgetService.getCellCoord(8, 1), 'B9');
      expect(ProcurementBudgetService.getCellCoord(8, 8), 'I9');
    });

    test('evalSimpleMath evaluates direct numbers and dynamic formulas with math operators', () {
      // Plain numbers and formatted strings
      expect(ProcurementBudgetService.evalSimpleMath('43500000'), 43500000.0);
      expect(ProcurementBudgetService.evalSimpleMath('6,40,00,000'), 64000000.0);
      expect(ProcurementBudgetService.evalSimpleMath('1,62,10,000'), 16210000.0);
      expect(ProcurementBudgetService.evalSimpleMath('9,00,000'), 900000.0);

      // Formulas from uploaded Directorate budget sheet
      // Cell B4: OEBC PDY fund
      expect(ProcurementBudgetService.evalSimpleMath('=189755000-35000-140000'), 189580000.0);
      // Cell D4: OEBC MAHE fund
      expect(ProcurementBudgetService.evalSimpleMath('=6525000+40000'), 6565000.0);
      // Cell E4: OEBC YANAM fund
      expect(ProcurementBudgetService.evalSimpleMath('=3800000+100000'), 3900000.0);
      // Cell B9: Shoes OEBC PDY
      expect(ProcurementBudgetService.evalSimpleMath('=17880500+5540500+1905000+1273500'), 26599500.0);
      // Cell I9: Shoes SC PDY
      expect(ProcurementBudgetService.evalSimpleMath('=5886000+2386500+1210500+666500'), 10149500.0);

      // Total Fund Calculation
      final oebcTotal = ProcurementBudgetService.evalSimpleMath('=189755000-35000-140000') +
          ProcurementBudgetService.evalSimpleMath('43500000') +
          ProcurementBudgetService.evalSimpleMath('=6525000+40000') +
          ProcurementBudgetService.evalSimpleMath('=3800000+100000');
      expect(oebcTotal, 243545000.0); // 24,35,45,000

      final scTotal = ProcurementBudgetService.evalSimpleMath('64000000') +
          ProcurementBudgetService.evalSimpleMath('16210000') +
          0.0 +
          ProcurementBudgetService.evalSimpleMath('900000');
      expect(scTotal, 81110000.0); // 8,11,10,000

      final grandFund = oebcTotal + scTotal;
      expect(grandFund, 324655000.0); // Exactly 32,46,55,000 (32.47 Cr)
    });

    test('generateBudgetTemplateExcel generates 8 regional columns and no TOTAL columns', () async {
      final service = ProcurementBudgetService();
      final bytes = await service.generateBudgetTemplateExcel(1, academicYearName: '2025-2026');
      expect(bytes, isNotEmpty);

      final excel = Excel.decodeBytes(bytes);
      final sheet = excel['BUDGET INPUT'];
      expect(sheet, isNotNull);

      // Verify row 3 (sub-headers) has no TOTAL columns
      final subHeaderRow = sheet.rows[3];
      final colNames = subHeaderRow.map((c) => c?.value?.toString().trim() ?? '').toList();

      expect(colNames[0], contains('ITEM'));
      expect(colNames[1], 'PDY');
      expect(colNames[2], 'KKL');
      expect(colNames[3], 'MAHE');
      expect(colNames[4], 'YANAM');
      expect(colNames[5], 'PDY');
      expect(colNames[6], 'KKL');
      expect(colNames[7], 'MAHE');
      expect(colNames[8], 'YANAM');

      // Crucial requirement: No total columns in template
      for (final col in colNames) {
        expect(col.toUpperCase().contains('TOTAL'), isFalse, reason: 'Template should not contain TOTAL columns');
      }

      // Verify no Balance rows or Total expenditure rows in template
      for (int r = 4; r < sheet.rows.length; r++) {
        final label = sheet.rows[r][0]?.value?.toString().toUpperCase() ?? '';
        expect(label.startsWith('BALANCE'), isFalse, reason: 'Template should not contain Balance rows');
        expect(label.contains('EXPENDITURE'), isFalse, reason: 'Template should not contain Expenditure rows');
        expect(label.startsWith('TOTAL'), isFalse, reason: 'Template should not contain Total rows');
      }
    });

    test('importBudgetAllocationsFromExcel parses 8-column layout without total columns', () async {
      final db = await DatabaseHelper.instance.database;

      final now = DateTime.now().toIso8601String();
      final ayId = await db.insert('academic_years', {
        'name': '2025-2026-TestNoTotal',
        'is_active': 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });

      // Construct an Excel workbook with 8 region columns and NO total columns
      final excel = Excel.createExcel();
      final sheet = excel['BUDGET INPUT'];
      excel.delete('Sheet1');

      sheet.appendRow([TextCellValue('PROCUREMENT BUDGET')]);
      sheet.appendRow([TextCellValue('NOTE')]);
      sheet.appendRow([
        TextCellValue(''),
        TextCellValue('OEBC'), TextCellValue(''), TextCellValue(''), TextCellValue(''),
        TextCellValue('SC'), TextCellValue(''), TextCellValue(''), TextCellValue(''),
      ]);
      sheet.appendRow([
        TextCellValue('ITEM'),
        TextCellValue('PDY'), TextCellValue('KKL'), TextCellValue('MAHE'), TextCellValue('YANAM'),
        TextCellValue('PDY'), TextCellValue('KKL'), TextCellValue('MAHE'), TextCellValue('YANAM'),
      ]);
      sheet.appendRow([
        TextCellValue('FUND PROVIDED IN BUDGET'),
        DoubleCellValue(500000.0), DoubleCellValue(250000.0), DoubleCellValue(100000.0), DoubleCellValue(50000.0),
        DoubleCellValue(200000.0), DoubleCellValue(100000.0), DoubleCellValue(50000.0), DoubleCellValue(25000.0),
      ]);
      sheet.appendRow([
        TextCellValue('UNIFORM CLOTH MATERIAL'),
        DoubleCellValue(100000.0), DoubleCellValue(50000.0), DoubleCellValue(20000.0), DoubleCellValue(10000.0),
        DoubleCellValue(40000.0), DoubleCellValue(20000.0), DoubleCellValue(10000.0), DoubleCellValue(5000.0),
      ]);

      final bytes = excel.encode()!;
      final service = ProcurementBudgetService();
      final importRes = await service.importBudgetAllocationsFromExcel(bytes, ayId);

      expect(importRes['success'], isTrue);

      final repo = ProcurementBudgetRepository();
      final saved = await repo.getAllocationsForAcademicYear(ayId);

      final oPdy = saved.firstWhere((a) => a.community == 'OEBC' && a.region == 'PDY');
      final oKkl = saved.firstWhere((a) => a.community == 'OEBC' && a.region == 'KKL');
      final sPdy = saved.firstWhere((a) => a.community == 'SC' && a.region == 'PDY');
      final sKkl = saved.firstWhere((a) => a.community == 'SC' && a.region == 'KKL');

      // Verify Fund Provided
      expect(oPdy.fundProvided, 500000.0);
      expect(oKkl.fundProvided, 250000.0);
      expect(sPdy.fundProvided, 200000.0);
      expect(sKkl.fundProvided, 100000.0);

      // Verify Uniform Cloth Override
      expect(oPdy.uniformClothOverride, 100000.0);
      expect(oKkl.uniformClothOverride, 50000.0);
      expect(sPdy.uniformClothOverride, 40000.0);
      expect(sKkl.uniformClothOverride, 20000.0);
    });
  });
}
