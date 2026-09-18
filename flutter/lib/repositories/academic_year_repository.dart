import '../database/database_helper.dart';
import '../services/actual_stock_service.dart';

class AcademicYear {
  final int id;
  final String name;
  final String? startDate;
  final String? endDate;
  final bool isActive;
  final bool isArchived;

  AcademicYear({
    required this.id,
    required this.name,
    this.startDate,
    this.endDate,
    required this.isActive,
    required this.isArchived,
  });

  factory AcademicYear.fromMap(Map<String, dynamic> map) {
    return AcademicYear(
      id: map['id'] as int,
      name: map['name'] as String,
      startDate: map['start_date'] as String?,
      endDate: map['end_date'] as String?,
      isActive: (map['is_active'] as int) == 1,
      isArchived: (map['is_archived'] as int) == 1,
    );
  }
}

class AcademicYearRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<AcademicYear>> getAllAcademicYears() async {
    final db = await _dbHelper.database;
    final res = await db.query('academic_years', orderBy: 'id DESC');
    return res.map((e) => AcademicYear.fromMap(e)).toList();
  }

  Future<AcademicYear?> getActiveAcademicYear() async {
    final db = await _dbHelper.database;
    final res = await db.query(
      'academic_years',
      where: 'is_active = 1',
      limit: 1,
    );
    if (res.isNotEmpty) {
      return AcademicYear.fromMap(res.first);
    }
    return null;
  }

  Future<int> addAcademicYear(
    String name,
    String startDate,
    String endDate,
  ) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    // 1. Prevent duplicate academic year creation
    final existing = await db.query(
      'academic_years',
      where: 'LOWER(name) = LOWER(?)',
      whereArgs: [name.trim()],
    );
    if (existing.isNotEmpty) {
      throw ArgumentError('Academic Year "$name" already exists.');
    }

    final activePrev = await getActiveAcademicYear();

    final ayId = await db.insert('academic_years', {
      'name': name.trim(),
      'start_date': startDate.trim(),
      'end_date': endDate.trim(),
      'is_active': 0,
      'is_archived': 0,
      'created_at': now,
      'updated_at': now,
    });

    // 2. Initialize fresh budget records for the new academic year (both Estimation and Actual start clean)
    await db.insert('global_budgets', {
      'academic_year_id': ayId,
      'cloth_budget': 0.0,
      'stitching_budget': 0.0,
      'ncert_books': 0.0,
      'samacheer_books': 0.0,
      'ncert_notes': 0.0,
      'samacheer_notes': 0.0,
    });

    await db.insert('actual_budgets', {
      'academic_year_id': ayId,
      'cloth_budget': 0.0,
      'stitching_budget': 0.0,
      'ncert_books': 0.0,
      'samacheer_books': 0.0,
      'ncert_notes': 0.0,
      'samacheer_notes': 0.0,
      'created_at': now,
      'updated_at': now,
    });

    await db.insert('actual_year_closures', {
      'academic_year_id': ayId,
      'status': 'DRAFT',
    });

    // 3. Perform independent stock carry-forward from previous active session (if any)
    if (activePrev != null) {
      // 3A. Estimation stock carry-forward (existing)
      await carryForwardPreviousYearData(
        previousAcademicYearId: activePrev.id,
        newAcademicYearId: ayId,
      );

      // 3B. Actual stock carry-forward (completely separate and independent)
      await ActualStockService().carryForwardActualStock(
        previousAcademicYearId: activePrev.id,
        newAcademicYearId: ayId,
      );
    }

    return ayId;
  }

  Future<void> updateAcademicYear(
    int id,
    String name,
    String startDate,
    String endDate,
  ) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    // Check for duplicate name if renamed
    final existing = await db.query(
      'academic_years',
      where: 'LOWER(name) = LOWER(?) AND id != ?',
      whereArgs: [name.trim(), id],
    );
    if (existing.isNotEmpty) {
      throw ArgumentError('Another academic year with name "$name" already exists.');
    }

    await db.update(
      'academic_years',
      {
        'name': name.trim(),
        'start_date': startDate.trim(),
        'end_date': endDate.trim(),
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Sets the specified academic year as active.
  /// Switching existing academic years MUST ONLY update active state and load existing data.
  /// It MUST NOT trigger carry-forward, recreate budgets, reset student counts, or modify historical records.
  Future<void> setActiveAcademicYear(int id) async {
    final db = await _dbHelper.database;

    await db.transaction((txn) async {
      await txn.update('academic_years', {'is_active': 0});
      await txn.update(
        'academic_years',
        {'is_active': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  /// Resets all transactional distribution data and student census counts for the specified
  /// academic year to ZERO, while preserving Regions, Zones, Schools, and Master Catalogs intact.
  Future<void> resetAcademicYearSessionDataToZero({
    required int academicYearId,
  }) async {
    final db = await _dbHelper.database;
    await db.delete(
      'student_counts',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );
    await db.delete(
      'uniform_distributions',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );
    await db.delete(
      'textbook_distributions',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );
    await db.delete(
      'notebook_distributions',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );
  }

  /// Idempotently maintains central warehouse stock carry-forward from previous academic year
  /// to the new academic year. Leftover inventory belongs strictly to the Central Warehouse,
  /// while schools start clean with fresh census-driven allocations.
  Future<void> carryForwardPreviousYearData({
    required int previousAcademicYearId,
    required int newAcademicYearId,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.execute('''
      CREATE TABLE IF NOT EXISTS academic_year_stock_rollovers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        previous_academic_year_id INTEGER NOT NULL,
        new_academic_year_id INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE(previous_academic_year_id, new_academic_year_id)
      );
    ''');

    // Check if carry-forward was already applied between these two academic years
    final alreadyRolled = await db.query(
      'academic_year_stock_rollovers',
      where: 'previous_academic_year_id = ? AND new_academic_year_id = ?',
      whereArgs: [previousAcademicYearId, newAcademicYearId],
    );
    if (alreadyRolled.isNotEmpty) {
      return; // Already executed, perfectly idempotent
    }

    // 1. Textbooks: Calculate Central Warehouse Leftover Stock
    final textbooks = await db.query('textbooks');
    final tbDists = await db.rawQuery('''
      SELECT textbook_id, SUM(distributed_quantity) as total_dist
      FROM textbook_distributions
      WHERE academic_year_id = ?
      GROUP BY textbook_id
    ''', [previousAcademicYearId]);

    for (var tb in textbooks) {
      final tbId = tb['id'] as int;
      final currentStock = (tb['total_stock'] as int? ?? 0);
      final match = tbDists.where((d) => d['textbook_id'] == tbId).firstOrNull;
      final distInPrevYear = (match?['total_dist'] as num? ?? 0).toInt();
      final leftoverWarehouseStock = (currentStock - distInPrevYear) > 0 ? (currentStock - distInPrevYear) : 0;

      // Ensure warehouse inventory reflects leftover stock if stock was consumed
      if (distInPrevYear > 0 && leftoverWarehouseStock < currentStock) {
        await db.update(
          'textbooks',
          {'total_stock': leftoverWarehouseStock},
          where: 'id = ?',
          whereArgs: [tbId],
        );
      }
    }

    // 2. Notebooks: Calculate Central Warehouse Leftover Stock
    final notebooks = await db.query('notebook_items');
    final nbDists = await db.rawQuery('''
      SELECT notebook_item_id, SUM(distributed_quantity) as total_dist
      FROM notebook_distributions
      WHERE academic_year_id = ?
      GROUP BY notebook_item_id
    ''', [previousAcademicYearId]);

    for (var nb in notebooks) {
      final nbId = nb['id'] as int;
      final currentStock = (nb['total_stock'] as int? ?? 0);
      final match = nbDists.where((d) => d['notebook_item_id'] == nbId).firstOrNull;
      final distInPrevYear = (match?['total_dist'] as num? ?? 0).toInt();
      final leftoverWarehouseStock = (currentStock - distInPrevYear) > 0 ? (currentStock - distInPrevYear) : 0;

      if (distInPrevYear > 0 && leftoverWarehouseStock < currentStock) {
        await db.update(
          'notebook_items',
          {'total_stock': leftoverWarehouseStock},
          where: 'id = ?',
          whereArgs: [nbId],
        );
      }
    }

    // Record rollover completion
    await db.insert('academic_year_stock_rollovers', {
      'previous_academic_year_id': previousAcademicYearId,
      'new_academic_year_id': newAcademicYearId,
      'created_at': now,
    });
  }

  Future<void> toggleArchive(int id, bool archive) async {
    final db = await _dbHelper.database;
    await db.update(
      'academic_years',
      {'is_archived': archive ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
