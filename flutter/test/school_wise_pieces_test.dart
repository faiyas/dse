import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:dse_procurement/services/report_service.dart';
import 'package:dse_procurement/services/sanction_report_service.dart';
import 'package:dse_procurement/models/school_wise_pieces_requirement_model.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'dart:io';

class FakePathProviderPlatform extends Fake with MockPlatformInterfaceMixin implements PathProviderPlatform {
  final String _path = 'C:\\Users\\Acer\\AppData\\Roaming\\com.example\\dse_procurement';
  @override
  Future<String?> getApplicationSupportPath() async {
    return _path;
  }
  @override
  Future<String?> getApplicationDocumentsPath() async {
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

  test('School-Wise Pieces Requirement Report for Exercise Notebooks', () async {
    final reportService = ReportService();
    final ayRepo = AcademicYearRepository();

    final ays = await ayRepo.getAllAcademicYears();
    expect(ays, isNotEmpty);
    final ayId = ays.first.id;

    final result = await reportService.generateSchoolWisePiecesRequirementReport(
      academicYearId: ayId,
      reportType: SchoolWisePiecesType.exerciseNotebook,
    );

    print('Total Schools: ${result.totalSchools}');
    print('Total Beneficiaries: ${result.totalBeneficiaries}');
    print('Total Pieces: ${result.totalPieces}');
    for (var c in result.casteCategories) {
      print('Caste: ${c.code} (${c.name}) Pieces: ${result.overallCasteTotalPieces[c.id]} Students: ${result.overallCasteTotalStudents[c.id]}');
    }

    final cols = result.buildDynamicColumns(includeCounts: false, includePieces: true);
    final colHeaders = cols.map((c) => '${c.tier1Header} | ${c.tier2Header} -> ${c.tier3Header}').toList();
    print('Columns count: ${cols.length}');
    for (var h in colHeaders.where((h) => h.contains('Class 11') || h.contains('Class 12'))) {
      print('  $h');
    }

    expect(result.totalPieces, 1147214);
    expect(result.overallCasteTotalPieces[result.casteCategories.firstWhere((c) => c.code == 'OEBC').id], 876925);
    expect(result.overallCasteTotalPieces[result.casteCategories.firstWhere((c) => c.code == 'SC').id], 270289);
  });

  test('School-Wise Pieces Requirement Report for Shoes and Bags', () async {
    final reportService = ReportService();
    final ayRepo = AcademicYearRepository();

    final ays = await ayRepo.getAllAcademicYears();
    expect(ays, isNotEmpty);
    final ayId = ays.first.id;

    final shoeResult = await reportService.generateSchoolWisePiecesRequirementReport(
      academicYearId: ayId,
      reportType: SchoolWisePiecesType.shoes,
    );

    print('Shoes Total Schools: ${shoeResult.totalSchools}');
    print('Shoes Total Beneficiaries: ${shoeResult.totalBeneficiaries}');
    print('Shoes Total Pieces: ${shoeResult.totalPieces}');
    print('Shoes Class Levels: ${shoeResult.classLevels.map((c) => c.name).toList()}');
    expect(shoeResult.totalPieces, greaterThan(0));

    final bagResult = await reportService.generateSchoolWisePiecesRequirementReport(
      academicYearId: ayId,
      reportType: SchoolWisePiecesType.bags,
    );

    print('Bags Total Schools: ${bagResult.totalSchools}');
    print('Bags Total Beneficiaries: ${bagResult.totalBeneficiaries}');
    print('Bags Total Pieces: ${bagResult.totalPieces}');
    print('Bags Class Levels: ${bagResult.classLevels.map((c) => c.name).toList()}');
    expect(bagResult.totalPieces, greaterThan(0));
    expect(shoeResult.totalPieces, equals(bagResult.totalPieces));

    final indentReport = await reportService.generateRegionalShoeBagRequirementReport(
      academicYearId: ayId,
      itemCategory: 'ALL',
      community: 'OEBC',
      additionalBufferPct: 3.0,
    );
    print('Regional Shoe/Bag Indent Rows: ${indentReport.rows.length}');
    expect(indentReport.rows.length >= 2, isTrue); // Items + TOTAL row

    final shoeOebc = await reportService.generateRegionalShoeBagRequirementReport(
      academicYearId: ayId,
      itemCategory: 'SHOES',
      community: 'OEBC',
      additionalBufferPct: 3.0,
    );
    final shoeSc = await reportService.generateRegionalShoeBagRequirementReport(
      academicYearId: ayId,
      itemCategory: 'SHOES',
      community: 'SC',
      additionalBufferPct: 3.0,
    );
    final oebcCost = double.tryParse(shoeOebc.rows.last.cells.last.replaceAll(',', '')) ?? 0.0;
    final scCost = double.tryParse(shoeSc.rows.last.cells.last.replaceAll(',', '')) ?? 0.0;
    print('Shoe OEBC Outlay: Rs. $oebcCost');
    print('Shoe SC Outlay: Rs. $scCost');
    print('Shoe Total Combined Sanction Outlay: Rs. ${oebcCost + scCost}');
    expect(oebcCost, greaterThan(0));
    expect(scCost, greaterThan(0));

    // Test Combined Shoes & Bags School-Wise Pieces Report
    final bothResult = await reportService.generateSchoolWisePiecesRequirementReport(
      academicYearId: ayId,
      reportType: SchoolWisePiecesType.shoesAndBags,
    );
    print('Shoes & Bags Total Schools: ${bothResult.totalSchools}');
    print('Shoes & Bags Total Beneficiaries: ${bothResult.totalBeneficiaries}');
    print('Shoes & Bags Total Pieces: ${bothResult.totalPieces}');
    expect(bothResult.totalBeneficiaries, greaterThan(0));
    expect(bothResult.totalPieces, greaterThan(0));

    // Test Statutory Shoes & Bags Sanction Report (Card 26)
    final sanctionService = SanctionReportService();
    final shoeBagSanction = await sanctionService.generateOfficialShoeBagSanctionReport(
      ayId,
      isActual: false,
    );
    print('Shoe & Bag Sanction Report Generated: ${shoeBagSanction.academicYearName}');
    print('OEBC Rows: ${shoeBagSanction.oebcStatement1.rows.map((r) => r.item).toList()}');
    print('SC Rows: ${shoeBagSanction.statement1.rows.map((r) => r.item).toList()}');
    print('Total Cost: Rs. ${shoeBagSanction.totalSanctionCost}');
    expect(shoeBagSanction.oebcStatement1.rows.length >= 1, isTrue);
    expect(shoeBagSanction.statement1.rows.length >= 1, isTrue);
    expect(shoeBagSanction.totalSanctionCost, greaterThan(0));
  });

  test('School-Wise Pieces Requirement Report Master Indent Summary & Regional Godown Stocks', () async {
    final reportService = ReportService();
    final ayRepo = AcademicYearRepository();

    final ays = await ayRepo.getAllAcademicYears();
    expect(ays, isNotEmpty);
    final ayId = ays.first.id;

    final result = await reportService.generateSchoolWisePiecesRequirementReport(
      academicYearId: ayId,
      reportType: SchoolWisePiecesType.exerciseNotebook,
    );

    // Verify dynamic columns contain Master Indent Summary columns
    final cols = result.buildDynamicColumns(includeCounts: true, includePieces: true);
    final indentCols = cols.where((c) => c.type == DynamicPieceColumnType.indentSummary).toList();
    expect(indentCols, isNotEmpty);
    print('Found ${indentCols.length} Master Indent Summary Columns:');
    for (var col in indentCols) {
      print('  ${col.tier2Header} -> ${col.tier3Header} (itemId: ${col.itemId})');
      expect(col.tier1Header, 'MASTER INDENT SUMMARY (PIECES)');
    }

    // Verify first school has indent piece counts calculated
    final firstSchool = result.zoneGroups.first.schools.first;
    for (var col in indentCols) {
      final val = col.getSchoolRawValue(firstSchool);
      expect(val, isA<num>());
    }

    // Verify Regional Godown Stocks map is initialized from DB
    expect(result.regionalGodownStocks, isNotNull);
    print('Regional Godown Stocks Map keys: ${result.regionalGodownStocks.keys.toList()}');
    for (var reg in result.regionalGodownStocks.keys) {
      final stockMap = result.regionalGodownStocks[reg]!;
      print('  Region $reg has ${stockMap.length} stock entries: $stockMap');
    }

    // Verify Grand Total includes Godown stock correctly
    expect(result.totalPiecesWithGodown, greaterThanOrEqualTo(result.totalPieces));

    // Verify case-insensitive lookup for both TitleCase and UPPERCASE
    final pdyStock1 = result.getRegionalStockMap('Puducherry');
    final pdyStock2 = result.getRegionalStockMap('PUDUCHERRY');
    expect(pdyStock1, isNotEmpty);
    expect(pdyStock2, isNotEmpty);
    expect(pdyStock1, equals(pdyStock2));
    expect(pdyStock1[500], 2301.0); // Note 1: Fourlined
    expect(pdyStock1[504], 6674.0); // Note 2: Shortsize Ruled 120p
    print('Puducherry Godown Stock successfully resolved via getRegionalStockMap (Fourlined: ${pdyStock1[500]}, Shortsize: ${pdyStock1[504]})');
  });
}
