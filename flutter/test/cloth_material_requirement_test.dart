import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/services/excel_service.dart';
import 'package:dse_procurement/services/report_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_cloth_test_').path;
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

  group('Cloth Material Requirement Output Tests', () {
    test('Calculates and returns exact 17-column regional statements', () async {
      final dbHelper = DatabaseHelper.instance;
      final db = await dbHelper.database;
      final reportService = ReportService();

      // Ensure regions exist
      final regionNames = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
      for (var r in regionNames) {
        final res = await db.query('regions', where: 'name = ?', whereArgs: [r]);
        if (res.isEmpty) {
          await db.insert('regions', {
            'code': r.toUpperCase().substring(0, 3),
            'name': r,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });
        }
      }

      final ayRes = await db.query('academic_years', limit: 1);
      int ayId;
      String ayName;
      if (ayRes.isNotEmpty) {
        ayId = ayRes.first['id'] as int;
        ayName = (ayRes.first['name'] as String).trim();
      } else {
        ayId = await db.insert('academic_years', {
          'name': '2026-27',
          'is_active': 1,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        ayName = '2026-27';
      }

      final result = await reportService.generateOfficialClothMaterialRequirementReport(ayId);

      expect(result.academicYearName, ayName);
      expect(result.regionalStatements.containsKey('Puducherry'), true);
      expect(result.regionalStatements.containsKey('Karaikal'), true);
      expect(result.regionalStatements.containsKey('Mahe'), true);
      expect(result.regionalStatements.containsKey('Yanam'), true);

      // Verify Puducherry Statement Heading
      final puducherryStmt = result.getStatement('Puducherry')!;
      expect(
        puducherryStmt.heading,
        'Requirement of cloth materials in respect of Puducherry region for the year $ayName',
      );

      // Verify Section 1: BOYS (OEBC)
      expect(puducherryStmt.boysOebcRows.length, 5);
      expect(puducherryStmt.boysOebcRows[0].label.startsWith('Govt. Schools'), true);
      expect(puducherryStmt.boysOebcRows[1].label.startsWith('Aided Schools'), true);
      expect(puducherryStmt.boysOebcRows[2].label, 'Total Beneficiaries');
      expect(puducherryStmt.boysOebcRows[3].label, 'Shirt material for 2 nos');
      expect(puducherryStmt.boysOebcRows[4].label, 'Pant material for 2 nos');

      // Verify Section 2: GIRLS (OEBC)
      expect(puducherryStmt.girlsOebcRows.length, 7);
      expect(puducherryStmt.girlsOebcRows[0].label.startsWith('Govt. Schools'), true);
      expect(puducherryStmt.girlsOebcRows[1].label.startsWith('Aided Schools'), true);
      expect(puducherryStmt.girlsOebcRows[2].label, 'Total Beneficiaries');
      expect(puducherryStmt.girlsOebcRows[3].label, 'Shirt material for 2 nos');
      expect(puducherryStmt.girlsOebcRows[4].label, 'Skirt for 2 nos');
      expect(puducherryStmt.girlsOebcRows[5].label, 'Chudi pant for 2 nos');
      expect(puducherryStmt.girlsOebcRows[6].label, 'Overcoat material for 2 nos');

      // Verify Section 3: BOYS (SC)
      expect(puducherryStmt.boysScRows.length, 5);
      expect(puducherryStmt.boysScRows[0].label.startsWith('Govt. Schools'), true);
      expect(puducherryStmt.boysScRows[1].label.startsWith('Aided Schools'), true);
      expect(puducherryStmt.boysScRows[2].label, 'Total Beneficiaries');
      expect(puducherryStmt.boysScRows[3].label, 'Shirt material for 2 nos');
      expect(puducherryStmt.boysScRows[4].label, 'Pant material for 2 nos');

      // Verify Section 4: Girls (SC)
      expect(puducherryStmt.girlsScRows.length, 7);
      expect(puducherryStmt.girlsScRows[0].label.startsWith('Govt. Schools'), true);
      expect(puducherryStmt.girlsScRows[1].label.startsWith('Aided Schools'), true);
      expect(puducherryStmt.girlsScRows[2].label, 'Total Beneficiaries');
      expect(puducherryStmt.girlsScRows[3].label, 'Shirt material for 2 nos');
      expect(puducherryStmt.girlsScRows[4].label, 'Skirt for 2 nos');
      expect(puducherryStmt.girlsScRows[5].label, 'Chudi pant for 2 nos');
      expect(puducherryStmt.girlsScRows[6].label, 'Overcoat material for 2 nos');

      // Verify Section 5: Standard wise Student Strength
      expect(puducherryStmt.studentStrengthRows.length, 3);
      expect(puducherryStmt.studentStrengthRows[0].label, 'OEBC Student Strength');
      expect(puducherryStmt.studentStrengthRows[1].label, 'SC Student Strength');
      expect(puducherryStmt.studentStrengthRows[2].label, 'Grand Total');

      // Verify Mathematical Invariants for 17-column logic
      for (var r in puducherryStmt.studentStrengthRows) {
        final expectedTotal1To8 = r.std1 + r.std2 + r.std3 + r.std4 + r.std5 + r.std6 + r.std7 + r.std8;
        expect(r.total1To8, expectedTotal1To8);

        final expectedTotal9To12 = r.std9 + r.std10 + r.std11 + r.std12;
        expect(r.total9To12, expectedTotal9To12);

        final expectedGrandTotal = expectedTotal1To8 + r.lkgUkg + expectedTotal9To12;
        expect(r.grandTotal, expectedGrandTotal);
      }
    });

    test('Stitching Cost Output generates OEBC and SC statements with exact column structure', () async {
      final dbHelper = DatabaseHelper.instance;
      final db = await dbHelper.database;
      final reportService = ReportService();

      final ayRes = await db.query('academic_years', limit: 1);
      final ayId = ayRes.first['id'] as int;
      final ayName = (ayRes.first['name'] as String).trim();

      final stitchingRes = await reportService.generateOfficialStitchingCostReport(ayId);

      // Statements Titles
      expect(
        stitchingRes.oebcStatement.title,
        'Statement Showing details of expenditure towards Stitching charges to OEBC Students for the Academic Year $ayName',
      );
      expect(
        stitchingRes.scStatement.title,
        'Statement Showing details of expenditure towards Stitching charges to SC Students for the Academic Year $ayName',
      );

      // Verify OEBC Statement Row Structure
      final oebcRows = stitchingRes.oebcStatement.rows;
      expect(oebcRows.any((r) => r.item == 'Primary Classes'), true);
      expect(oebcRows.any((r) => r.item.contains('Boys') && r.item.contains('I to V')), true);
      expect(oebcRows.any((r) => r.item.contains('Girls') && r.item.contains('I to V')), true);
      expect(oebcRows.any((r) => r.item.contains('Boys') && r.item.contains('VI to VIII')), true);
      expect(oebcRows.any((r) => r.item.contains('Girls') && r.item.contains('VI to VIII')), true);
      expect(oebcRows.any((r) => r.item == 'Higher Classes'), true);
      expect(oebcRows.any((r) => r.item.contains('LKG & UKG')), true);
      expect(oebcRows.any((r) => r.item.contains('Boys') && r.item.contains('IX to XII')), true);
      expect(oebcRows.any((r) => r.item.contains('Girls') && r.item.contains('IX to XII')), true);
      expect(oebcRows.any((r) => r.item == 'Total Stitching Charges'), true);

      // Verify Mathematical Cross-Sum
      for (var r in oebcRows) {
        if (!r.isSectionHeader) {
          final sumCosts = r.puducherryCost + r.karaikalCost + r.maheCost + r.yanamCost;
          expect(r.grandTotalCost, sumCosts);
        }
      }

      // Verify Actual Mode execution without errors
      final actualStitchingRes = await reportService.generateOfficialStitchingCostReport(ayId, isActual: true);
      expect(actualStitchingRes.oebcStatement.rows.isNotEmpty, true);
      expect(actualStitchingRes.scStatement.rows.isNotEmpty, true);

      final actualClothRes = await reportService.generateOfficialClothMaterialRequirementReport(ayId, isActual: true);
      expect(actualClothRes.regionalStatements.isNotEmpty, true);
    });

    test('Excel Export generates populated workbooks for single region and Consolidated All 4 Regions', () async {
      final dbHelper = DatabaseHelper.instance;
      final db = await dbHelper.database;
      final reportService = ReportService();
      final excelService = ExcelService();

      final ayRes = await db.query('academic_years', limit: 1);
      final ayId = ayRes.first['id'] as int;

      final clothRes = await reportService.generateOfficialClothMaterialRequirementReport(ayId);

      // 1. Single Region Export
      final singlePath = await excelService.generateOfficialClothMaterialRequirementExcel(
        clothRes,
        regionFilter: 'Puducherry',
      );
      expect(singlePath.isNotEmpty, true);
      final singleFile = File(singlePath);
      expect(singleFile.existsSync(), true);
      expect(singleFile.lengthSync() > 1000, true);

      // 2. All 4 Regions (Consolidated) Export
      final allPath = await excelService.generateOfficialClothMaterialRequirementExcel(
        clothRes,
        regionFilter: 'All 4 Regions (Consolidated)',
      );
      expect(allPath.isNotEmpty, true);
      final allFile = File(allPath);
      expect(allFile.existsSync(), true);
      expect(allFile.lengthSync() > 2000, true);

      // 3. Stitching Cost Excel Export
      final stitchRes = await reportService.generateOfficialStitchingCostReport(ayId);
      final stitchPath = await excelService.generateOfficialStitchingCostExcel(stitchRes, categoryTab: 'ALL');
      expect(stitchPath.isNotEmpty, true);
      final stitchFile = File(stitchPath);
      expect(stitchFile.existsSync(), true);
      expect(stitchFile.lengthSync() > 1000, true);
    });
  });
}
