import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/notebook_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/services/report_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_dedup_test_').path;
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

  test('Verify Notebook Indent Statements have no duplicate specifications and calculations match', () async {
    final dbHelper = DatabaseHelper.instance;
    final db = await dbHelper.database;
    final ayRepo = AcademicYearRepository();
    final regionRepo = RegionRepository();
    final zoneRepo = ZoneRepository();
    final schoolRepo = SchoolRepository();
    final studentRepo = StudentRepository();
    final nbRepo = NotebookRepository();
    final reportService = ReportService();

    final activeAy = await ayRepo.getActiveAcademicYear();
    expect(activeAy != null, isTrue);
    final ayId = activeAy!.id;

    // 1. Setup Regions
    final regPdy = await regionRepo.addRegion(name: 'Puducherry', code: 'PDY');
    final regKkl = await regionRepo.addRegion(name: 'Karaikal', code: 'KKL');
    await regionRepo.addRegion(name: 'Mahe', code: 'MAH');
    await regionRepo.addRegion(name: 'Yanam', code: 'YNM');

    // 2. Setup Zones & Schools
    final zonePdy = await zoneRepo.addZone(regionId: regPdy, name: 'Puducherry Zone', code: 'Z_PDY');
    final zoneKkl = await zoneRepo.addZone(regionId: regKkl, name: 'Karaikal Zone', code: 'Z_KKL');

    final schoolPdy = await schoolRepo.addSchool(zoneId: zonePdy, name: 'Puducherry Govt High School', udiseCode: '340101001');
    final schoolKkl = await schoolRepo.addSchool(zoneId: zoneKkl, name: 'Karaikal Govt High School', udiseCode: '340201001');

    // 3. Class levels
    final classes = await studentRepo.getClassLevels();
    final class9 = classes.firstWhere((c) => c.name.contains('9') || c.name.contains('IX'));
    final class11 = classes.firstWhere((c) => c.name.contains('11') || c.name.contains('XI'));
    final class1 = classes.firstWhere((c) => c.name.contains('1') || c.name.contains('I'));

    // 4. Add Notebook Items with same specification for Class 9 and Class 11
    final nb9Id = await nbRepo.addNotebookItem(
      name: 'LONGSIZE RULED160P',
      code: 'E_LONGRULED9',
      type: 'Exercise',
      classLevelId: class9.id,
      rulingType: 'LONG RULED',
      pageCount: 160,
      rate: 45.0,
      totalStock: 0,
    );
    await nbRepo.saveNotebookConfiguration(
      classLevelId: class9.id,
      notebookItemId: nb9Id,
      quantityPerStudent: 4,
    );

    final nb11Id = await nbRepo.addNotebookItem(
      name: 'LONGSIZE RULED160P',
      code: 'E_LONGRULED11',
      type: 'Exercise',
      classLevelId: class11.id,
      rulingType: 'LONG RULED',
      pageCount: 160,
      rate: 45.0,
      totalStock: 0,
    );
    await nbRepo.saveNotebookConfiguration(
      classLevelId: class11.id,
      notebookItemId: nb11Id,
      quantityPerStudent: 8,
    );

    final compId = await nbRepo.addNotebookItem(
      name: 'COMPOSITION 60P',
      code: 'E_COMP06',
      type: 'Exercise',
      classLevelId: class1.id,
      rulingType: 'COMPOSITION',
      pageCount: 60,
      rate: 25.0,
      totalStock: 0,
    );
    await nbRepo.saveNotebookConfiguration(
      classLevelId: class1.id,
      notebookItemId: compId,
      quantityPerStudent: 2,
    );

    // 5. Add Students
    // School Pdy: 100 students in Class 9 (400 books), 50 students in Class 11 (400 books), 200 students in Class 1 (400 books)
    final nowStr = DateTime.now().toIso8601String();
    final scClass9Pdy = await db.insert('student_counts', {
      'academic_year_id': ayId,
      'school_id': schoolPdy,
      'class_level_id': class9.id,
      'boys_count': 60,
      'girls_count': 40,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    final scClass11Pdy = await db.insert('student_counts', {
      'academic_year_id': ayId,
      'school_id': schoolPdy,
      'class_level_id': class11.id,
      'boys_count': 30,
      'girls_count': 20,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    final scClass1Pdy = await db.insert('student_counts', {
      'academic_year_id': ayId,
      'school_id': schoolPdy,
      'class_level_id': class1.id,
      'boys_count': 100,
      'girls_count': 100,
      'created_at': nowStr,
      'updated_at': nowStr,
    });

    // School Kkl: 50 students in Class 9 (200 books), 30 students in Class 11 (240 books)
    final scClass9Kkl = await db.insert('student_counts', {
      'academic_year_id': ayId,
      'school_id': schoolKkl,
      'class_level_id': class9.id,
      'boys_count': 25,
      'girls_count': 25,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    final scClass11Kkl = await db.insert('student_counts', {
      'academic_year_id': ayId,
      'school_id': schoolKkl,
      'class_level_id': class11.id,
      'boys_count': 15,
      'girls_count': 15,
      'created_at': nowStr,
      'updated_at': nowStr,
    });

    // Caste breakdown (OEBC)
    final oebcCaste = (await db.query('caste_categories', where: 'code = ?', whereArgs: ['OEBC'])).first;
    final oebcId = oebcCaste['id'] as int;

    for (var scId in [scClass9Pdy, scClass11Pdy, scClass1Pdy]) {
      final scRow = (await db.query('student_counts', where: 'id = ?', whereArgs: [scId])).first;
      await db.insert('caste_student_counts', {
        'student_count_id': scId,
        'caste_category_id': oebcId,
        'boys_count': scRow['boys_count'],
        'girls_count': scRow['girls_count'],
      });
    }
    for (var scId in [scClass9Kkl, scClass11Kkl]) {
      final scRow = (await db.query('student_counts', where: 'id = ?', whereArgs: [scId])).first;
      await db.insert('caste_student_counts', {
        'student_count_id': scId,
        'caste_category_id': oebcId,
        'boys_count': scRow['boys_count'],
        'girls_count': scRow['girls_count'],
      });
    }

    // 6. Generate Report
    final nbReport = await reportService.generateRegionalNotebookRequirementReport(
      academicYearId: ayId,
      notebookType: 'Exercise',
      community: 'OEBC',
      additionalBufferPct: 3.0,
      standardRange: 'All Standards',
    );

    final dataRows = nbReport.rows.where((r) => r.cells.first != 'TOTAL').toList();
    print('\n======================================================');
    print('Generated Indent Statement Rows:');
    print('======================================================');
    for (var r in dataRows) {
      print('Code: ${r.cells[0]} | Spec: ${r.cells[1]} | Rate: ${r.cells[2]} | Pdy: ${r.cells[3]} | Kkl: ${r.cells[9]} | Total Copies: ${r.cells[27]} | Total Cost: ${r.cells[28]}');
    }

    // VERIFICATION 1: No duplicate specifications
    final descriptions = dataRows.map((r) => r.cells[1]).toList();
    expect(descriptions.toSet().length, descriptions.length, reason: 'Every row must have a unique specification');

    // VERIFICATION 2: LONGSIZE RULED160P appears exactly ONCE
    final ruledRows = dataRows.where((r) => r.cells[1].contains('LONGSIZE RULED160P')).toList();
    expect(ruledRows.length, 1, reason: 'LONGSIZE RULED160P must appear exactly once');
    
    final ruledRow = ruledRows.first;
    expect(ruledRow.cells[0], 'E_LONGRULED', reason: 'Consolidated code should be E_LONGRULED');

    // VERIFICATION 3: Math check for consolidated LONGSIZE RULED160P
    // Pdy Class 9: 100 * 4 = 400
    // Pdy Class 11: 50 * 8 = 400
    // Total Pdy Actual = 800
    expect(ruledRow.cells[3], '800', reason: 'Puducherry actual requirement should be 400 + 400 = 800');

    // Kkl Class 9: 50 * 4 = 200
    // Kkl Class 11: 30 * 8 = 240
    // Total Kkl Actual = 440
    expect(ruledRow.cells[9], '440', reason: 'Karaikal actual requirement should be 200 + 240 = 440');

    // Combined Actual = 800 + 440 = 1240
    // 3% buffer on 1240 = ceil(1240 * 0.03) = 38
    // Total copies = 1240 + 38 = 1278
    expect(ruledRow.cells[27], '1278', reason: 'Combined copies should be 1240 + 38 buffer = 1278');

    // Cost = 1278 * 45.0 = 57510.0
    expect(ruledRow.cells[28], '57510.00', reason: 'Total cost should be 1278 * 45 = 57510.00');

    // VERIFICATION 4: COMPOSITION 60P
    final compRows = dataRows.where((r) => r.cells[1].contains('COMPOSITION 60P')).toList();
    expect(compRows.length, 1);
    expect(compRows.first.cells[0], 'E_COMP06');
    // Pdy: 200 * 2 = 400, Buffer 3% = 12 -> 412 copies, Cost = 412 * 25 = 10300
    expect(compRows.first.cells[3], '400');
    expect(compRows.first.cells[27], '412');
    expect(compRows.first.cells[28], '10300.00');

    // VERIFICATION 5: Total row matches sum
    final totalRow = nbReport.rows.firstWhere((r) => r.cells.first == 'TOTAL');
    print('\nTOTAL ROW: Copies=${totalRow.cells[27]}, Cost=${totalRow.cells[28]}');
    // 1278 + 412 = 1690 copies
    expect(totalRow.cells[27], '1690');
    // 57510 + 10300 = 67810.00
    expect(totalRow.cells[28], '67810.00');

    print('\nALL VERIFICATIONS PASSED WITH 100% MATHEMATICAL ACCURACY!');
  });
}
