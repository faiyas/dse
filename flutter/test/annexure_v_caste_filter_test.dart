import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/services/report_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_ann5_test_').path;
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

  test('Annexure V caste filter and dynamic calculations (Combined vs OEBC vs SC)', () async {
    final ayRepo = AcademicYearRepository();
    final activeAy = await ayRepo.getActiveAcademicYear();
    expect(activeAy != null, isTrue);

    final repService = ReportService();

    // 1. Combined (OEBC + SC)
    final repCombined = await repService.generateAnnexureV(
      activeAy!.id,
      casteFilter: 'Combined',
      notebookTypeFilter: 'Exercise',
    );
    expect(repCombined.rows.any((r) => r.cells.first == 'BOYS (COMBINED OEBC + SC)'), isTrue);
    expect(repCombined.rows.any((r) => r.cells.first == 'GIRLS (COMBINED OEBC + SC)'), isTrue);
    expect(repCombined.rows.any((r) => r.cells.first.contains('CONSOLIDATED STATE TOTAL')), isTrue);
    expect(repCombined.rows.any((r) => r.cells.first == 'BOYS (OEBC)'), isFalse);

    // 2. OEBC Only
    final repOEBC = await repService.generateAnnexureV(
      activeAy.id,
      casteFilter: 'OEBC',
      notebookTypeFilter: 'Exercise',
    );
    expect(repOEBC.rows.any((r) => r.cells.first == 'BOYS (OEBC)'), isTrue);
    expect(repOEBC.rows.any((r) => r.cells.first == 'GIRLS (OEBC)'), isTrue);
    expect(repOEBC.rows.any((r) => r.cells.first.contains('BOYS (SC)')), isFalse);
    expect(repOEBC.rows.any((r) => r.cells.first.contains('COMBINED')), isFalse);

    // 3. SC Only
    final repSC = await repService.generateAnnexureV(
      activeAy.id,
      casteFilter: 'SC',
      notebookTypeFilter: 'Exercise',
    );
    expect(repSC.rows.any((r) => r.cells.first == 'BOYS (SC)'), isTrue);
    expect(repSC.rows.any((r) => r.cells.first == 'GIRLS (SC)'), isTrue);
    expect(repSC.rows.any((r) => r.cells.first.contains('BOYS (OEBC)')), isFalse);
    expect(repSC.rows.any((r) => r.cells.first.contains('COMBINED')), isFalse);

    // 4. Split Matrix (All 4 Groups)
    final repSplit = await repService.generateAnnexureV(
      activeAy.id,
      casteFilter: 'Split',
      notebookTypeFilter: 'Exercise',
    );
    expect(repSplit.rows.any((r) => r.cells.first == 'BOYS (OEBC)'), isTrue);
    expect(repSplit.rows.any((r) => r.cells.first == 'GIRLS (OEBC)'), isTrue);
    expect(repSplit.rows.any((r) => r.cells.first == 'BOYS (SC)'), isTrue);
    expect(repSplit.rows.any((r) => r.cells.first == 'GIRLS (SC)'), isTrue);
  });
}
