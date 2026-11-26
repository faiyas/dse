import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/services/excel_service.dart';
import 'package:dse_procurement/services/report_service.dart';
import 'package:dse_procurement/services/backup_service.dart';
import 'package:dse_procurement/database/database_helper.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_rep_test_').path;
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

  group('Phase 9-11 Excel, Reports & Backup Unit Tests', () {
    test('Excel Template & Annexures I-VI Report Service', () async {
      final ayRepo = AcademicYearRepository();
      final regionRepo = RegionRepository();
      final zoneRepo = ZoneRepository();
      final schoolRepo = SchoolRepository();
      final excelService = ExcelService();
      final reportService = ReportService();

      final activeAy = await ayRepo.getActiveAcademicYear();
      expect(activeAy != null, true);

      final regId = await regionRepo.addRegion(
        name: 'West Region',
        code: 'REG_WEST',
      );
      final zId = await zoneRepo.addZone(
        regionId: regId,
        name: 'Zone W1',
        code: 'ZONE_W1',
      );
      await schoolRepo.addSchool(
        zoneId: zId,
        name: 'West Model School',
        udiseCode: '33010100444',
      );

      // Test Template Generation (A-Z and Z-A)
      final templatePathAsc = await excelService.generateStudentCountTemplate(schoolSortOrder: 'asc');
      expect(File(templatePathAsc).existsSync(), true);

      final templatePathDesc = await excelService.generateStudentCountTemplate(schoolSortOrder: 'desc');
      expect(File(templatePathDesc).existsSync(), true);

      final exportPathDesc = await excelService.exportStudentCountsToExcel(activeAy!.id, schoolSortOrder: 'desc');
      expect(File(exportPathDesc).existsSync(), true);

      // Test Annexures I - VI
      final ann1 = await reportService.generateAnnexureI(activeAy.id);
      expect(ann1.headers.length, 18);
      expect(ann1.rows.isNotEmpty, true);

      final ann2 = await reportService.generateAnnexureII();
      expect(ann2.headers.length, 9);

      final ann3 = await reportService.generateAnnexureIII(activeAy.id);
      expect(ann3.headers.length, 18);

      final ann4 = await reportService.generateAnnexureIV(activeAy.id);
      expect(ann4.headers.length, 18);

      final ann5 = await reportService.generateAnnexureV(activeAy.id);
      expect(ann5.headers.length, 18);

      final ann6 = await reportService.generateAnnexureVI(activeAy.id);
      expect(ann6.headers.length, 18);

      // Test CSV Export
      final csvPath = await reportService.exportReportToCsv(ann1);
      expect(File(csvPath).existsSync(), true);
    });

    test('Local Database .dsebackup Backup & Restoration Engine', () async {
      final backupService = BackupService();

      final backupRes = await backupService.createBackup();
      expect(backupRes.success, true);
      expect(File(backupRes.backupFilePath).existsSync(), true);

      final restoreRes = await backupService.restoreBackup(
        backupRes.backupFilePath,
      );
      expect(restoreRes.success, true);

      // Test Case A: Restore directly from raw SQLite file (.sqlite)
      final tempDir = Directory.systemTemp.createTempSync('dse_test_restore_');
      final rawSqlitePath = '${tempDir.path}${Platform.pathSeparator}dse_procurement.sqlite';
      final dbPath = await DatabaseHelper.instance.getDatabasePath();
      await File(dbPath).copy(rawSqlitePath);

      final rawSqliteRestoreRes = await backupService.restoreBackup(rawSqlitePath);
      expect(rawSqliteRestoreRes.success, true);
      expect(rawSqliteRestoreRes.message.contains('dse_procurement.sqlite'), true);

      // Test Case B: Restore from an extracted folder containing dse_procurement.sqlite
      final folderRestoreRes = await backupService.restoreBackup(tempDir.path);
      expect(folderRestoreRes.success, true);

      // Test Case C: Restore when user clicks backup_manifest.json inside the extracted folder
      final manifestPath = '${tempDir.path}${Platform.pathSeparator}backup_manifest.json';
      await File(manifestPath).writeAsString('{"application":"test"}');
      final manifestRestoreRes = await backupService.restoreBackup(manifestPath);
      expect(manifestRestoreRes.success, true);

      tempDir.deleteSync(recursive: true);
    });
  });
}
