import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/actual_notebook_repository.dart';
import 'package:dse_procurement/repositories/actual_textbook_repository.dart';
import 'package:dse_procurement/repositories/actual_uniform_repository.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_bulk_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  late DatabaseHelper dbHelper;
  late ActualNotebookRepository notebookRepo;
  late ActualTextbookRepository textbookRepo;
  late ActualUniformRepository uniformRepo;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    dbHelper = DatabaseHelper.instance;
    notebookRepo = ActualNotebookRepository();
    textbookRepo = ActualTextbookRepository();
    uniformRepo = ActualUniformRepository();

    final db = await dbHelper.database;

    // Seed or get academic year
    final ays = await db.query('academic_years');
    int ayId = 1;
    if (ays.isNotEmpty) {
      ayId = ays.first['id'] as int;
    } else {
      ayId = await db.insert('academic_years', {
        'name': '2026-2027',
        'is_active': 1,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    }

    final regId = await db.insert('regions', {
      'name': 'Test Reg',
      'code': 'TR_BLK',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    final zoneId = await db.insert('zones', {
      'region_id': regId,
      'name': 'Test Zone',
      'code': 'TZ_BLK',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await db.insert('schools', {
      'id': 1001,
      'name': 'Government Higher Secondary School',
      'udise_code': '34020100101',
      'zone_id': zoneId,
      'management_type': 'Government',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await db.insert('schools', {
      'id': 1002,
      'name': 'Government Model School',
      'udise_code': '34020100102',
      'zone_id': zoneId,
      'management_type': 'Government',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await db.insert('notebook_items', {
      'id': 101,
      'name': '192 Pg Ruled Long Book',
      'code': 'NB-01',
      'type': 'Exercise',
      'ruling_type': 'Single Line',
      'page_count': 192,
      'rate': 25.0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await db.insert('textbooks', {
      'id': 201,
      'name': 'Mathematics Class 10',
      'code': 'TB-M10',
      'syllabus': 'NCERT',
      'class_level_id': 10,
      'subject': 'Maths',
      'rate': 65.0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await db.insert('uniform_items', {
      'id': 301,
      'name': 'Boys Shirt Set',
      'code': 'UNI-BS',
      'unit': 'Meters',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });

  tearDownAll(() async {
    await dbHelper.closeDatabase();
  });

  test('Bulk update actual notebook rates across schools and bulk delete', () async {
    // 1. Initial distributions
    await notebookRepo.saveActualDistribution(
      academicYearId: 1,
      schoolId: 1001,
      notebookItemId: 101,
      scBeneficiaries: 10,
      oebcBeneficiaries: 20,
      oldStock: 5,
      receivedQuantity: 30,
      distributedQuantity: 25,
      actualRate: 25.0,
    );

    await notebookRepo.saveActualDistribution(
      academicYearId: 1,
      schoolId: 1002,
      notebookItemId: 101,
      scBeneficiaries: 15,
      oebcBeneficiaries: 25,
      oldStock: 0,
      receivedQuantity: 40,
      distributedQuantity: 35,
      actualRate: 25.0,
    );

    // 2. Bulk update actual rate to 32.50 across all schools
    await notebookRepo.bulkUpdateActualNotebookRates(
      academicYearId: 1,
      itemRates: {101: 32.50},
      applyToAllSchools: true,
    );

    final s1Dists = await notebookRepo.getActualDistributions(academicYearId: 1, schoolId: 1001);
    expect(s1Dists.first.actualRate, equals(32.50));

    final s2Dists = await notebookRepo.getActualDistributions(academicYearId: 1, schoolId: 1002);
    expect(s2Dists.first.actualRate, equals(32.50));

    // 3. Bulk delete notebook distributions
    final deletedCount = await notebookRepo.bulkDeleteActualNotebookDistributions(
      academicYearId: 1,
      notebookItemIds: [101],
      allSchools: true,
    );
    expect(deletedCount, equals(2));

    final s1After = await notebookRepo.getActualDistributions(academicYearId: 1, schoolId: 1001);
    expect(s1After.isEmpty, isTrue);
  });

  test('Bulk update actual textbook prices across schools and bulk delete', () async {
    await textbookRepo.saveActualDistribution(
      academicYearId: 1,
      schoolId: 1001,
      textbookId: 201,
      scBeneficiaries: 10,
      oebcBeneficiaries: 10,
      oldStock: 0,
      receivedQuantity: 20,
      distributedQuantity: 20,
      actualRate: 65.0,
    );

    // Bulk price update to 72.00
    await textbookRepo.bulkUpdateActualTextbookPrices(
      academicYearId: 1,
      bookPrices: {201: 72.00},
      applyToAllSchools: true,
    );

    final s1Tb = await textbookRepo.getActualDistributions(academicYearId: 1, schoolId: 1001);
    expect(s1Tb.first.actualRate, equals(72.00));

    // Bulk delete
    final delCount = await textbookRepo.bulkDeleteActualTextbookDistributions(
      academicYearId: 1,
      textbookIds: [201],
      allSchools: true,
    );
    expect(delCount, equals(1));
  });

  test('Bulk update actual uniform cloth and stitching costs and bulk delete', () async {
    await uniformRepo.saveActualDistribution(
      academicYearId: 1,
      schoolId: 1001,
      uniformItemId: 301,
      targetQty: 50,
      oldStock: 0,
      receivedQty: 50,
      distributedQty: 50,
      actualClothCost: 5000.0,
      actualStitchingCost: 2500.0,
    );

    // Bulk update cloth and stitching cost
    await uniformRepo.bulkUpdateActualUniformCosts(
      academicYearId: 1,
      itemCosts: {301: (clothCost: 5500.0, stitchingCost: 2800.0)},
      applyToAllSchools: true,
    );

    final s1Uni = await uniformRepo.getActualDistributions(academicYearId: 1, schoolId: 1001);
    expect(s1Uni.first.actualClothCost, equals(5500.0));
    expect(s1Uni.first.actualStitchingCost, equals(2800.0));

    // Bulk delete
    final delCount = await uniformRepo.bulkDeleteActualUniformDistributions(
      academicYearId: 1,
      uniformItemIds: [301],
      allSchools: true,
    );
    expect(delCount, equals(1));
  });
}
