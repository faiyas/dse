import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:excel/excel.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/services/excel_service.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/database/database_helper.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_excel_test_').path;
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

  group('Excel Export & Bulk Import Header Compatibility Tests', () {
    test('Header matching helper finds columns with spaces, underscores, and extra text', () {
      final exportHeaders = [
        'Academic Session',
        'Region',
        'Item Code',
        'Product Name',
        'Class / Category',
        'Specification',
        'Opening Old Stock (Prev Year)',
        'New Inward / Received Stock',
        'Total Warehouse Available',
        'Distributed to Schools',
        'Current Remaining Balance',
        'Stock Status',
        'Remarks',
      ];

      expect(
        ExcelService.findColumnIndex(exportHeaders, ['REGION', 'REGION_NAME']),
        1,
      );
      expect(
        ExcelService.findColumnIndex(exportHeaders, ['ITEM_CODE', 'ITEM CODE', 'CODE']),
        2,
      );
      expect(
        ExcelService.findColumnIndex(exportHeaders, ['ITEM_NAME', 'PRODUCT_NAME', 'NAME']),
        3,
      );
      expect(
        ExcelService.findColumnIndex(exportHeaders, ['OPENING_OLD_STOCK', 'OPENING OLD STOCK', 'OPENING_STOCK']),
        6,
      );
      expect(
        ExcelService.findColumnIndex(exportHeaders, ['NEW_INWARD_STOCK_RECEIVED', 'NEW INWARD / RECEIVED STOCK', 'RECEIVED_STOCK']),
        7,
      );
      expect(
        ExcelService.findColumnIndex(exportHeaders, ['REMARKS', 'REMARK']),
        12,
      );

      final templateHeaders = [
        'ACADEMIC_YEAR',
        'REGION',
        'ITEM_CODE',
        'ITEM_NAME',
        'CATEGORY_OR_CLASS',
        'UNIT',
        'OPENING_OLD_STOCK',
        'NEW_INWARD_STOCK_RECEIVED',
        'REMARKS',
      ];

      expect(
        ExcelService.findColumnIndex(templateHeaders, ['REGION', 'REGION_NAME']),
        1,
      );
      expect(
        ExcelService.findColumnIndex(templateHeaders, ['ITEM_CODE', 'ITEM CODE', 'CODE']),
        2,
      );
      expect(
        ExcelService.findColumnIndex(templateHeaders, ['ITEM_NAME', 'PRODUCT_NAME', 'NAME']),
        3,
      );
      expect(
        ExcelService.findColumnIndex(templateHeaders, ['OPENING_OLD_STOCK', 'OPENING OLD STOCK', 'OPENING_STOCK']),
        6,
      );
      expect(
        ExcelService.findColumnIndex(templateHeaders, ['NEW_INWARD_STOCK_RECEIVED', 'NEW INWARD / RECEIVED STOCK', 'RECEIVED_STOCK']),
        7,
      );
      expect(
        ExcelService.findColumnIndex(templateHeaders, ['REMARKS', 'REMARK']),
        8,
      );
    });

    test('Zone Head Stock & School Stock Distribution headers match properly', () {
      final zoneHeadExportHeaders = [
        'Academic Session',
        'Region',
        'Inspecting Officer & Store',
        'S.No',
        'Items',
        'Item Code',
        'Unit',
        'Quantity Received During Session (Inward)',
        'Prev Year Carryforward Stock on Hand',
        'Total Stock Available in Store',
        'Dispatched to Area Schools',
        'Live Stock on Hand (Store Balance)',
        'Remarks',
      ];

      expect(
        ExcelService.findColumnIndex(zoneHeadExportHeaders, [
          'INSPECTING_OFFICER_STORE',
          'INSPECTING OFFICER STORE',
          'INSPECTING OFFICER & STORE',
          'ZONE_HEAD',
        ]),
        2,
      );
      expect(
        ExcelService.findColumnIndex(zoneHeadExportHeaders, ['ITEM_CODE', 'ITEM CODE', 'CODE']),
        5,
      );
      expect(
        ExcelService.findColumnIndex(zoneHeadExportHeaders, ['ITEMS', 'ITEM_NAME', 'PRODUCT_NAME']),
        4,
      );
      expect(
        ExcelService.findColumnIndex(zoneHeadExportHeaders, [
          'QUANTITY_RECEIVED_DURING_SESSION_INWARD',
          'QUANTITY RECEIVED DURING SESSION INWARD',
          'CURRENT_CUMULATIVE_RECEIVED',
        ]),
        7,
      );
      expect(
        ExcelService.findColumnIndex(zoneHeadExportHeaders, [
          'PREV_CARRYFORWARD_STOCK_ON_HAND',
          'PREV YEAR CARRYFORWARD STOCK ON HAND',
        ]),
        8,
      );

      final schoolExportHeaders = [
        'Academic Session',
        'Zone Name',
        'Item Code',
        'Item Name',
        'UDISE Code',
        'School Name',
        'Student Census',
        'Gross Demand',
        'Previous Year Carryforward',
        'Net Requirement',
        'Distributed Stock Qty',
        'Status',
      ];

      expect(
        ExcelService.findColumnIndex(schoolExportHeaders, ['UDISE_CODE', 'UDISE CODE', 'UDISE']),
        4,
      );
      expect(
        ExcelService.findColumnIndex(schoolExportHeaders, ['ITEM_CODE', 'ITEM CODE', 'CODE']),
        2,
      );
      expect(
        ExcelService.findColumnIndex(schoolExportHeaders, ['ITEM_NAME', 'ITEM NAME', 'NAME']),
        3,
      );
      expect(
        ExcelService.findColumnIndex(schoolExportHeaders, [
          'DISTRIBUTED_STOCK_QTY',
          'DISTRIBUTED STOCK QTY',
          'NEW_QUANTITY_TO_ISSUE',
        ]),
        10,
      );
      expect(
        ExcelService.findColumnIndex(schoolExportHeaders, [
          'PREVIOUS_YEAR_CARRYFORWARD',
          'PREVIOUS YEAR CARRYFORWARD',
        ]),
        8,
      );
    });

    test('Bulk Import Warehouse Stock accepts an Export Data Excel file successfully', () async {
      final ayRepo = AcademicYearRepository();
      final ays = await ayRepo.getAllAcademicYears();
      expect(ays.isNotEmpty, true);
      final activeAy = ays.first;

      final excelService = ExcelService();

      // Ensure item exists in test database
      final db = await DatabaseHelper.instance.database;
      await db.insert('notebook_items', {
        'code': 'C_CURSIVE12',
        'name': 'Tamil Cursive 2',
        'type': 'Cursive',
        'class_level_id': 2,
        'ruling_type': 'Four Line',
        'page_count': 80,
        'rate': 25.0,
        'is_elective': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // 1. Create a simulated Exported Data Excel file
      final excel = Excel.createExcel();
      final sheet = excel['NOTEBOOK_Stock_Ledger'];
      excel.delete('Sheet1');

      sheet.appendRow([
        TextCellValue('Academic Session'),
        TextCellValue('Region'),
        TextCellValue('Item Code'),
        TextCellValue('Product Name'),
        TextCellValue('Class / Category'),
        TextCellValue('Specification'),
        TextCellValue('Opening Old Stock (Prev Year)'),
        TextCellValue('New Inward / Received Stock'),
        TextCellValue('Total Warehouse Available'),
        TextCellValue('Distributed to Schools'),
        TextCellValue('Current Remaining Balance'),
        TextCellValue('Stock Status'),
        TextCellValue('Remarks'),
      ]);

      // Row with C_CURSIVE12 (from the user image)
      sheet.appendRow([
        TextCellValue(activeAy.name),
        TextCellValue('Puducherry'),
        TextCellValue('C_CURSIVE12'),
        TextCellValue('Tamil Cursive 2'),
        TextCellValue('Class 2'),
        TextCellValue('80 Pgs'),
        DoubleCellValue(50.0),
        DoubleCellValue(200.0),
        DoubleCellValue(250.0),
        DoubleCellValue(0.0),
        DoubleCellValue(250.0),
        TextCellValue('IN STOCK'),
        TextCellValue('Test import from export ledger'),
      ]);

      final tempDir = Directory.systemTemp.createTempSync('excel_export_test_');
      final filePath = '${tempDir.path}/simulated_export.xlsx';
      final bytes = excel.encode()!;
      await File(filePath).writeAsBytes(bytes);

      // 2. Perform Bulk Import using the exported file
      final result = await excelService.importWarehouseStockFromExcel(
        filePath: filePath,
        schemeType: 'NOTEBOOK',
        academicYearId: activeAy.id,
      );

      // Verify that it parsed and succeeded without failing on Item Code "PUDUCHERRY"
      expect(result.rowsFailed, 0, reason: 'Errors: ${result.errorMessages.join(", ")}');
      expect(result.rowsInsertedOrUpdated >= 1, true);
      expect(result.totalRowsProcessed, 1);
    });
  });
}
