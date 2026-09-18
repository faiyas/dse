import '../database/database_helper.dart';

class TextbookMetricsSummary {
  final String syllabus; // 'NCERT' or 'Samacheer' or 'All'
  final int totalTargetQuantity;
  final int totalOldStock;
  final int totalDistributedQuantity;
  final int totalNetProcurementQuantity;
  final int totalPendingQuantity;
  final double totalTargetCost;
  final double totalNetProcurementCost;
  final double totalDistributedCost;

  TextbookMetricsSummary({
    required this.syllabus,
    required this.totalTargetQuantity,
    required this.totalOldStock,
    required this.totalDistributedQuantity,
    required this.totalNetProcurementQuantity,
    required this.totalPendingQuantity,
    required this.totalTargetCost,
    required this.totalNetProcurementCost,
    required this.totalDistributedCost,
  });
}

class TextbookCalculationService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<TextbookMetricsSummary> calculateTextbookSummary({
    required int academicYearId,
    String? syllabusFilter, // 'NCERT', 'Samacheer', or null for all
    String? casteFilter, // 'All Castes', 'SC', 'OEBC', or null
    String? schoolFilter,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
  }) async {
    final db = await _dbHelper.database;

    String sql = '''
      SELECT td.*, tb.syllabus, tb.rate
      FROM textbook_distributions td
      JOIN textbooks tb ON td.textbook_id = tb.id
      JOIN schools s ON td.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      WHERE td.academic_year_id = ?
    ''';

    List<dynamic> args = [academicYearId];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      sql += ' AND tb.syllabus = ?';
      args.add(syllabusFilter);
    }
    if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      args.add(schoolFilter);
    }
    if (regionFilter != null && regionFilter.isNotEmpty && regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      args.add(regionFilter);
    }
    if (zoneFilter != null && zoneFilter.isNotEmpty && zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      args.add(zoneFilter);
    }
    if (classFilter != null && classFilter.isNotEmpty && classFilter != 'All Classes') {
      final cfLower = classFilter.toLowerCase();
      sql += " AND (LOWER(tb.applicable_classes) LIKE '%$cfLower%' OR LOWER(tb.class_level) LIKE '%$cfLower%')";
    }

    final res = await db.rawQuery(sql, args);

    int totalTarget = 0;
    int totalOldStock = 0;
    int totalDistributed = 0;
    int totalNetProcurement = 0;
    int totalPending = 0;
    double totalTargetCost = 0.0;
    double totalNetCost = 0.0;
    double totalDistributedCost = 0.0;

    for (var r in res) {
      final sc = r['sc_beneficiaries'] as int;
      final oebc = r['oebc_beneficiaries'] as int;
      final oldStock = r['old_stock'] as int;
      final distributed = r['distributed_quantity'] as int;
      final rate = (r['rate'] as num).toDouble();

      int beneCount = sc + oebc;
      if (casteFilter == 'SC') {
        beneCount = sc;
      } else if (casteFilter == 'OEBC') {
        beneCount = oebc;
      }

      final target = beneCount;
      final netProc = (target - oldStock) > 0 ? (target - oldStock) : 0;
      final pending = (target - (oldStock + distributed)) > 0
          ? (target - (oldStock + distributed))
          : 0;

      totalTarget += target;
      totalOldStock += oldStock;
      totalDistributed += distributed;
      totalNetProcurement += netProc;
      totalPending += pending;

      totalTargetCost += target * rate;
      totalNetCost += netProc * rate;
      totalDistributedCost += distributed * rate;
    }

    return TextbookMetricsSummary(
      syllabus: syllabusFilter ?? 'All Syllabi',
      totalTargetQuantity: totalTarget,
      totalOldStock: totalOldStock,
      totalDistributedQuantity: totalDistributed,
      totalNetProcurementQuantity: totalNetProcurement,
      totalPendingQuantity: totalPending,
      totalTargetCost: totalTargetCost,
      totalNetProcurementCost: totalNetCost,
      totalDistributedCost: totalDistributedCost,
    );
  }
}
