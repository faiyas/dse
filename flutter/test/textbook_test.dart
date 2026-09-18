import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';
import 'package:dse_procurement/services/textbook_calculation_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_tb_test_').path;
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

  group('Phase 7 Textbook Module Unit Tests', () {
    test('NCERT & Samacheer Textbook Catalog & Distribution Engine', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();
      final tbRepo = TextbookRepository();
      final calcService = TextbookCalculationService();

      final activeAy = await ayRepo.getActiveAcademicYear();
      expect(activeAy != null, true);

      final regId = await regionRepo.addRegion(
        name: 'East Region',
        code: 'REG_EAST',
      );
      final zId = await zoneRepo.addZone(
        regionId: regId,
        name: 'Zone E1',
        code: 'ZONE_E1',
      );
      final sId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'Government Primary School',
        udiseCode: '33010100666',
      );

      final classes = await studentRepo.getClassLevels();
      final class1Id = classes.firstWhere((c) => c.name == 'Class 1').id;

      // Add NCERT Textbook (Mathematics Part 1, Rate: ₹50, Stock: 500)
      final ncertId = await tbRepo.addTextbook(
        name: 'Mathematics Part 1',
        code: 'NCERT_MATH_C1',
        syllabus: 'NCERT',
        classLevelId: class1Id,
        subject: 'Mathematics',
        medium: 'English',
        rate: 50.0,
        totalStock: 500,
      );
      expect(ncertId > 0, true);

      // Add Samacheer Textbook (Tamil Part 1, Rate: ₹40, Stock: 600)
      final samId = await tbRepo.addTextbook(
        name: 'Tamil Part 1',
        code: 'SAM_TAMIL_C1',
        syllabus: 'Samacheer',
        classLevelId: class1Id,
        subject: 'Tamil',
        medium: 'Tamil',
        rate: 40.0,
        totalStock: 600,
      );
      expect(samId > 0, true);

      // Log Distribution for NCERT:
      // SC: 30, OEBC: 20 => Target = 50 books
      // Old Stock: 10 => Net Procurement Demand = max(0, 50 - 10) = 40 books
      // Distributed: 35 => Pending Balance = max(0, 50 - (10 + 35)) = 5 books
      await tbRepo.saveTextbookDistribution(
        academicYearId: activeAy!.id,
        schoolId: sId,
        textbookId: ncertId,
        scBeneficiaries: 30,
        oebcBeneficiaries: 20,
        oldStock: 10,
        distributedQuantity: 35,
      );

      final dists = await tbRepo.getTextbookDistributions(
        academicYearId: activeAy.id,
        syllabusFilter: 'NCERT',
      );
      expect(dists.isNotEmpty, true);

      final dist = dists.firstWhere((d) => d.textbookId == ncertId);
      expect(dist.targetQuantity, 50);
      expect(dist.netProcurementQuantity, 40);
      expect(dist.pendingQuantity, 5);
      expect(dist.targetCost, 2500.0); // 50 * ₹50
      expect(dist.netProcurementCost, 2000.0); // 40 * ₹50

      // Execute Calculation Service for NCERT
      final ncertSummary = await calcService.calculateTextbookSummary(
        academicYearId: activeAy.id,
        syllabusFilter: 'NCERT',
      );
      expect(ncertSummary.totalTargetQuantity, 50);
      expect(ncertSummary.totalNetProcurementQuantity, 40);
      expect(ncertSummary.totalPendingQuantity, 5);
      expect(ncertSummary.totalNetProcurementCost, 2000.0);
    });

    test('Elective Textbook: Enforce elective student counts over matrix for NCERT & Samacheer', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();
      final tbRepo = TextbookRepository();

      final activeAy = await ayRepo.getActiveAcademicYear();
      final classes = await studentRepo.getClassLevels();
      final class11Id = classes.firstWhere((c) => c.name.contains('11')).id;
      final class12Id = classes.firstWhere((c) => c.name.contains('12')).id;

      // Add NCERT Elective textbook: Class 11 Computer Science
      final ncertElecId = await tbRepo.addTextbook(
        name: 'NCERT Computer Science (Elective)',
        code: 'NCERT_CS_ELEC_11',
        syllabus: 'NCERT',
        classLevelId: class11Id,
        subject: 'Computer Science',
        medium: 'English',
        rate: 120.0,
        totalStock: 300,
        isElective: true,
        class11Count: 45,
        class12Count: 0,
      );

      // Add Samacheer Elective textbook: Higher Secondary French
      final samElecId = await tbRepo.addTextbook(
        name: 'Samacheer French (Elective)',
        code: 'SAM_FR_ELEC_12',
        syllabus: 'Samacheer',
        classLevelId: class12Id,
        subject: 'French',
        medium: 'French',
        rate: 150.0,
        totalStock: 200,
        isElective: true,
        class11Count: 0,
        class12Count: 35,
      );

      final ncertBooks = await tbRepo.getTextbooks(syllabusFilter: 'NCERT');
      final ncertElec = ncertBooks.firstWhere((b) => b.id == ncertElecId);
      expect(ncertElec.isElective, isTrue);
      expect(ncertElec.class11Count, 45);

      final samBooks = await tbRepo.getTextbooks(syllabusFilter: 'Samacheer');
      final samElec = samBooks.firstWhere((b) => b.id == samElecId);
      expect(samElec.isElective, isTrue);
      expect(samElec.class12Count, 35);
    });
  });
}
