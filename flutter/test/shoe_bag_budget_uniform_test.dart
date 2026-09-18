import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/actual_budget_repository.dart';
import 'package:dse_procurement/repositories/budget_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/uniform_repository.dart';
import 'package:dse_procurement/repositories/warehouse_stock_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/services/excel_service.dart';
import 'package:dse_procurement/services/uniform_calculation_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_shoe_bag_test_').path;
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

  group('Shoe & Bag Budget and Uniform Accessories Tests', () {
    test('Global and Actual Budget save & retrieve Shoe and Bag funds', () async {
      final ayRepo = AcademicYearRepository();
      final budgetRepo = BudgetRepository();
      final actualBudgetRepo = ActualBudgetRepository();

      final ay = await ayRepo.getActiveAcademicYear();
      expect(ay != null, true);

      // Save Global Budget with Shoe and Bag funds
      await budgetRepo.saveBudgetAllocations(
        academicYearId: ay!.id,
        clothBudget: 15000000.0,
        stitchingBudget: 5000000.0,
        shoeBudget: 3500000.0,
        bagBudget: 2500000.0,
        ncertBooks: 8000000.0,
        samacheerBooks: 12000000.0,
        ncertNotes: 3000000.0,
        samacheerNotes: 4000000.0,
      );

      final global = await budgetRepo.getBudgetForAcademicYear(ay.id);
      expect(global != null, true);
      expect(global!.shoeBudget, 3500000.0);
      expect(global.bagBudget, 2500000.0);
      expect(global.totalAllocation, 53000000.0);

      // Save Actual Budget with Shoe and Bag funds
      await actualBudgetRepo.saveBudgetAllocations(
        academicYearId: ay.id,
        clothBudget: 14000000.0,
        stitchingBudget: 4800000.0,
        shoeBudget: 3200000.0,
        bagBudget: 2400000.0,
        ncertBooks: 7900000.0,
        samacheerBooks: 11500000.0,
        ncertNotes: 2900000.0,
        samacheerNotes: 3900000.0,
      );

      final actual = await actualBudgetRepo.getBudgetForAcademicYear(ay.id);
      expect(actual != null, true);
      expect(actual!.shoeBudget, 3200000.0);
      expect(actual.bagBudget, 2400000.0);
      expect(actual.totalActualBudget, 50600000.0);
    });

    test('Uniform Item Master supports Garment, Shoe, and Bag item types', () async {
      final uniformRepo = UniformRepository();

      final shoeId = await uniformRepo.addUniformItem(
        code: 'TEST_SHOE_01',
        name: 'Black Oxford Shoes',
        unit: 'Pairs',
        ratePerMeter: 350.0,
        itemType: 'Shoe',
      );

      final bagId = await uniformRepo.addUniformItem(
        code: 'TEST_BAG_01',
        name: 'School Backpack',
        unit: 'Pieces',
        ratePerMeter: 450.0,
        itemType: 'Bag',
      );

      final items = await uniformRepo.getUniformItems();
      final shoe = items.firstWhere((i) => i.id == shoeId);
      final bag = items.firstWhere((i) => i.id == bagId);

      expect(shoe.itemType, 'Shoe');
      expect(shoe.isShoe, true);
      expect(shoe.isGarment, false);
      expect(shoe.ratePerMeter, 350.0);

      expect(bag.itemType, 'Bag');
      expect(bag.isBag, true);
      expect(bag.isGarment, false);
      expect(bag.ratePerMeter, 450.0);
    });

    test('Calculation service calculates Shoe & Bag costs for all Uniform Beneficiaries', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();
      final calcService = UniformCalculationService();

      final ay = await ayRepo.getActiveAcademicYear();

      final rId = await regionRepo.addRegion(name: 'North Region', code: 'REG_NORTH');
      final zId = await zoneRepo.addZone(regionId: rId, name: 'Zone N1', code: 'ZONE_N1');
      final sId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'North Model Primary School',
        udiseCode: '33010199999',
      );

      final rows = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: ay!.id,
      );
      rows[0].boysCount = 30;
      rows[0].girlsCount = 20; // 50 total students
      await studentRepo.saveStudentCountsMatrix(
        schoolId: sId,
        academicYearId: ay.id,
        rows: rows,
      );

      final summary = await calcService.calculateSchoolSummary(
        schoolId: sId,
        academicYearId: ay.id,
      );

      expect(summary.totalStudents, 50);
      expect(summary.totalShoePairs >= 50, true);
      expect(summary.totalBags >= 50, true);
    });

    test('Excel Service generates Zone-filtered Student Census Matrix template', () async {
      final excelService = ExcelService();
      final zoneRepo = ZoneRepository();
      final zones = await zoneRepo.getZones();
      expect(zones.isNotEmpty, true);

      final targetZone = zones.first;
      final filePath = await excelService.generateStudentCountTemplate(
        zoneId: targetZone.id,
        filterLabel: targetZone.name,
      );

      expect(filePath.isNotEmpty, true);
      expect(File(filePath).existsSync(), true);
    });

    test('School with disabled uniform benefit is excluded from warehouse demand and calculations', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();
      final uniformRepo = UniformRepository();
      final calcService = UniformCalculationService();
      final warehouseRepo = WarehouseStockRepository();

      final ay = await ayRepo.getActiveAcademicYear();
      expect(ay != null, true);

      final rId = await regionRepo.addRegion(name: 'Disabled Test Region', code: 'REG_DIS');
      final zId = await zoneRepo.addZone(regionId: rId, name: 'Zone D1', code: 'ZONE_D1');
      final sId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'Non Uniform Beneficiary High School',
        udiseCode: '33010188888',
        uniformEnabled: false, // DISABLED UNIFORM BENEFICIARY
        ncertEnabled: true,
      );

      final rows = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: ay!.id,
      );
      rows[0].boysCount = 100;
      rows[0].girlsCount = 100; // 200 students
      await studentRepo.saveStudentCountsMatrix(
        schoolId: sId,
        academicYearId: ay.id,
        rows: rows,
      );

      // Verify calculation service returns 0 for this disabled school
      final summary = await calcService.calculateSchoolSummary(
        schoolId: sId,
        academicYearId: ay.id,
      );
      expect(summary.totalStudents, 0);
      expect(summary.totalClothMeters, 0.0);
      expect(summary.totalShoePairs, 0);
      expect(summary.totalBags, 0);

      // Verify warehouse stock school breakdown does not include disabled school
      final items = await uniformRepo.getUniformItems();
      expect(items.isNotEmpty, true);
      final sampleItem = items.first;

      final breakdown = await warehouseRepo.getItemSchoolBreakdown(
        academicYearId: ay.id,
        schemeType: 'UNIFORM',
        itemId: sampleItem.id,
      );

      final hasDisabledSchool = breakdown.any((b) => b.schoolId == sId);
      expect(hasDisabledSchool, false);
    });

    test('School with subset of enabled classes only counts students from those enabled classes', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();
      final uniformRepo = UniformRepository();
      final calcService = UniformCalculationService();
      final warehouseRepo = WarehouseStockRepository();

      final ay = await ayRepo.getActiveAcademicYear();
      expect(ay != null, true);

      final rId = await regionRepo.addRegion(name: 'Class Scope Region', code: 'REG_SCOPE');
      final zId = await zoneRepo.addZone(regionId: rId, name: 'Zone S1', code: 'ZONE_S1');
      final sId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'Primary Only Uniform School',
        udiseCode: '33010177777',
        uniformEnabled: true,
        uniformClasses: 'Class 1, Class 2', // ONLY CLASS 1 & 2
      );

      final rows = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: ay!.id,
      );

      // Set counts: Class 1 = 40, Class 2 = 60, Class 3 = 100, Class 4 = 100
      for (var r in rows) {
        if (r.className == 'Class 1') {
          r.boysCount = 20;
          r.girlsCount = 20; // 40
        } else if (r.className == 'Class 2') {
          r.boysCount = 30;
          r.girlsCount = 30; // 60
        } else {
          r.boysCount = 50;
          r.girlsCount = 50; // 100 per other class
        }
      }

      await studentRepo.saveStudentCountsMatrix(
        schoolId: sId,
        academicYearId: ay.id,
        rows: rows,
      );

      // Verify calculation service only counts 100 students (40 from Class 1 + 60 from Class 2)
      final summary = await calcService.calculateSchoolSummary(
        schoolId: sId,
        academicYearId: ay.id,
      );
      expect(summary.totalStudents, 100);
      expect(summary.totalShoePairs >= 100, true);
      expect(summary.totalBags >= 100, true);

      // Verify warehouse stock school breakdown for Shoes calculates 100 (not total of all classes)
      final items = await uniformRepo.getUniformItems();
      final shoeItem = items.firstWhere((i) => i.isShoe, orElse: () => items.first);

      final breakdown = await warehouseRepo.getItemSchoolBreakdown(
        academicYearId: ay.id,
        schemeType: 'UNIFORM',
        itemId: shoeItem.id,
      );

      final schoolRow = breakdown.firstWhere((b) => b.schoolId == sId);
      expect(schoolRow.neededQty, 100);
    });
  });
}
