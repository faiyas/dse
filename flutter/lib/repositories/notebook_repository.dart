import 'dart:convert';
import '../database/database_helper.dart';

class NotebookItemModel {
  final int id;
  final String name;
  final String code;
  final String type; // 'Cursive' or 'Exercise' or 'Practical'
  final int classLevelId;
  final String className;
  final String
  rulingType; // 'Four Line', 'Two Line', 'Single Line', 'Square Grid', 'Unruled'
  final int pageCount; // 80, 192
  final double rate;
  final int totalStock;
  final String? applicableClasses;
  final bool isElective;
  final int class11Count;
  final int class11AccCount;
  final int class12Count;
  final int class12AccCount;
  final String electiveRegions;
  final String? electiveRegionCounts;

  NotebookItemModel({
    required this.id,
    required this.name,
    required this.code,
    required this.type,
    required this.classLevelId,
    required this.className,
    required this.rulingType,
    required this.pageCount,
    required this.rate,
    required this.totalStock,
    this.applicableClasses,
    this.isElective = false,
    this.class11Count = 0,
    this.class11AccCount = 0,
    this.class12Count = 0,
    this.class12AccCount = 0,
    this.electiveRegions = 'All Regions',
    this.electiveRegionCounts,
  });

  String get displayClassName =>
      (applicableClasses != null && applicableClasses!.trim().isNotEmpty)
      ? applicableClasses!
      : className;

  List<String> get classList {
    if (applicableClasses != null && applicableClasses!.trim().isNotEmpty) {
      return applicableClasses!
          .split(',')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
    }
    return [className];
  }

  Map<String, Map<String, int>> get parsedElectiveRegionCounts {
    if (electiveRegionCounts == null || electiveRegionCounts!.trim().isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecode(electiveRegionCounts!);
      if (decoded is Map) {
        final Map<String, Map<String, int>> result = {};
        decoded.forEach((key, val) {
          if (val is Map) {
            final c11 = (val['class_11'] as num? ?? val['11'] as num? ?? 0)
                .toInt();
            final c11Acc =
                (val['class_11_acc'] as num? ??
                        val['11_acc'] as num? ??
                        val['11acc'] as num? ??
                        0)
                    .toInt();
            final c12 = (val['class_12'] as num? ?? val['12'] as num? ?? 0)
                .toInt();
            final c12Acc =
                (val['class_12_acc'] as num? ??
                        val['12_acc'] as num? ??
                        val['12acc'] as num? ??
                        0)
                    .toInt();
            final rawKey = key.toString().trim();
            final lowerKey = rawKey.toLowerCase();
            String standardRegion = rawKey;
            if (lowerKey.contains('pudu')) {
              standardRegion = 'Puducherry';
            } else if (lowerKey.contains('karai')) {
              standardRegion = 'Karaikal';
            } else if (lowerKey.contains('mahe')) {
              standardRegion = 'Mahe';
            } else if (lowerKey.contains('yanam')) {
              standardRegion = 'Yanam';
            } else if (rawKey.isNotEmpty) {
              standardRegion = rawKey[0].toUpperCase() + rawKey.substring(1);
            }
            result[standardRegion] = {
              'class_11': c11,
              'class_11_acc': c11Acc,
              'class_12': c12,
              'class_12_acc': c12Acc,
            };
          }
        });
        return result;
      }
    } catch (_) {}
    return {};
  }

  factory NotebookItemModel.fromMap(Map<String, dynamic> map) {
    return NotebookItemModel(
      id: map['id'] as int,
      name: map['name'] as String,
      code: map['code'] as String,
      type: map['type'] as String,
      classLevelId: map['class_level_id'] as int,
      className: (map['class_name'] as String?) ?? 'Class',
      rulingType: map['ruling_type'] as String,
      pageCount: map['page_count'] as int,
      rate: (map['rate'] as num).toDouble(),
      totalStock: (map['total_stock'] as num? ?? 0).toInt(),
      applicableClasses: map['applicable_classes'] as String?,
      isElective: (map['is_elective'] as int? ?? 0) == 1,
      class11Count: (map['class_11_count'] as num? ?? 0).toInt(),
      class11AccCount: (map['class_11_acc_count'] as num? ?? 0).toInt(),
      class12Count: (map['class_12_count'] as num? ?? 0).toInt(),
      class12AccCount: (map['class_12_acc_count'] as num? ?? 0).toInt(),
      electiveRegions: (map['elective_regions'] as String?) ?? 'All Regions',
      electiveRegionCounts: map['elective_region_counts'] as String?,
    );
  }
}

class NotebookConfigModel {
  final int id;
  final int classLevelId;
  final String className;
  final int notebookItemId;
  final String notebookName;
  final String notebookType;
  final int quantityPerStudent;

  NotebookConfigModel({
    required this.id,
    required this.classLevelId,
    required this.className,
    required this.notebookItemId,
    required this.notebookName,
    required this.notebookType,
    required this.quantityPerStudent,
  });

  factory NotebookConfigModel.fromMap(Map<String, dynamic> map) {
    return NotebookConfigModel(
      id: map['id'] as int,
      classLevelId: map['class_level_id'] as int,
      className: (map['class_name'] as String?) ?? 'Class',
      notebookItemId: map['notebook_item_id'] as int,
      notebookName: (map['notebook_name'] as String?) ?? 'Notebook',
      notebookType: (map['notebook_type'] as String?) ?? 'Cursive',
      quantityPerStudent: map['quantity_per_student'] as int,
    );
  }
}

class NotebookDistributionModel {
  final int id;
  final int academicYearId;
  final int schoolId;
  final String schoolName;
  final int notebookItemId;
  final String notebookName;
  final String notebookType;
  final double rate;
  final int quantityPerStudent;
  final int scBeneficiaries;
  final int oebcBeneficiaries;
  final int oldStock;
  final int distributedQuantity;

  NotebookDistributionModel({
    required this.id,
    required this.academicYearId,
    required this.schoolId,
    required this.schoolName,
    required this.notebookItemId,
    required this.notebookName,
    required this.notebookType,
    required this.rate,
    required this.quantityPerStudent,
    required this.scBeneficiaries,
    required this.oebcBeneficiaries,
    required this.oldStock,
    required this.distributedQuantity,
  });

  int get targetQuantity =>
      (scBeneficiaries + oebcBeneficiaries) *
      (quantityPerStudent > 0 ? quantityPerStudent : 1);

  int get netProcurementQuantity {
    final net = targetQuantity - oldStock;
    return net > 0 ? net : 0;
  }

  int get pendingQuantity {
    final p = targetQuantity - (oldStock + distributedQuantity);
    return p > 0 ? p : 0;
  }

  double get netProcurementCost => netProcurementQuantity * rate;

  factory NotebookDistributionModel.fromMap(Map<String, dynamic> map) {
    return NotebookDistributionModel(
      id: map['id'] as int,
      academicYearId: map['academic_year_id'] as int,
      schoolId: map['school_id'] as int,
      schoolName: (map['school_name'] as String?) ?? 'School',
      notebookItemId: map['notebook_item_id'] as int,
      notebookName: (map['notebook_name'] as String?) ?? 'Notebook',
      notebookType: (map['notebook_type'] as String?) ?? 'Cursive',
      rate: (map['rate'] as num? ?? 0.0).toDouble(),
      quantityPerStudent: map['quantity_per_student'] as int? ?? 1,
      scBeneficiaries: map['sc_beneficiaries'] as int,
      oebcBeneficiaries: map['oebc_beneficiaries'] as int,
      oldStock: map['old_stock'] as int,
      distributedQuantity: map['distributed_quantity'] as int,
    );
  }
}

class NotebookRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  // Notebook Master CRUD
  Future<List<NotebookItemModel>> getNotebookItems({
    String? typeFilter,
    String? searchQuery,
    String? classFilter,
    int? classLevelId,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT ni.*, cl.name as class_name,
             COALESCE(
               (SELECT (wse.opening_stock + wse.received_stock)
                FROM warehouse_stock_entries wse 
                WHERE wse.scheme_type = 'NOTEBOOK' AND wse.item_id = ni.id 
                ORDER BY wse.id DESC LIMIT 1),
               ni.total_stock, 
               0
             ) as total_stock
      FROM notebook_items ni
      JOIN class_levels cl ON ni.class_level_id = cl.id
    ''';

    List<dynamic> args = [];
    List<String> whereClauses = [];

    if (typeFilter != null &&
        typeFilter.isNotEmpty &&
        typeFilter != 'All Types') {
      whereClauses.add('LOWER(ni.type) = LOWER(?)');
      args.add(typeFilter);
    }
    if (classLevelId != null) {
      whereClauses.add('ni.class_level_id = ?');
      args.add(classLevelId);
    } else if (classFilter != null &&
        classFilter.isNotEmpty &&
        classFilter != 'All Classes') {
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') ||
          cfLower.contains('lkg') && cfLower.contains('ukg')) {
        whereClauses.add(
          "(LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')",
        );
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        whereClauses.add("(cl.display_order BETWEEN 3 AND 7)");
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        whereClauses.add("(cl.display_order BETWEEN 8 AND 10)");
      } else if (cfLower.contains('elementary') ||
          cfLower.contains('i to viii')) {
        whereClauses.add("(cl.display_order BETWEEN 3 AND 10)");
      } else if (cfLower.contains('secondary (ix & x)') ||
          cfLower == 'secondary') {
        whereClauses.add("(cl.display_order BETWEEN 11 AND 12)");
      } else if (cfLower.contains('higher sec') ||
          cfLower.contains('xi & xii')) {
        whereClauses.add("(cl.display_order BETWEEN 13 AND 16)");
      } else {
        whereClauses.add(
          '(LOWER(cl.name) = ? OR LOWER(COALESCE(ni.applicable_classes, "")) LIKE ?)',
        );
        args.add(classFilter.toLowerCase());
        args.add('%${classFilter.toLowerCase()}%');
      }
    }
    if (searchQuery != null && searchQuery.isNotEmpty) {
      whereClauses.add(
        '(ni.name LIKE ? OR ni.code LIKE ? OR ni.ruling_type LIKE ?)',
      );
      args.addAll(['%$searchQuery%', '%$searchQuery%', '%$searchQuery%']);
    }

    if (whereClauses.isNotEmpty) {
      sql += ' WHERE ${whereClauses.join(' AND ')}';
    }
    sql += ' ORDER BY cl.display_order ASC, ni.name ASC';

    final res = await db.rawQuery(sql, args);
    return res.map((e) => NotebookItemModel.fromMap(e)).toList();
  }

  Future<int> addNotebookItem({
    required String name,
    required String code,
    required String type,
    required int classLevelId,
    required String rulingType,
    required int pageCount,
    required double rate,
    int totalStock = 0,
    String? applicableClasses,
    bool isElective = false,
    int class11Count = 0,
    int class11AccCount = 0,
    int class12Count = 0,
    int class12AccCount = 0,
    String electiveRegions = 'All Regions',
    String? electiveRegionCounts,
    List<int>? classLevelIds,
  }) async {
    final db = await _dbHelper.database;
    final nbId = await db.insert('notebook_items', {
      'name': name,
      'code': code,
      'type': type,
      'class_level_id': classLevelId,
      'ruling_type': rulingType,
      'page_count': pageCount,
      'rate': rate,
      'total_stock': totalStock,
      'applicable_classes': applicableClasses,
      'is_elective': isElective ? 1 : 0,
      'class_11_count': class11Count,
      'class_11_acc_count': class11AccCount,
      'class_12_count': class12Count,
      'class_12_acc_count': class12AccCount,
      'elective_regions': electiveRegions,
      'elective_region_counts': electiveRegionCounts,
    });

    final effectiveClassIds =
        (classLevelIds != null && classLevelIds.isNotEmpty)
        ? classLevelIds
        : [classLevelId];
    for (var cId in effectiveClassIds) {
      await saveNotebookConfiguration(
        classLevelId: cId,
        notebookItemId: nbId,
        quantityPerStudent: 1,
      );
    }

    return nbId;
  }

  Future<int> updateNotebookItem({
    required int id,
    required String name,
    required String code,
    required String type,
    required int classLevelId,
    required String rulingType,
    required int pageCount,
    required double rate,
    int totalStock = 0,
    String? applicableClasses,
    bool isElective = false,
    int class11Count = 0,
    int class11AccCount = 0,
    int class12Count = 0,
    int class12AccCount = 0,
    String electiveRegions = 'All Regions',
    String? electiveRegionCounts,
    List<int>? classLevelIds,
  }) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'notebook_items',
      {
        'name': name,
        'code': code,
        'type': type,
        'class_level_id': classLevelId,
        'ruling_type': rulingType,
        'page_count': pageCount,
        'rate': rate,
        'total_stock': totalStock,
        'applicable_classes': applicableClasses,
        'is_elective': isElective ? 1 : 0,
        'class_11_count': class11Count,
        'class_11_acc_count': class11AccCount,
        'class_12_count': class12Count,
        'class_12_acc_count': class12AccCount,
        'elective_regions': electiveRegions,
        'elective_region_counts': electiveRegionCounts,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    if (classLevelIds != null && classLevelIds.isNotEmpty) {
      for (var cId in classLevelIds) {
        await saveNotebookConfiguration(
          classLevelId: cId,
          notebookItemId: id,
          quantityPerStudent: 1,
        );
      }
    }

    return res;
  }

  Future<int> deleteNotebookItem(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('notebook_items', where: 'id = ?', whereArgs: [id]);
  }

  // Notebook Configuration Rules
  Future<List<NotebookConfigModel>> getNotebookConfigurations() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT nc.*, cl.name as class_name, ni.name as notebook_name, ni.type as notebook_type
      FROM notebook_configurations nc
      JOIN class_levels cl ON nc.class_level_id = cl.id
      JOIN notebook_items ni ON nc.notebook_item_id = ni.id
      ORDER BY cl.display_order ASC, ni.name ASC
    ''';
    final res = await db.rawQuery(sql);
    return res.map((e) => NotebookConfigModel.fromMap(e)).toList();
  }

  Future<void> saveNotebookConfiguration({
    required int classLevelId,
    required int notebookItemId,
    required int quantityPerStudent,
  }) async {
    final db = await _dbHelper.database;
    final exist = await db.query(
      'notebook_configurations',
      where: 'class_level_id = ? AND notebook_item_id = ?',
      whereArgs: [classLevelId, notebookItemId],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'notebook_configurations',
        {'quantity_per_student': quantityPerStudent},
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert('notebook_configurations', {
        'class_level_id': classLevelId,
        'notebook_item_id': notebookItemId,
        'quantity_per_student': quantityPerStudent,
      });
    }
  }

  Future<int> deleteNotebookConfiguration(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'notebook_configurations',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Notebook Distribution Registry
  Future<List<NotebookDistributionModel>> getNotebookDistributions({
    required int academicYearId,
    String? typeFilter,
    int? schoolId,
    String? schoolFilter,
    int? classLevelId,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT nd.*, s.name as school_name, ni.name as notebook_name, ni.type as notebook_type, ni.rate,
             COALESCE(nc.quantity_per_student, 1) as quantity_per_student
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
    if (typeFilter != null &&
        typeFilter.isNotEmpty &&
        typeFilter != 'All Types') {
      sql += ' AND ni.type = ?';
      args.add(typeFilter);
    }
    if (schoolId != null) {
      sql += ' AND nd.school_id = ?';
      args.add(schoolId);
    } else if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      args.add(schoolFilter);
    }
    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      args.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      args.add(zoneFilter);
    }
    if (classLevelId != null) {
      sql += ' AND ni.class_level_id = ?';
      args.add(classLevelId);
    } else if (classFilter != null &&
        classFilter.isNotEmpty &&
        classFilter != 'All Classes') {
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') ||
          cfLower.contains('lkg') && cfLower.contains('ukg')) {
        sql +=
            " AND (LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        sql += " AND (cl.display_order BETWEEN 3 AND 7)";
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        sql += " AND (cl.display_order BETWEEN 8 AND 10)";
      } else if (cfLower.contains('elementary') ||
          cfLower.contains('i to viii')) {
        sql += " AND (cl.display_order BETWEEN 3 AND 10)";
      } else if (cfLower.contains('secondary (ix & x)') ||
          cfLower == 'secondary') {
        sql += " AND (cl.display_order BETWEEN 11 AND 12)";
      } else if (cfLower.contains('higher sec') ||
          cfLower.contains('xi & xii')) {
        sql += " AND (cl.display_order BETWEEN 13 AND 16)";
      } else {
        sql +=
            ' AND (LOWER(cl.name) = ? OR LOWER(COALESCE(ni.applicable_classes, "")) LIKE ?)';
        args.add(classFilter.toLowerCase());
        args.add('%${classFilter.toLowerCase()}%');
      }
    }
    sql += ' ORDER BY s.name ASC, ni.name ASC';

    final res = await db.rawQuery(sql, args);
    return res.map((e) => NotebookDistributionModel.fromMap(e)).toList();
  }

  Future<void> saveNotebookDistribution({
    required int academicYearId,
    required int schoolId,
    required int notebookItemId,
    required int scBeneficiaries,
    required int oebcBeneficiaries,
    required int oldStock,
    required int distributedQuantity,
  }) async {
    final db = await _dbHelper.database;
    final exist = await db.query(
      'notebook_distributions',
      where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
      whereArgs: [academicYearId, schoolId, notebookItemId],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'notebook_distributions',
        {
          'sc_beneficiaries': scBeneficiaries,
          'oebc_beneficiaries': oebcBeneficiaries,
          'old_stock': oldStock,
          'distributed_quantity': distributedQuantity,
        },
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert('notebook_distributions', {
        'academic_year_id': academicYearId,
        'school_id': schoolId,
        'notebook_item_id': notebookItemId,
        'sc_beneficiaries': scBeneficiaries,
        'oebc_beneficiaries': oebcBeneficiaries,
        'old_stock': oldStock,
        'distributed_quantity': distributedQuantity,
      });
    }
  }

  Future<int> deleteNotebookDistribution(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'notebook_distributions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<Map<int, Map<String, dynamic>>> getNotebookWarehouseStockSummary(
    int academicYearId, {
    String? typeFilter,
  }) async {
    final db = await _dbHelper.database;
    final items = await getNotebookItems(typeFilter: typeFilter);
    final dists = await db.rawQuery(
      '''
      SELECT notebook_item_id, SUM(sc_beneficiaries + oebc_beneficiaries) as total_target, SUM(distributed_quantity) as total_dist
      FROM notebook_distributions
      WHERE academic_year_id = ?
      GROUP BY notebook_item_id
    ''',
      [academicYearId],
    );

    final Map<int, Map<String, dynamic>> result = {};
    for (var nb in items) {
      final match = dists.firstWhere(
        (d) => d['notebook_item_id'] == nb.id,
        orElse: () => {},
      );
      final totalTarget = (match['total_target'] as num? ?? 0).toInt();
      final totalDist = (match['total_dist'] as num? ?? 0).toInt();
      final available = nb.totalStock - totalDist;
      result[nb.id] = {
        'item_id': nb.id,
        'item_name': nb.name,
        'total_stock': nb.totalStock,
        'allocated_qty': totalTarget,
        'distributed_qty': totalDist,
        'available_stock': available > 0 ? available : 0,
      };
    }
    return result;
  }

  Future<int> bulkDeleteNotebookItems(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'notebook_items',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> bulkDeleteNotebookConfigurations(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'notebook_configurations',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> bulkDeleteNotebookDistributions(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'notebook_distributions',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}
