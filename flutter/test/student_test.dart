import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_student_test_').path;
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

  group('Phase 5 Student Module Unit Tests', () {
    test('Student Census Collection & Metrics Aggregation', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final studentRepo = StudentRepository();

      final activeAy = await ayRepo.getActiveAcademicYear();
      expect(activeAy != null, true);

      final regId = await regionRepo.addRegion(
        name: 'Central Region',
        code: 'REG_CENTRAL',
      );
      final zId = await zoneRepo.addZone(
        regionId: regId,
        name: 'Zone C',
        code: 'ZONE_C',
      );
      final sId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'St. Mary High School',
        udiseCode: '33010100888',
      );

      final rows = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: activeAy!.id,
      );
      expect(rows.length >= 14, true); // At least 14 standard class levels (LKG to Class 12)

      // Set Class 1 counts (Boys: 25, Girls: 20)
      final class1Row = rows.firstWhere((r) => r.className == 'Class 1');
      class1Row.boysCount = 25;
      class1Row.girlsCount = 20;

      final castes = await studentRepo.getCasteCategories();
      final scId = castes.firstWhere((c) => c.code == 'SC').id;
      class1Row.casteCounts[scId] = {'boys': 10, 'girls': 8};

      await studentRepo.saveStudentCountsMatrix(
        schoolId: sId,
        academicYearId: activeAy.id,
        rows: rows,
      );

      final updatedRows = await studentRepo.getStudentCountsForSchool(
        schoolId: sId,
        academicYearId: activeAy.id,
      );
      final updatedClass1 = updatedRows.firstWhere(
        (r) => r.className == 'Class 1',
      );
      expect(updatedClass1.boysCount, 25);
      expect(updatedClass1.girlsCount, 20);
      expect(updatedClass1.totalStudents, 45);
      expect(updatedClass1.casteCounts[scId]!['boys'], 10);

      final metrics = await studentRepo.getOverallSummaryMetrics(activeAy.id);
      expect(metrics.totalBoys, 25);
      expect(metrics.totalGirls, 20);
      expect(metrics.totalStudents, 45);
      expect(metrics.scStudents, 18);
    });
  });
}
