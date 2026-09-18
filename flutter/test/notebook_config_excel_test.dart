import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/repositories/notebook_repository.dart';
import 'package:dse_procurement/services/excel_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_nb_cfg_excel_test_').path;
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

  test('Notebook Configuration Excel Operations (Template, Export, Import)', () async {
    final excelService = ExcelService();
    final nbRepo = NotebookRepository();

    // 1. Generate Template
    final templatePath = await excelService.generateNotebookConfigsTemplate();
    expect(templatePath.isNotEmpty, true);
    expect(File(templatePath).existsSync(), true);

    // Seed master item & save a sample config rule
    final itemId = await nbRepo.addNotebookItem(
      code: 'NB_CURSIVE_1',
      name: 'Cursive Writing Four Lines (80 Pgs)',
      classLevelId: 1,
      type: 'Cursive',
      rulingType: 'Four Lines',
      pageCount: 80,
      rate: 15.0,
      totalStock: 1000,
    );

    await nbRepo.saveNotebookConfiguration(
      classLevelId: 1,
      notebookItemId: itemId,
      quantityPerStudent: 3,
    );

    // 2. Export Notebook Configurations
    final exportPath = await excelService.exportNotebookConfigsToExcel();
    expect(exportPath.isNotEmpty, true);
    expect(File(exportPath).existsSync(), true);

    // 3. Import from exported file
    final importRes = await excelService.importNotebookConfigsFromExcel(exportPath);
    expect(importRes.isSuccess, true);
    expect(importRes.errorMessages.isEmpty, true);

    // 4. Verify DB content via repo
    final cfgs = await nbRepo.getNotebookConfigurations();
    expect(cfgs.isNotEmpty, true);
  });
}
