import '../database/database_helper.dart';

class ActualNotebookDistributionModel {
  final int id;
  final int academicYearId;
  final int schoolId;
  final String schoolName;
  final int notebookItemId;
  final String notebookName;
  final String notebookCode;
  final String notebookType;
  final double standardRate;
  final double actualRate;
  final int scBeneficiaries;
  final int oebcBeneficiaries;
  final int oldStock;
  final int receivedQuantity;
  final int distributedQuantity;
  final String status;

  ActualNotebookDistributionModel({
    required this.id,
    required this.academicYearId,
    required this.schoolId,
    required this.schoolName,
    required this.notebookItemId,
    required this.notebookName,
    required this.notebookCode,
    required this.notebookType,
    required this.standardRate,
    required this.actualRate,
    required this.scBeneficiaries,
    required this.oebcBeneficiaries,
    required this.oldStock,
    required this.receivedQuantity,
    required this.distributedQuantity,
    this.status = 'DRAFT',
  });

  int get targetQuantity => scBeneficiaries + oebcBeneficiaries;
  int get netProcurementRequired =>
      (targetQuantity - oldStock) > 0 ? (targetQuantity - oldStock) : 0;
  int get closingStock =>
      (oldStock + receivedQuantity - distributedQuantity) > 0
          ? (oldStock + receivedQuantity - distributedQuantity)
          : 0;

  double get effectiveRate => actualRate > 0.0 ? actualRate : standardRate;
  double get totalTargetCost => targetQuantity * effectiveRate;
  double get totalActualExpenditure => distributedQuantity * effectiveRate;
}

class ActualNotebookRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<Map<int, double>> getActualNotebookPrices(int academicYearId) async {
    final db = await _dbHelper.database;
    final res = await db.query(
      'actual_notebook_prices',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );
    final Map<int, double> prices = {};
    for (var r in res) {
      final itemId = r['notebook_item_id'] as int;
      final rate = (r['actual_rate'] as num? ?? 0.0).toDouble();
      prices[itemId] = rate;
    }
    return prices;
  }

  Future<void> setActualNotebookPrice({
    required int academicYearId,
    required int notebookItemId,
    required double actualRate,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final existing = await db.query(
      'actual_notebook_prices',
      where: 'academic_year_id = ? AND notebook_item_id = ?',
      whereArgs: [academicYearId, notebookItemId],
    );
    if (existing.isNotEmpty) {
      await db.update(
        'actual_notebook_prices',
        {'actual_rate': actualRate, 'effective_date': now},
        where: 'academic_year_id = ? AND notebook_item_id = ?',
        whereArgs: [academicYearId, notebookItemId],
      );
    } else {
      await db.insert('actual_notebook_prices', {
        'academic_year_id': academicYearId,
        'notebook_item_id': notebookItemId,
        'actual_rate': actualRate,
        'effective_date': now,
      });
    }
  }

  Future<List<ActualNotebookDistributionModel>> getActualDistributions({
    required int academicYearId,
    int? schoolId,
    String? schoolFilter,
    String? classFilter,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT 
        and_tbl.*, 
        s.name as school_name, 
        ni.name as notebook_name, 
        ni.code as notebook_code,
        ni.type as notebook_type,
        ni.rate as standard_rate,
        COALESCE(NULLIF(and_tbl.actual_rate, 0.0), anp.actual_rate, ni.rate) as resolved_actual_rate
      FROM actual_notebook_distributions and_tbl
      JOIN schools s ON and_tbl.school_id = s.id
      JOIN notebook_items ni ON and_tbl.notebook_item_id = ni.id
      JOIN class_levels cl ON ni.class_level_id = cl.id
      LEFT JOIN actual_notebook_prices anp ON (anp.notebook_item_id = ni.id AND anp.academic_year_id = and_tbl.academic_year_id)
      WHERE and_tbl.academic_year_id = ?
    ''';

    List<dynamic> args = [academicYearId];
    if (schoolId != null) {
      sql += ' AND and_tbl.school_id = ?';
      args.add(schoolId);
    } else if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      args.add(schoolFilter);
    }
    if (classFilter != null && classFilter.isNotEmpty && classFilter != 'All Classes') {
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') || cfLower.contains('lkg') && cfLower.contains('ukg')) {
        sql += " AND (LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        sql += " AND (cl.display_order BETWEEN 3 AND 7)";
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        sql += " AND (cl.display_order BETWEEN 8 AND 10)";
      } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
        sql += " AND (cl.display_order BETWEEN 3 AND 10)";
      } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
        sql += " AND (cl.display_order BETWEEN 11 AND 12)";
      } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
        sql += " AND (cl.display_order BETWEEN 13 AND 16)";
      } else {
        sql += ' AND (LOWER(cl.name) = ? OR LOWER(COALESCE(ni.applicable_classes, "")) LIKE ?)';
        args.add(classFilter.toLowerCase());
        args.add('%${classFilter.toLowerCase()}%');
      }
    }

    final res = await db.rawQuery(sql, args);
    return res.map((r) {
      return ActualNotebookDistributionModel(
        id: r['id'] as int,
        academicYearId: r['academic_year_id'] as int,
        schoolId: r['school_id'] as int,
        schoolName: (r['school_name'] as String?) ?? 'Unknown',
        notebookItemId: r['notebook_item_id'] as int,
        notebookName: (r['notebook_name'] as String?) ?? 'Unknown',
        notebookCode: (r['notebook_code'] as String?) ?? '',
        notebookType: (r['notebook_type'] as String?) ?? 'Exercise',
        standardRate: (r['standard_rate'] as num? ?? 0.0).toDouble(),
        actualRate: (r['resolved_actual_rate'] as num? ?? 0.0).toDouble(),
        scBeneficiaries: r['sc_beneficiaries'] as int? ?? 0,
        oebcBeneficiaries: r['oebc_beneficiaries'] as int? ?? 0,
        oldStock: r['old_stock'] as int? ?? 0,
        receivedQuantity: r['received_quantity'] as int? ?? 0,
        distributedQuantity: r['distributed_quantity'] as int? ?? 0,
        status: (r['status'] as String?) ?? 'DRAFT',
      );
    }).toList();
  }

  Future<void> saveActualDistribution({
    required int academicYearId,
    required int schoolId,
    required int notebookItemId,
    required int scBeneficiaries,
    required int oebcBeneficiaries,
    required int oldStock,
    required int receivedQuantity,
    required int distributedQuantity,
    double? actualRate,
    String status = 'DRAFT',
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final existing = await db.query(
      'actual_notebook_distributions',
      where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
      whereArgs: [academicYearId, schoolId, notebookItemId],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'actual_notebook_distributions',
        {
          'sc_beneficiaries': scBeneficiaries,
          'oebc_beneficiaries': oebcBeneficiaries,
          'old_stock': oldStock,
          'received_quantity': receivedQuantity,
          'distributed_quantity': distributedQuantity,
          if (actualRate != null) 'actual_rate': actualRate,
          'status': status,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('actual_notebook_distributions', {
        'academic_year_id': academicYearId,
        'school_id': schoolId,
        'notebook_item_id': notebookItemId,
        'sc_beneficiaries': scBeneficiaries,
        'oebc_beneficiaries': oebcBeneficiaries,
        'old_stock': oldStock,
        'received_quantity': receivedQuantity,
        'distributed_quantity': distributedQuantity,
        'actual_rate': actualRate ?? 0.0,
        'status': status,
        'created_at': now,
        'updated_at': now,
      });
    }
  }

  /// Bulk updates actual rates for notebook items.
  /// If [applyToAllSchools] is true, it updates all distribution records for that academic year
  /// and sets the persistent actual notebook price.
  Future<void> bulkUpdateActualNotebookRates({
    required int academicYearId,
    required Map<int, double> itemRates,
    bool applyToAllSchools = true,
    int? schoolId,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (var entry in itemRates.entries) {
        final itemId = entry.key;
        final rate = entry.value;

        // 1. Update year master rate
        final pExisting = await txn.query(
          'actual_notebook_prices',
          where: 'academic_year_id = ? AND notebook_item_id = ?',
          whereArgs: [academicYearId, itemId],
        );
        if (pExisting.isNotEmpty) {
          await txn.update(
            'actual_notebook_prices',
            {'actual_rate': rate, 'effective_date': now},
            where: 'academic_year_id = ? AND notebook_item_id = ?',
            whereArgs: [academicYearId, itemId],
          );
        } else {
          await txn.insert('actual_notebook_prices', {
            'academic_year_id': academicYearId,
            'notebook_item_id': itemId,
            'actual_rate': rate,
            'effective_date': now,
          });
        }

        // 2. Update distributions
        if (applyToAllSchools) {
          await txn.update(
            'actual_notebook_distributions',
            {'actual_rate': rate, 'updated_at': now},
            where: 'academic_year_id = ? AND notebook_item_id = ?',
            whereArgs: [academicYearId, itemId],
          );
        } else if (schoolId != null) {
          await txn.update(
            'actual_notebook_distributions',
            {'actual_rate': rate, 'updated_at': now},
            where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
            whereArgs: [academicYearId, schoolId, itemId],
          );
        }
      }
    });
  }

  /// Bulk deletes actual distributions for selected notebook items.
  /// If [allSchools] is true, deletes across all schools for the academic year.
  /// Otherwise deletes for the specific [schoolId].
  Future<int> bulkDeleteActualNotebookDistributions({
    required int academicYearId,
    required List<int> notebookItemIds,
    int? schoolId,
    bool allSchools = false,
  }) async {
    if (notebookItemIds.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(notebookItemIds.length, '?').join(',');

    if (allSchools || schoolId == null) {
      return await db.delete(
        'actual_notebook_distributions',
        where: 'academic_year_id = ? AND notebook_item_id IN ($placeholders)',
        whereArgs: [academicYearId, ...notebookItemIds],
      );
    } else {
      return await db.delete(
        'actual_notebook_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id IN ($placeholders)',
        whereArgs: [academicYearId, schoolId, ...notebookItemIds],
      );
    }
  }
}
