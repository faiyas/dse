import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/notebook_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';
import 'package:dse_procurement/repositories/uniform_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/actual_student_repository.dart';
import 'package:dse_procurement/repositories/actual_procurement_repository.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_bulk_cfg_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  late DatabaseHelper dbHelper;
  late NotebookRepository notebookRepo;
  late TextbookRepository textbookRepo;
  late UniformRepository uniformRepo;
  late SchoolRepository schoolRepo;
  late RegionRepository regionRepo;
  late ZoneRepository zoneRepo;
  late ActualStudentRepository studentRepo;
  late ActualProcurementRepository procurementRepo;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    dbHelper = DatabaseHelper.instance;
    notebookRepo = NotebookRepository();
    textbookRepo = TextbookRepository();
    uniformRepo = UniformRepository();
    schoolRepo = SchoolRepository();
    regionRepo = RegionRepository();
    zoneRepo = ZoneRepository();
    studentRepo = ActualStudentRepository();
    procurementRepo = ActualProcurementRepository();

    await dbHelper.database;
  });

  tearDownAll(() async {
    await dbHelper.closeDatabase();
  });

  test('Bulk delete Notebook Master items and Class Config rules', () async {
    final itemId1 = await notebookRepo.addNotebookItem(
      name: 'Book A',
      code: 'NB_A',
      type: 'Cursive',
      classLevelId: 1,
      rulingType: 'Four Line',
      pageCount: 80,
      rate: 20.0,
      totalStock: 500,
    );
    final itemId2 = await notebookRepo.addNotebookItem(
      name: 'Book B',
      code: 'NB_B',
      type: 'Exercise',
      classLevelId: 2,
      rulingType: 'Single Line',
      pageCount: 192,
      rate: 35.0,
      totalStock: 500,
    );

    await notebookRepo.saveNotebookConfiguration(classLevelId: 1, notebookItemId: itemId1, quantityPerStudent: 2);
    await notebookRepo.saveNotebookConfiguration(classLevelId: 2, notebookItemId: itemId2, quantityPerStudent: 4);

    final cfgs = await notebookRepo.getNotebookConfigurations();
    final cfgIds = cfgs.map((c) => c.id).toList();

    final deletedCfgs = await notebookRepo.bulkDeleteNotebookConfigurations(cfgIds);
    expect(deletedCfgs, greaterThanOrEqualTo(2));

    final deletedItems = await notebookRepo.bulkDeleteNotebookItems([itemId1, itemId2]);
    expect(deletedItems, equals(2));
  });

  test('Bulk delete Textbook Master items and Allocation rules', () async {
    final tbId1 = await textbookRepo.addTextbook(
      name: 'Science 1',
      code: 'SCI_01',
      syllabus: 'NCERT',
      classLevelId: 1,
      subject: 'Science',
      medium: 'English',
      rate: 45.0,
      totalStock: 300,
    );
    final tbId2 = await textbookRepo.addTextbook(
      name: 'Social 1',
      code: 'SOC_01',
      syllabus: 'Samacheer',
      classLevelId: 1,
      subject: 'Social',
      medium: 'Tamil',
      rate: 55.0,
      totalStock: 300,
    );

    await textbookRepo.saveTextbookConfiguration(classLevelId: 1, textbookId: tbId1, quantityPerStudent: 1);
    await textbookRepo.saveTextbookConfiguration(classLevelId: 1, textbookId: tbId2, quantityPerStudent: 1);

    final cfgs = await textbookRepo.getTextbookConfigurations();
    final cfgIds = cfgs.map((c) => c.id).toList();

    final deletedCfgs = await textbookRepo.bulkDeleteTextbookConfigurations(cfgIds);
    expect(deletedCfgs, greaterThanOrEqualTo(2));

    final deletedBooks = await textbookRepo.bulkDeleteTextbooks([tbId1, tbId2]);
    expect(deletedBooks, equals(2));
  });

  test('Bulk delete Uniform items, cloth configs and tailoring costs', () async {
    final uId = await uniformRepo.addUniformItem(
      name: 'Special Skirt',
      code: 'UNI_SK',
      unit: 'Meters',
    );

    await uniformRepo.saveUniformConfiguration(classLevelId: 1, gender: 'Girls', uniformItemId: uId, meter: 1.5);
    await uniformRepo.saveTailoringCost(classLevelId: 1, gender: 'Girls', uniformItemId: uId, cost: 120.0);

    final cfgs = await uniformRepo.getUniformConfigurations();
    final tcs = await uniformRepo.getTailoringCosts();

    final delCfgs = await uniformRepo.bulkDeleteUniformConfigurations(cfgs.map((c) => c.id).toList());
    final delTcs = await uniformRepo.bulkDeleteTailoringCosts(tcs.map((t) => t.id).toList());
    final delItems = await uniformRepo.bulkDeleteUniformItems([uId]);

    expect(delCfgs, greaterThanOrEqualTo(1));
    expect(delTcs, greaterThanOrEqualTo(1));
    expect(delItems, equals(1));
  });

  test('Bulk delete Regions, Zones, and Schools', () async {
    final regId = await regionRepo.addRegion(name: 'Bulk Region', code: 'REG_BULK');
    final zoneId = await zoneRepo.addZone(regionId: regId, name: 'Bulk Zone', code: 'ZONE_BULK');
    final sId = await schoolRepo.addSchool(
      zoneId: zoneId,
      name: 'Bulk School',
      udiseCode: '34020999999',
    );

    final delSchools = await schoolRepo.bulkDeleteSchools([sId]);
    final delZones = await zoneRepo.bulkDeleteZones([zoneId]);
    final delRegions = await regionRepo.bulkDeleteRegions([regId]);

    expect(delSchools, equals(1));
    expect(delZones, equals(1));
    expect(delRegions, equals(1));
  });

  test('Bulk delete Actual Student Headcount and Procurements', () async {
    final pId1 = await procurementRepo.addProcurement(
      academicYearId: 1,
      materialType: 'NOTEBOOK',
      itemId: 1,
      itemName: 'Notebook Test',
      itemCode: 'NB-T',
      sanctionedQuantity: 100,
      procuredQuantity: 100,
      receivedQuantity: 100,
      unitRate: 20.0,
    );

    final delProc = await procurementRepo.bulkDeleteProcurements([pId1]);
    expect(delProc, equals(1));

    final rId = await regionRepo.addRegion(name: 'Census Region', code: 'C_REG');
    final zId = await zoneRepo.addZone(regionId: rId, name: 'Census Zone', code: 'C_ZONE');
    final testSchoolId = await schoolRepo.addSchool(
      zoneId: zId,
      name: 'Census School',
      udiseCode: '34020111111',
    );

    await studentRepo.saveStudentCount(
      schoolId: testSchoolId,
      academicYearId: 1,
      classLevelId: 1,
      boysCount: 15,
      girlsCount: 20,
    );

    final delCensus = await studentRepo.bulkDeleteActualStudentCounts(academicYearId: 1, schoolId: testSchoolId);
    expect(delCensus, greaterThanOrEqualTo(1));
  });
}
