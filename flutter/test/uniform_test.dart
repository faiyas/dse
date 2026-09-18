import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/uniform_repository.dart';
import 'package:dse_procurement/services/uniform_calculation_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_uniform_test_').path;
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

  group('Phase 6 Uniform Module Unit Tests', () {
    test('Uniform 2-Set Multiplier & Tailoring Cost Engine', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();
      final uniformRepo = UniformRepository();
      final calcService = UniformCalculationService();

      final activeAy = await ayRepo.getActiveAcademicYear();
      expect(activeAy != null, true);

      // Create hierarchy
      final regId = await regionRepo.addRegion(
        name: 'South Region',
        code: 'REG_SOUTH',
      );
      final zId = await zoneRepo.addZone(
        regionId: regId,
        name: 'Zone S1',
        code: 'ZONE_S1',
      );
      final sId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'Govt Model School',
        udiseCode: '33010100777',
      );

      // Populate student counts for Class 1 (Boys: 25, Girls: 20)
      final rows = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: activeAy!.id,
      );
      final class1 = rows.firstWhere((r) => r.className == 'Class 1');
      class1.boysCount = 25;
      class1.girlsCount = 20;
      await studentRepo.saveStudentCountsMatrix(
        schoolId: sId,
        academicYearId: activeAy.id,
        rows: rows,
      );

      // Fetch Shirt & Skirt uniform items
      var items = await uniformRepo.getUniformItems();
      if (items.isEmpty) {
        await uniformRepo.addUniformItem(name: 'Shirt', code: 'UNI_SHIRT', unit: 'Meters');
        await uniformRepo.addUniformItem(name: 'Skirt', code: 'UNI_SKIRT', unit: 'Meters');
        items = await uniformRepo.getUniformItems();
      }
      final shirtItem = items.firstWhere((i) => i.code == 'UNI_SHIRT');
      final skirtItem = items.firstWhere((i) => i.code == 'UNI_SKIRT');

      // Configure fabric rules:
      // Boys Class 1 Shirt = 1.00m, Girls Class 1 Skirt = 1.25m
      await uniformRepo.saveUniformConfiguration(
        classLevelId: class1.classLevelId,
        gender: 'Boys',
        uniformItemId: shirtItem.id,
        meter: 1.00,
      );

      await uniformRepo.saveUniformConfiguration(
        classLevelId: class1.classLevelId,
        gender: 'Girls',
        uniformItemId: skirtItem.id,
        meter: 1.25,
      );

      // Configure tailoring rates:
      // Boys Class 1 Shirt = ₹ 100, Girls Class 1 Skirt = ₹ 120
      await uniformRepo.saveTailoringCost(
        classLevelId: class1.classLevelId,
        gender: 'Boys',
        uniformItemId: shirtItem.id,
        cost: 100.0,
      );

      await uniformRepo.saveTailoringCost(
        classLevelId: class1.classLevelId,
        gender: 'Girls',
        uniformItemId: skirtItem.id,
        cost: 120.0,
      );

      // Execute Calculation Engine
      final summary = await calcService.calculateSchoolSummary(
        schoolId: sId,
        academicYearId: activeAy.id,
      );

      // Expected Fabric Calculations:
      // Boys Shirt = 25 students * 1.00m * 2 sets = 50.0m
      // Girls Skirt = 20 students * 1.25m * 2 sets = 50.0m
      // Total Fabric = 100.0m
      expect(summary.totalClothMeters, 100.0);

      // Expected Tailoring Costs:
      // Boys Shirt = 25 * ₹100 * 2 sets = ₹5,000
      // Girls Skirt = 20 * ₹120 * 2 sets = ₹4,800
      // Total Tailoring Cost = ₹9,800
      expect(summary.totalTailoringCost, 9800.0);
    });

    test('Uniform Distribution Pending Balance Calculation', () async {
      final uniformRepo = UniformRepository();
      final ayRepo = AcademicYearRepository();
      final schoolRepo = SchoolRepository();

      final activeAy = await ayRepo.getActiveAcademicYear();
      final schools = await schoolRepo.getSchools();
      final items = await uniformRepo.getUniformItems();

      final sId = schools.first.id;
      final iId = items.first.id;

      // Target: 100 sets, Old Stock: 10 sets, Distributed: 70 sets
      // Pending = max(0, 100 - (10 + 70)) = 20 sets
      await uniformRepo.saveUniformDistribution(
        academicYearId: activeAy!.id,
        schoolId: sId,
        uniformItemId: iId,
        targetQty: 100,
        oldStock: 10,
        distributedQty: 70,
      );

      final dists = await uniformRepo.getUniformDistributions(
        academicYearId: activeAy.id,
        schoolId: sId,
      );

      expect(dists.isNotEmpty, true);
      final dist = dists.firstWhere((d) => d.uniformItemId == iId);
      expect(dist.targetQty, 100);
      expect(dist.oldStock, 10);
      expect(dist.distributedQty, 70);
      expect(dist.pendingQty, 20);
    });
  });
}
