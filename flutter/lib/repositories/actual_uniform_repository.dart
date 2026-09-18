import '../database/database_helper.dart';

class ActualUniformDistributionModel {
  final int id;
  final int academicYearId;
  final int schoolId;
  final String schoolName;
  final int uniformItemId;
  final String itemName;
  final String itemCode;
  final int targetQty;
  final int oldStock;
  final int receivedQty;
  final int distributedQty;
  final double actualClothCost;
  final double actualStitchingCost;
  final String status;

  ActualUniformDistributionModel({
    required this.id,
    required this.academicYearId,
    required this.schoolId,
    required this.schoolName,
    required this.uniformItemId,
    required this.itemName,
    required this.itemCode,
    required this.targetQty,
    required this.oldStock,
    required this.receivedQty,
    required this.distributedQty,
    required this.actualClothCost,
    required this.actualStitchingCost,
    this.status = 'DRAFT',
  });

  int get netProcurementRequired =>
      (targetQty - oldStock) > 0 ? (targetQty - oldStock) : 0;
  int get closingStock =>
      (oldStock + receivedQty - distributedQty) > 0
          ? (oldStock + receivedQty - distributedQty)
          : 0;
  double get totalActualExpenditure => actualClothCost + actualStitchingCost;
}

class ActualUniformRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<Map<int, ({double clothCost, double stitchingCost})>> getActualUniformPrices(int academicYearId) async {
    final db = await _dbHelper.database;
    final res = await db.query(
      'actual_uniform_prices',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );
    final Map<int, ({double clothCost, double stitchingCost})> prices = {};
    for (var r in res) {
      final itemId = r['uniform_item_id'] as int;
      final cloth = (r['actual_cloth_cost'] as num? ?? 0.0).toDouble();
      final stitch = (r['actual_stitching_cost'] as num? ?? 0.0).toDouble();
      prices[itemId] = (clothCost: cloth, stitchingCost: stitch);
    }
    return prices;
  }

  Future<void> setActualUniformPrice({
    required int academicYearId,
    required int uniformItemId,
    required double clothCost,
    required double stitchingCost,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final existing = await db.query(
      'actual_uniform_prices',
      where: 'academic_year_id = ? AND uniform_item_id = ?',
      whereArgs: [academicYearId, uniformItemId],
    );
    if (existing.isNotEmpty) {
      await db.update(
        'actual_uniform_prices',
        {
          'actual_cloth_cost': clothCost,
          'actual_stitching_cost': stitchingCost,
          'effective_date': now,
        },
        where: 'academic_year_id = ? AND uniform_item_id = ?',
        whereArgs: [academicYearId, uniformItemId],
      );
    } else {
      await db.insert('actual_uniform_prices', {
        'academic_year_id': academicYearId,
        'uniform_item_id': uniformItemId,
        'actual_cloth_cost': clothCost,
        'actual_stitching_cost': stitchingCost,
        'effective_date': now,
      });
    }
  }

  Future<List<ActualUniformDistributionModel>> getActualDistributions({
    required int academicYearId,
    int? schoolId,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT 
        aud.*, 
        s.name as school_name, 
        ui.name as item_name, 
        ui.code as item_code,
        COALESCE(NULLIF(aud.actual_cloth_cost, 0.0), aup.actual_cloth_cost, 0.0) as resolved_cloth_cost,
        COALESCE(NULLIF(aud.actual_stitching_cost, 0.0), aup.actual_stitching_cost, 0.0) as resolved_stitching_cost
      FROM actual_uniform_distributions aud
      JOIN schools s ON aud.school_id = s.id
      JOIN uniform_items ui ON aud.uniform_item_id = ui.id
      LEFT JOIN actual_uniform_prices aup ON (aup.uniform_item_id = ui.id AND aup.academic_year_id = aud.academic_year_id)
      WHERE aud.academic_year_id = ?
    ''';

    List<dynamic> args = [academicYearId];
    if (schoolId != null) {
      sql += ' AND aud.school_id = ?';
      args.add(schoolId);
    }

    final res = await db.rawQuery(sql, args);
    return res.map((r) {
      return ActualUniformDistributionModel(
        id: r['id'] as int,
        academicYearId: r['academic_year_id'] as int,
        schoolId: r['school_id'] as int,
        schoolName: (r['school_name'] as String?) ?? 'Unknown',
        uniformItemId: r['uniform_item_id'] as int,
        itemName: (r['item_name'] as String?) ?? 'Unknown',
        itemCode: (r['item_code'] as String?) ?? '',
        targetQty: r['target_qty'] as int? ?? 0,
        oldStock: r['old_stock'] as int? ?? 0,
        receivedQty: r['received_qty'] as int? ?? 0,
        distributedQty: r['distributed_qty'] as int? ?? 0,
        actualClothCost: (r['resolved_cloth_cost'] as num? ?? (r['actual_cloth_cost'] as num? ?? 0.0)).toDouble(),
        actualStitchingCost: (r['resolved_stitching_cost'] as num? ?? (r['actual_stitching_cost'] as num? ?? 0.0)).toDouble(),
        status: (r['status'] as String?) ?? 'DRAFT',
      );
    }).toList();
  }

  Future<void> saveActualDistribution({
    required int academicYearId,
    required int schoolId,
    required int uniformItemId,
    required int targetQty,
    required int oldStock,
    required int receivedQty,
    required int distributedQty,
    required double actualClothCost,
    required double actualStitchingCost,
    String status = 'DRAFT',
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final existing = await db.query(
      'actual_uniform_distributions',
      where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
      whereArgs: [academicYearId, schoolId, uniformItemId],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'actual_uniform_distributions',
        {
          'target_qty': targetQty,
          'old_stock': oldStock,
          'received_qty': receivedQty,
          'distributed_qty': distributedQty,
          'actual_cloth_cost': actualClothCost,
          'actual_stitching_cost': actualStitchingCost,
          'status': status,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('actual_uniform_distributions', {
        'academic_year_id': academicYearId,
        'school_id': schoolId,
        'uniform_item_id': uniformItemId,
        'target_qty': targetQty,
        'old_stock': oldStock,
        'received_qty': receivedQty,
        'distributed_qty': distributedQty,
        'actual_cloth_cost': actualClothCost,
        'actual_stitching_cost': actualStitchingCost,
        'status': status,
        'created_at': now,
        'updated_at': now,
      });
    }
  }

  /// Bulk updates actual cloth and stitching costs for uniform items across schools.
  Future<void> bulkUpdateActualUniformCosts({
    required int academicYearId,
    required Map<int, ({double clothCost, double stitchingCost})> itemCosts,
    bool applyToAllSchools = true,
    int? schoolId,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (var entry in itemCosts.entries) {
        final itemId = entry.key;
        final cloth = entry.value.clothCost;
        final stitch = entry.value.stitchingCost;

        // 1. Update year master uniform price
        final pExisting = await txn.query(
          'actual_uniform_prices',
          where: 'academic_year_id = ? AND uniform_item_id = ?',
          whereArgs: [academicYearId, itemId],
        );
        if (pExisting.isNotEmpty) {
          await txn.update(
            'actual_uniform_prices',
            {
              'actual_cloth_cost': cloth,
              'actual_stitching_cost': stitch,
              'effective_date': now,
            },
            where: 'academic_year_id = ? AND uniform_item_id = ?',
            whereArgs: [academicYearId, itemId],
          );
        } else {
          await txn.insert('actual_uniform_prices', {
            'academic_year_id': academicYearId,
            'uniform_item_id': itemId,
            'actual_cloth_cost': cloth,
            'actual_stitching_cost': stitch,
            'effective_date': now,
          });
        }

        // 2. Update distributions
        if (applyToAllSchools) {
          await txn.update(
            'actual_uniform_distributions',
            {
              'actual_cloth_cost': cloth,
              'actual_stitching_cost': stitch,
              'updated_at': now,
            },
            where: 'academic_year_id = ? AND uniform_item_id = ?',
            whereArgs: [academicYearId, itemId],
          );
        } else if (schoolId != null) {
          await txn.update(
            'actual_uniform_distributions',
            {
              'actual_cloth_cost': cloth,
              'actual_stitching_cost': stitch,
              'updated_at': now,
            },
            where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
            whereArgs: [academicYearId, schoolId, itemId],
          );
        }
      }
    });
  }

  /// Bulk deletes actual distributions for selected uniform items.
  Future<int> bulkDeleteActualUniformDistributions({
    required int academicYearId,
    required List<int> uniformItemIds,
    int? schoolId,
    bool allSchools = false,
  }) async {
    if (uniformItemIds.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(uniformItemIds.length, '?').join(',');

    if (allSchools || schoolId == null) {
      return await db.delete(
        'actual_uniform_distributions',
        where: 'academic_year_id = ? AND uniform_item_id IN ($placeholders)',
        whereArgs: [academicYearId, ...uniformItemIds],
      );
    } else {
      return await db.delete(
        'actual_uniform_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id IN ($placeholders)',
        whereArgs: [academicYearId, schoolId, ...uniformItemIds],
      );
    }
  }
}
