import '../database/database_helper.dart';

class ActualTextbookDistributionModel {
  final int id;
  final int academicYearId;
  final int schoolId;
  final String schoolName;
  final int textbookId;
  final String textbookName;
  final String syllabus;
  final double standardRate;
  final double actualRate;
  final int scBeneficiaries;
  final int oebcBeneficiaries;
  final int oldStock;
  final int receivedQuantity;
  final int distributedQuantity;
  final String? className;
  final bool crossSyllabus;
  final String status;

  ActualTextbookDistributionModel({
    required this.id,
    required this.academicYearId,
    required this.schoolId,
    required this.schoolName,
    required this.textbookId,
    required this.textbookName,
    required this.syllabus,
    required this.standardRate,
    required this.actualRate,
    required this.scBeneficiaries,
    required this.oebcBeneficiaries,
    required this.oldStock,
    required this.receivedQuantity,
    required this.distributedQuantity,
    this.className,
    this.crossSyllabus = false,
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

class ActualTextbookRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<double?> getActualBookPrice({
    required int academicYearId,
    required int textbookId,
  }) async {
    final db = await _dbHelper.database;
    final res = await db.query(
      'actual_textbook_prices',
      where: 'academic_year_id = ? AND textbook_id = ?',
      whereArgs: [academicYearId, textbookId],
    );
    if (res.isNotEmpty) {
      return (res.first['actual_rate'] as num? ?? 0.0).toDouble();
    }
    return null;
  }

  Future<void> setActualBookPrice({
    required int academicYearId,
    required int textbookId,
    required double actualRate,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final existing = await db.query(
      'actual_textbook_prices',
      where: 'academic_year_id = ? AND textbook_id = ?',
      whereArgs: [academicYearId, textbookId],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'actual_textbook_prices',
        {'actual_rate': actualRate, 'effective_date': now},
        where: 'academic_year_id = ? AND textbook_id = ?',
        whereArgs: [academicYearId, textbookId],
      );
    } else {
      await db.insert('actual_textbook_prices', {
        'academic_year_id': academicYearId,
        'textbook_id': textbookId,
        'actual_rate': actualRate,
        'effective_date': now,
      });
    }
  }

  Future<List<ActualTextbookDistributionModel>> getActualDistributions({
    required int academicYearId,
    int? schoolId,
    String? schoolFilter,
    String? classFilter,
    String? syllabus,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT 
        atd.*, 
        s.name as school_name, 
        t.name as textbook_name, 
        t.syllabus, 
        t.rate as standard_rate,
        COALESCE(atp.actual_rate, t.rate) as resolved_actual_rate
      FROM actual_textbook_distributions atd
      JOIN schools s ON atd.school_id = s.id
      JOIN textbooks t ON atd.textbook_id = t.id
      JOIN class_levels cl ON t.class_level_id = cl.id
      LEFT JOIN actual_textbook_prices atp ON (atp.textbook_id = t.id AND atp.academic_year_id = atd.academic_year_id)
      WHERE atd.academic_year_id = ?
    ''';

    List<dynamic> args = [academicYearId];
    if (schoolId != null) {
      sql += ' AND atd.school_id = ?';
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
        sql += ' AND (LOWER(cl.name) = ? OR LOWER(COALESCE(t.applicable_classes, "")) LIKE ?)';
        args.add(classFilter.toLowerCase());
        args.add('%${classFilter.toLowerCase()}%');
      }
    }
    if (syllabus != null && syllabus.isNotEmpty) {
      sql += ' AND t.syllabus = ?';
      args.add(syllabus);
    }

    final res = await db.rawQuery(sql, args);
    return res.map((r) {
      return ActualTextbookDistributionModel(
        id: r['id'] as int,
        academicYearId: r['academic_year_id'] as int,
        schoolId: r['school_id'] as int,
        schoolName: (r['school_name'] as String?) ?? 'Unknown',
        textbookId: r['textbook_id'] as int,
        textbookName: (r['textbook_name'] as String?) ?? 'Unknown',
        syllabus: (r['syllabus'] as String?) ?? 'NCERT',
        standardRate: (r['standard_rate'] as num? ?? 0.0).toDouble(),
        actualRate: (r['resolved_actual_rate'] as num? ?? 0.0).toDouble(),
        scBeneficiaries: r['sc_beneficiaries'] as int? ?? 0,
        oebcBeneficiaries: r['oebc_beneficiaries'] as int? ?? 0,
        oldStock: r['old_stock'] as int? ?? 0,
        receivedQuantity: r['received_quantity'] as int? ?? 0,
        distributedQuantity: r['distributed_quantity'] as int? ?? 0,
        className: r['class_name'] as String?,
        crossSyllabus: (r['cross_syllabus'] as int? ?? 0) == 1,
        status: (r['status'] as String?) ?? 'DRAFT',
      );
    }).toList();
  }

  Future<void> saveActualDistribution({
    required int academicYearId,
    required int schoolId,
    required int textbookId,
    required int scBeneficiaries,
    required int oebcBeneficiaries,
    required int oldStock,
    required int receivedQuantity,
    required int distributedQuantity,
    double? actualRate,
    String? className,
    bool crossSyllabus = false,
    String status = 'DRAFT',
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final existing = await db.query(
      'actual_textbook_distributions',
      where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
      whereArgs: [academicYearId, schoolId, textbookId],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'actual_textbook_distributions',
        {
          'sc_beneficiaries': scBeneficiaries,
          'oebc_beneficiaries': oebcBeneficiaries,
          'old_stock': oldStock,
          'received_quantity': receivedQuantity,
          'distributed_quantity': distributedQuantity,
          if (actualRate != null) 'actual_rate': actualRate,
          if (className != null) 'class_name': className,
          'cross_syllabus': crossSyllabus ? 1 : 0,
          'status': status,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('actual_textbook_distributions', {
        'academic_year_id': academicYearId,
        'school_id': schoolId,
        'textbook_id': textbookId,
        'sc_beneficiaries': scBeneficiaries,
        'oebc_beneficiaries': oebcBeneficiaries,
        'old_stock': oldStock,
        'received_quantity': receivedQuantity,
        'distributed_quantity': distributedQuantity,
        'actual_rate': actualRate ?? 0.0,
        'class_name': className,
        'cross_syllabus': crossSyllabus ? 1 : 0,
        'status': status,
        'created_at': now,
        'updated_at': now,
      });
    }
  }

  /// Bulk updates actual prices for textbook items.
  /// If [applyToAllSchools] is true, updates all school distribution records in the academic year.
  Future<void> bulkUpdateActualTextbookPrices({
    required int academicYearId,
    required Map<int, double> bookPrices,
    bool applyToAllSchools = true,
    int? schoolId,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (var entry in bookPrices.entries) {
        final tbId = entry.key;
        final rate = entry.value;

        // 1. Update year master book price
        final pExisting = await txn.query(
          'actual_textbook_prices',
          where: 'academic_year_id = ? AND textbook_id = ?',
          whereArgs: [academicYearId, tbId],
        );
        if (pExisting.isNotEmpty) {
          await txn.update(
            'actual_textbook_prices',
            {'actual_rate': rate, 'effective_date': now},
            where: 'academic_year_id = ? AND textbook_id = ?',
            whereArgs: [academicYearId, tbId],
          );
        } else {
          await txn.insert('actual_textbook_prices', {
            'academic_year_id': academicYearId,
            'textbook_id': tbId,
            'actual_rate': rate,
            'effective_date': now,
          });
        }

        // 2. Update distributions
        if (applyToAllSchools) {
          await txn.update(
            'actual_textbook_distributions',
            {'actual_rate': rate, 'updated_at': now},
            where: 'academic_year_id = ? AND textbook_id = ?',
            whereArgs: [academicYearId, tbId],
          );
        } else if (schoolId != null) {
          await txn.update(
            'actual_textbook_distributions',
            {'actual_rate': rate, 'updated_at': now},
            where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
            whereArgs: [academicYearId, schoolId, tbId],
          );
        }
      }
    });
  }

  /// Bulk deletes actual distributions for selected textbook items.
  Future<int> bulkDeleteActualTextbookDistributions({
    required int academicYearId,
    required List<int> textbookIds,
    int? schoolId,
    bool allSchools = false,
  }) async {
    if (textbookIds.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(textbookIds.length, '?').join(',');

    if (allSchools || schoolId == null) {
      return await db.delete(
        'actual_textbook_distributions',
        where: 'academic_year_id = ? AND textbook_id IN ($placeholders)',
        whereArgs: [academicYearId, ...textbookIds],
      );
    } else {
      return await db.delete(
        'actual_textbook_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND textbook_id IN ($placeholders)',
        whereArgs: [academicYearId, schoolId, ...textbookIds],
      );
    }
  }
}
