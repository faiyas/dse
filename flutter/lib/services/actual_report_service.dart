import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../database/database_helper.dart';
import '../repositories/actual_textbook_repository.dart';
import '../repositories/actual_uniform_repository.dart';
import '../repositories/actual_notebook_repository.dart';
import 'actual_stock_service.dart';
import 'comparison_service.dart';

class ActualReportService {
  final ActualStockService _stockService = ActualStockService();
  final ComparisonService _comparisonService = ComparisonService();
  final ActualTextbookRepository _actTbRepo = ActualTextbookRepository();
  final ActualUniformRepository _actUniformRepo = ActualUniformRepository();
  final ActualNotebookRepository _actNotebookRepo = ActualNotebookRepository();

  /// Generic Excel Template Generator
  Future<String> generateTemplate({
    required String title,
    required List<String> headers,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Template';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value =
          TextCellValue(headers[i]);
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Templates'));
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }
    final file = File(p.join(outDir.path, '${title}_template.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) {
      await file.writeAsBytes(bytes);
    }
    return file.path;
  }

  /// Generates demo template pre-populated with active schools and class levels
  Future<String> generateStudentCensusTemplate() async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Student_Census';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    final headers = [
      'UDISE Code',
      'School Name',
      'Class Level',
      'Boys Count',
      'Girls Count',
      'SC Boys',
      'SC Girls',
      'OEBC Boys',
      'OEBC Girls',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value =
          TextCellValue(headers[i]);
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Templates'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_Student_Census_Template.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Exports Actual Student Census to Excel
  Future<String> exportActualStudentCensusExcel({
    required int academicYearId,
    required String academicYearName,
    int? schoolId,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Census';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    final headers = [
      'UDISE Code',
      'School Name',
      'Class Level',
      'Boys Count',
      'Girls Count',
      'Total Strength',
      'SC Boys',
      'SC Girls',
      'OEBC Boys',
      'OEBC Girls',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value =
          TextCellValue(headers[i]);
    }

    final db = await DatabaseHelper.instance.database;
    String whereClause = 'asc_tbl.academic_year_id = ?';
    List<dynamic> whereArgs = [academicYearId];
    if (schoolId != null) {
      whereClause += ' AND asc_tbl.school_id = ?';
      whereArgs.add(schoolId);
    }

    final res = await db.rawQuery('''
      SELECT s.udise_code, s.name as school_name, cl.name as class_name,
             asc_tbl.id as asc_id, asc_tbl.boys_count, asc_tbl.girls_count
      FROM actual_student_counts asc_tbl
      JOIN schools s ON asc_tbl.school_id = s.id
      JOIN class_levels cl ON asc_tbl.class_level_id = cl.id
      WHERE $whereClause
      ORDER BY s.name ASC, cl.display_order ASC
    ''', whereArgs);

    int rowIndex = 1;
    for (var r in res) {
      final ascId = r['asc_id'] as int;
      final boys = r['boys_count'] as int;
      final girls = r['girls_count'] as int;
      final total = boys + girls;

      final casteRes = await db.rawQuery('''
        SELECT cc.code, acsc.boys_count, acsc.girls_count
        FROM actual_caste_student_counts acsc
        JOIN caste_categories cc ON acsc.caste_category_id = cc.id
        WHERE acsc.actual_student_count_id = ?
      ''', [ascId]);

      int scBoys = 0, scGirls = 0, oebcBoys = 0, oebcGirls = 0;
      for (var c in casteRes) {
        final code = (c['code'] as String? ?? '').toUpperCase();
        if (code == 'SC') {
          scBoys = (c['boys_count'] as num? ?? 0).toInt();
          scGirls = (c['girls_count'] as num? ?? 0).toInt();
        } else if (code == 'OEBC' || code == 'OBC') {
          oebcBoys = (c['boys_count'] as num? ?? 0).toInt();
          oebcGirls = (c['girls_count'] as num? ?? 0).toInt();
        }
      }

      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = TextCellValue(r['udise_code'] as String);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = TextCellValue(r['school_name'] as String);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = TextCellValue(r['class_name'] as String);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value = IntCellValue(boys);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value = IntCellValue(girls);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value = IntCellValue(total);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIndex)).value = IntCellValue(scBoys);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIndex)).value = IntCellValue(scGirls);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIndex)).value = IntCellValue(oebcBoys);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rowIndex)).value = IntCellValue(oebcGirls);
      rowIndex++;
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_Student_Census_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Exports Actual Inventory Stock Ledger to Excel with CARRIED_FORWARD badges
  Future<String> exportActualStockLedgerExcel({
    required int academicYearId,
    required String academicYearName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Stock_Ledger';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    // Title Row
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).value =
        TextCellValue('DIRECTORATE OF SCHOOL EDUCATION - ACTUAL STOCK LEDGER');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
        TextCellValue('Academic Session: $academicYearName');

    // Headers
    final headers = [
      'Material Type',
      'Item Code',
      'Item Name',
      'Stock Source',
      'Opening Stock',
      'Received Qty',
      'Distributed Qty',
      'Closing Physical Stock',
      'Shortage',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 3)).value =
          TextCellValue(headers[i]);
    }

    final stockItems = await _stockService.calculateActualStockSummary(academicYearId);
    int rowIndex = 4;

    for (var item in stockItems) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value =
          TextCellValue(item.materialType);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value =
          TextCellValue(item.code);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value =
          TextCellValue(item.name);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value =
          TextCellValue(item.stockSource);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value =
          IntCellValue(item.openingStock);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value =
          IntCellValue(item.receivedQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIndex)).value =
          IntCellValue(item.distributedQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIndex)).value =
          IntCellValue(item.closingStock);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIndex)).value =
          IntCellValue(item.shortage);
      rowIndex++;
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }
    final file = File(p.join(outDir.path, 'Actual_Stock_Ledger_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) {
      await file.writeAsBytes(bytes);
    }
    return file.path;
  }

  /// Exports Estimation vs Actual Comparison Sheet to Excel
  Future<String> exportComparisonExcel({
    required int academicYearId,
    required String academicYearName,
    String? schoolFilter,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Estimation_vs_Actual';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).value =
        TextCellValue('DSE PROCUREMENT: ESTIMATION VS ACTUAL VARIANCE MATRIX');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
        TextCellValue('Academic Session: $academicYearName ${schoolFilter != null ? "• School: $schoolFilter" : ""} ${classFilter != null ? "• Class: $classFilter" : ""}');

    final headers = [
      'Category',
      'Field / Metric Name',
      'Estimated Value (Plan)',
      'Actual Value (Final)',
      'Variance Delta (Act - Est)',
      'Variance %',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 3)).value =
          TextCellValue(headers[i]);
    }

    final compData = await _comparisonService.getComparisonData(
      academicYearId,
      academicYearName,
      schoolFilter: schoolFilter,
      classFilter: classFilter,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
    );
    int rowIndex = 4;

    for (var r in compData.rows) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value =
          TextCellValue(r.category);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value =
          TextCellValue(r.fieldName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value =
          TextCellValue('${r.estimatedValue} ${r.unit}');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value =
          TextCellValue('${r.actualValue} ${r.unit}');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value =
          TextCellValue('${r.variance} ${r.unit}');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value =
          TextCellValue('${r.variancePercentage.toStringAsFixed(1)}%');
      rowIndex++;
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }
    final file = File(p.join(outDir.path, 'Estimation_vs_Actual_Variance_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) {
      await file.writeAsBytes(bytes);
    }
    return file.path;
  }

  /// Exports Actual Textbook Distribution Matrix to Excel
  Future<String> exportActualTextbookDistributions({
    required int academicYearId,
    required String academicYearName,
    String? syllabus,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Textbooks';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    final headers = [
      'School Name',
      'Textbook Title',
      'Syllabus',
      'Actual Rate (₹)',
      'SC Beneficiaries',
      'OEBC Beneficiaries',
      'Target Qty',
      'Received Qty',
      'Distributed Qty',
      'Closing Physical Stock',
      'Total Spend (₹)',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value =
          TextCellValue(headers[i]);
    }

    final dists = await _actTbRepo.getActualDistributions(
      academicYearId: academicYearId,
      syllabus: syllabus,
    );

    int rowIndex = 1;
    for (var d in dists) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = TextCellValue(d.schoolName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = TextCellValue(d.textbookName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = TextCellValue(d.syllabus);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value = DoubleCellValue(d.effectiveRate);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value = IntCellValue(d.scBeneficiaries);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value = IntCellValue(d.oebcBeneficiaries);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIndex)).value = IntCellValue(d.targetQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIndex)).value = IntCellValue(d.receivedQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIndex)).value = IntCellValue(d.distributedQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rowIndex)).value = IntCellValue(d.closingStock);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: rowIndex)).value = DoubleCellValue(d.totalActualExpenditure);
      rowIndex++;
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_${syllabus ?? "Textbook"}_Distribution_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Exports Actual Uniform Distribution Matrix to Excel
  Future<String> exportActualUniformDistributions({
    required int academicYearId,
    required String academicYearName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Uniforms';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    final headers = [
      'School Name',
      'Uniform Item Code',
      'Uniform Item Name',
      'Target Sets',
      'Old Stock',
      'Received Sets',
      'Distributed Sets',
      'Cloth Cost (₹)',
      'Tailoring Cost (₹)',
      'Closing Physical Stock',
      'Total Spend (₹)',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value = TextCellValue(headers[i]);
    }

    final dists = await _actUniformRepo.getActualDistributions(academicYearId: academicYearId);
    int rowIndex = 1;
    for (var d in dists) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = TextCellValue(d.schoolName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = TextCellValue(d.itemCode);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = TextCellValue(d.itemName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value = IntCellValue(d.targetQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value = IntCellValue(d.oldStock);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value = IntCellValue(d.receivedQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIndex)).value = IntCellValue(d.distributedQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIndex)).value = DoubleCellValue(d.actualClothCost);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIndex)).value = DoubleCellValue(d.actualStitchingCost);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rowIndex)).value = IntCellValue(d.closingStock);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: rowIndex)).value = DoubleCellValue(d.totalActualExpenditure);
      rowIndex++;
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_Uniform_Distribution_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Exports Actual Notebook Distribution Matrix to Excel
  Future<String> exportActualNotebookDistributions({
    required int academicYearId,
    required String academicYearName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Notebooks';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    final headers = [
      'School Name',
      'Notebook Code',
      'Notebook Title',
      'Notebook Type',
      'Actual Rate (₹)',
      'SC Beneficiaries',
      'OEBC Beneficiaries',
      'Target Qty',
      'Received Qty',
      'Distributed Qty',
      'Closing Physical Stock',
      'Total Spend (₹)',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value = TextCellValue(headers[i]);
    }

    final dists = await _actNotebookRepo.getActualDistributions(academicYearId: academicYearId);
    int rowIndex = 1;
    for (var d in dists) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = TextCellValue(d.schoolName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = TextCellValue(d.notebookCode);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = TextCellValue(d.notebookName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value = TextCellValue(d.notebookType);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value = DoubleCellValue(d.effectiveRate);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value = IntCellValue(d.scBeneficiaries);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIndex)).value = IntCellValue(d.oebcBeneficiaries);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIndex)).value = IntCellValue(d.targetQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIndex)).value = IntCellValue(d.receivedQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rowIndex)).value = IntCellValue(d.distributedQuantity);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: rowIndex)).value = IntCellValue(d.closingStock);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: rowIndex)).value = DoubleCellValue(d.totalActualExpenditure);
      rowIndex++;
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_Notebook_Distribution_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Generates demo template for Actual Budget Sanctions
  Future<String> generateActualBudgetTemplate() async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Budget_Template';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    final headers = [
      'ACADEMIC_SESSION',
      'CLOTH_BUDGET (₹)',
      'STITCHING_BUDGET (₹)',
      'NCERT_BOOKS_BUDGET (₹)',
      'SAMACHEER_BOOKS_BUDGET (₹)',
      'NCERT_NOTEBOOKS_BUDGET (₹)',
      'SAMACHEER_NOTEBOOKS_BUDGET (₹)',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value = TextCellValue(headers[i]);
    }

    final db = await DatabaseHelper.instance.database;
    final ayList = await db.query('academic_years', orderBy: 'id DESC');

    if (ayList.isNotEmpty) {
      for (var ay in ayList) {
        sheet.appendRow([
          TextCellValue(ay['name'] as String),
          DoubleCellValue(15000000.0),
          DoubleCellValue(5000000.0),
          DoubleCellValue(8000000.0),
          DoubleCellValue(12000000.0),
          DoubleCellValue(3000000.0),
          DoubleCellValue(4000000.0),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('2026-2027'),
        DoubleCellValue(15000000.0),
        DoubleCellValue(5000000.0),
        DoubleCellValue(8000000.0),
        DoubleCellValue(12000000.0),
        DoubleCellValue(3000000.0),
        DoubleCellValue(4000000.0),
      ]);
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Templates'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_Budget_Sanctions_Template.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Exports Actual Budget vs Expenditure to Excel
  Future<String> exportActualBudgetExcel({
    required int academicYearId,
    required String academicYearName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Budget_Report';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    final headers = [
      'Scheme / Module Head',
      'Sanctioned Budget (₹)',
      'Actual Verified Spend (₹)',
      'Remaining / (Overrun) (₹)',
      'Utilization %',
      'Status',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value = TextCellValue(headers[i]);
    }

    final db = await DatabaseHelper.instance.database;
    final bRes = await db.query(
      'actual_budget_allocations',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );

    double clothB = 0, stitchB = 0, ncertB = 0, samB = 0, ncertNB = 0, samNB = 0;
    if (bRes.isNotEmpty) {
      final b = bRes.first;
      clothB = (b['cloth_budget'] as num? ?? 0.0).toDouble();
      stitchB = (b['stitching_budget'] as num? ?? 0.0).toDouble();
      ncertB = (b['ncert_books'] as num? ?? 0.0).toDouble();
      samB = (b['samacheer_books'] as num? ?? 0.0).toDouble();
      ncertNB = (b['ncert_notes'] as num? ?? 0.0).toDouble();
      samNB = (b['samacheer_notes'] as num? ?? 0.0).toDouble();
    }

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_Budget_Report_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }
}
