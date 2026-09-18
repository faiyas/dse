import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/notebook_repository.dart';
import 'package:dse_procurement/services/notebook_calculation_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_nb_test_').path;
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

  group('Phase 8 Notebook Module Unit Tests', () {
    test('Cursive & Exercise Notebook Catalog & Multiplier Engine', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();
      final nbRepo = NotebookRepository();
      final calcService = NotebookCalculationService();

      final activeAy = await ayRepo.getActiveAcademicYear();
      expect(activeAy != null, true);

      final regId = await regionRepo.addRegion(
        name: 'North Region',
        code: 'REG_NORTH',
      );
      final zId = await zoneRepo.addZone(
        regionId: regId,
        name: 'Zone N1',
        code: 'ZONE_N1',
      );
      final sId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'State High School',
        udiseCode: '33010100555',
      );

      final classes = await studentRepo.getClassLevels();
      final class1Id = classes.firstWhere((c) => c.name == 'Class 1').id;

      // Add Cursive Notebook (Four Line, Rate: ₹25, Stock: 1000)
      final cursiveId = await nbRepo.addNotebookItem(
        name: 'English Cursive Four Line',
        code: 'NB_CURSIVE_4L',
        type: 'Cursive',
        classLevelId: class1Id,
        rulingType: 'Four Line',
        pageCount: 80,
        rate: 25.0,
        totalStock: 1000,
      );
      expect(cursiveId > 0, true);

      // Save Multiplier Configuration: 2 books per student for Class 1 Cursive Notebook
      await nbRepo.saveNotebookConfiguration(
        classLevelId: class1Id,
        notebookItemId: cursiveId,
        quantityPerStudent: 2,
      );

      // Log Distribution for Cursive:
      // SC: 40, OEBC: 30 => Base Beneficiaries = 70 students
      // Multiplier = 2 => Target Quantity = 70 * 2 = 140 books
      // Old Stock: 20 => Net Procurement Demand = max(0, 140 - 20) = 120 books
      // Distributed: 100 => Pending Balance = max(0, 140 - (20 + 100)) = 20 books
      await nbRepo.saveNotebookDistribution(
        academicYearId: activeAy!.id,
        schoolId: sId,
        notebookItemId: cursiveId,
        scBeneficiaries: 40,
        oebcBeneficiaries: 30,
        oldStock: 20,
        distributedQuantity: 100,
      );

      final dists = await nbRepo.getNotebookDistributions(
        academicYearId: activeAy.id,
        typeFilter: 'Cursive',
      );
      expect(dists.isNotEmpty, true);

      final dist = dists.firstWhere((d) => d.notebookItemId == cursiveId);
      expect(dist.targetQuantity, 140);
      expect(dist.netProcurementQuantity, 120);
      expect(dist.pendingQuantity, 20);
      expect(dist.netProcurementCost, 3000.0); // 120 * ₹25

      // Execute Calculation Service for Cursive
      final summary = await calcService.calculateNotebookSummary(
        academicYearId: activeAy.id,
        typeFilter: 'Cursive',
      );
      expect(summary.totalTargetQuantity, 140);
      expect(summary.totalNetProcurementQuantity, 120);
      expect(summary.totalPendingQuantity, 20);
      expect(summary.totalNetProcurementCost, 3000.0);
    });
  });
}
