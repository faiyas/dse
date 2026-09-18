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
    _path ??= Directory.systemTemp.createTempSync('dse_statutory_test_').path;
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

  test('Statutory Regional Textbook Indent & Cost Report (NCERT & Samacheer)', () async {
    final dbHelper = DatabaseHelper.instance;
    final db = await dbHelper.database;
    final reportService = ReportService();

    // 1. Ensure test regions exist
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

    // 2. Ensure test academic year exists
    final ayRes = await db.query('academic_years', limit: 1);
    final ayId = ayRes.isNotEmpty
        ? (ayRes.first['id'] as int)
        : await db.insert('academic_years', {
            'name': '2025-2026',
            'is_active': 1,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });

    // 3. Generate NCERT Regional Report
    final ncertReport = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'OEBC',
      additionalBufferPct: 3.0,
      standardRange: 'All Standards',
    );

    expect(ncertReport.headers.length, 30);
    expect(ncertReport.headers[0], 'Std');
    expect(ncertReport.headers[1], 'Subject code');
    expect(ncertReport.headers[2], 'Subject');
    expect(ncertReport.headers[3], 'Rate');
    expect(ncertReport.headers.contains('Puducherry Actual requirement'), isTrue);
    expect(ncertReport.headers.contains('Karaikal Actual requirement'), isTrue);
    expect(ncertReport.headers.contains('Mahe Actual requirement'), isTrue);
    expect(ncertReport.headers.contains('Yanam Actual requirement'), isTrue);
    expect(ncertReport.headers.contains('Total No. of copies'), isTrue);
    expect(ncertReport.headers.contains('Total Cost'), isTrue);

    // Summary Total row must be present
    expect(ncertReport.rows.isNotEmpty, isTrue);
    expect(ncertReport.rows.last.cells.first, 'Total');

    // 4. Generate Samacheer Regional Report
    final samacheerReport = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'Samacheer',
      community: 'SC',
      additionalBufferPct: 3.0,
      standardRange: 'All Standards',
    );

    expect(samacheerReport.headers.length, 30);
    expect(samacheerReport.rows.isNotEmpty, isTrue);
    expect(samacheerReport.rows.last.cells.first, 'Total');

    // 5. Generate Notebook Regional Report
    final notebookReport = await reportService.generateRegionalNotebookRequirementReport(
      academicYearId: ayId,
      notebookType: 'ALL',
      community: 'OEBC',
      additionalBufferPct: 3.0,
      standardRange: 'All Standards',
    );

    expect(notebookReport.headers.length, 30);
    expect(notebookReport.headers[0], 'Std');
    expect(notebookReport.headers[1], 'Notebook code');
    expect(notebookReport.headers[2], 'Notebook Item Specification');
    expect(notebookReport.headers[3], 'Rate');
    expect(notebookReport.rows.isNotEmpty, isTrue);
    expect(notebookReport.rows.last.cells.first, 'Total');

    // 6. Test Book Buffer Exclusion ('Except' feature)
    // Insert a dummy textbook and dummy student counts
    final clRes = await db.query('class_levels', limit: 1);
    final clId = clRes.isNotEmpty ? (clRes.first['id'] as int) : 1;

    final tbId = await db.insert('textbooks', {
      'code': 'TB_EXCL_TEST',
      'name': 'Exclusion Test Book',
      'syllabus': 'NCERT',
      'class_level_id': clId,
      'subject': 'Mathematics',
      'rate': 100.0,
      'total_stock': 0,
    });

    // Generate with NO exclusions -> should have additionalBufferPct
    final repNoExcl = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'OEBC',
      additionalBufferPct: 10.0,
    );
    expect(repNoExcl.rows.isNotEmpty, isTrue);

    // Generate WITH exclusion for tbId -> buffer should be 0 for that book
    final repWithExcl = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'OEBC',
      additionalBufferPct: 10.0,
      excludedBookIds: {tbId},
    );
    expect(repWithExcl.rows.isNotEmpty, isTrue);
    // 7. Test Elective Region Targeting ('Puducherry Only')
    final elecTbId = await db.insert('textbooks', {
      'code': 'TB_ELEC_PDY_ONLY',
      'name': 'Elective Puducherry Only Book',
      'syllabus': 'NCERT',
      'class_level_id': clId,
      'subject': 'Commerce',
      'rate': 85.0,
      'total_stock': 0,
      'is_elective': 1,
      'class_11_count': 50,
      'class_12_count': 0,
      'elective_regions': 'Puducherry',
    });

    final repElec = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'TOTAL',
      additionalBufferPct: 3.0,
    );

    final elecRow = repElec.rows.firstWhere((r) => r.cells.length > 1 && r.cells[1] == 'TB_ELEC_PDY_ONLY');
    // Puducherry Actual requirement (index 4) should have count (50)
    expect(elecRow.cells[4], '50');
    // 8. Test Granular Per-Region Elective Counts ('+ Add Region Count' JSON)
    final cl11Res = await db.query('class_levels', where: "name LIKE '%11%'", limit: 1);
    final cl11Id = cl11Res.isNotEmpty
        ? (cl11Res.first['id'] as int)
        : await db.insert('class_levels', {'name': 'Class 11', 'sequence_order': 11});

    final granTbId = await db.insert('textbooks', {
      'code': 'TB_ELEC_GRANULAR',
      'name': 'Elective Granular Counts Book',
      'syllabus': 'NCERT',
      'class_level_id': cl11Id,
      'subject': 'Computer Science',
      'rate': 120.0,
      'total_stock': 0,
      'is_elective': 1,
      'class_11_count': 35,
      'class_12_count': 42,
      'elective_regions': 'Puducherry, Karaikal',
      'elective_region_counts': '{"Puducherry": {"class_11": 25, "class_12": 30}, "Karaikal": {"class_11": 10, "class_12": 12}}',
    });

    final repGran = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'TOTAL',
      additionalBufferPct: 3.0,
    );

    final granRow = repGran.rows.firstWhere((r) => r.cells.length > 1 && r.cells[1] == 'TB_ELEC_GRANULAR');
    // For Class 11 (clId), Puducherry gets 25 (index 4)
    expect(granRow.cells[4], '25');
    // Karaikal gets 10 (index 10)
    expect(granRow.cells[10], '10');
    // Mahe was not configured -> blank / 0 (index 16)
    expect(granRow.cells[16], '');
    // Yanam was not configured -> blank / 0 (index 22)
    expect(granRow.cells[22], '');

    // 9. Test Book-Level Buffer Exclusion ('Except...' book exclusion feature)
    final repExcluded = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'TOTAL',
      additionalBufferPct: 3.0,
      excludedBookIds: {tbId}, // Exclude primary textbook from buffer
    );
    final exclRow = repExcluded.rows.firstWhere((r) => r.cells.length > 1 && r.cells[1] == 'TB_EXCL_TEST');
    // Puducherry additional buffer (index 7) should be 0 ('') because it is excluded
    expect(exclRow.cells[7], '');
    // Granular book was NOT excluded -> should get 3% buffer on 25 copies -> ceil(0.75) = 1 copy
    final nonExclRow = repExcluded.rows.firstWhere((r) => r.cells.length > 1 && r.cells[1] == 'TB_ELEC_GRANULAR');
    expect(nonExclRow.cells[7], '1');

    // 10. Test Regional Notebook Indent Report with Buffer & Exclusion
    final pdyRes = await db.query('regions', where: "name LIKE '%puducherry%'", limit: 1);
    final pdyId = pdyRes.isNotEmpty ? (pdyRes.first['id'] as int) : 1;
    final zoneRes = await db.query('zones', where: 'region_id = ?', whereArgs: [pdyId], limit: 1);
    final zoneId = zoneRes.isNotEmpty
        ? (zoneRes.first['id'] as int)
        : await db.insert('zones', {
            'code': 'ZN_PDY_1',
            'name': 'Zone 1',
            'region_id': pdyId,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });

    final schRes = await db.query('schools', limit: 1);
    final schId = schRes.isNotEmpty
        ? (schRes.first['id'] as int)
        : await db.insert('schools', {
            'udise_code': 'UDISE_NB_TEST_99',
            'name': 'Test Govt School Puducherry',
            'zone_id': zoneId,
            'management_type': 'Government',
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });

    await db.insert('student_counts', {
      'school_id': schId,
      'academic_year_id': ayId,
      'class_level_id': clId,
      'boys_count': 50,
      'girls_count': 50,
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    final nbItem = await db.insert('notebook_items', {
      'code': 'NB_EXERCISE_80P',
      'name': 'Exercise Notebook 80 Pages',
      'type': 'Exercise',
      'class_level_id': clId,
      'ruling_type': 'Four Line',
      'page_count': 80,
      'rate': 25.0,
      'total_stock': 0,
    });
    await db.insert('notebook_configurations', {
      'class_level_id': clId,
      'notebook_item_id': nbItem,
      'quantity_per_student': 2,
    });

    final repNotebook = await reportService.generateRegionalNotebookRequirementReport(
      academicYearId: ayId,
      notebookType: 'ALL',
      community: 'TOTAL',
      additionalBufferPct: 3.0,
    );
    expect(repNotebook.rows.isNotEmpty, true);
    final nbRow = repNotebook.rows.firstWhere((r) => r.cells.length > 1 && r.cells[1] == 'NB_EXERCISE_80P');
    // Actual requirement = 100 students * 2 per student = 200 copies (index 4)
    expect(nbRow.cells[4], '200');
    // Additional 3% buffer = ceil(200 * 0.03) = 6 copies (index 7)
    expect(nbRow.cells[7], '6');
    // Total Puducherry requirement = 206 copies (index 8)
    expect(nbRow.cells[8], '206');
    // Total Puducherry cost without discount = 206 * 25.0 = 5150.00 (index 9)
    expect(nbRow.cells[9], '5150.00');

    // 11. Test Book Discount Percentage on Textbooks (10% discount on Rate 100.0 -> 90.0 effective rate)
    final repDiscounted = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'TOTAL',
      additionalBufferPct: 0.0,
      bookDiscountPct: 10.0,
    );
    final discRow = repDiscounted.rows.firstWhere((r) => r.cells.length > 1 && r.cells[1] == 'TB_EXCL_TEST');
    expect(discRow.cells[3], '100.00'); // Catalog Rate
    // Total Puducherry cost with 10% discount = 100 copies * 90.0 = 9000.00 (index 9)
    expect(discRow.cells[9], '9000.00');

    final repGovtOnly = await reportService.generateRegionalNotebookRequirementReport(
      academicYearId: ayId,
      notebookType: 'ALL',
      community: 'TOTAL',
      schoolTypeFilter: 'Government',
    );
    expect(repGovtOnly.rows.isNotEmpty, isTrue);

    // 13. Test Standard Range Filter
    final repPrimary = await reportService.generateRegionalTextbookRequirementReport(
      academicYearId: ayId,
      syllabus: 'NCERT',
      community: 'TOTAL',
      standardRange: 'Primary',
    );
    expect(repPrimary.rows.isNotEmpty, isTrue);
  });
}
