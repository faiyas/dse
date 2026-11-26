import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;
import 'package:excel/excel.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/zone_head_stock_repository.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/uniform_repository.dart';
import 'package:dse_procurement/repositories/warehouse_stock_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';
import 'package:dse_procurement/repositories/notebook_repository.dart';
import 'package:dse_procurement/services/excel_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_zh_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  late Directory tempDir;
  late ZoneHeadStockRepository repo;
  late ExcelService excelService;
  late int ayId;
  late int regId;
  late int zoneId;
  late int schoolId;
  late int uniformItemId;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    tempDir = await Directory.systemTemp.createTemp('dse_zh_temp_');
    await DatabaseHelper.instance.database;

    repo = ZoneHeadStockRepository();
    excelService = ExcelService();

    final ayRepo = AcademicYearRepository();
    final ays = await ayRepo.getAllAcademicYears();
    ayId = ays.isNotEmpty ? ays.first.id : 1;

    final regRepo = RegionRepository();
    final rList = await regRepo.getRegions();
    regId = rList.isNotEmpty ? rList.first.id : await regRepo.addRegion(name: 'Puducherry', code: 'PDY');

    final zRepo = ZoneRepository();
    final zList = await zRepo.getZones();
    zoneId = zList.isNotEmpty ? zList.first.id : await zRepo.addZone(regionId: regId, name: 'Zone 1', code: 'Z1');

    final sRepo = SchoolRepository();
    final sList = await sRepo.getSchools();
    schoolId = sList.isNotEmpty ? sList.first.id : await sRepo.addSchool(zoneId: zoneId, name: 'Test School', udiseCode: '34010100101');

    final uniformRepo = UniformRepository();
    var uniformItems = await uniformRepo.getUniformItems();
    if (uniformItems.isEmpty) {
      await uniformRepo.addUniformItem(name: 'Shirt Cloth', code: 'UNI_SHIRT', unit: 'Meters');
      uniformItems = await uniformRepo.getUniformItems();
    }
    uniformItemId = uniformItems.firstWhere((i) => i.code == 'UNI_SHIRT').id;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('ZoneHeadStockRepository: CRUD and School Allocations', () async {
    final zones = await repo.getZoneHeads();
    expect(zones, isNotEmpty);

    // Save Head Stock Allocation
    await repo.saveHeadStockAllocation(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
      itemId: uniformItemId,
      allocatedStock: 500.0,
      openingStock: 50.0,
      remarks: 'Test Inward Delivery',
    );

    // Retrieve Zone Head Stock Summary
    final summary = await repo.getZoneHeadStockSummary(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
    );
    expect(summary, isNotEmpty);
    final targetItem = summary.firstWhere((it) => it.itemId == uniformItemId);
    expect(targetItem.headAllocatedStock, 500.0);
    expect(targetItem.headOpeningStock, 50.0);
    expect(targetItem.totalAvailable, 550.0);

    // Retrieve School Allocation List
    final schoolList = await repo.getSchoolAllocationList(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
      itemId: uniformItemId,
    );
    expect(schoolList, isNotEmpty);

    // Batch Save School Allocations
    await repo.saveSchoolAllocationsBatch(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
      itemId: uniformItemId,
      schoolQuantities: {schoolId: 120.0},
      headAvailableStock: 550.0,
    );

    // Verify distributed stock reflected on zone head balance
    final updatedSummary = await repo.getZoneHeadStockSummary(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
    );
    final updatedItem = updatedSummary.firstWhere((it) => it.itemId == uniformItemId);
    expect(updatedItem.distributedToSchools, 120.0);
    expect(updatedItem.remainingBalance, 430.0);
  });

  test('ExcelService: School Allocation Templates & Import Validation', () async {
    // Generate Template
    final templateBytes = Excel.createExcel();
    final sheet = templateBytes['School_Stock_Allocation'];
    templateBytes.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('ACADEMIC_YEAR'),
      TextCellValue('ZONE_HEAD'),
      TextCellValue('ITEM_CODE'),
      TextCellValue('ITEM_NAME'),
      TextCellValue('HEAD_AVAILABLE_STOCK'),
      TextCellValue('UDISE_CODE'),
      TextCellValue('SCHOOL_NAME'),
      TextCellValue('STUDENT_COUNT'),
      TextCellValue('GROSS_DEMAND'),
      TextCellValue('PREVIOUS_YEAR_CARRYFORWARD'),
      TextCellValue('NET_REQUIREMENT'),
      TextCellValue('PREVIOUSLY_GIVEN'),
      TextCellValue('NEW_QUANTITY_TO_ISSUE'),
    ]);

    final sRepo = SchoolRepository();
    final schools = await sRepo.getSchools();
    final school = schools.firstWhere((s) => s.id == schoolId, orElse: () => schools.first);
    final udise = school.udiseCode;

    sheet.appendRow([
      TextCellValue('2025-2026'),
      TextCellValue('Zone 1'),
      TextCellValue('UNI_SHIRT'),
      TextCellValue('Shirt Cloth'),
      DoubleCellValue(430.0),
      TextCellValue(udise),
      TextCellValue('Test School'),
      IntCellValue(100),
      DoubleCellValue(200.0),
      DoubleCellValue(15.0), // Carryforward old stock of 15 units
      DoubleCellValue(185.0),
      DoubleCellValue(120.0),
      DoubleCellValue(50.0), // User issues 50 more units
    ]);

    final testFilePath = p.join(tempDir.path, 'test_school_allocation.xlsx');
    final file = File(testFilePath);
    await file.writeAsBytes(templateBytes.save()!);

    // Import from Excel
    final importResult = await excelService.importSchoolStockAllocationFromExcel(
      filePath: testFilePath,
      schemeType: 'UNIFORM',
      academicYearId: ayId,
      zoneId: zoneId,
      itemId: uniformItemId,
      headAvailableStock: 550.0,
    );

    expect(importResult.isSuccess, isTrue);
    expect(importResult.rowsInsertedOrUpdated, 1);

    // Verify cumulative quantity updated to 170 (120 prev + 50 new) & carryforward set to 15
    final schoolList = await repo.getSchoolAllocationList(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
      itemId: uniformItemId,
    );
    final targetSchool = schoolList.firstWhere((s) => s.schoolId == schoolId);
    expect(targetSchool.previouslyGiven, 170.0);
    expect(targetSchool.carryforwardOldStock, 15.0);
  });

  test('One-Way Parent-Child Stock Dependency & Over-Allocation Guardrail', () async {
    // 1. School Carryforward increases Head Carryforward dynamically
    final summary = await repo.getZoneHeadStockSummary(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
    );
    final itemSummary = summary.firstWhere((it) => it.itemId == uniformItemId);
    // Base head opening is 50.0, plus school carryforward of 15.0 = 65.0
    expect(itemSummary.headOpeningStock, 65.0);
    expect(itemSummary.totalAvailable, 565.0); // 65 opening + 500 allocated
    expect(itemSummary.distributedToSchools, 170.0);
    expect(itemSummary.remainingBalance, 395.0); // 565 - 170

    // 2. Increasing Head Stock only stays at Head level (does NOT alter school demand/census)
    await repo.saveHeadStockAllocation(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
      itemId: uniformItemId,
      allocatedStock: 600.0, // increased from 500 to 600
      openingStock: 50.0,
      remarks: 'Head-only inward replenishment',
    );

    final schoolList = await repo.getSchoolAllocationList(
      academicYearId: ayId,
      schemeType: 'UNIFORM',
      zoneId: zoneId,
      itemId: uniformItemId,
    );
    final school = schoolList.firstWhere((s) => s.schoolId == schoolId);
    // School carryforward and demand are completely unaffected by Head increase
    expect(school.carryforwardOldStock, 15.0);
    expect(school.previouslyGiven, 170.0);

    // 3. Strict Condition: Sum of schools MUST be <= Head stock
    // Head available is now (50 base + 15 school carryforward) + 600 = 665.0
    // Attempting to allocate 700.0 should be blocked
    expect(
      () => repo.saveSchoolAllocationsBatch(
        academicYearId: ayId,
        schemeType: 'UNIFORM',
        zoneId: zoneId,
        itemId: uniformItemId,
        schoolQuantities: {schoolId: 700.0},
        headAvailableStock: 665.0,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('Class 11 (Acc) and Class 12 (Acc) items derive stock demand from Class 11 and 12 census', () async {
    final db = await DatabaseHelper.instance.database;
    final whRepo = WarehouseStockRepository();
    final tbRepo = TextbookRepository();
    final nbRepo = NotebookRepository();

    // 1. Resolve Class 11 and Class 11 (Acc) from class_levels
    var c11Rows = await db.query('class_levels', where: 'name = ?', whereArgs: ['Class 11']);
    int c11Id;
    if (c11Rows.isEmpty) {
      c11Id = await db.insert('class_levels', {'name': 'Class 11', 'display_order': 11});
    } else {
      c11Id = c11Rows.first['id'] as int;
    }

    var c11AccRows = await db.query('class_levels', where: 'name = ?', whereArgs: ['Class 11 (Acc)']);
    int c11AccId;
    if (c11AccRows.isEmpty) {
      c11AccId = await db.insert('class_levels', {'name': 'Class 11 (Acc)', 'display_order': 15});
    } else {
      c11AccId = c11AccRows.first['id'] as int;
    }

    // 2. Set school benefit settings for schoolId: enable Class 11
    await db.delete('school_benefit_settings', where: 'school_id = ?', whereArgs: [schoolId]);
    await db.insert('school_benefit_settings', {
      'school_id': schoolId,
      'samacheer_enabled': 1,
      'samacheer_classes': 'Class 11',
      'notebook_enabled': 1,
      'exercise_notebook_enabled': 1,
      'exercise_notebook_classes': 'Class 11',
    });

    // 3. Scenario A: School leaves Class 11 (Acc) empty (0 count), only has standard Class 11 (30 students)
    await db.delete('student_counts', where: 'school_id = ? AND academic_year_id = ?', whereArgs: [schoolId, ayId]);
    await db.insert('student_counts', {
      'school_id': schoolId,
      'academic_year_id': ayId,
      'class_level_id': c11Id,
      'boys_count': 18,
      'girls_count': 12,
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    // 4. Create a Class 11 (Acc) Samacheer textbook
    final tbId = await tbRepo.addTextbook(
      name: 'Accountancy Vol 1 (Acc)',
      code: 'TB_ACC11_TEST',
      syllabus: 'Samacheer',
      classLevelId: c11AccId,
      subject: 'Accountancy',
      medium: 'English',
      rate: 55.0,
      totalStock: 100,
    );

    // 5. Create a Class 11 (Acc) Notebook
    final nbId = await nbRepo.addNotebookItem(
      name: 'Accountancy Ledger 160 Pgs',
      code: 'NB_ACC11_TEST',
      type: 'Exercise',
      classLevelId: c11AccId,
      rulingType: 'Accountancy',
      pageCount: 160,
      rate: 35.0,
      totalStock: 100,
    );

    // Verify: If Class 11 (Acc) was left empty by this school, demand for Accountancy books & ledgers is 0
    final tbBreakdownA = await whRepo.getItemSchoolBreakdown(
      academicYearId: ayId,
      schemeType: 'SAMACHEER',
      itemId: tbId,
    );
    final tbSchoolA = tbBreakdownA.where((s) => s.schoolId == schoolId);
    expect(tbSchoolA.isEmpty || tbSchoolA.first.neededQty == 0, isTrue);

    // 6. Scenario B: School offers Accountancy and enters 25 students in Class 11 (Acc)
    await db.insert('student_counts', {
      'school_id': schoolId,
      'academic_year_id': ayId,
      'class_level_id': c11AccId,
      'boys_count': 15,
      'girls_count': 10,
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    // Verify: Accountancy textbook now derives exactly 25 needed stock
    final tbBreakdownB = await whRepo.getItemSchoolBreakdown(
      academicYearId: ayId,
      schemeType: 'SAMACHEER',
      itemId: tbId,
    );
    expect(tbBreakdownB, isNotEmpty);
    final tbSchoolB = tbBreakdownB.firstWhere((s) => s.schoolId == schoolId);
    expect(tbSchoolB.neededQty, 25);

    // Verify: Accountancy notebook now derives exactly 25 needed stock
    final nbBreakdownB = await whRepo.getItemSchoolBreakdown(
      academicYearId: ayId,
      schemeType: 'NOTEBOOK',
      itemId: nbId,
    );
    expect(nbBreakdownB, isNotEmpty);
    final nbSchoolB = nbBreakdownB.firstWhere((s) => s.schoolId == schoolId);
    expect(nbSchoolB.neededQty, 25);

    // 7. Scenario C: Common subject book (e.g. English) assigned to Class 11 and Class 11 (Acc)
    final commonTbId = await tbRepo.addTextbook(
      name: 'General English Class 11',
      code: 'TB_ENG11_TEST',
      syllabus: 'Samacheer',
      classLevelId: c11Id,
      classLevelIds: [c11Id, c11AccId],
      applicableClasses: 'Class 11, Class 11 (Acc)',
      subject: 'English',
      medium: 'English',
      rate: 45.0,
      totalStock: 200,
    );

    final commonBreakdown = await whRepo.getItemSchoolBreakdown(
      academicYearId: ayId,
      schemeType: 'SAMACHEER',
      itemId: commonTbId,
    );
    final commonSchool = commonBreakdown.firstWhere((s) => s.schoolId == schoolId);
    // Total = 30 general XI + 25 Acc XI = 55 students!
    expect(commonSchool.neededQty, 55);
  });
}
