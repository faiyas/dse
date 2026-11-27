import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/services/report_service.dart';
import 'package:dse_procurement/services/sanction_report_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_community_stock_test_').path;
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

  group('Community Stock on Hand Attribution Tests', () {
    late Database db;
    late ReportService reportService;
    late SanctionReportService sanctionReportService;
    int testAyId = 999;

    setUp(() async {
      reportService = ReportService();
      sanctionReportService = SanctionReportService();
      db = await DatabaseHelper.instance.database;

      // Seed test academic year
      await db.insert('academic_years', {
        'id': testAyId,
        'name': '2027-2028',
        'is_active': 1,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed regions & zones
      await db.insert('regions', {
        'id': 1,
        'name': 'Puducherry',
        'code': 'PUDUCHERRY',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);

      await db.insert('zones', {
        'id': 1,
        'region_id': 1,
        'name': 'Zone 1',
        'code': 'Z1',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);

      // Seed school
      await db.insert('schools', {
        'id': 1,
        'zone_id': 1,
        'name': 'Model HSS Puducherry',
        'udise_code': '34020100101',
        'management_type': 'Government',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await db.insert('school_benefit_settings', {
        'school_id': 1,
        'uniform_enabled': 1,
        'ncert_enabled': 1,
        'samacheer_enabled': 1,
        'notebook_enabled': 1,
        'cursive_notebook_enabled': 1,
        'exercise_notebook_enabled': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed notebook item
      await db.insert('notebook_items', {
        'id': 101,
        'code': 'E_SHORTRULE1',
        'name': 'SHORTSIZE RULED120P',
        'type': 'Exercise',
        'class_level_id': 3, // Class 1
        'ruling_type': 'SHORT RULED',
        'page_count': 120,
        'rate': 32.863,
        'total_stock': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed notebook config: 2 books per student for class 3 (Class 1)
      await db.insert('notebook_configurations', {
        'id': 101,
        'class_level_id': 3,
        'notebook_item_id': 101,
        'quantity_per_student': 2,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed student census: 100 students total (30 SC, 70 OEBC)
      await db.insert('student_counts', {
        'id': 501,
        'school_id': 1,
        'academic_year_id': testAyId,
        'class_level_id': 3,
        'boys_count': 50,
        'girls_count': 50,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // SC count = 30 (15 boys, 15 girls)
      await db.insert('caste_student_counts', {
        'id': 601,
        'student_count_id': 501,
        'caste_category_id': 1, // SC
        'boys_count': 15,
        'girls_count': 15,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // OEBC count = 70 (35 boys, 35 girls)
      await db.insert('caste_student_counts', {
        'id': 602,
        'student_count_id': 501,
        'caste_category_id': 2, // OEBC
        'boys_count': 35,
        'girls_count': 35,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed Central Warehouse Stock on Hand = 40 books for E_SHORTRULE1
      await db.insert('warehouse_stock_entries', {
        'id': 701,
        'academic_year_id': testAyId,
        'scheme_type': 'NOTEBOOK',
        'item_id': 101,
        'opening_stock': 10,
        'received_stock': 30, // Total = 40
        'stock_unit': 'Units',
        'region_name': 'Puducherry',
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed textbook item
      await db.insert('textbooks', {
        'id': 201,
        'code': 'TB_TAMIL1',
        'name': 'Tamil Primer Class 1',
        'class_level_id': 3, // Class 1
        'syllabus': 'NCERT',
        'subject': 'Tamil',
        'medium': 'Tamil',
        'rate': 45.0,
        'total_stock': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed warehouse stock for Textbook TB_TAMIL1 = 50 copies
      await db.insert('warehouse_stock_entries', {
        'id': 702,
        'academic_year_id': testAyId,
        'scheme_type': 'NCERT',
        'item_id': 201,
        'opening_stock': 20,
        'received_stock': 30, // Total = 50
        'stock_unit': 'Units',
        'region_name': 'Puducherry',
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed uniform items for Uniform Sanction Statement
      await db.insert('uniform_items', {
        'id': 301,
        'code': 'SHIRT_MAT',
        'name': 'Shirt Material',
        'item_type': 'shirt',
        'unit': 'Meters',
        'rate_per_meter': 75.0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await db.insert('uniform_items', {
        'id': 302,
        'code': 'PANT_MAT',
        'name': 'Pant Material',
        'item_type': 'pant',
        'unit': 'Meters',
        'rate_per_meter': 85.0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await db.insert('uniform_items', {
        'id': 303,
        'code': 'SHOE_1',
        'name': 'School Shoes Class 1',
        'item_type': 'shoe',
        'unit': 'Pairs',
        'rate_per_meter': 250.0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed uniform configs for Class 1 (id 3): 1.5m shirt, 1.2m pant
      await db.insert('uniform_configurations', {
        'id': 401,
        'class_level_id': 3,
        'uniform_item_id': 301,
        'gender': 'all',
        'meter': 1.5,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await db.insert('uniform_configurations', {
        'id': 402,
        'class_level_id': 3,
        'uniform_item_id': 302,
        'gender': 'all',
        'meter': 1.2,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed warehouse stock for Shirt Material (id 301) = 30 meters
      await db.insert('warehouse_stock_entries', {
        'id': 703,
        'academic_year_id': testAyId,
        'scheme_type': 'UNIFORM',
        'item_id': 301,
        'opening_stock': 10,
        'received_stock': 20, // Total = 30
        'stock_unit': 'Meters',
        'region_name': 'Puducherry',
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Seed warehouse stock for Shoes (id 303) = 15 pairs
      await db.insert('warehouse_stock_entries', {
        'id': 704,
        'academic_year_id': testAyId,
        'scheme_type': 'UNIFORM',
        'item_id': 303,
        'opening_stock': 5,
        'received_stock': 10, // Total = 15
        'stock_unit': 'Pairs',
        'region_name': 'Puducherry',
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });

    test('Notebook Indent: SC stock is 0, OEBC stock is 40, TOTAL stock is 40, and OEBC + SC = TOTAL', () async {
      // 1. Generate SC report
      final scData = await reportService.generateRegionalNotebookRequirementReport(
        academicYearId: testAyId,
        notebookType: 'Exercise',
        community: 'SC',
        additionalBufferPct: 3.0,
      );

      // 2. Generate OEBC report
      final oebcData = await reportService.generateRegionalNotebookRequirementReport(
        academicYearId: testAyId,
        notebookType: 'Exercise',
        community: 'OEBC',
        additionalBufferPct: 3.0,
      );

      // 3. Generate TOTAL report
      final totalData = await reportService.generateRegionalNotebookRequirementReport(
        academicYearId: testAyId,
        notebookType: 'Exercise',
        community: 'TOTAL',
        additionalBufferPct: 3.0,
      );

      final scRow = scData.rows.firstWhere((r) => r.cells.first == 'E_SHORTRULE1');
      final oebcRow = oebcData.rows.firstWhere((r) => r.cells.first == 'E_SHORTRULE1');
      final totalRow = totalData.rows.firstWhere((r) => r.cells.first == 'E_SHORTRULE1');

      // Col indices: 0=code, 1=desc, 2=rate, 3=PudActual, 4=PudStock, 5=PudNetReq, 6=PudBuffer, 7=PudFinalReq, 8=PudCost ... 27=TotalCopies, 28=TotalCost
      final scStock = int.parse(scRow.cells[4]);
      final oebcStock = int.parse(oebcRow.cells[4]);
      final totalStock = int.parse(totalRow.cells[4]);

      expect(scStock, equals(0), reason: 'SC must have 0 stock deducted');
      expect(oebcStock, equals(40), reason: 'OEBC must have full warehouse stock (40) deducted');
      expect(totalStock, equals(40), reason: 'TOTAL must have warehouse stock (40) deducted once');

      // Actual demands: 30 SC students * 2 = 60; 70 OEBC students * 2 = 140; Total = 200
      final scActual = int.parse(scRow.cells[3]);
      final oebcActual = int.parse(oebcRow.cells[3]);
      final totalActual = int.parse(totalRow.cells[3]);
      expect(scActual, equals(60));
      expect(oebcActual, equals(140));
      expect(totalActual, equals(200));
      expect(scActual + oebcActual, equals(totalActual));

      // Net requirements:
      // SC Net = 60 - 0 = 60
      // OEBC Net = 140 - 40 = 100
      // Total Net = 200 - 40 = 160
      final scNet = int.parse(scRow.cells[5]);
      final oebcNet = int.parse(oebcRow.cells[5]);
      final totalNet = int.parse(totalRow.cells[5]);
      expect(scNet, equals(60));
      expect(oebcNet, equals(100));
      expect(totalNet, equals(160));
      expect(scNet + oebcNet, equals(totalNet), reason: 'SC Net + OEBC Net must equal Total Net');

      // Sanction copies (+3% buffer):
      // SC: 60 + ceil(60 * 0.03 = 1.8 -> 2) = 62
      // OEBC: 100 + ceil(100 * 0.03 = 3) = 103
      // TOTAL: 160 + ceil(160 * 0.03 = 4.8 -> 5) = 165
      // 62 + 103 = 165!
      final scFinal = int.parse(scRow.cells[7]);
      final oebcFinal = int.parse(oebcRow.cells[7]);
      final totalFinal = int.parse(totalRow.cells[7]);
      expect(scFinal, equals(62));
      expect(oebcFinal, equals(103));
      expect(totalFinal, equals(165));
      expect(scFinal + oebcFinal, equals(totalFinal), reason: 'SC Sanction + OEBC Sanction must equal Total Sanction!');
    });

    test('Textbook Indent: SC stock is 0, OEBC stock is 50, TOTAL stock is 50, and OEBC + SC = TOTAL', () async {
      final scData = await reportService.generateRegionalTextbookRequirementReport(
        academicYearId: testAyId,
        syllabus: 'NCERT',
        community: 'SC',
        additionalBufferPct: 3.0,
      );

      final oebcData = await reportService.generateRegionalTextbookRequirementReport(
        academicYearId: testAyId,
        syllabus: 'NCERT',
        community: 'OEBC',
        additionalBufferPct: 3.0,
      );

      final totalData = await reportService.generateRegionalTextbookRequirementReport(
        academicYearId: testAyId,
        syllabus: 'NCERT',
        community: 'TOTAL',
        additionalBufferPct: 3.0,
      );

      final scRow = scData.rows.firstWhere((r) => r.cells[1] == 'TB_TAMIL1');
      final oebcRow = oebcData.rows.firstWhere((r) => r.cells[1] == 'TB_TAMIL1');
      final totalRow = totalData.rows.firstWhere((r) => r.cells[1] == 'TB_TAMIL1');

      // Col indices: 0=std, 1=code, 2=name, 3=rate, 4=PudActual, 5=PudStock, 6=PudNetReq, 7=PudBuffer, 8=PudFinalReq
      final scStock = scRow.cells[5].isEmpty ? 0 : int.parse(scRow.cells[5]);
      final oebcStock = oebcRow.cells[5].isEmpty ? 0 : int.parse(oebcRow.cells[5]);
      final totalStock = totalRow.cells[5].isEmpty ? 0 : int.parse(totalRow.cells[5]);

      expect(scStock, equals(0), reason: 'Textbook SC stock must be 0');
      expect(oebcStock, equals(50), reason: 'Textbook OEBC stock must be 50');
      expect(totalStock, equals(50), reason: 'Textbook TOTAL stock must be 50');

      final scActual = int.parse(scRow.cells[4]);
      final oebcActual = int.parse(oebcRow.cells[4]);
      final totalActual = int.parse(totalRow.cells[4]);
      expect(scActual, equals(30));
      expect(oebcActual, equals(70));
      expect(totalActual, equals(100));

      final scNet = int.parse(scRow.cells[6]);
      final oebcNet = int.parse(oebcRow.cells[6]);
      final totalNet = int.parse(totalRow.cells[6]);
      expect(scNet, equals(30));
      expect(oebcNet, equals(20)); // 70 - 50 = 20
      expect(totalNet, equals(50)); // 100 - 50 = 50
      expect(scNet + oebcNet, equals(totalNet));
    });

    test('Uniform Sanction Statements: SC pool receives 0 stock, OEBC receives warehouse stock, SC + OEBC = ALL', () async {
      final sanctionData = await sanctionReportService.generateOfficialUniformSanctionReport(
        testAyId,
      );

      // Statement 1 (SC) & Statement 2 (SC) must have 0 stock
      expect(sanctionData.statement1.totalRow.totalStock, equals(0.0), reason: 'SC Stmt 1 totalStock must be 0');
      expect(sanctionData.statement2.totalRow.totalStock, equals(0.0), reason: 'SC Stmt 2 totalStock must be 0');
      expect(sanctionData.scCombinedGrandTotalRow.totalStock, equals(0.0), reason: 'SC Combined totalStock must be 0');

      // OEBC statement must have stock deducted (30 meters allocated)
      expect(sanctionData.oebcCombinedGrandTotalRow.totalStock, greaterThan(0.0), reason: 'OEBC Combined totalStock must reflect warehouse stock');

      // Invariant: SC + OEBC == All Categories Combined Grand Total
      expect(
        (sanctionData.scCombinedGrandTotalRow.totalStock + sanctionData.oebcCombinedGrandTotalRow.totalStock),
        closeTo(sanctionData.allCategoriesCombinedGrandTotalRow.totalStock, 0.01),
        reason: 'SC Stock + OEBC Stock must equal All Categories Stock',
      );
      expect(
        (sanctionData.scCombinedGrandTotalRow.totalCost + sanctionData.oebcCombinedGrandTotalRow.totalCost),
        closeTo(sanctionData.allCategoriesCombinedGrandTotalRow.totalCost, 0.01),
        reason: 'SC Cost + OEBC Cost must equal All Categories Cost',
      );
    });

    test('Shoes & Bags Indent: SC stock is 0, OEBC stock receives warehouse stock', () async {
      final scData = await reportService.generateRegionalShoeBagRequirementReport(
        academicYearId: testAyId,
        itemCategory: 'SHOES',
        community: 'SC',
      );
      final oebcData = await reportService.generateRegionalShoeBagRequirementReport(
        academicYearId: testAyId,
        itemCategory: 'SHOES',
        community: 'OEBC',
      );
      final totalData = await reportService.generateRegionalShoeBagRequirementReport(
        academicYearId: testAyId,
        itemCategory: 'SHOES',
        community: 'TOTAL',
      );

      final scRow = scData.rows.firstWhere((r) => r.cells.first == 'SHOE_1');
      final oebcRow = oebcData.rows.firstWhere((r) => r.cells.first == 'SHOE_1');
      final totalRow = totalData.rows.firstWhere((r) => r.cells.first == 'SHOE_1');

      final scStock = int.parse(scRow.cells[4]);
      final oebcStock = int.parse(oebcRow.cells[4]);
      final totalStock = int.parse(totalRow.cells[4]);

      expect(scStock, equals(0), reason: 'Shoe SC stock must be 0');
      expect(oebcStock, equals(15), reason: 'Shoe OEBC stock must be 15');
      expect(totalStock, equals(15), reason: 'Shoe TOTAL stock must be 15');
    });
  });
}
