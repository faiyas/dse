import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/services/report_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_statutory_modes_test_').path;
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

  group('Statutory Report Generation - Estimation vs Actual Tests', () {
    late DatabaseHelper dbHelper;
    late ReportService reportService;
    int academicYearId = 1;

    setUpAll(() async {
      dbHelper = DatabaseHelper.instance;
      reportService = ReportService();
      final db = await dbHelper.database;

      // Seed test Academic Year
      academicYearId = await db.insert('academic_years', {
        'name': '2026-27',
        'is_active': 1,
        'is_archived': 0,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      final now = DateTime.now().toIso8601String();

      // Ensure Regions
      final regRes = await db.query('regions', where: 'name = ?', whereArgs: ['Puducherry']);
      int regId;
      if (regRes.isNotEmpty) {
        regId = regRes.first['id'] as int;
      } else {
        regId = await db.insert('regions', {'name': 'Puducherry', 'code': 'PUD', 'created_at': now, 'updated_at': now});
      }

      // Ensure Zone
      final zoneRes = await db.query('zones', where: 'name = ?', whereArgs: ['Zone 1']);
      int zoneId;
      if (zoneRes.isNotEmpty) {
        zoneId = zoneRes.first['id'] as int;
      } else {
        zoneId = await db.insert('zones', {
          'name': 'Zone 1',
          'code': 'Z1',
          'region_id': regId,
          'created_at': now,
          'updated_at': now,
        });
      }

      // Ensure School
      final schoolRes = await db.query('schools', where: 'name = ?', whereArgs: ['Govt GHSS Puducherry']);
      int schoolId;
      if (schoolRes.isNotEmpty) {
        schoolId = schoolRes.first['id'] as int;
      } else {
        schoolId = await db.insert('schools', {
          'name': 'Govt GHSS Puducherry',
          'udise_code': '34020100101',
          'zone_id': zoneId,
          'management_type': 'Government',
          'status': 'active',
          'created_at': now,
          'updated_at': now,
        });
      }

      // Ensure Class 1
      final classRes = await db.query('class_levels', where: 'name = ?', whereArgs: ['Class 1']);
      int class1Id;
      if (classRes.isNotEmpty) {
        class1Id = classRes.first['id'] as int;
      } else {
        class1Id = await db.insert('class_levels', {
          'name': 'Class 1',
          'display_order': 1,
          'is_pre_primary': 0,
          'created_at': now,
          'updated_at': now,
        });
      }

      // Ensure Caste Categories
      final oebcRes = await db.query('caste_categories', where: 'code = ?', whereArgs: ['OEBC']);
      int oebcId = oebcRes.isNotEmpty ? (oebcRes.first['id'] as int) : await db.insert('caste_categories', {'code': 'OEBC', 'name': 'Other Economically Backward Classes', 'created_at': now, 'updated_at': now});

      final scRes = await db.query('caste_categories', where: 'code = ?', whereArgs: ['SC']);
      int scId = scRes.isNotEmpty ? (scRes.first['id'] as int) : await db.insert('caste_categories', {'code': 'SC', 'name': 'Scheduled Caste', 'created_at': now, 'updated_at': now});

      // 1. Seed Estimation Data (student_counts & caste_student_counts)
      final scIdRow = await db.insert('student_counts', {
        'school_id': schoolId,
        'academic_year_id': academicYearId,
        'class_level_id': class1Id,
        'boys_count': 50,
        'girls_count': 40,
        'created_at': now,
        'updated_at': now,
      });
      await db.insert('caste_student_counts', {
        'student_count_id': scIdRow,
        'caste_category_id': oebcId,
        'boys_count': 30,
        'girls_count': 25,
      });
      await db.insert('caste_student_counts', {
        'student_count_id': scIdRow,
        'caste_category_id': scId,
        'boys_count': 20,
        'girls_count': 15,
      });

      // 2. Seed Actual Data (actual_student_counts & actual_caste_student_counts)
      final ascIdRow = await db.insert('actual_student_counts', {
        'school_id': schoolId,
        'academic_year_id': academicYearId,
        'class_level_id': class1Id,
        'boys_count': 55,
        'girls_count': 45,
        'created_at': now,
        'updated_at': now,
      });
      await db.insert('actual_caste_student_counts', {
        'actual_student_count_id': ascIdRow,
        'caste_category_id': oebcId,
        'boys_count': 33,
        'girls_count': 27,
      });
      await db.insert('actual_caste_student_counts', {
        'actual_student_count_id': ascIdRow,
        'caste_category_id': scId,
        'boys_count': 22,
        'girls_count': 18,
      });

      // Seed a textbook & notebook item
      await db.insert('textbooks', {
        'code': 'TB101',
        'name': 'Tamil Primer 1',
        'class_level_id': class1Id,
        'syllabus': 'NCERT',
        'subject': 'Tamil',
        'medium': 'Tamil',
        'rate': 65.0,
        'total_stock': 0,
      });
      await db.insert('notebook_items', {
        'code': 'NB101',
        'name': '192 Pg Ruled Notebook',
        'class_level_id': class1Id,
        'type': 'Exercise',
        'ruling_type': 'Single Line',
        'page_count': 192,
        'rate': 35.0,
        'total_stock': 0,
      });
    });

    test('Annexure I generates distinct counts for Estimation vs Actual', () async {
      final repEst = await reportService.generateAnnexureI(academicYearId, isActual: false);
      final repAct = await reportService.generateAnnexureI(academicYearId, isActual: true);

      expect(repEst.rows.isNotEmpty, isTrue);
      expect(repAct.rows.isNotEmpty, isTrue);

      final estTotalRows = repEst.rows.where((r) => r.cells.first.contains('Total Beneficiaries')).toList();
      final actTotalRows = repAct.rows.where((r) => r.cells.first.contains('Total Beneficiaries')).toList();

      final estSum = estTotalRows.fold(0, (s, r) => s + (int.tryParse(r.cells.last) ?? 0));
      final actSum = actTotalRows.fold(0, (s, r) => s + (int.tryParse(r.cells.last) ?? 0));

      expect(estSum, equals(90));
      expect(actSum, equals(100));
    });

    test('Annexure III (Uniform Budget) generates proportional values based on data mode', () async {
      final repEst = await reportService.generateAnnexureIII(academicYearId, isActual: false);
      final repAct = await reportService.generateAnnexureIII(academicYearId, isActual: true);

      expect(repEst.rows.isNotEmpty, isTrue);
      expect(repAct.rows.isNotEmpty, isTrue);
    });

    test('Annexures IV, V, VI support isActual parameter cleanly', () async {
      final rep4 = await reportService.generateAnnexureIV(academicYearId, isActual: true);
      final rep5 = await reportService.generateAnnexureV(academicYearId, isActual: true);
      final rep6 = await reportService.generateAnnexureVI(academicYearId, isActual: true);

      expect(rep4.rows.isNotEmpty, isTrue);
      expect(rep5.rows.isNotEmpty, isTrue);
      expect(rep6.rows.isNotEmpty, isTrue);
    });

    test('Regional Textbook Requirement Report switches demand correctly for Estimation vs Actual', () async {
      final repEst = await reportService.generateRegionalTextbookRequirementReport(
        academicYearId: academicYearId,
        syllabus: 'NCERT',
        community: 'TOTAL',
        isActual: false,
      );

      final repAct = await reportService.generateRegionalTextbookRequirementReport(
        academicYearId: academicYearId,
        syllabus: 'NCERT',
        community: 'TOTAL',
        isActual: true,
      );

      expect(repEst.rows.isNotEmpty, isTrue);
      expect(repAct.rows.isNotEmpty, isTrue);
    });

    test('Regional Notebook Requirement Report switches demand correctly for Estimation vs Actual', () async {
      final repEst = await reportService.generateRegionalNotebookRequirementReport(
        academicYearId: academicYearId,
        notebookType: 'ALL',
        community: 'TOTAL',
        isActual: false,
      );

      final repAct = await reportService.generateRegionalNotebookRequirementReport(
        academicYearId: academicYearId,
        notebookType: 'ALL',
        community: 'TOTAL',
        isActual: true,
      );

      expect(repEst.rows.isNotEmpty, isTrue);
      expect(repAct.rows.isNotEmpty, isTrue);
    });

    test('Statutory Cloth Requirement & Stitching Cost Report Data generate without error', () async {
      final clothEst = await reportService.generateStatutoryClothRequirementReportData(academicYearId, isActual: false);
      final clothAct = await reportService.generateStatutoryClothRequirementReportData(academicYearId, isActual: true);
      final stitchEst = await reportService.generateStatutoryStitchingChargesReportData(academicYearId, isActual: false);
      final stitchAct = await reportService.generateStatutoryStitchingChargesReportData(academicYearId, isActual: true);
      final clothCostEst = await reportService.generateStatutoryClothCostReportData(academicYearId, isActual: false);
      final clothCostAct = await reportService.generateStatutoryClothCostReportData(academicYearId, isActual: true);

      expect(clothEst.rows, isNotNull);
      expect(clothAct.rows, isNotNull);
      expect(stitchEst.rows, isNotNull);
      expect(stitchAct.rows, isNotNull);
      expect(clothCostEst.rows, isNotNull);
      expect(clothCostAct.rows, isNotNull);
    });

    test('Cloth Material Requirement scales dynamically with uniformSetCount', () async {
      final cloth2Sets = await reportService.generateOfficialClothMaterialRequirementReport(
        academicYearId,
        uniformSetCount: 2,
      );
      final cloth3Sets = await reportService.generateOfficialClothMaterialRequirementReport(
        academicYearId,
        uniformSetCount: 3,
      );

      final pdy2 = cloth2Sets.getStatement('Puducherry')!;
      final pdy3 = cloth3Sets.getStatement('Puducherry')!;

      final shirt2Row = pdy2.boysOebcRows.firstWhere((r) => r.label.contains('Shirt material'));
      final shirt3Row = pdy3.boysOebcRows.firstWhere((r) => r.label.contains('Shirt material'));

      // 3 sets requirement should be exactly 1.5x of 2 sets requirement (30 boys * 1.25m * 2 = 75m vs 30 boys * 1.25m * 3 = 112.5m)
      expect(shirt3Row.std1, equals(shirt2Row.std1 * 1.5));
    });

    test('Stitching Cost Report scales expenditure dynamically with uniformSetCount', () async {
      final stitch2Sets = await reportService.generateOfficialStitchingCostReport(
        academicYearId,
        uniformSetCount: 2,
      );
      final stitch3Sets = await reportService.generateOfficialStitchingCostReport(
        academicYearId,
        uniformSetCount: 3,
      );

      final oebc2Tot = stitch2Sets.oebcStatement.rows.firstWhere((r) => r.isGrandTotal);
      final oebc3Tot = stitch3Sets.oebcStatement.rows.firstWhere((r) => r.isGrandTotal);

      // 3 sets expenditure should be exactly 1.5x of 2 sets expenditure
      expect(oebc3Tot.grandTotalCost, equals(oebc2Tot.grandTotalCost * 1.5));
    });

    test('Textbook Requirement applies discountPct and bufferPct correctly', () async {
      final repZeroDiscount = await reportService.generateRegionalTextbookRequirementReport(
        academicYearId: academicYearId,
        syllabus: 'NCERT',
        community: 'TOTAL',
        bookDiscountPct: 0.0,
        additionalBufferPct: 0.0,
      );
      final repTenDiscount = await reportService.generateRegionalTextbookRequirementReport(
        academicYearId: academicYearId,
        syllabus: 'NCERT',
        community: 'TOTAL',
        bookDiscountPct: 10.0,
        additionalBufferPct: 0.0,
      );

      final rowZero = repZeroDiscount.rows.firstWhere((r) => r.cells[1] == 'TB101');
      final rowTen = repTenDiscount.rows.firstWhere((r) => r.cells[1] == 'TB101');

      // 90 copies * ₹65.0 = 5850.00 vs 10% discount: 90 * ₹58.50 = 5265.00
      expect(double.parse(rowZero.cells[9]), equals(5850.00));
      expect(double.parse(rowTen.cells[9]), equals(5265.00));
    });

    test('Notebook Requirement applies bufferPct and calculates net price without book discount', () async {
      final repZeroBuffer = await reportService.generateRegionalNotebookRequirementReport(
        academicYearId: academicYearId,
        notebookType: 'ALL',
        community: 'TOTAL',
        additionalBufferPct: 0.0,
      );
      final repTenBuffer = await reportService.generateRegionalNotebookRequirementReport(
        academicYearId: academicYearId,
        notebookType: 'ALL',
        community: 'TOTAL',
        additionalBufferPct: 10.0,
      );

      final rowZero = repZeroBuffer.rows.firstWhere((r) => r.cells[1] == 'NB101');
      final rowTen = repTenBuffer.rows.firstWhere((r) => r.cells[1] == 'NB101');

      // 90 copies * ₹35.0 = 3150.00
      expect(double.parse(rowZero.cells[9]), equals(3150.00));
      // 90 copies + 10% buffer (9 copies) = 99 copies * ₹35.0 = 3465.00
      expect(double.parse(rowTen.cells[9]), equals(3465.00));
    });
  });
}
