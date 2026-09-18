import '../database/database_helper.dart';
import '../repositories/actual_budget_repository.dart';
import '../repositories/actual_student_repository.dart';
import 'actual_stock_service.dart';

class ActualOverallMetrics {
  final int totalStudents;
  final int totalBoys;
  final int totalGirls;
  final double totalBudget;
  final double totalExpenditure;
  final double ncertExpenditure;
  final double samacheerExpenditure;
  final double notebookExpenditure;
  final double uniformClothExpenditure;
  final double tailoringExpenditure;
  final double shoeExpenditure;
  final double bagExpenditure;
  final int totalDistributedItems;
  final int totalClosingStock;
  final double remainingBudget;
  final double excessBudget;
  final bool isBudgetExceeded;

  ActualOverallMetrics({
    required this.totalStudents,
    required this.totalBoys,
    required this.totalGirls,
    required this.totalBudget,
    required this.totalExpenditure,
    required this.ncertExpenditure,
    required this.samacheerExpenditure,
    required this.notebookExpenditure,
    required this.uniformClothExpenditure,
    required this.tailoringExpenditure,
    this.shoeExpenditure = 0.0,
    this.bagExpenditure = 0.0,
    required this.totalDistributedItems,
    required this.totalClosingStock,
    required this.remainingBudget,
    required this.excessBudget,
    required this.isBudgetExceeded,
  });
}

class ActualCalculationService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ActualStudentRepository _studentRepo = ActualStudentRepository();
  final ActualBudgetRepository _budgetRepo = ActualBudgetRepository();
  final ActualStockService _stockService = ActualStockService();

  Future<ActualOverallMetrics> calculateOverallMetrics(
    int academicYearId, {
    String? schoolFilter,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
  }) async {
    final db = await _dbHelper.database;

    // 1. Students
    final summary = await _studentRepo.getStudentSummaryMetrics(
      academicYearId,
      schoolFilter: schoolFilter ?? 'All Schools',
      classFilter: classFilter ?? 'All Classes',
    );
    final totalStudents = summary.totalStudents;
    final totalBoys = summary.totalBoys;
    final totalGirls = summary.totalGirls;

    // 2. Budgets
    final b = await _budgetRepo.getBudgetForAcademicYear(academicYearId);
    final totalBudget = b?.totalActualBudget ?? 0.0;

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

    // 3. Textbook Expenditures (NCERT & Samacheer)
    String tbWhere = 'WHERE atd.academic_year_id = ?';
    tbWhere += buildSchoolFilterSql('s.');
    tbWhere += buildRegionFilterSql('r.');
    tbWhere += buildZoneFilterSql('z.');
    if (classFilter != null && classFilter.isNotEmpty && classFilter != 'All Classes') {
      tbWhere += " AND (LOWER(t.applicable_classes) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%' OR LOWER(t.class_level) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%')";
    }

    final tbRes = await db.rawQuery('''
      SELECT 
        t.syllabus,
        SUM(atd.distributed_quantity) as total_dist,
        SUM(atd.distributed_quantity * COALESCE(atp.actual_rate, t.rate)) as total_cost
      FROM actual_textbook_distributions atd
      JOIN textbooks t ON atd.textbook_id = t.id
      JOIN schools s ON atd.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN actual_textbook_prices atp ON (atp.textbook_id = t.id AND atp.academic_year_id = atd.academic_year_id)
      $tbWhere
      GROUP BY t.syllabus
    ''', [academicYearId]);

    double ncertExp = 0.0;
    double samacheerExp = 0.0;
    int tbDistCount = 0;

    for (var r in tbRes) {
      final syl = (r['syllabus'] as String?) ?? 'NCERT';
      final cost = (r['total_cost'] as num? ?? 0.0).toDouble();
      final count = (r['total_dist'] as num? ?? 0).toInt();
      tbDistCount += count;
      if (syl.toUpperCase().contains('SAMACHEER')) {
        samacheerExp += cost;
      } else {
        ncertExp += cost;
      }
    }

    // 4. Notebook Expenditures
    String nbWhere = 'WHERE and_tbl.academic_year_id = ?';
    nbWhere += buildSchoolFilterSql('s.');
    nbWhere += buildRegionFilterSql('r.');
    nbWhere += buildZoneFilterSql('z.');
    if (classFilter != null && classFilter.isNotEmpty && classFilter != 'All Classes') {
      nbWhere += " AND (LOWER(ni.applicable_classes) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%' OR LOWER(ni.class_level) LIKE '%${classFilter.toLowerCase().replaceAll("'", "''")}%')";
    }

    final nbRes = await db.rawQuery('''
      SELECT 
        SUM(and_tbl.distributed_quantity) as total_dist,
        SUM(and_tbl.distributed_quantity * COALESCE(and_tbl.actual_rate, ni.rate)) as total_cost
      FROM actual_notebook_distributions and_tbl
      JOIN notebook_items ni ON and_tbl.notebook_item_id = ni.id
      JOIN schools s ON and_tbl.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      $nbWhere
    ''', [academicYearId]);

    final notebookExp = (nbRes.first['total_cost'] as num? ?? 0.0).toDouble();
    final nbDistCount = (nbRes.first['total_dist'] as num? ?? 0).toInt();

    // 5. Uniform Expenditures
    String uWhere = 'WHERE aud.academic_year_id = ?';
    uWhere += buildSchoolFilterSql('s.');
    uWhere += buildRegionFilterSql('r.');
    uWhere += buildZoneFilterSql('z.');

    final uRes = await db.rawQuery('''
      SELECT 
        SUM(aud.distributed_qty) as total_dist,
        SUM(aud.actual_cloth_cost) as total_cloth_cost,
        SUM(aud.actual_stitching_cost) as total_stitching_cost
      FROM actual_uniform_distributions aud
      JOIN schools s ON aud.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      $uWhere
    ''', [academicYearId]);

    final uClothExp = (uRes.first['total_cloth_cost'] as num? ?? 0.0).toDouble();
    final uStitchExp = (uRes.first['total_stitching_cost'] as num? ?? 0.0).toDouble();
    final uDistCount = (uRes.first['total_dist'] as num? ?? 0).toInt();

    // 5B. Shoes & Bags Expenditures
    double shoeExp = 0.0;
    double bagExp = 0.0;
    try {
      final accRes = await db.rawQuery('''
        SELECT 
          ui.item_type,
          ui.name,
          SUM(aud.distributed_qty * COALESCE(ui.default_rate, 0.0)) as total_cost
        FROM actual_uniform_distributions aud
        JOIN uniform_items ui ON aud.uniform_item_id = ui.id
        JOIN schools s ON aud.school_id = s.id
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        $uWhere
        GROUP BY ui.item_type, ui.name
      ''', [academicYearId]);
      for (var r in accRes) {
        final type = (r['item_type'] as String? ?? '').toLowerCase();
        final name = (r['name'] as String? ?? '').toLowerCase();
        final cost = (r['total_cost'] as num? ?? 0.0).toDouble();
        if (type.contains('shoe') || name.contains('shoe')) {
          shoeExp += cost;
        } else if (type.contains('bag') || name.contains('bag')) {
          bagExp += cost;
        }
      }
    } catch (_) {}

    final totalExp = ncertExp + samacheerExp + notebookExp + uClothExp + uStitchExp + shoeExp + bagExp;
    final totalDistItems = tbDistCount + nbDistCount + uDistCount;

    // 6. Stock
    final stockItems = await _stockService.calculateActualStockSummary(academicYearId);
    int totalClosingStock = 0;
    for (var s in stockItems) {
      totalClosingStock += s.closingStock;
    }

    // 7. Budget Remaining vs Exceeded
    final rawDiff = totalBudget - totalExp;
    final remaining = rawDiff > 0 ? rawDiff : 0.0;
    final excess = rawDiff < 0 ? (-rawDiff) : 0.0;
    final isExceeded = rawDiff < 0;

    return ActualOverallMetrics(
      totalStudents: totalStudents,
      totalBoys: totalBoys,
      totalGirls: totalGirls,
      totalBudget: totalBudget,
      totalExpenditure: totalExp,
      ncertExpenditure: ncertExp,
      samacheerExpenditure: samacheerExp,
      notebookExpenditure: notebookExp,
      uniformClothExpenditure: uClothExp,
      tailoringExpenditure: uStitchExp,
      shoeExpenditure: shoeExp,
      bagExpenditure: bagExp,
      totalDistributedItems: totalDistItems,
      totalClosingStock: totalClosingStock,
      remainingBudget: remaining,
      excessBudget: excess,
      isBudgetExceeded: isExceeded,
    );
  }
}
