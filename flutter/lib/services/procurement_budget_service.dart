import 'dart:convert';
import 'dart:math' as math;
import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import '../database/database_helper.dart';
import '../models/procurement_budget_model.dart';
import '../repositories/procurement_budget_repository.dart';
import 'sanction_report_service.dart';

class ProcurementBudgetService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ProcurementBudgetRepository _procurementRepo = ProcurementBudgetRepository();
  final SanctionReportService _sanctionService = SanctionReportService();

  static const List<String> regions = ['PDY', 'KKL', 'MAHE', 'YANAM'];

  String normalizeRegion(String? r) {
    if (r == null) return 'PDY';
    final s = r.toUpperCase().trim();
    if (s.contains('KARAI') || s.contains('KKL') || s == 'PY004') return 'KKL';
    if (s.contains('MAHE') || s == 'PY002') return 'MAHE';
    if (s.contains('YANAM') || s == 'PY003') return 'YANAM';
    if (s.contains('POND') || s.contains('PUDU') || s == 'PDY' || s == 'PY001') return 'PDY';
    return 'PDY';
  }

  Future<String> _getAcademicYearName(dynamic db, int academicYearId) async {
    try {
      final res = await db.query(
        'academic_years',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [academicYearId],
        limit: 1,
      );
      if (res.isNotEmpty && res.first['name'] != null) {
        return (res.first['name'] as String).trim();
      }
    } catch (_) {}
    return '2025-2026';
  }

  /// Compute raw un-overridden baseline system costs from student census, indents, and rates
  Future<Map<String, SchemeRegionalData>> computeBaselineSystemCosts(
    int academicYearId, {
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';
    final casteStudentTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final casteStudentFk = isActual ? 'actual_student_count_id' : 'student_count_id';
    final tbDistTable = isActual ? 'actual_textbook_distributions' : 'textbook_distributions';
    final nbDistTable = isActual ? 'actual_notebook_distributions' : 'notebook_distributions';

    final Map<String, Map<String, double>> ncertCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> samacheerCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> shoeCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> bagCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> uniformClothCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> stitchingCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> notebookCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> cursiveCosts = {'OEBC': {}, 'SC': {}};
    final Map<String, Map<String, double>> fundProvided = {'OEBC': {}, 'SC': {}};

    for (var r in regions) {
      ncertCosts['OEBC']![r] = 0.0;
      ncertCosts['SC']![r] = 0.0;
      samacheerCosts['OEBC']![r] = 0.0;
      samacheerCosts['SC']![r] = 0.0;
      shoeCosts['OEBC']![r] = 0.0;
      shoeCosts['SC']![r] = 0.0;
      bagCosts['OEBC']![r] = 0.0;
      bagCosts['SC']![r] = 0.0;
      uniformClothCosts['OEBC']![r] = 0.0;
      uniformClothCosts['SC']![r] = 0.0;
      stitchingCosts['OEBC']![r] = 0.0;
      stitchingCosts['SC']![r] = 0.0;
      notebookCosts['OEBC']![r] = 0.0;
      notebookCosts['SC']![r] = 0.0;
      cursiveCosts['OEBC']![r] = 0.0;
      cursiveCosts['SC']![r] = 0.0;
      fundProvided['OEBC']![r] = 0.0;
      fundProvided['SC']![r] = 0.0;
    }

    // Common Student Census Query Helper
    List<Map<String, dynamic>> censusRows = [];
    try {
      censusRows = await db.rawQuery('''
        SELECT sc.class_level_id,
               COALESCE(cc.code, 'OEBC') as caste_code,
               r.name as region_name, r.code as region_code,
               cl.display_order,
               SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys_count,
               SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls_count
        FROM $studentTable sc
        JOIN schools s ON sc.school_id = s.id
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        LEFT JOIN $casteStudentTable csc ON csc.$casteStudentFk = sc.id
        LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
        LEFT JOIN class_levels cl ON sc.class_level_id = cl.id
        WHERE sc.academic_year_id = ?
        GROUP BY sc.class_level_id, cc.code, r.name, r.code, cl.display_order
      ''', [academicYearId]);
    } catch (_) {}

    // --- A. NCERT & SAMACHEER TEXTBOOKS ---
    bool hasTbDists = false;
    try {
      final tbRows = await db.rawQuery('''
        SELECT td.sc_beneficiaries, td.oebc_beneficiaries, td.old_stock,
               tb.syllabus, tb.rate, r.name as region_name, r.code as region_code
        FROM $tbDistTable td
        JOIN textbooks tb ON td.textbook_id = tb.id
        JOIN schools s ON td.school_id = s.id
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        WHERE td.academic_year_id = ?
      ''', [academicYearId]);

      if (tbRows.isNotEmpty) {
        for (var row in tbRows) {
          final reg = normalizeRegion(row['region_code']?.toString() ?? row['region_name']?.toString());
          final syllabus = (row['syllabus']?.toString() ?? '').trim().toLowerCase();
          final sc = (row['sc_beneficiaries'] as num? ?? 0).toInt();
          final oebc = (row['oebc_beneficiaries'] as num? ?? 0).toInt();
          final rate = (row['rate'] as num? ?? 0.0).toDouble();

          if (sc > 0 || oebc > 0) hasTbDists = true;

          if (syllabus.contains('ncert')) {
            ncertCosts['OEBC']![reg] = (ncertCosts['OEBC']![reg] ?? 0.0) + (oebc * rate);
            ncertCosts['SC']![reg] = (ncertCosts['SC']![reg] ?? 0.0) + (sc * rate);
          } else {
            samacheerCosts['OEBC']![reg] = (samacheerCosts['OEBC']![reg] ?? 0.0) + (oebc * rate);
            samacheerCosts['SC']![reg] = (samacheerCosts['SC']![reg] ?? 0.0) + (sc * rate);
          }
        }
      }
    } catch (_) {}

    // Fallback: If distribution logs are not yet entered, calculate from student census using DB rates
    if (!hasTbDists && censusRows.isNotEmpty) {
      try {
        final tbRates = await db.rawQuery('SELECT syllabus, AVG(rate) as avg_rate FROM textbooks GROUP BY syllabus');
        double ncertAvgRate = 85.0;
        double samacheerAvgRate = 65.0;
        for (var r in tbRates) {
          final syl = (r['syllabus']?.toString() ?? '').toLowerCase();
          final avg = (r['avg_rate'] as num?)?.toDouble() ?? 0.0;
          if (syl.contains('ncert') && avg > 0) ncertAvgRate = avg;
          if (syl.contains('samacheer') && avg > 0) samacheerAvgRate = avg;
        }

        for (var row in censusRows) {
          final reg = normalizeRegion(row['region_code']?.toString() ?? row['region_name']?.toString());
          final caste = (row['caste_code']?.toString().toUpperCase() == 'SC') ? 'SC' : 'OEBC';
          final boys = (row['boys_count'] as num? ?? 0).toInt();
          final girls = (row['girls_count'] as num? ?? 0).toInt();
          final totalCount = boys + girls;
          if (totalCount <= 0) continue;

          // NCERT in Mahe & Yanam and higher secondary; Samacheer in PDY & KKL
          if (reg == 'MAHE' || reg == 'YANAM') {
            final ncertBookCost = totalCount * 6 * ncertAvgRate;
            ncertCosts[caste]![reg] = (ncertCosts[caste]![reg] ?? 0.0) + ncertBookCost;
          } else {
            final samacheerBookCost = totalCount * 6 * samacheerAvgRate;
            samacheerCosts[caste]![reg] = (samacheerCosts[caste]![reg] ?? 0.0) + samacheerBookCost;
            final ncertRefCost = totalCount * 2 * ncertAvgRate;
            ncertCosts[caste]![reg] = (ncertCosts[caste]![reg] ?? 0.0) + ncertRefCost;
          }
        }
      } catch (_) {}
    }

    // --- B. UNIFORM CLOTH (From Sanction Report Engine) ---
    try {
      final sanctionRes = await _sanctionService.generateOfficialUniformSanctionReport(
        academicYearId,
        isActual: isActual,
      );

      for (var r in regions) {
        final scStmt1Row = sanctionRes.statement1.totalRow;
        final scStmt2Row = sanctionRes.statement2.totalRow;
        final oebcStmt1Row = sanctionRes.oebcStatement1.totalRow;
        final oebcStmt2Row = sanctionRes.oebcStatement2.totalRow;

        double scCloth = 0.0;
        double oebcCloth = 0.0;

        if (r == 'PDY') {
          scCloth = scStmt1Row.puducherryCost + scStmt2Row.puducherryCost;
          oebcCloth = oebcStmt1Row.puducherryCost + oebcStmt2Row.puducherryCost;
        } else if (r == 'KKL') {
          scCloth = scStmt1Row.karaikalCost + scStmt2Row.karaikalCost;
          oebcCloth = oebcStmt1Row.karaikalCost + oebcStmt2Row.karaikalCost;
        } else if (r == 'MAHE') {
          scCloth = scStmt1Row.maheCost + scStmt2Row.maheCost;
          oebcCloth = oebcStmt1Row.maheCost + oebcStmt2Row.maheCost;
        } else if (r == 'YANAM') {
          scCloth = scStmt1Row.yanamCost + scStmt2Row.yanamCost;
          oebcCloth = oebcStmt1Row.yanamCost + oebcStmt2Row.yanamCost;
        }

        uniformClothCosts['SC']![r] = scCloth;
        uniformClothCosts['OEBC']![r] = oebcCloth;
      }
    } catch (_) {}

    // --- C. STITCHING CHARGES, SHOES & BAGS (From Student Counts & Rates) ---
    try {
      final tailoringRows = await db.query('tailoring_costs');
      final Map<int, double> tailoringRateByClass = {};
      for (var tr in tailoringRows) {
        final cid = tr['class_level_id'] as int?;
        final rate = (tr['rate_per_set'] as num? ?? 0.0).toDouble();
        if (cid != null) tailoringRateByClass[cid] = rate;
      }

      double shoeUnitRate = 180.0;
      double bagUnitRate = 450.0;
      try {
        final shoeItem = await db.query(
          'uniform_items',
          where: 'LOWER(item_type) = ? OR LOWER(name) LIKE ?',
          whereArgs: ['shoe', '%shoe%'],
          limit: 1,
        );
        if (shoeItem.isNotEmpty) {
          shoeUnitRate = (shoeItem.first['default_rate'] as num? ?? 180.0).toDouble();
        }
      } catch (_) {}

      try {
        final bagItem = await db.query(
          'uniform_items',
          where: 'LOWER(item_type) = ? OR LOWER(name) LIKE ?',
          whereArgs: ['bag', '%bag%'],
          limit: 1,
        );
        if (bagItem.isNotEmpty) {
          bagUnitRate = (bagItem.first['default_rate'] as num? ?? 450.0).toDouble();
        }
      } catch (_) {}

      for (var row in censusRows) {
        final reg = normalizeRegion(row['region_code']?.toString() ?? row['region_name']?.toString());
        final caste = (row['caste_code']?.toString().toUpperCase() == 'SC') ? 'SC' : 'OEBC';
        final cid = row['class_level_id'] as int? ?? 1;
        final dOrder = row['display_order'] as int? ?? 1;
        final boys = (row['boys_count'] as num? ?? 0).toInt();
        final girls = (row['girls_count'] as num? ?? 0).toInt();
        final totalCount = boys + girls;

        final tRate = tailoringRateByClass[cid] ?? (tailoringRateByClass.isNotEmpty ? tailoringRateByClass.values.first : 50.0);
        final stitchCost = totalCount * 2 * tRate;
        stitchingCosts[caste]![reg] = (stitchingCosts[caste]![reg] ?? 0.0) + stitchCost;

        if (dOrder >= 3 && dOrder <= 10) {
          final sCost = totalCount * shoeUnitRate;
          shoeCosts[caste]![reg] = (shoeCosts[caste]![reg] ?? 0.0) + sCost;

          final bCost = totalCount * bagUnitRate;
          bagCosts[caste]![reg] = (bagCosts[caste]![reg] ?? 0.0) + bCost;
        }
      }
    } catch (_) {}

    // --- D. NOTEBOOKS (From Notebook Distributions / Calculation) ---
    bool hasNbDists = false;
    try {
      final nbRows = await db.rawQuery('''
        SELECT nd.sc_beneficiaries, nd.oebc_beneficiaries,
               ni.rate, r.name as region_name, r.code as region_code
        FROM $nbDistTable nd
        JOIN notebook_items ni ON nd.notebook_item_id = ni.id
        JOIN schools s ON nd.school_id = s.id
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        WHERE nd.academic_year_id = ?
      ''', [academicYearId]);

      if (nbRows.isNotEmpty) {
        for (var row in nbRows) {
          final reg = normalizeRegion(row['region_code']?.toString() ?? row['region_name']?.toString());
          final sc = (row['sc_beneficiaries'] as num? ?? 0).toInt();
          final oebc = (row['oebc_beneficiaries'] as num? ?? 0).toInt();
          final rate = (row['rate'] as num? ?? 0.0).toDouble();

          if (sc > 0 || oebc > 0) hasNbDists = true;

          notebookCosts['OEBC']![reg] = (notebookCosts['OEBC']![reg] ?? 0.0) + (oebc * rate);
          notebookCosts['SC']![reg] = (notebookCosts['SC']![reg] ?? 0.0) + (sc * rate);
        }
      }
    } catch (_) {}

    if (!hasNbDists && censusRows.isNotEmpty) {
      try {
        final nbItems = await db.query('notebook_items');
        double avgNbRate = 25.0;
        if (nbItems.isNotEmpty) {
          double totalR = 0.0;
          int count = 0;
          for (var item in nbItems) {
            final r = (item['rate'] as num?)?.toDouble() ?? 0.0;
            if (r > 0) {
              totalR += r;
              count++;
            }
          }
          if (count > 0) avgNbRate = totalR / count;
        }

        for (var row in censusRows) {
          final reg = normalizeRegion(row['region_code']?.toString() ?? row['region_name']?.toString());
          final caste = (row['caste_code']?.toString().toUpperCase() == 'SC') ? 'SC' : 'OEBC';
          final dOrder = row['display_order'] as int? ?? 1;
          final boys = (row['boys_count'] as num? ?? 0).toInt();
          final girls = (row['girls_count'] as num? ?? 0).toInt();
          final totalCount = boys + girls;
          if (totalCount <= 0) continue;

          // Exercise Notebooks (6 books per student)
          final nbCost = totalCount * 6 * avgNbRate;
          notebookCosts[caste]![reg] = (notebookCosts[caste]![reg] ?? 0.0) + nbCost;

          // Cursive Writing Notebooks (2 copybooks per student for Primary: Classes 1 to 5)
          if (dOrder >= 3 && dOrder <= 7) {
            final cursiveCost = totalCount * 2 * avgNbRate;
            cursiveCosts[caste]![reg] = (cursiveCosts[caste]![reg] ?? 0.0) + cursiveCost;
          }
        }
      } catch (_) {}
    }

    // Auto-calculate Fund Provided in Budget as the sum of all 8 product schemes
    for (var r in regions) {
      fundProvided['OEBC']![r] = ncertCosts['OEBC']![r]! +
          samacheerCosts['OEBC']![r]! +
          shoeCosts['OEBC']![r]! +
          bagCosts['OEBC']![r]! +
          uniformClothCosts['OEBC']![r]! +
          stitchingCosts['OEBC']![r]! +
          notebookCosts['OEBC']![r]! +
          cursiveCosts['OEBC']![r]!;

      fundProvided['SC']![r] = ncertCosts['SC']![r]! +
          samacheerCosts['SC']![r]! +
          shoeCosts['SC']![r]! +
          bagCosts['SC']![r]! +
          uniformClothCosts['SC']![r]! +
          stitchingCosts['SC']![r]! +
          notebookCosts['SC']![r]! +
          cursiveCosts['SC']![r]!;
    }

    return {
      'fund_provided': SchemeRegionalData(
        schemeKey: 'fund_provided',
        schemeTitle: 'FUND PROVIDED IN BUDGET',
        oebcValues: fundProvided['OEBC']!,
        scValues: fundProvided['SC']!,
      ),
      'uniforms': SchemeRegionalData(
        schemeKey: 'uniforms',
        schemeTitle: 'UNIFORM CLOTH MATERIAL',
        oebcValues: uniformClothCosts['OEBC']!,
        scValues: uniformClothCosts['SC']!,
      ),
      'stitching_charges': SchemeRegionalData(
        schemeKey: 'stitching_charges',
        schemeTitle: 'STITCHING CHARGES',
        oebcValues: stitchingCosts['OEBC']!,
        scValues: stitchingCosts['SC']!,
      ),
      'shoes': SchemeRegionalData(
        schemeKey: 'shoes',
        schemeTitle: 'SHOES SCHEME',
        oebcValues: shoeCosts['OEBC']!,
        scValues: shoeCosts['SC']!,
      ),
      'bags': SchemeRegionalData(
        schemeKey: 'bags',
        schemeTitle: 'SCHOOL BAGS SCHEME',
        oebcValues: bagCosts['OEBC']!,
        scValues: bagCosts['SC']!,
      ),
      'samacheer_kalvi': SchemeRegionalData(
        schemeKey: 'samacheer_kalvi',
        schemeTitle: 'SAMACHEER KALVI TEXTBOOKS',
        oebcValues: samacheerCosts['OEBC']!,
        scValues: samacheerCosts['SC']!,
      ),
      'ncert_textbooks': SchemeRegionalData(
        schemeKey: 'ncert_textbooks',
        schemeTitle: 'NCERT TEXTBOOKS',
        oebcValues: ncertCosts['OEBC']!,
        scValues: ncertCosts['SC']!,
      ),
      'exercise_notebook': SchemeRegionalData(
        schemeKey: 'exercise_notebook',
        schemeTitle: 'EXERCISE NOTEBOOKS',
        oebcValues: notebookCosts['OEBC']!,
        scValues: notebookCosts['SC']!,
      ),
      'cursive_notebook': SchemeRegionalData(
        schemeKey: 'cursive_notebook',
        schemeTitle: 'CURSIVE WRITING NOTEBOOKS',
        oebcValues: cursiveCosts['OEBC']!,
        scValues: cursiveCosts['SC']!,
      ),
    };
  }

  /// Calculates the product-wise total requirements and sums them into the recommended Fund Provided
  Future<Map<String, SchemeRegionalData>> computeProductWiseFundProvided(
    int academicYearId, {
    bool isActual = true,
  }) async {
    final baseline = await computeBaselineSystemCosts(academicYearId, isActual: isActual);

    final Map<String, double> oebcTotal = {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0};
    final Map<String, double> scTotal = {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0};

    // 8 products: Uniform Cloth, Stitching, Shoes, Bags, Samacheer, NCERT, Exercise Notebooks, Cursive Notebooks
    final productKeys = [
      'uniforms',
      'stitching_charges',
      'shoes',
      'bags',
      'samacheer_kalvi',
      'ncert_textbooks',
      'exercise_notebook',
      'cursive_notebook',
    ];

    for (var k in productKeys) {
      final s = baseline[k];
      if (s != null) {
        for (var r in regions) {
          oebcTotal[r] = (oebcTotal[r] ?? 0.0) + (s.oebcValues[r] ?? 0.0);
          scTotal[r] = (scTotal[r] ?? 0.0) + (s.scValues[r] ?? 0.0);
        }
      }
    }

    final productFund = SchemeRegionalData(
      schemeKey: 'fund_provided',
      schemeTitle: 'FUND PROVIDED IN BUDGET (AUTO-CALCULATED FROM 7 PRODUCTS)',
      oebcValues: oebcTotal,
      scValues: scTotal,
    );

    return {
      'fund_provided': productFund,
      ...baseline,
    };
  }

  /// Generates a clean Excel Input Template without any Total or Balance columns/rows.
  /// Totals are auto-calculated dynamically upon import and in the budget area.
  Future<List<int>> generateBudgetTemplateExcel(
    int academicYearId, {
    String? academicYearName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'BUDGET INPUT';
    excel.rename('Sheet1', sheetName);
    final Sheet sheet = excel[sheetName];

    // Colors and Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1A365D'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final infoBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      fontSize: 10,
      italic: true,
      horizontalAlign: HorizontalAlign.Left,
    );
    final oebcBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#2B6CB0'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );
    final scBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#7B341E'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );
    final itemHeaderBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1A365D'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );
    final itemLabelStyle = CellStyle(
      bold: true,
      horizontalAlign: HorizontalAlign.Left,
    );
    final fundItemLabelStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#047857'),
      backgroundColorHex: ExcelColor.fromHexString('#ECFDF5'),
      horizontalAlign: HorizontalAlign.Left,
    );
    final numStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
    );

    final ayName = academicYearName ?? '2025-2026';

    // Row 1: Title
    sheet.appendRow([
      TextCellValue('PROCUREMENT BUDGET INPUT TEMPLATE $ayName'),
    ]);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).cellStyle = titleBg;

    // Row 2: Helper Instruction Notice (Explaining no total needed in Excel)
    sheet.appendRow([
      TextCellValue('NOTE: Enter regional values only (PDY, KKL, MAHE, YANAM). All community totals, regional balances, and net budgets are AUTO-CALCULATED upon import.'),
    ]);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).cellStyle = infoBg;

    // Row 3: Community Super-headers (OEBC: cols 1..4, SC: cols 5..8)
    sheet.appendRow([
      TextCellValue(''),
      TextCellValue('OEBC / GENERAL CATEGORY'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('SC CATEGORY'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
    ]);
    for (int col = 1; col <= 4; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2)).cellStyle = oebcBg;
    }
    for (int col = 5; col <= 8; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2)).cellStyle = scBg;
    }

    // Row 4: Sub-columns (ITEM | PDY | KKL | MAHE | YANAM | PDY | KKL | MAHE | YANAM)
    sheet.appendRow([
      TextCellValue('ITEM / SCHEME'),
      TextCellValue('PDY'),
      TextCellValue('KKL'),
      TextCellValue('MAHE'),
      TextCellValue('YANAM'),
      TextCellValue('PDY'),
      TextCellValue('KKL'),
      TextCellValue('MAHE'),
      TextCellValue('YANAM'),
    ]);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 3)).cellStyle = itemHeaderBg;
    for (int col = 1; col <= 4; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 3)).cellStyle = oebcBg;
    }
    for (int col = 5; col <= 8; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 3)).cellStyle = scBg;
    }

    // Existing allocations to prefill
    final existing = await _procurementRepo.getAllocationsForAcademicYear(academicYearId);
    final Map<String, Map<String, ProcurementBudgetAllocation>> allocMap = {'OEBC': {}, 'SC': {}};
    for (var a in existing) {
      final reg = normalizeRegion(a.region);
      final comm = a.community.toUpperCase() == 'SC' ? 'SC' : 'OEBC';
      allocMap[comm]![reg] = a;
    }

    // The 9 editable items
    final templateItems = [
      {'key': 'fund_provided', 'label': 'FUND PROVIDED IN BUDGET'},
      {'key': 'uniforms', 'label': 'UNIFORM CLOTH MATERIAL'},
      {'key': 'stitching_charges', 'label': 'STITCHING CHARGES'},
      {'key': 'shoes', 'label': 'SHOES SCHEME'},
      {'key': 'bags', 'label': 'SCHOOL BAGS'},
      {'key': 'samacheer_kalvi', 'label': 'SAMACHEER KALVI TEXTBOOKS'},
      {'key': 'ncert_textbooks', 'label': 'NCERT TEXTBOOKS'},
      {'key': 'exercise_notebook', 'label': 'EXERCISE NOTEBOOKS'},
      {'key': 'cursive_notebook', 'label': 'CURSIVE WRITING NOTEBOOKS'},
    ];

    double getExistingVal(String key, String comm, String reg) {
      final a = allocMap[comm]?[reg];
      if (a == null) return 0.0;
      switch (key) {
        case 'fund_provided': return a.fundProvided;
        case 'uniforms': return a.uniformClothOverride ?? 0.0;
        case 'stitching_charges': return a.stitchingOverride ?? 0.0;
        case 'shoes': return a.shoeOverride ?? 0.0;
        case 'bags': return a.bagOverride ?? 0.0;
        case 'samacheer_kalvi': return a.samacheerBooksOverride ?? 0.0;
        case 'ncert_textbooks': return a.ncertBooksOverride ?? 0.0;
        case 'exercise_notebook': return a.notebookOverride ?? 0.0;
        case 'cursive_notebook': return a.cursiveNotebookOverride ?? 0.0;
        default: return 0.0;
      }
    }

    int rowIdx = 4;
    for (final it in templateItems) {
      final k = it['key']!;
      final lbl = it['label']!;
      final isFund = k == 'fund_provided';

      sheet.appendRow([
        TextCellValue(lbl),
        DoubleCellValue(getExistingVal(k, 'OEBC', 'PDY')),
        DoubleCellValue(getExistingVal(k, 'OEBC', 'KKL')),
        DoubleCellValue(getExistingVal(k, 'OEBC', 'MAHE')),
        DoubleCellValue(getExistingVal(k, 'OEBC', 'YANAM')),
        DoubleCellValue(getExistingVal(k, 'SC', 'PDY')),
        DoubleCellValue(getExistingVal(k, 'SC', 'KKL')),
        DoubleCellValue(getExistingVal(k, 'SC', 'MAHE')),
        DoubleCellValue(getExistingVal(k, 'SC', 'YANAM')),
      ]);

      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx)).cellStyle =
          isFund ? fundItemLabelStyle : itemLabelStyle;

      for (int c = 1; c <= 8; c++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx)).cellStyle = numStyle;
      }
      rowIdx++;
    }

    final encoded = excel.encode();
    return encoded ?? <int>[];
  }

  /// Helper to calculate cell coordinate: e.g. (3, 1) -> 'B4'
  static String getCellCoord(int rIdx, int cIdx) {
    int c = cIdx;
    String colStr = '';
    while (c >= 0) {
      colStr = String.fromCharCode(65 + (c % 26)) + colStr;
      c = (c ~/ 26) - 1;
    }
    return '$colStr${rIdx + 1}';
  }

  /// Dynamic arithmetic evaluator for formulas e.g. 189755000-35000-140000 or 6525000+40000
  static double evalSimpleMath(String formula) {
    var s = formula.replaceAll('=', '').replaceAll(',', '').replaceAll(' ', '').trim();
    if (s.isEmpty) return 0.0;
    final direct = double.tryParse(s);
    if (direct != null) return direct;

    double total = 0.0;
    String current = '';
    String op = '+';

    void commit() {
      if (current.isNotEmpty) {
        final val = double.tryParse(current) ?? 0.0;
        if (op == '+') total += val;
        if (op == '-') total -= val;
        current = '';
      }
    }

    for (int i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '+' || ch == '-') {
        commit();
        op = ch;
      } else {
        current += ch;
      }
    }
    commit();
    return total;
  }

  /// Parses an uploaded Excel template (including multi-sheet workbooks with 'BUDGET BOOKED' tab)
  /// and updates the budget ceilings and scheme overrides.
  /// All running balances and final net balances are auto-calculated from the needed and provided budget.
  Future<Map<String, dynamic>> importBudgetAllocationsFromExcel(
    List<int> bytes,
    int academicYearId,
  ) async {
    final excel = Excel.decodeBytes(bytes);

    // Helper to safely extract string from any CellValue
    String cellToString(Data? cell) {
      if (cell == null || cell.value == null) return '';
      final v = cell.value;
      if (v is TextCellValue) {
        return v.value.text ?? '';
      }
      return v.toString();
    }

    // Helper to resolve cell numbers, including formulas and cross-sheet references
    double resolveCellValue(Data? cell, Sheet currentSheet, [int depth = 0]) {
      if (cell == null || cell.value == null || depth > 3) return 0.0;
      final v = cell.value;
      if (v is DoubleCellValue) return v.value;
      if (v is IntCellValue) return v.value.toDouble();

      if (v is FormulaCellValue) {
        final f = v.formula.trim();
        final mathVal = evalSimpleMath(f);
        if (mathVal != 0.0) return mathVal;

        String cleanF = f;
        if (cleanF.startsWith('=')) cleanF = cleanF.substring(1).trim();

        final exclamationIdx = cleanF.indexOf('!');
        if (exclamationIdx != -1) {
          var targetSheetName = cleanF.substring(0, exclamationIdx).trim();
          if ((targetSheetName.startsWith("'") && targetSheetName.endsWith("'")) ||
              (targetSheetName.startsWith('"') && targetSheetName.endsWith('"'))) {
            targetSheetName = targetSheetName.substring(1, targetSheetName.length - 1).trim();
          }
          final cellRef = cleanF.substring(exclamationIdx + 1).trim();
          final cellMatch = RegExp(r'^([A-Za-z]+)(\d+)').firstMatch(cellRef);
          if (cellMatch != null) {
            final colLetters = cellMatch.group(1)!.toUpperCase();
            final rowNum = int.tryParse(cellMatch.group(2)!) ?? 0;

            Sheet? targetSheet;
            for (var k in excel.sheets.keys) {
              if (k.toUpperCase().trim() == targetSheetName.toUpperCase().trim()) {
                targetSheet = excel.sheets[k];
                break;
              }
            }

            if (targetSheet != null && rowNum > 0) {
              int targetCol = 0;
              for (int i = 0; i < colLetters.length; i++) {
                targetCol = targetCol * 26 + (colLetters.codeUnitAt(i) - 64);
              }
              targetCol -= 1;
              final targetRow = rowNum - 1;
              if (targetRow < targetSheet.rows.length && targetCol < targetSheet.rows[targetRow].length) {
                return resolveCellValue(targetSheet.rows[targetRow][targetCol], targetSheet, depth + 1);
              }
            }
          }
        } else {
          final sameMatch = RegExp(r'^([A-Za-z]+)(\d+)').firstMatch(cleanF);
          if (sameMatch != null) {
            final colLetters = sameMatch.group(1)!.toUpperCase();
            final rowNum = int.tryParse(sameMatch.group(2)!) ?? 0;
            if (rowNum > 0) {
              int targetCol = 0;
              for (int i = 0; i < colLetters.length; i++) {
                targetCol = targetCol * 26 + (colLetters.codeUnitAt(i) - 64);
              }
              targetCol -= 1;
              final targetRow = rowNum - 1;
              if (targetRow < currentSheet.rows.length && targetCol < currentSheet.rows[targetRow].length) {
                return resolveCellValue(currentSheet.rows[targetRow][targetCol], currentSheet, depth + 1);
              }
            }
          }
        }
      }

      String s = cellToString(cell);
      return evalSimpleMath(s);
    }

    // Dynamically extract pre-calculated XML <v> values from XLSX archive for any formula cell
    final Map<String, double> cachedXmlValues = {};
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final sheetFiles = archive.files.where((f) => f.name.startsWith('xl/worksheets/sheet') && f.name.endsWith('.xml')).toList();

      for (var f in sheetFiles) {
        final xmlStr = utf8.decode(f.content as List<int>, allowMalformed: true);
        final Map<String, double> currentSheetMap = {};
        for (var m in RegExp(r'<c\b[^>]*\br="([A-Za-z]+[0-9]+)"[^>]*>(?:(?!<\/c>).)*?<v>([^<]+)<\/v>', dotAll: true).allMatches(xmlStr)) {
          final coord = m.group(1)!.toUpperCase();
          final val = double.tryParse(m.group(2)!.trim());
          if (val != null) {
            currentSheetMap[coord] = val;
          }
        }
        if ((currentSheetMap.containsKey('B4') || currentSheetMap.containsKey('C4')) &&
            (currentSheetMap.containsKey('B5') || currentSheetMap.containsKey('C5'))) {
          cachedXmlValues.addAll(currentSheetMap);
          break;
        }
      }
    } catch (_) {}

    // 1. Locate the budget sheet across all tabs
    Sheet? sheet;
    for (var entry in excel.sheets.entries) {
      final name = entry.key.toUpperCase().trim();
      if (name.contains('BUDGET') || name.contains('BOOKED') || name.contains('ALLOCATION')) {
        sheet = entry.value;
        break;
      }
    }
    // Fallback: scan sheet rows for 'FUND PROVIDED' or 'OEBC'/'SC'
    if (sheet == null) {
      for (var s in excel.sheets.values) {
        for (var row in s.rows.take(15)) {
          final rowStr = row.map((c) => cellToString(c).toUpperCase()).join(' ');
          if (rowStr.contains('FUND PROVIDED') || (rowStr.contains('OEBC') && rowStr.contains('SC'))) {
            sheet = s;
            break;
          }
        }
        if (sheet != null) break;
      }
    }
    sheet ??= excel.sheets.values.firstOrNull;
    if (sheet == null) {
      return {'success': false, 'error': 'No sheet found in uploaded Excel file'};
    }
    final Sheet budgetSheet = sheet;

    final existing = await _procurementRepo.getAllocationsForAcademicYear(academicYearId);
    final Map<String, Map<String, ProcurementBudgetAllocation>> map = {'OEBC': {}, 'SC': {}};
    for (var a in existing) {
      final reg = normalizeRegion(a.region);
      final comm = a.community.toUpperCase() == 'SC' ? 'SC' : 'OEBC';
      map[comm]![reg] = a;
    }

    for (var comm in ['OEBC', 'SC']) {
      for (var r in regions) {
        map[comm]![r] ??= ProcurementBudgetAllocation(
          academicYearId: academicYearId,
          community: comm,
          region: r,
          fundProvided: 0.0,
          cursiveNotebookOverride: null,
          updatedAt: DateTime.now().toIso8601String(),
        );
      }
    }

    // 2. Detect column indices dynamically
    int oPdyCol = 2, oKklCol = 3, oMaheCol = 4, oYanamCol = 5;
    int sPdyCol = 7, sKklCol = 8, sMaheCol = 9, sYanamCol = 10;
    int itemCol = 1;

    for (int r = 0; r < math.min(10, sheet.rows.length); r++) {
      final row = sheet.rows[r];
      final cellsUpper = row.map((c) => cellToString(c).toUpperCase().trim()).toList();

      final pdyIndices = <int>[];
      final kklIndices = <int>[];
      final maheIndices = <int>[];
      final yanamIndices = <int>[];

      for (int c = 0; c < cellsUpper.length; c++) {
        final val = cellsUpper[c];
        if (val == 'PDY' || val == 'PUDUCHERRY' || val.startsWith('PUDU')) pdyIndices.add(c);
        if (val == 'KKL' || val == 'KARAIKAL' || val.startsWith('KARAI')) kklIndices.add(c);
        if (val == 'MAHE' || val.startsWith('MAH') || val == 'M') maheIndices.add(c);
        if (val == 'YANAM' || val.startsWith('YAN')) yanamIndices.add(c);
        if (val.contains('ITEM') || val.contains('SCHEME') || val.contains('PARTICULAR')) itemCol = c;
      }

      if (pdyIndices.isNotEmpty) {
        oPdyCol = pdyIndices[0];
        oKklCol = kklIndices.isNotEmpty ? kklIndices[0] : oPdyCol + 1;
        oMaheCol = maheIndices.isNotEmpty ? maheIndices[0] : oPdyCol + 2;
        oYanamCol = yanamIndices.isNotEmpty ? yanamIndices[0] : oPdyCol + 3;

        if (pdyIndices.length >= 2) {
          sPdyCol = pdyIndices[1];
          sKklCol = kklIndices.length >= 2 ? kklIndices[1] : sPdyCol + 1;
          sMaheCol = maheIndices.length >= 2 ? maheIndices[1] : sPdyCol + 2;
          sYanamCol = yanamIndices.length >= 2 ? yanamIndices[1] : sPdyCol + 3;
        } else {
          // Detect whether column oPdyCol + 4 is a Total column or the start of SC
          final col4Val = (oPdyCol + 4 < cellsUpper.length) ? cellsUpper[oPdyCol + 4] : '';
          final hasOebcTotal = col4Val.contains('TOTAL') || col4Val.contains('TOT');
          sPdyCol = hasOebcTotal ? oPdyCol + 5 : oPdyCol + 4;
          sKklCol = sPdyCol + 1;
          sMaheCol = sPdyCol + 2;
          sYanamCol = sPdyCol + 3;
        }
        break;
      }
    }

    int processedRows = 0;

    for (int r = 0; r < sheet.rows.length; r++) {
      final row = sheet.rows[r];
      if (row.isEmpty) continue;

      // Extract row text across first few columns
      String rawRowText = '';
      for (int c = 0; c < math.min(row.length, itemCol + 4); c++) {
        rawRowText += ' ${cellToString(row[c])}';
      }
      final cleanText = rawRowText.toLowerCase().replaceAll('_', ' ').replaceAll(RegExp(r'[\s\u00A0\r\n\t]+'), ' ').trim();
      if (cleanText.isEmpty) continue;

      // Skip balance rows and summary rows: these are calculated dynamically
      if (cleanText.startsWith('balance') || cleanText == 'balance' ||
          cleanText.contains('expenditure incurred') || cleanText.contains('expenditure so far') ||
          cleanText.contains('net balance') || cleanText.contains('grand total') ||
          cleanText.startsWith('total') || cleanText == 'total') {
        continue;
      }

      String? schemeKey;
      if (cleanText.contains('fund provided') ||
          cleanText.contains('fund allocation') ||
          cleanText.contains('fund ceiling') ||
          cleanText.contains('sanctioned budget') ||
          (cleanText.contains('fund') && (cleanText.contains('provided') || cleanText.contains('in')))) {
        schemeKey = 'fund_provided';
      } else if (cleanText.contains('ncert')) {
        schemeKey = 'ncert_textbooks';
      } else if (cleanText.contains('samacheer kalvi') || (cleanText.contains('samacheer') && !cleanText.contains('expost'))) {
        schemeKey = 'samacheer_kalvi';
      } else if (cleanText.contains('shoe')) {
        schemeKey = 'shoes';
      } else if (cleanText.contains('bag')) {
        schemeKey = 'bags';
      } else if (cleanText.contains('uniform')) {
        schemeKey = 'uniforms';
      } else if (cleanText.contains('stitching')) {
        schemeKey = 'stitching_charges';
      } else if (cleanText.contains('exercise notebook') || (cleanText.contains('notebook') && !cleanText.contains('cursive'))) {
        schemeKey = 'exercise_notebook';
      } else if (cleanText.contains('cursive')) {
        schemeKey = 'cursive_notebook';
      }

      if (schemeKey == null) continue;

      double parseVal(int rIdx, int cIdx) {
        if (rIdx >= budgetSheet.rows.length) return 0.0;
        final row = budgetSheet.rows[rIdx];
        if (cIdx >= row.length || row[cIdx] == null) return 0.0;

        final coord = getCellCoord(rIdx, cIdx);

        // 1. Check pre-calculated cached value from the worksheet XML
        if (cachedXmlValues.containsKey(coord)) {
          final xmlNum = cachedXmlValues[coord]!;
          if (xmlNum != 0.0) return xmlNum;
        }

        // 2. Resolve via cell.value
        final cell = row[cIdx];
        if (cell != null && cell.value != null) {
          final v = cell.value;
          if (v is DoubleCellValue) return v.value;
          if (v is IntCellValue) return v.value.toDouble();

          if (v is FormulaCellValue) {
            final mathVal = evalSimpleMath(v.formula);
            if (mathVal != 0.0) return mathVal;

            final refVal = resolveCellValue(cell, budgetSheet);
            if (refVal != 0.0) return refVal;
          }

          final s = cellToString(cell);
          final mathVal = evalSimpleMath(s);
          if (mathVal != 0.0) return mathVal;
        }

        if (cachedXmlValues.containsKey(coord)) {
          return cachedXmlValues[coord]!;
        }

        return 0.0;
      }

      final oPdy = parseVal(r, oPdyCol);
      final oKkl = parseVal(r, oKklCol);
      final oMahe = parseVal(r, oMaheCol);
      final oYanam = parseVal(r, oYanamCol);

      final sPdy = parseVal(r, sPdyCol);
      final sKkl = parseVal(r, sKklCol);
      final sMahe = parseVal(r, sMaheCol);
      final sYanam = parseVal(r, sYanamCol);

      void updateAlloc(String comm, String reg, double val) {
        final cur = map[comm]![reg]!;
        map[comm]![reg] = ProcurementBudgetAllocation(
          id: cur.id,
          academicYearId: academicYearId,
          community: comm,
          region: reg,
          fundProvided: schemeKey == 'fund_provided' ? val : cur.fundProvided,
          cursiveNotebookOverride: schemeKey == 'cursive_notebook' ? val : cur.cursiveNotebookOverride,
          ncertBooksOverride: schemeKey == 'ncert_textbooks' ? val : cur.ncertBooksOverride,
          samacheerBooksOverride: schemeKey == 'samacheer_kalvi' ? val : cur.samacheerBooksOverride,
          shoeOverride: schemeKey == 'shoes' ? val : cur.shoeOverride,
          bagOverride: schemeKey == 'bags' ? val : cur.bagOverride,
          uniformClothOverride: schemeKey == 'uniforms' ? val : cur.uniformClothOverride,
          stitchingOverride: schemeKey == 'stitching_charges' ? val : cur.stitchingOverride,
          notebookOverride: schemeKey == 'exercise_notebook' ? val : cur.notebookOverride,
          updatedAt: DateTime.now().toIso8601String(),
        );
      }

      updateAlloc('OEBC', 'PDY', oPdy);
      updateAlloc('OEBC', 'KKL', oKkl);
      updateAlloc('OEBC', 'MAHE', oMahe);
      updateAlloc('OEBC', 'YANAM', oYanam);

      updateAlloc('SC', 'PDY', sPdy);
      updateAlloc('SC', 'KKL', sKkl);
      updateAlloc('SC', 'MAHE', sMahe);
      updateAlloc('SC', 'YANAM', sYanam);

      processedRows++;
    }

    final List<ProcurementBudgetAllocation> toSave = [];
    for (var comm in ['OEBC', 'SC']) {
      for (var r in regions) {
        if (map[comm]?[r] != null) toSave.add(map[comm]![r]!);
      }
    }

    await _procurementRepo.saveAllAllocations(toSave);

    return {
      'success': true,
      'updatedCount': processedRows,
      'message': 'Successfully imported $processedRows budget items. Sequential balances and final net balances have been dynamically calculated.',
    };
  }

  /// Clears manual override records for the academic year so calculations default 100% to live nominal roll data
  Future<void> resetAllOverrides(int academicYearId) async {
    await _procurementRepo.deleteAllocationsForAcademicYear(academicYearId);
  }

  /// Primary calculation engine that builds the complete matrix with sequential balances
  Future<ProcurementBudgetMatrixResult> computeProcurementBudgetMatrix(
    int academicYearId, {
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    final Map<String, Map<String, double>> ncertCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> samacheerCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> shoeCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> bagCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> uniformClothCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> stitchingCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> notebookCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> cursiveCosts = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };
    final Map<String, Map<String, double>> fundProvided = {
      'OEBC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
      'SC': {'PDY': 0.0, 'KKL': 0.0, 'MAHE': 0.0, 'YANAM': 0.0},
    };

    // 2. Fetch saved allocations & manual inputs from DB
    final savedAllocations = await _procurementRepo.getAllocationsForAcademicYear(academicYearId);
    final Map<String, Map<String, ProcurementBudgetAllocation>> allocMap = {
      'OEBC': {},
      'SC': {},
    };
    for (var a in savedAllocations) {
      final reg = normalizeRegion(a.region);
      final comm = a.community.toUpperCase() == 'SC' ? 'SC' : 'OEBC';
      allocMap[comm]![reg] = a;
    }

    // Track override flags per scheme row
    bool ncertOverridden = false;
    bool samacheerOverridden = false;
    bool shoeOverridden = false;
    bool bagOverridden = false;
    bool uniformOverridden = false;
    bool stitchingOverridden = false;
    bool notebookOverridden = false;
    bool cursiveOverridden = false;
    bool fundProvidedOverridden = false;

    for (var r in regions) {
      final oAlloc = allocMap['OEBC']?[r];
      if (oAlloc?.ncertBooksOverride != null && oAlloc!.ncertBooksOverride! > 0.0) {
        ncertCosts['OEBC']![r] = oAlloc.ncertBooksOverride!;
        ncertOverridden = true;
      }
      if (oAlloc?.samacheerBooksOverride != null && oAlloc!.samacheerBooksOverride! > 0.0) {
        samacheerCosts['OEBC']![r] = oAlloc.samacheerBooksOverride!;
        samacheerOverridden = true;
      }
      if (oAlloc?.shoeOverride != null && oAlloc!.shoeOverride! > 0.0) {
        shoeCosts['OEBC']![r] = oAlloc.shoeOverride!;
        shoeOverridden = true;
      }
      if (oAlloc?.bagOverride != null && oAlloc!.bagOverride! > 0.0) {
        bagCosts['OEBC']![r] = oAlloc.bagOverride!;
        bagOverridden = true;
      }
      if (oAlloc?.uniformClothOverride != null && oAlloc!.uniformClothOverride! > 0.0) {
        uniformClothCosts['OEBC']![r] = oAlloc.uniformClothOverride!;
        uniformOverridden = true;
      }
      if (oAlloc?.stitchingOverride != null && oAlloc!.stitchingOverride! > 0.0) {
        stitchingCosts['OEBC']![r] = oAlloc.stitchingOverride!;
        stitchingOverridden = true;
      }
      if (oAlloc?.notebookOverride != null && oAlloc!.notebookOverride! > 0.0) {
        notebookCosts['OEBC']![r] = oAlloc.notebookOverride!;
        notebookOverridden = true;
      }
      if (oAlloc?.cursiveNotebookOverride != null && oAlloc!.cursiveNotebookOverride! > 0.0) {
        cursiveCosts['OEBC']![r] = oAlloc.cursiveNotebookOverride!;
        cursiveOverridden = true;
      }

      final sAlloc = allocMap['SC']?[r];
      if (sAlloc?.ncertBooksOverride != null && sAlloc!.ncertBooksOverride! > 0.0) {
        ncertCosts['SC']![r] = sAlloc.ncertBooksOverride!;
        ncertOverridden = true;
      }
      if (sAlloc?.samacheerBooksOverride != null && sAlloc!.samacheerBooksOverride! > 0.0) {
        samacheerCosts['SC']![r] = sAlloc.samacheerBooksOverride!;
        samacheerOverridden = true;
      }
      if (sAlloc?.shoeOverride != null && sAlloc!.shoeOverride! > 0.0) {
        shoeCosts['SC']![r] = sAlloc.shoeOverride!;
        shoeOverridden = true;
      }
      if (sAlloc?.bagOverride != null && sAlloc!.bagOverride! > 0.0) {
        bagCosts['SC']![r] = sAlloc.bagOverride!;
        bagOverridden = true;
      }
      if (sAlloc?.uniformClothOverride != null && sAlloc!.uniformClothOverride! > 0.0) {
        uniformClothCosts['SC']![r] = sAlloc.uniformClothOverride!;
        uniformOverridden = true;
      }
      if (sAlloc?.stitchingOverride != null && sAlloc!.stitchingOverride! > 0.0) {
        stitchingCosts['SC']![r] = sAlloc.stitchingOverride!;
        stitchingOverridden = true;
      }
      if (sAlloc?.notebookOverride != null && sAlloc!.notebookOverride! > 0.0) {
        notebookCosts['SC']![r] = sAlloc.notebookOverride!;
        notebookOverridden = true;
      }
      if (sAlloc?.cursiveNotebookOverride != null && sAlloc!.cursiveNotebookOverride! > 0.0) {
        cursiveCosts['SC']![r] = sAlloc.cursiveNotebookOverride!;
        cursiveOverridden = true;
      }
    }

    for (var r in regions) {
      final oAlloc = allocMap['OEBC']?[r];
      final sAlloc = allocMap['SC']?[r];

      // Use strictly what the user uploaded or entered; do not auto-derive from product sums
      fundProvided['OEBC']![r] = oAlloc?.fundProvided ?? 0.0;
      fundProvided['SC']![r] = sAlloc?.fundProvided ?? 0.0;
      if (fundProvided['OEBC']![r]! > 0.0 || fundProvided['SC']![r]! > 0.0) {
        fundProvidedOverridden = true;
      }
    }

    // --- E. BUILD SEQUENTIAL MATRIX ROWS AND RUNNING BALANCES ---
    final List<ProcurementMatrixRow> matrixRows = [];

    // Helper to construct a matrix row
    ProcurementMatrixRow createRow({
      required String key,
      required String label,
      required Map<String, double> oebc,
      required Map<String, double> sc,
      bool isBalance = false,
      bool isSummary = false,
      bool isHeader = false,
      bool isManualOverride = false,
    }) {
      double oTotal = 0.0;
      double sTotal = 0.0;
      for (var r in regions) {
        oTotal += oebc[r] ?? 0.0;
        sTotal += sc[r] ?? 0.0;
      }
      return ProcurementMatrixRow(
        key: key,
        label: label,
        isBalanceRow: isBalance,
        isSummaryRow: isSummary,
        isHeaderOrFundRow: isHeader,
        isManualOverride: isManualOverride,
        oebcValues: Map<String, double>.from(oebc),
        oebcTotal: oTotal,
        scValues: Map<String, double>.from(sc),
        scTotal: sTotal,
        grandTotal: oTotal + sTotal,
      );
    }

    // Initialize running balances per cell
    final Map<String, double> runningBalOebc = {};
    final Map<String, double> runningBalSc = {};
    for (var r in regions) {
      runningBalOebc[r] = fundProvided['OEBC']![r]!;
      runningBalSc[r] = fundProvided['SC']![r]!;
    }

    // 1. FUND PROVIDED IN BUDGET
    final row1 = createRow(
      key: 'fund_provided',
      label: 'FUND PROVIDED IN BUDGET',
      oebc: fundProvided['OEBC']!,
      sc: fundProvided['SC']!,
      isHeader: true,
      isManualOverride: fundProvidedOverridden,
    );
    matrixRows.add(row1);

    // 2. NCERT TEXTBOOKS
    final rowNcert = createRow(
      key: 'ncert_textbooks',
      label: 'NCERT TEXTBOOKS',
      oebc: ncertCosts['OEBC']!,
      sc: ncertCosts['SC']!,
      isManualOverride: ncertOverridden,
    );
    matrixRows.add(rowNcert);

    // 3. BALANCE (After NCERT Textbooks)
    for (var r in regions) {
      runningBalOebc[r] = runningBalOebc[r]! - ncertCosts['OEBC']![r]!;
      runningBalSc[r] = runningBalSc[r]! - ncertCosts['SC']![r]!;
    }
    final balNcert = createRow(
      key: 'balance_ncert',
      label: 'BALANCE',
      oebc: runningBalOebc,
      sc: runningBalSc,
      isBalance: true,
    );
    matrixRows.add(balNcert);

    // 4. SAMACHEER KALVI TEXTBOOKS
    final rowSam = createRow(
      key: 'samacheer_kalvi',
      label: 'SAMACHEER KALVI TEXTBOOKS',
      oebc: samacheerCosts['OEBC']!,
      sc: samacheerCosts['SC']!,
      isManualOverride: samacheerOverridden,
    );
    matrixRows.add(rowSam);

    // 5. BALANCE (After Samacheer Kalvi)
    for (var r in regions) {
      runningBalOebc[r] = runningBalOebc[r]! - samacheerCosts['OEBC']![r]!;
      runningBalSc[r] = runningBalSc[r]! - samacheerCosts['SC']![r]!;
    }
    final balSam = createRow(
      key: 'balance_samacheer',
      label: 'BALANCE',
      oebc: runningBalOebc,
      sc: runningBalSc,
      isBalance: true,
    );
    matrixRows.add(balSam);

    // 6. SHOES SCHEME
    final rowShoes = createRow(
      key: 'shoes',
      label: 'SHOES SCHEME',
      oebc: shoeCosts['OEBC']!,
      sc: shoeCosts['SC']!,
      isManualOverride: shoeOverridden,
    );
    matrixRows.add(rowShoes);

    // 7. BALANCE (After Shoes)
    for (var r in regions) {
      runningBalOebc[r] = runningBalOebc[r]! - shoeCosts['OEBC']![r]!;
      runningBalSc[r] = runningBalSc[r]! - shoeCosts['SC']![r]!;
    }
    final balShoes = createRow(
      key: 'balance_shoes',
      label: 'BALANCE',
      oebc: runningBalOebc,
      sc: runningBalSc,
      isBalance: true,
    );
    matrixRows.add(balShoes);

    // 8. UNIFORM CLOTH MATERIAL
    final rowUniforms = createRow(
      key: 'uniforms',
      label: 'UNIFORM CLOTH MATERIAL',
      oebc: uniformClothCosts['OEBC']!,
      sc: uniformClothCosts['SC']!,
      isManualOverride: uniformOverridden,
    );
    matrixRows.add(rowUniforms);

    // 9. STITCHING CHARGES
    final rowStitching = createRow(
      key: 'stitching_charges',
      label: 'STITCHING CHARGES',
      oebc: stitchingCosts['OEBC']!,
      sc: stitchingCosts['SC']!,
      isManualOverride: stitchingOverridden,
    );
    matrixRows.add(rowStitching);

    // 10. BALANCE (After Uniform Cloth & Stitching Charges)
    for (var r in regions) {
      runningBalOebc[r] = runningBalOebc[r]! - uniformClothCosts['OEBC']![r]! - stitchingCosts['OEBC']![r]!;
      runningBalSc[r] = runningBalSc[r]! - uniformClothCosts['SC']![r]! - stitchingCosts['SC']![r]!;
    }
    final balUniforms = createRow(
      key: 'balance_stitching',
      label: 'BALANCE',
      oebc: runningBalOebc,
      sc: runningBalSc,
      isBalance: true,
    );
    matrixRows.add(balUniforms);

    // 11. EXERCISE NOTEBOOKS
    final rowExercise = createRow(
      key: 'exercise_notebook',
      label: 'EXERCISE NOTEBOOKS',
      oebc: notebookCosts['OEBC']!,
      sc: notebookCosts['SC']!,
      isManualOverride: notebookOverridden,
    );
    matrixRows.add(rowExercise);

    // 12. BALANCE (After Exercise Notebooks)
    for (var r in regions) {
      runningBalOebc[r] = runningBalOebc[r]! - notebookCosts['OEBC']![r]!;
      runningBalSc[r] = runningBalSc[r]! - notebookCosts['SC']![r]!;
    }
    final balExercise = createRow(
      key: 'balance_exercise_nb',
      label: 'BALANCE',
      oebc: runningBalOebc,
      sc: runningBalSc,
      isBalance: true,
    );
    matrixRows.add(balExercise);

    // 13. SCHOOL BAGS SCHEME
    final rowBags = createRow(
      key: 'bags',
      label: 'SCHOOL BAGS SCHEME',
      oebc: bagCosts['OEBC']!,
      sc: bagCosts['SC']!,
      isManualOverride: bagOverridden,
    );
    matrixRows.add(rowBags);

    // 14. BALANCE (After Bags)
    for (var r in regions) {
      runningBalOebc[r] = runningBalOebc[r]! - (bagCosts['OEBC']?[r] ?? 0.0);
      runningBalSc[r] = runningBalSc[r]! - (bagCosts['SC']?[r] ?? 0.0);
    }
    final balBags = createRow(
      key: 'balance_bags',
      label: 'BALANCE',
      oebc: runningBalOebc,
      sc: runningBalSc,
      isBalance: true,
    );
    matrixRows.add(balBags);

    // 15. CURSIVE WRITING NOTEBOOKS
    final rowCursive = createRow(
      key: 'cursive_notebook',
      label: 'CURSIVE WRITING NOTEBOOKS',
      oebc: cursiveCosts['OEBC']!,
      sc: cursiveCosts['SC']!,
      isManualOverride: cursiveOverridden,
    );
    matrixRows.add(rowCursive);

    // 16. BALANCE (After Cursive Writing Notebooks)
    for (var r in regions) {
      runningBalOebc[r] = runningBalOebc[r]! - cursiveCosts['OEBC']![r]!;
      runningBalSc[r] = runningBalSc[r]! - cursiveCosts['SC']![r]!;
    }
    final balCursive = createRow(
      key: 'balance_cursive_nb',
      label: 'BALANCE',
      oebc: runningBalOebc,
      sc: runningBalSc,
      isBalance: true,
    );
    matrixRows.add(balCursive);

    // Total Expenditure Incurred So Far Calculation
    final Map<String, double> expSoFarOebc = {};
    final Map<String, double> expSoFarSc = {};
    for (var r in regions) {
      expSoFarOebc[r] = uniformClothCosts['OEBC']![r]! +
          stitchingCosts['OEBC']![r]! +
          shoeCosts['OEBC']![r]! +
          (bagCosts['OEBC']?[r] ?? 0.0) +
          samacheerCosts['OEBC']![r]! +
          ncertCosts['OEBC']![r]! +
          notebookCosts['OEBC']![r]! +
          cursiveCosts['OEBC']![r]!;

      expSoFarSc[r] = uniformClothCosts['SC']![r]! +
          stitchingCosts['SC']![r]! +
          shoeCosts['SC']![r]! +
          (bagCosts['SC']?[r] ?? 0.0) +
          samacheerCosts['SC']![r]! +
          ncertCosts['SC']![r]! +
          notebookCosts['SC']![r]! +
          cursiveCosts['SC']![r]!;
    }

    // 16. EXPENDITURE INCURRED SO FAR
    final row16 = createRow(
      key: 'expenditure_so_far',
      label: 'EXPENDITURE INCURRED SO FAR',
      oebc: expSoFarOebc,
      sc: expSoFarSc,
      isSummary: true,
    );
    matrixRows.add(row16);

    // Final Net Balance (Fund - Exp so far)
    final Map<String, double> finalBalOebc = {};
    final Map<String, double> finalBalSc = {};
    for (var r in regions) {
      finalBalOebc[r] = fundProvided['OEBC']![r]! - expSoFarOebc[r]!;
      finalBalSc[r] = fundProvided['SC']![r]! - expSoFarSc[r]!;
    }

    // 17. FINAL BALANCE
    final row17 = createRow(
      key: 'final_balance',
      label: 'BALANCE',
      oebc: finalBalOebc,
      sc: finalBalSc,
      isSummary: true,
      isBalance: true,
    );
    matrixRows.add(row17);

    // Calculate Summary Metrics
    final totalFund = row1.grandTotal;
    final totalExp = row16.grandTotal;
    final finalNetBal = row17.grandTotal;
    final burnRate = totalFund > 0 ? (totalExp / totalFund * 100.0) : 0.0;

    final Map<String, double> regionTotals = {};
    for (var r in regions) {
      regionTotals[r] = expSoFarOebc[r]! + expSoFarSc[r]!;
    }

    return ProcurementBudgetMatrixResult(
      academicYearId: academicYearId,
      academicYearName: ayName,
      rows: matrixRows,
      totalFundProvided: totalFund,
      totalExpenditureSoFar: totalExp,
      finalNetBalance: finalNetBal,
      burnRatePercentage: burnRate,
      oebcExpenditures: expSoFarOebc,
      scExpenditures: expSoFarSc,
      totalExpendituresByRegion: regionTotals,
    );
  }

  /// Generate Excel file matching exact Directorate of School Education table layout
  Future<List<int>> generateExcelReport(ProcurementBudgetMatrixResult result) async {
    final excel = Excel.createExcel();
    final sheetName = 'BUDGET BOOKED';
    excel.rename('Sheet1', sheetName);
    final Sheet sheet = excel[sheetName];

    // Colors and Styles
    final headerBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1A365D'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#2B6CB0'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );
    final scBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#7B341E'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );
    final totalBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#234E52'),
      fontColorHex: ExcelColor.white,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );
    final balanceStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEFCBF'),
      bold: true,
      horizontalAlign: HorizontalAlign.Right,
    );
    final summaryStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
      bold: true,
      horizontalAlign: HorizontalAlign.Right,
    );
    final itemLabelStyle = CellStyle(
      bold: true,
      horizontalAlign: HorizontalAlign.Left,
    );
    final numStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
    );

    // Row 1: Title
    sheet.appendRow([
      TextCellValue('PROCUREMENT BUDGET BOOKED DETAILS ${result.academicYearName}'),
    ]);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).cellStyle = headerBg;

    // Row 2: Community Super-headers
    // ITEM(0), OEBC(1..5), SC(6..10), GRAND TOTAL(11)
    sheet.appendRow([
      TextCellValue(''),
      TextCellValue('OEBC'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('SC'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('TOTAL'),
    ]);

    for (int col = 1; col <= 5; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 1)).cellStyle = oebcBg;
    }
    for (int col = 6; col <= 10; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 1)).cellStyle = scBg;
    }
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: 1)).cellStyle = totalBg;

    // Row 3: Sub-columns
    sheet.appendRow([
      TextCellValue('ITEM'),
      TextCellValue('PDY'),
      TextCellValue('KKL'),
      TextCellValue('MAHE'),
      TextCellValue('YANAM'),
      TextCellValue('TOTAL'),
      TextCellValue('PDY'),
      TextCellValue('KKL'),
      TextCellValue('MAHE'),
      TextCellValue('YANAM'),
      TextCellValue('TOTAL'),
      TextCellValue('TOTAL'),
    ]);

    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2)).cellStyle = headerBg;
    for (int col = 1; col <= 5; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2)).cellStyle = oebcBg;
    }
    for (int col = 6; col <= 10; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2)).cellStyle = scBg;
    }
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: 2)).cellStyle = totalBg;

    // Data Rows
    int rowIndex = 3;
    for (final r in result.rows) {
      sheet.appendRow([
        TextCellValue(r.label),
        DoubleCellValue(r.getOebc('PDY')),
        DoubleCellValue(r.getOebc('KKL')),
        DoubleCellValue(r.getOebc('MAHE')),
        DoubleCellValue(r.getOebc('YANAM')),
        DoubleCellValue(r.oebcTotal),
        DoubleCellValue(r.getSc('PDY')),
        DoubleCellValue(r.getSc('KKL')),
        DoubleCellValue(r.getSc('MAHE')),
        DoubleCellValue(r.getSc('YANAM')),
        DoubleCellValue(r.scTotal),
        DoubleCellValue(r.grandTotal),
      ]);

      final isBal = r.isBalanceRow;
      final isSumm = r.isSummaryRow || r.isHeaderOrFundRow;

      final currentStyle = isBal ? balanceStyle : (isSumm ? summaryStyle : numStyle);

      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).cellStyle =
          isBal || isSumm ? summaryStyle : itemLabelStyle;

      for (int c = 1; c <= 11; c++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIndex)).cellStyle = currentStyle;
      }
      rowIndex++;
    }

    final encoded = excel.encode();
    return encoded ?? <int>[];
  }
}
