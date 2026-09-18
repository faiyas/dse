import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/budget_repository.dart';
import 'package:dse_procurement/repositories/master_dropdown_repository.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_test_').path;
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

  group('Phase 4 Administration Repositories Unit Tests', () {
    test('Academic Years CRUD Operations', () async {
      final repo = AcademicYearRepository();
      final years = await repo.getAllAcademicYears();
      expect(years.isNotEmpty, true);

      final activeYear = await repo.getActiveAcademicYear();
      expect(activeYear != null, true);
      expect(activeYear!.name, '2025-2026');

      final newAyId = await repo.addAcademicYear(
        '2026-2027',
        '2026-06-01',
        '2027-05-31',
      );
      expect(newAyId > 0, true);

      await repo.setActiveAcademicYear(newAyId);
      final updatedActive = await repo.getActiveAcademicYear();
      expect(updatedActive!.name, '2026-2027');
    });

    test('Region, Zone, and School Hierarchy CRUD Operations', () async {
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();

      // 1. Add Region
      final regId = await regionRepo.addRegion(
        name: 'Test Northern Division',
        code: 'REG_TEST_NORTH',
        description: 'Test Region',
      );
      expect(regId > 0, true);

      final regions = await regionRepo.getRegions(
        searchQuery: 'REG_TEST_NORTH',
      );
      expect(regions.length, 1);
      expect(regions.first.name, 'Test Northern Division');

      // 2. Add Zone linked to Region
      final zoneId = await zoneRepo.addZone(
        regionId: regId,
        name: 'Test Zone A',
        code: 'ZONE_TEST_A',
      );
      expect(zoneId > 0, true);

      final zones = await zoneRepo.getZones(searchQuery: 'ZONE_TEST_A');
      expect(zones.length, 1);
      expect(zones.first.regionName, 'Test Northern Division');

      // 3. Add School linked to Zone
      final schoolId = await schoolRepo.addSchool(
        zoneId: zoneId,
        name: 'Test Government High School',
        udiseCode: '33010100999',
        headmasterName: 'Dr. Smith',
        phone: '9876543210',
        uniformEnabled: true,
        ncertEnabled: true,
        samacheerEnabled: false,
        notebookEnabled: true,
      );
      expect(schoolId > 0, true);

      final schools = await schoolRepo.getSchools(searchQuery: '33010100999');
      expect(schools.length, 1);
      expect(schools.first.name, 'Test Government High School');
      expect(schools.first.samacheerEnabled, false);
      expect(schools.first.uniformEnabled, true);
    });

    test('Global Budget Repository Operations', () async {
      final budgetRepo = BudgetRepository();
      final ayRepo = AcademicYearRepository();

      final activeAy = await ayRepo.getActiveAcademicYear();
      expect(activeAy != null, true);

      await budgetRepo.saveBudgetAllocations(
        academicYearId: activeAy!.id,
        clothBudget: 20000000.0,
        stitchingBudget: 6000000.0,
        ncertBooks: 10000000.0,
        samacheerBooks: 15000000.0,
        ncertNotes: 4000000.0,
        samacheerNotes: 5000000.0,
      );

      final b = await budgetRepo.getBudgetForAcademicYear(activeAy.id);
      expect(b != null, true);
      expect(b!.clothBudget, 20000000.0);
      expect(b.totalAllocation, 60000000.0);
    });

    test('Master Dropdowns Deactivation & Usage Check Operations', () async {
      final masterRepo = MasterDropdownRepository();
      var options = await masterRepo.getOptions('MeasurementUnit');
      if (options.isEmpty) {
        await masterRepo.addOption('MeasurementUnit', 'Meters');
        await masterRepo.addOption('MeasurementUnit', 'Sets');
        options = await masterRepo.getOptions('MeasurementUnit');
      }
      expect(options.isNotEmpty, true);

      final firstOpt = options.first;
      final usage = await masterRepo.checkUsageCount('MeasurementUnit', firstOpt.value);
      expect(usage >= 0, true);

      await masterRepo.toggleActive(firstOpt.id, false);
      final activeOnly = await masterRepo.getOptions('MeasurementUnit', activeOnly: true);
      expect(activeOnly.any((o) => o.id == firstOpt.id), false);

      await masterRepo.toggleActive(firstOpt.id, true);
      final restored = await masterRepo.getOptions('MeasurementUnit', activeOnly: true);
      expect(restored.any((o) => o.id == firstOpt.id), true);
    });
  });
}
