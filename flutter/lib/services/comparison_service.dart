import '../database/database_helper.dart';
import '../repositories/budget_repository.dart';
import '../repositories/actual_budget_repository.dart';
import '../services/actual_calculation_service.dart';
import '../services/actual_stock_service.dart';
import '../services/notebook_calculation_service.dart';
import '../services/textbook_calculation_service.dart';
import '../services/uniform_calculation_service.dart';

class ComparisonRowItem {
  final String category;
  final String fieldName;
  final num estimatedValue;
  final num actualValue;
  final String unit;

  ComparisonRowItem({
    required this.category,
    required this.fieldName,
    required this.estimatedValue,
    required this.actualValue,
    this.unit = '',
  });

  num get variance => actualValue - estimatedValue;

  double get variancePercentage {
    if (estimatedValue == 0) return 0.0;
    return ((actualValue - estimatedValue) / estimatedValue.abs()) * 100.0;
  }
}

class ComparisonReportData {
  final int academicYearId;
  final String academicYearName;
  final List<ComparisonRowItem> rows;
  final Map<String, dynamic> summary;

  ComparisonReportData({
    required this.academicYearId,
    required this.academicYearName,
    required this.rows,
    required this.summary,
  });
}

class ComparisonService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final BudgetRepository _estBudgetRepo = BudgetRepository();
  final ActualBudgetRepository _actBudgetRepo = ActualBudgetRepository();
  final ActualCalculationService _actCalcService = ActualCalculationService();
  final TextbookCalculationService _estTextbookService = TextbookCalculationService();
  final NotebookCalculationService _estNotebookService = NotebookCalculationService();
  final UniformCalculationService _estUniformService = UniformCalculationService();
  final ActualStockService _actStockService = ActualStockService();

  Future<ComparisonReportData> getComparisonData(
    int academicYearId,
    String academicYearName, {
    String? schoolFilter,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
  }) async {
    final db = await _dbHelper.database;
    final List<ComparisonRowItem> rows = [];

    String buildSchoolFilterSql(String prefix) {
      if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
        return " AND ${prefix}name = '${schoolFilter.replaceAll("'", "''")}'";
      }
      return '';
    }

    String buildRegionFilterSql(String prefix) {
      if (regionFilter != null && regionFilter.isNotEmpty && regionFilter != 'All Regions') {
        return " AND ${prefix}name = '${regionFilter.replaceAll("'", "''")}'";
      }
      return '';
    }

    String buildZoneFilterSql(String prefix) {
      if (zoneFilter != null && zoneFilter.isNotEmpty && zoneFilter != 'All Zones') {
        return " AND ${prefix}name = '${zoneFilter.replaceAll("'", "''")}'";
      }
      return '';
    }

    String buildClassFilterSql(String prefix) {
      if (classFilter == null || classFilter.isEmpty || classFilter == 'All Classes') return '';
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') || (cfLower.contains('lkg') && cfLower.contains('ukg'))) {
        return " AND (LOWER(${prefix}name) LIKE '%lkg%' OR LOWER(${prefix}name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        return " AND ${prefix}display_order BETWEEN 3 AND 7";
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        return " AND ${prefix}display_order BETWEEN 8 AND 10";
      } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
        return " AND ${prefix}display_order BETWEEN 3 AND 10";
      } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
        return " AND ${prefix}display_order BETWEEN 11 AND 12";
      } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
        return " AND ${prefix}display_order BETWEEN 13 AND 16";
      } else {
        return " AND LOWER(${prefix}name) = '${cfLower.replaceAll("'", "''")}'";
      }
    }

    // 1. Students Comparison
    final estStudentRes = await db.rawQuery('''
      SELECT 
        COALESCE(SUM(sc.boys_count), 0) as boys,
        COALESCE(SUM(sc.girls_count), 0) as girls,
        COALESCE(SUM(sc.boys_count + sc.girls_count), 0) as total
      FROM student_counts sc
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      JOIN class_levels cl ON sc.class_level_id = cl.id
      WHERE sc.academic_year_id = ?
      ${buildSchoolFilterSql('s.')}
      ${buildRegionFilterSql('r.')}
      ${buildZoneFilterSql('z.')}
      ${buildClassFilterSql('cl.')}
    ''', [academicYearId]);

    final actStudentRes = await db.rawQuery('''
      SELECT 
        COALESCE(SUM(asc_tbl.boys_count), 0) as boys,
        COALESCE(SUM(asc_tbl.girls_count), 0) as girls,
        COALESCE(SUM(asc_tbl.boys_count + asc_tbl.girls_count), 0) as total
      FROM actual_student_counts asc_tbl
      JOIN schools s ON asc_tbl.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      JOIN class_levels cl ON asc_tbl.class_level_id = cl.id
      WHERE asc_tbl.academic_year_id = ?
      ${buildSchoolFilterSql('s.')}
      ${buildRegionFilterSql('r.')}
      ${buildZoneFilterSql('z.')}
      ${buildClassFilterSql('cl.')}
    ''', [academicYearId]);

    final estBoys = (estStudentRes.first['boys'] as num? ?? 0).toInt();
    final estGirls = (estStudentRes.first['girls'] as num? ?? 0).toInt();
    final estTotalStudents = (estStudentRes.first['total'] as num? ?? 0).toInt();

    final actBoys = (actStudentRes.first['boys'] as num? ?? 0).toInt();
    final actGirls = (actStudentRes.first['girls'] as num? ?? 0).toInt();
    final actTotalStudents = (actStudentRes.first['total'] as num? ?? 0).toInt();

    rows.add(ComparisonRowItem(
      category: 'Student Census',
      fieldName: 'Total Students',
      estimatedValue: estTotalStudents,
      actualValue: actTotalStudents,
    ));
    rows.add(ComparisonRowItem(
      category: 'Student Census',
      fieldName: 'Boys Enrolled',
      estimatedValue: estBoys,
      actualValue: actBoys,
    ));
    rows.add(ComparisonRowItem(
      category: 'Student Census',
      fieldName: 'Girls Enrolled',
      estimatedValue: estGirls,
      actualValue: actGirls,
    ));

    // 2. Budget Comparison
    final estB = await _estBudgetRepo.getBudgetForAcademicYear(academicYearId);
    final actB = await _actBudgetRepo.getBudgetForAcademicYear(academicYearId);

    final estTotalBudget = estB?.totalAllocation ?? 0.0;
    final actTotalBudget = actB?.totalActualBudget ?? 0.0;

    rows.add(ComparisonRowItem(
      category: 'Financial Budget',
      fieldName: 'Total Sanctioned Budget',
      estimatedValue: estTotalBudget,
      actualValue: actTotalBudget,
      unit: '₹',
    ));
    rows.add(ComparisonRowItem(
      category: 'Financial Budget',
      fieldName: 'Cloth Budget',
      estimatedValue: estB?.clothBudget ?? 0.0,
      actualValue: actB?.clothBudget ?? 0.0,
      unit: '₹',
    ));
    rows.add(ComparisonRowItem(
      category: 'Financial Budget',
      fieldName: 'Stitching Budget',
      estimatedValue: estB?.stitchingBudget ?? 0.0,
      actualValue: actB?.stitchingBudget ?? 0.0,
      unit: '₹',
    ));
    rows.add(ComparisonRowItem(
      category: 'Financial Budget',
      fieldName: 'NCERT Books Budget',
      estimatedValue: estB?.ncertBooks ?? 0.0,
      actualValue: actB?.ncertBooks ?? 0.0,
      unit: '₹',
    ));
    rows.add(ComparisonRowItem(
      category: 'Financial Budget',
      fieldName: 'Samacheer Books Budget',
      estimatedValue: estB?.samacheerBooks ?? 0.0,
      actualValue: actB?.samacheerBooks ?? 0.0,
      unit: '₹',
    ));
    rows.add(ComparisonRowItem(
      category: 'Financial Budget',
      fieldName: 'Notebooks Budget',
      estimatedValue: (estB?.ncertNotes ?? 0.0) + (estB?.samacheerNotes ?? 0.0),
      actualValue: (actB?.ncertNotes ?? 0.0) + (actB?.samacheerNotes ?? 0.0),
      unit: '₹',
    ));

    // 3. Overall Actual Metrics vs Estimation Metrics
    final actMetrics = await _actCalcService.calculateOverallMetrics(
      academicYearId,
      schoolFilter: schoolFilter,
      classFilter: classFilter,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
    );
    final estNcertSummary = await _estTextbookService.calculateTextbookSummary(
      academicYearId: academicYearId,
      syllabusFilter: 'NCERT',
      schoolFilter: schoolFilter,
      classFilter: classFilter,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
    );
    final estSamacheerSummary = await _estTextbookService.calculateTextbookSummary(
      academicYearId: academicYearId,
      syllabusFilter: 'Samacheer',
      schoolFilter: schoolFilter,
      classFilter: classFilter,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
    );
    final estNotebookSummary = await _estNotebookService.calculateNotebookSummary(
      academicYearId: academicYearId,
      schoolFilter: schoolFilter,
      classFilter: classFilter,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
    );
    final estUniformSummary = await _estUniformService.calculateOverallSummary(
      academicYearId,
      schoolFilter: schoolFilter,
      classFilter: classFilter,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
    );

    // Query actual textbook distribution quantities
    String atbWhere = 'WHERE atd.academic_year_id = ?';
    atbWhere += buildSchoolFilterSql('s.');
    atbWhere += buildRegionFilterSql('r.');
    atbWhere += buildZoneFilterSql('z.');
    if (classFilter != null && classFilter.isNotEmpty && classFilter != 'All Classes') {
      atbWhere += " AND (LOWER(t.applicable_classes) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%' OR LOWER(t.class_level) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%')";
    }

    final actTbRes = await db.rawQuery('''
      SELECT 
        t.syllabus,
        SUM(atd.distributed_quantity) as total_dist
      FROM actual_textbook_distributions atd
      JOIN textbooks t ON atd.textbook_id = t.id
      JOIN schools s ON atd.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      $atbWhere
      GROUP BY t.syllabus
    ''', [academicYearId]);

    int actNcertDistQty = 0;
    int actSamacheerDistQty = 0;
    for (var r in actTbRes) {
      final syl = (r['syllabus'] as String?) ?? 'NCERT';
      final count = (r['total_dist'] as num? ?? 0).toInt();
      if (syl.toUpperCase().contains('SAMACHEER')) {
        actSamacheerDistQty += count;
      } else {
        actNcertDistQty += count;
      }
    }

    String anbWhere = 'WHERE and_tbl.academic_year_id = ?';
    anbWhere += buildSchoolFilterSql('s.');
    anbWhere += buildRegionFilterSql('r.');
    anbWhere += buildZoneFilterSql('z.');
    if (classFilter != null && classFilter.isNotEmpty && classFilter != 'All Classes') {
      anbWhere += " AND (LOWER(ni.applicable_classes) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%' OR LOWER(ni.class_level) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%')";
    }

    final actNbRes = await db.rawQuery('''
      SELECT COALESCE(SUM(and_tbl.distributed_quantity), 0) as total_dist
      FROM actual_notebook_distributions and_tbl
      JOIN notebook_items ni ON and_tbl.notebook_item_id = ni.id
      JOIN schools s ON and_tbl.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      $anbWhere
    ''', [academicYearId]);
    final actNotebookDistQty = (actNbRes.first['total_dist'] as num? ?? 0).toInt();

    String auWhere = 'WHERE aud.academic_year_id = ?';
    auWhere += buildSchoolFilterSql('s.');
    auWhere += buildRegionFilterSql('r.');
    auWhere += buildZoneFilterSql('z.');

    final actUnifRes = await db.rawQuery('''
      SELECT COALESCE(SUM(aud.distributed_qty), 0) as total_dist
      FROM actual_uniform_distributions aud
      JOIN schools s ON aud.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      $auWhere
    ''', [academicYearId]);
    final actUniformDistQty = (actUnifRes.first['total_dist'] as num? ?? 0).toInt();

    // Textbook Quantities & Expenditure
    rows.add(ComparisonRowItem(
      category: 'NCERT Textbooks',
      fieldName: 'NCERT Books Target / Distributed Qty',
      estimatedValue: estNcertSummary.totalTargetQuantity,
      actualValue: actNcertDistQty,
    ));
    rows.add(ComparisonRowItem(
      category: 'NCERT Textbooks',
      fieldName: 'NCERT Books Distributed Cost',
      estimatedValue: estNcertSummary.totalNetProcurementCost,
      actualValue: actMetrics.ncertExpenditure,
      unit: '₹',
    ));

    rows.add(ComparisonRowItem(
      category: 'Samacheer Textbooks',
      fieldName: 'Samacheer Books Target / Distributed Qty',
      estimatedValue: estSamacheerSummary.totalTargetQuantity,
      actualValue: actSamacheerDistQty,
    ));
    rows.add(ComparisonRowItem(
      category: 'Samacheer Textbooks',
      fieldName: 'Samacheer Books Distributed Cost',
      estimatedValue: estSamacheerSummary.totalNetProcurementCost,
      actualValue: actMetrics.samacheerExpenditure,
      unit: '₹',
    ));

    // Notebooks
    rows.add(ComparisonRowItem(
      category: 'Notebooks',
      fieldName: 'Notebook Target / Distributed Qty',
      estimatedValue: estNotebookSummary.totalTargetQuantity,
      actualValue: actNotebookDistQty,
    ));
    rows.add(ComparisonRowItem(
      category: 'Notebooks',
      fieldName: 'Notebook Distributed Cost',
      estimatedValue: estNotebookSummary.totalNetProcurementCost,
      actualValue: actMetrics.notebookExpenditure,
      unit: '₹',
    ));

    // Uniforms & Tailoring
    rows.add(ComparisonRowItem(
      category: 'Uniforms & Tailoring',
      fieldName: 'Uniform Sets Required / Distributed',
      estimatedValue: estUniformSummary.totalStudents * 2,
      actualValue: actUniformDistQty,
    ));
    rows.add(ComparisonRowItem(
      category: 'Uniforms & Tailoring',
      fieldName: 'Uniform Cloth Cost',
      estimatedValue: estB?.clothBudget ?? 0.0,
      actualValue: actMetrics.uniformClothExpenditure,
      unit: '₹',
    ));
    rows.add(ComparisonRowItem(
      category: 'Uniforms & Tailoring',
      fieldName: 'Stitching Cost',
      estimatedValue: estB?.stitchingBudget ?? 0.0,
      actualValue: actMetrics.tailoringExpenditure,
      unit: '₹',
    ));

    // 4. Stock Comparison
    final actStocks = await _actStockService.calculateActualStockSummary(academicYearId);
    int actTotalOpeningStock = 0;
    int actTotalClosingStock = 0;
    for (var s in actStocks) {
      actTotalOpeningStock += s.openingStock;
      actTotalClosingStock += s.closingStock;
    }

    final estOpeningStock = estNcertSummary.totalOldStock +
        estSamacheerSummary.totalOldStock +
        estNotebookSummary.totalOldStock;

    rows.add(ComparisonRowItem(
      category: 'Material Inventory Stock',
      fieldName: 'Opening / Old Stock',
      estimatedValue: estOpeningStock,
      actualValue: actTotalOpeningStock,
    ));
    rows.add(ComparisonRowItem(
      category: 'Material Inventory Stock',
      fieldName: 'Closing Physical Stock',
      estimatedValue: estOpeningStock, // Baseline estimation
      actualValue: actTotalClosingStock,
    ));

    // Overall Expenditure
    final estTotalEstimatedExp = estNcertSummary.totalNetProcurementCost +
        estSamacheerSummary.totalNetProcurementCost +
        estNotebookSummary.totalNetProcurementCost +
        (estB?.clothBudget ?? 0.0) +
        (estB?.stitchingBudget ?? 0.0);

    rows.add(ComparisonRowItem(
      category: 'Total Expenditure',
      fieldName: 'Total Expenditure',
      estimatedValue: estTotalEstimatedExp,
      actualValue: actMetrics.totalExpenditure,
      unit: '₹',
    ));

    return ComparisonReportData(
      academicYearId: academicYearId,
      academicYearName: academicYearName,
      rows: rows,
      summary: {
        'est_students': estTotalStudents,
        'act_students': actTotalStudents,
        'student_variance': actTotalStudents - estTotalStudents,
        'est_budget': estTotalBudget,
        'act_budget': actTotalBudget,
        'budget_variance': actTotalBudget - estTotalBudget,
        'act_expenditure': actMetrics.totalExpenditure,
        'act_closing_stock': actTotalClosingStock,
      },
    );
  }
}
