import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../database/database_helper.dart';
import '../repositories/actual_textbook_repository.dart';
import '../repositories/actual_uniform_repository.dart';
import '../repositories/actual_notebook_repository.dart';
import 'actual_budget_service.dart';
import 'actual_stock_service.dart';
import 'comparison_service.dart';

class ActualReportService {
  final ActualStockService _stockService = ActualStockService();
  final ComparisonService _comparisonService = ComparisonService();
  final ActualBudgetService _budgetService = ActualBudgetService();
  final ActualTextbookRepository _actTbRepo = ActualTextbookRepository();
  final ActualUniformRepository _actUniformRepo = ActualUniformRepository();
  final ActualNotebookRepository _actNotebookRepo = ActualNotebookRepository();

  /// Generic Excel Template Generator strictly populated with all DB active items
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

    try {
      final db = await DatabaseHelper.instance.database;
      final schools = await db.query('schools', where: 'status = ?', whereArgs: ['Active'], orderBy: 'name ASC');
      int rowIdx = 1;

      if (title.contains('Uniform')) {
        final items = await db.query('uniform_items', orderBy: 'id ASC');
        // Fetch tailoring rates per uniform item from tailoring_costs SQLite table
        final tcRows = await db.rawQuery('''
          SELECT uniform_item_id, AVG(cost) as avg_cost
          FROM tailoring_costs
          GROUP BY uniform_item_id
        ''');
        final Map<int, double> tailoringMap = {
          for (var r in tcRows)
            if (r['uniform_item_id'] != null) (r['uniform_item_id'] as int): (r['avg_cost'] as num? ?? 0.0).toDouble()
        };

        for (var s in schools) {
          final udise = (s['udise_code'] as String? ?? '').trim();
          for (var item in items) {
            final itemId = item['id'] as int;
            final code = (item['code'] as String? ?? '').trim();
            final rate = (item['rate_per_meter'] as num?)?.toDouble() ?? 0.0;
            final tailoringRate = tailoringMap[itemId] ?? 0.0;

            sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx)).value = TextCellValue(udise);
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx)).value = TextCellValue(code);
            for (int c = 2; c < headers.length - 2; c++) {
              sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx)).value = IntCellValue(0);
            }
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: headers.length - 2, rowIndex: rowIdx)).value = DoubleCellValue(rate);
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: headers.length - 1, rowIndex: rowIdx)).value = DoubleCellValue(tailoringRate);
            rowIdx++;
          }
        }
      } else if (title.contains('Textbook') || title.contains('Samacheer') || title.contains('NCERT')) {
        final isNcert = title.contains('NCERT');
        final syllabus = isNcert ? 'NCERT' : 'Samacheer';
        final books = await db.query('textbooks', where: 'syllabus = ?', whereArgs: [syllabus], orderBy: 'id ASC');
        for (var s in schools) {
          final udise = (s['udise_code'] as String? ?? '').trim();
          for (var b in books) {
            final code = (b['code'] as String? ?? '').trim();
            final rate = (b['rate'] as num?)?.toDouble() ?? 0.0;
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx)).value = TextCellValue(udise);
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx)).value = TextCellValue(code);
            for (int c = 2; c < headers.length - 1; c++) {
              sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx)).value = IntCellValue(0);
            }
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: headers.length - 1, rowIndex: rowIdx)).value = DoubleCellValue(rate);
            rowIdx++;
          }
        }
      } else if (title.contains('Notebook')) {
        final items = await db.query('notebook_items', orderBy: 'id ASC');
        for (var s in schools) {
          final udise = (s['udise_code'] as String? ?? '').trim();
          for (var item in items) {
            final code = (item['code'] as String? ?? '').trim();
            final rate = (item['price'] as num?)?.toDouble() ?? 0.0;
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx)).value = TextCellValue(udise);
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx)).value = TextCellValue(code);
            for (int c = 2; c < headers.length - 1; c++) {
              sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx)).value = IntCellValue(0);
            }
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: headers.length - 1, rowIndex: rowIdx)).value = DoubleCellValue(rate);
            rowIdx++;
          }
        }
      }
    } catch (_) {}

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

  /// Generates template pre-populated with active schools and class levels from DB
  Future<String> generateStudentCensusTemplate({int? academicYearId}) async {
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

    try {
      final db = await DatabaseHelper.instance.database;
      final schools = await db.query('schools', where: 'status = ?', whereArgs: ['Active'], orderBy: 'name ASC');
      final classLevels = await db.query('class_levels', orderBy: 'display_order ASC');

      int? targetAyId = academicYearId;
      if (targetAyId == null) {
        final activeAy = await db.query('academic_years', where: 'is_active = 1', limit: 1);
        if (activeAy.isNotEmpty) {
          targetAyId = activeAy.first['id'] as int;
        }
      }

      final Map<String, Map<String, int>> existingCounts = {};
      if (targetAyId != null) {
        // Look up actual student counts first
        final countsRes = await db.rawQuery('''
          SELECT asc_tbl.school_id, asc_tbl.class_level_id, asc_tbl.id as asc_id,
                 asc_tbl.boys_count, asc_tbl.girls_count
          FROM actual_student_counts asc_tbl
          WHERE asc_tbl.academic_year_id = ?
        ''', [targetAyId]);

        for (var cr in countsRes) {
          final sId = cr['school_id'] as int;
          final clId = cr['class_level_id'] as int;
          final ascId = cr['asc_id'] as int;

          final casteRes = await db.rawQuery('''
            SELECT cc.code, acsc.boys_count, acsc.girls_count
            FROM actual_caste_student_counts acsc
            JOIN caste_categories cc ON acsc.caste_category_id = cc.id
            WHERE acsc.actual_student_count_id = ?
          ''', [ascId]);

          int scB = 0, scG = 0, oebcB = 0, oebcG = 0;
          for (var c in casteRes) {
            final code = (c['code'] as String? ?? '').toUpperCase();
            if (code == 'SC') {
              scB = (c['boys_count'] as num? ?? 0).toInt();
              scG = (c['girls_count'] as num? ?? 0).toInt();
            } else if (code == 'OEBC' || code == 'OBC') {
              oebcB = (c['boys_count'] as num? ?? 0).toInt();
              oebcG = (c['girls_count'] as num? ?? 0).toInt();
            }
          }

          existingCounts['${sId}_$clId'] = {
            'boys': (cr['boys_count'] as num? ?? 0).toInt(),
            'girls': (cr['girls_count'] as num? ?? 0).toInt(),
            'sc_boys': scB,
            'sc_girls': scG,
            'oebc_boys': oebcB,
            'oebc_girls': oebcG,
          };
        }

        // If no actual census exists yet, fallback to estimation student counts from DB
        if (existingCounts.isEmpty) {
          final estCountsRes = await db.rawQuery('''
            SELECT sc.school_id, sc.class_level_id, sc.id as sc_id,
                   sc.boys_count, sc.girls_count
            FROM student_counts sc
            WHERE sc.academic_year_id = ?
          ''', [targetAyId]);

          for (var cr in estCountsRes) {
            final sId = cr['school_id'] as int;
            final clId = cr['class_level_id'] as int;
            final scId = cr['sc_id'] as int;

            final casteRes = await db.rawQuery('''
              SELECT cc.code, csc.boys_count, csc.girls_count
              FROM caste_student_counts csc
              JOIN caste_categories cc ON csc.caste_category_id = cc.id
              WHERE csc.student_count_id = ?
            ''', [scId]);

            int scB = 0, scG = 0, oebcB = 0, oebcG = 0;
            for (var c in casteRes) {
              final code = (c['code'] as String? ?? '').toUpperCase();
              if (code == 'SC') {
                scB = (c['boys_count'] as num? ?? 0).toInt();
                scG = (c['girls_count'] as num? ?? 0).toInt();
              } else if (code == 'OEBC' || code == 'OBC') {
                oebcB = (c['boys_count'] as num? ?? 0).toInt();
                oebcG = (c['girls_count'] as num? ?? 0).toInt();
              }
            }

            existingCounts['${sId}_$clId'] = {
              'boys': (cr['boys_count'] as num? ?? 0).toInt(),
              'girls': (cr['girls_count'] as num? ?? 0).toInt(),
              'sc_boys': scB,
              'sc_girls': scG,
              'oebc_boys': oebcB,
              'oebc_girls': oebcG,
            };
          }
        }
      }

      int rowIdx = 1;
      for (var s in schools) {
        final schoolId = s['id'] as int;
        final udise = (s['udise_code'] as String? ?? '').trim();
        final name = (s['name'] as String? ?? '').trim();

        for (var cl in classLevels) {
          final clId = cl['id'] as int;
          final cName = (cl['name'] as String? ?? '').trim();
          final countData = existingCounts['${schoolId}_$clId'];

          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx)).value = TextCellValue(udise);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx)).value = TextCellValue(name);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIdx)).value = TextCellValue(cName);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIdx)).value = IntCellValue(countData?['boys'] ?? 0);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIdx)).value = IntCellValue(countData?['girls'] ?? 0);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIdx)).value = IntCellValue(countData?['sc_boys'] ?? 0);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIdx)).value = IntCellValue(countData?['sc_girls'] ?? 0);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIdx)).value = IntCellValue(countData?['oebc_boys'] ?? 0);
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIdx)).value = IntCellValue(countData?['oebc_girls'] ?? 0);
          rowIdx++;
        }
      }
    } catch (_) {}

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

  /// Generates template for Actual Budget Sanctions strictly from database records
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

    for (var ay in ayList) {
      final ayId = ay['id'] as int;
      final ayName = (ay['name'] as String? ?? '').trim();

      // Fetch actual budget if already recorded in actual_budgets
      final bRes = await db.query(
        'actual_budgets',
        where: 'academic_year_id = ?',
        whereArgs: [ayId],
        limit: 1,
      );

      double cloth = 0.0, stitching = 0.0, ncertB = 0.0, samB = 0.0, ncertN = 0.0, samN = 0.0;

      if (bRes.isNotEmpty) {
        final b = bRes.first;
        cloth = (b['cloth_budget'] as num? ?? 0.0).toDouble();
        stitching = (b['stitching_budget'] as num? ?? 0.0).toDouble();
        ncertB = (b['ncert_books'] as num? ?? 0.0).toDouble();
        samB = (b['samacheer_books'] as num? ?? 0.0).toDouble();
        ncertN = (b['ncert_notes'] as num? ?? 0.0).toDouble();
        samN = (b['samacheer_notes'] as num? ?? 0.0).toDouble();
      } else {
        // Fallback to estimated global_budgets if exists
        final gRes = await db.query(
          'global_budgets',
          where: 'academic_year_id = ?',
          whereArgs: [ayId],
          limit: 1,
        );
        if (gRes.isNotEmpty) {
          final g = gRes.first;
          cloth = (g['cloth_budget'] as num? ?? 0.0).toDouble();
          stitching = (g['stitching_budget'] as num? ?? 0.0).toDouble();
          ncertB = (g['ncert_books_budget'] as num? ?? 0.0).toDouble();
          samB = (g['samacheer_books_budget'] as num? ?? 0.0).toDouble();
          ncertN = (g['ncert_notebooks_budget'] as num? ?? 0.0).toDouble();
          samN = (g['samacheer_notebooks_budget'] as num? ?? 0.0).toDouble();
        }
      }

      sheet.appendRow([
        TextCellValue(ayName),
        DoubleCellValue(cloth),
        DoubleCellValue(stitching),
        DoubleCellValue(ncertB),
        DoubleCellValue(samB),
        DoubleCellValue(ncertN),
        DoubleCellValue(samN),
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

  /// Exports Actual Budget vs Expenditure to Excel strictly from database records
  Future<String> exportActualBudgetExcel({
    required int academicYearId,
    required String academicYearName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'Actual_Budget_Report';
    final Sheet sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).value =
        TextCellValue('DIRECTORATE OF SCHOOL EDUCATION - ACTUAL BUDGET VS EXPENDITURE');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
        TextCellValue('Academic Session: $academicYearName');

    final headers = [
      'Scheme / Module Head',
      'Sanctioned Budget (₹)',
      'Actual Verified Spend (₹)',
      'Remaining / (Overrun) (₹)',
      'Utilization %',
      'Status',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 3)).value = TextCellValue(headers[i]);
    }

    final summary = await _budgetService.getBudgetSummary(academicYearId);
    int rowIndex = 4;

    for (var m in summary.moduleBreakdowns) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = TextCellValue(m.moduleName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = DoubleCellValue(m.allocatedBudget);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = DoubleCellValue(m.actualExpenditure);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value =
          DoubleCellValue(m.remaining > 0 ? m.remaining : -m.excess);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value =
          TextCellValue('${m.percentageUtilized.toStringAsFixed(1)}%');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value =
          TextCellValue(m.isExceeded ? 'EXCEEDED' : 'WITHIN BUDGET');
      rowIndex++;
    }

    // Total Row
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = TextCellValue('TOTAL');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = DoubleCellValue(summary.totalAllocatedBudget);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = DoubleCellValue(summary.totalActualExpenditure);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value =
        DoubleCellValue(summary.remainingBudget > 0 ? summary.remainingBudget : -summary.excessBudget);
    final totalUtil = summary.totalAllocatedBudget > 0 ? (summary.totalActualExpenditure / summary.totalAllocatedBudget) * 100 : 0.0;
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value = TextCellValue('${totalUtil.toStringAsFixed(1)}%');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIndex)).value =
        TextCellValue(summary.isOverallExceeded ? 'EXCEEDED' : 'WITHIN BUDGET');

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'DSEProcurement', 'Reports'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, 'Actual_Budget_Report_${academicYearName.replaceAll("-", "_")}.xlsx'));
    final bytes = excel.encode();
    if (bytes != null) await file.writeAsBytes(bytes);
    return file.path;
  }
}
