import 'dart:convert';
import '../database/database_helper.dart';

class NotebookMetricsSummary {
  final String notebookType; // 'Cursive', 'Exercise', or 'All'
  final int totalTargetQuantity;
  final int totalOldStock;
  final int totalDistributedQuantity;
  final int totalNetProcurementQuantity;
  final int totalPendingQuantity;
  final double totalTargetCost;
  final double totalNetProcurementCost;
  final double totalDistributedCost;

  NotebookMetricsSummary({
    required this.notebookType,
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

class NotebookCalculationService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<NotebookMetricsSummary> calculateNotebookSummary({
    required int academicYearId,
    String? typeFilter, // 'Cursive', 'Exercise', or null
    String? casteFilter, // 'All Castes', 'SC', 'OEBC', or null
    String? schoolFilter,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
    String? streamFilter, // 'Class 11', 'Class 11 (Acc)', 'Class 12', 'Class 12 (Acc)', or null
  }) async {
    final db = await _dbHelper.database;

    String sql = '''
      SELECT nd.*, ni.type, ni.rate, nc.quantity_per_student, ni.applicable_classes,
             ni.is_elective, ni.elective_region_counts, ni.class_11_count, ni.class_11_acc_count,
             ni.class_12_count, ni.class_12_acc_count, ni.elective_regions,
             cl.name as class_name, cl.display_order, r.name as region_name
      FROM notebook_distributions nd
      JOIN schools s ON nd.school_id = s.id
      JOIN notebook_items ni ON nd.notebook_item_id = ni.id
      JOIN class_levels cl ON ni.class_level_id = cl.id
      LEFT JOIN notebook_configurations nc ON (nc.class_level_id = ni.class_level_id AND nc.notebook_item_id = ni.id)
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      WHERE nd.academic_year_id = ?
    ''';

    List<dynamic> args = [academicYearId];
    if (typeFilter != null && typeFilter.isNotEmpty && typeFilter != 'All Types') {
      sql += ' AND LOWER(ni.type) = LOWER(?)';
      args.add(typeFilter);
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
      if (cfLower.contains('pre-primary') || cfLower.contains('lkg') && cfLower.contains('ukg')) {
        sql += " AND (LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        sql += ' AND (cl.display_order BETWEEN 3 AND 7)';
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        sql += ' AND (cl.display_order BETWEEN 8 AND 10)';
      } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
        sql += ' AND (cl.display_order BETWEEN 3 AND 10)';
      } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
        sql += ' AND (cl.display_order BETWEEN 11 AND 12)';
      } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
        sql += ' AND (cl.display_order BETWEEN 13 AND 16)';
      } else {
        sql += ' AND (LOWER(cl.name) = ? OR LOWER(COALESCE(ni.applicable_classes, "")) LIKE ?)';
        args.add(classFilter.toLowerCase());
        args.add('%${classFilter.toLowerCase()}%');
      }
    }
    // Stream filter: always filter by applicable_classes for elective stream-specific views
    if (streamFilter != null && streamFilter.isNotEmpty && streamFilter != 'All Streams') {
      sql += ' AND (ni.is_elective = 1 AND LOWER(COALESCE(ni.applicable_classes, "")) LIKE ?)';
      args.add('%${streamFilter.toLowerCase()}%');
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

    // Determine the stream key for elective region counts JSON lookup
    String? streamKey;
    if (streamFilter != null && streamFilter != 'All Streams') {
      final sf = streamFilter.toLowerCase();
      if (sf.contains('11') && sf.contains('acc')) {
        streamKey = 'class_11_acc';
      } else if (sf.contains('11')) {
        streamKey = 'class_11';
      } else if (sf.contains('12') && sf.contains('acc')) {
        streamKey = 'class_12_acc';
      } else if (sf.contains('12')) {
        streamKey = 'class_12';
      }
    }

    for (var r in res) {
      final sc = r['sc_beneficiaries'] as int;
      final oebc = r['oebc_beneficiaries'] as int;
      final oldStock = r['old_stock'] as int;
      final distributed = r['distributed_quantity'] as int;
      final rate = (r['rate'] as num).toDouble();
      final multiplier = (r['quantity_per_student'] as int? ?? 1);
      final isElective = (r['is_elective'] as int? ?? 0) == 1;
      final regionName = r['region_name'] as String? ?? '';

      int beneCount;

      // For elective stream-specific filtering, use per-region counts from JSON
      if (isElective && streamKey != null) {
        final regionCountsJson = r['elective_region_counts'] as String?;
        int streamCount = 0;
        if (regionCountsJson != null && regionCountsJson.isNotEmpty) {
          try {
            final decoded = jsonDecode(regionCountsJson) as Map<String, dynamic>;
            // If region filter is active, look up that specific region
            // Otherwise sum all regions
            if (regionFilter != null && regionFilter != 'All Regions') {
              final rfLower = regionFilter.toLowerCase().trim();
              Map<String, dynamic>? regionData;
              for (var e in decoded.entries) {
                final kLower = e.key.toLowerCase().trim();
                if (kLower == rfLower ||
                    (rfLower.contains('puducherry') && (kLower.contains('puducherry') || kLower.contains('pondicherry'))) ||
                    (rfLower.contains('karaikal') && kLower.contains('karaikal')) ||
                    (rfLower.contains('mahe') && kLower.contains('mahe')) ||
                    (rfLower.contains('yanam') && kLower.contains('yanam'))) {
                  if (e.value is Map<String, dynamic>) {
                    regionData = e.value as Map<String, dynamic>;
                    break;
                  }
                }
              }
              streamCount = (regionData?[streamKey] as num? ?? 0).toInt();
            } else {
              for (var regionData in decoded.values) {
                if (regionData is Map<String, dynamic>) {
                  streamCount += (regionData[streamKey] as num? ?? 0).toInt();
                }
              }
            }
          } catch (_) {
            // Fallback to total count column
            streamCount = _getStreamTotalCount(r, streamKey);
          }
        } else {
          streamCount = _getStreamTotalCount(r, streamKey);
        }
        beneCount = streamCount;
      } else {
        beneCount = sc + oebc;
        if (casteFilter == 'SC') {
          beneCount = sc;
        } else if (casteFilter == 'OEBC') {
          beneCount = oebc;
        }
      }

      final target = beneCount * multiplier;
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

    if (res.isEmpty) {
      final scRes = await db.rawQuery('''
        SELECT sc.boys_count, sc.girls_count
        FROM student_counts sc
        JOIN schools s ON sc.school_id = s.id
        WHERE sc.academic_year_id = ? AND s.status = 'Active'
      ''', [academicYearId]);

      int totalStudents = 0;
      for (var r in scRes) {
        totalStudents += (r['boys_count'] as int) + (r['girls_count'] as int);
      }

      final mult = (typeFilter == 'Cursive') ? 2 : (typeFilter == 'Exercise') ? 4 : 6;
      final unitRate = (typeFilter == 'Cursive') ? 15.0 : 25.0;

      totalTarget = totalStudents * mult;
      totalNetProcurement = totalTarget;
      totalPending = totalTarget;
      totalTargetCost = totalTarget * unitRate;
      totalNetCost = totalTarget * unitRate;
    }

    return NotebookMetricsSummary(
      notebookType: typeFilter ?? 'All Types',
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

  int _getStreamTotalCount(Map<String, dynamic> r, String streamKey) {
    switch (streamKey) {
      case 'class_11':
        return (r['class_11_count'] as num? ?? 0).toInt();
      case 'class_11_acc':
        return (r['class_11_acc_count'] as num? ?? 0).toInt();
      case 'class_12':
        return (r['class_12_count'] as num? ?? 0).toInt();
      case 'class_12_acc':
        return (r['class_12_acc_count'] as num? ?? 0).toInt();
      default:
        return 0;
    }
  }
}
