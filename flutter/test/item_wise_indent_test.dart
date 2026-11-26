import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/services/report_service.dart';
import 'package:dse_procurement/models/item_wise_indent_model.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_item_indent_test_').path;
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

  group('Master Item-Wise Indent Statement Tests', () {
    test('Generate Item-Wise Indent for Exercise, Cursive, Samacheer, NCERT, and Uniforms', () async {
      final ayRepo = AcademicYearRepository();
      final reportService = ReportService();

      final ays = await ayRepo.getAllAcademicYears();
      expect(ays.isNotEmpty, true);
      final activeAyId = ays.first.id;

      final db = await DatabaseHelper.instance.database;
      await db.insert('uniform_items', {
        'name': 'Shirt Cloth (Boys)',
        'code': 'U_SHIRT',
        'rate_per_meter': 85.0,
        'unit': 'Meters',
        'item_type': 'Garment',
        'is_active': 1,
      });

      // 1. Exercise Notebooks Indent (buffer 3%)
      final exData = await reportService.generateItemWiseIndentReportData(
        academicYearId: activeAyId,
        category: ItemWiseCategory.exerciseNotebooks,
        bufferPct: 3.0,
      );
      expect(exData.category, ItemWiseCategory.exerciseNotebooks);
      expect(exData.matrixRows.isNotEmpty, true);
      expect(exData.matrixRows.any((r) => r.rowLabel.contains('Stock on Hand Reconciliation')), true);
      expect(exData.matrixRows.any((r) => r.rowLabel.contains('Net Fresh Procurement Required')), true);
      expect(exData.matrixRows.any((r) => r.metricType == 'BUFFER_STRENGTH'), true);
      expect(exData.matrixRows.any((r) => r.metricType == 'BUFFER_DEMAND'), true);

      // 1b. Exercise Notebooks Indent (buffer 0% - buffer rows omitted)
      final exDataZero = await reportService.generateItemWiseIndentReportData(
        academicYearId: activeAyId,
        category: ItemWiseCategory.exerciseNotebooks,
        bufferPct: 0.0,
      );
      expect(exDataZero.matrixRows.any((r) => r.metricType == 'BUFFER_STRENGTH'), false);
      expect(exDataZero.matrixRows.any((r) => r.metricType == 'BUFFER_DEMAND'), false);
      expect(exDataZero.matrixRows.any((r) => r.metricType == 'NET_DEMAND_NO_BUFFER'), false);
      expect(exDataZero.matrixRows.any((r) => r.rowLabel == 'Total Student Strength'), true);
      expect(exDataZero.matrixRows.any((r) => r.rowLabel.startsWith('Total Gross Requirement')), true);

      // 2. Cursive Writing Indent
      final curData = await reportService.generateItemWiseIndentReportData(
        academicYearId: activeAyId,
        category: ItemWiseCategory.cursiveNotebooks,
        bufferPct: 3.0,
      );
      expect(curData.category, ItemWiseCategory.cursiveNotebooks);
      expect(curData.matrixRows.isNotEmpty, true);

      // 3. Samacheer Textbooks Indent
      final samData = await reportService.generateItemWiseIndentReportData(
        academicYearId: activeAyId,
        category: ItemWiseCategory.samacheer,
        bufferPct: 3.0,
      );
      expect(samData.category, ItemWiseCategory.samacheer);
      expect(samData.matrixRows.isNotEmpty, true);

      // 4. NCERT Textbooks Indent
      final ncertData = await reportService.generateItemWiseIndentReportData(
        academicYearId: activeAyId,
        category: ItemWiseCategory.ncert,
        bufferPct: 3.0,
      );
      expect(ncertData.category, ItemWiseCategory.ncert);
      expect(ncertData.matrixRows.isNotEmpty, true);

      // 5. Uniforms Indent (untouched)
      final uniData = await reportService.generateItemWiseIndentReportData(
        academicYearId: activeAyId,
        category: ItemWiseCategory.uniforms,
        bufferPct: 3.0,
      );
      expect(uniData.category, ItemWiseCategory.uniforms);
      expect(uniData.columns.isNotEmpty, true);
      expect(uniData.matrixRows.isNotEmpty, true);
      expect(uniData.ledgerRows.isNotEmpty, true);
    });
  });
}

