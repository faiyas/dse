import '../database/database_helper.dart';

class MasterDropdownOption {
  final int id;
  final String category;
  final String value;
  final int displayOrder;
  final bool isActive;

  MasterDropdownOption({
    required this.id,
    required this.category,
    required this.value,
    required this.displayOrder,
    this.isActive = true,
  });

  factory MasterDropdownOption.fromMap(Map<String, dynamic> map) {
    return MasterDropdownOption(
      id: map['id'] as int,
      category: map['category'] as String,
      value: map['value'] as String,
      displayOrder: (map['display_order'] as int? ?? 0),
      isActive: (map['is_active'] as int? ?? 1) == 1,
    );
  }
}

class MasterDropdownRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<MasterDropdownOption>> getOptions(
    String category, {
    bool activeOnly = false,
  }) async {
    await _dbHelper.ensureMasterDropdownSchemaPublic();
    final db = await _dbHelper.database;

    try {
      await db.execute(
        'ALTER TABLE master_dropdown_options ADD COLUMN is_active INTEGER DEFAULT 1;',
      );
    } catch (_) {}

    // Clean up duplicate entries if any exist
    await db.execute('''
      DELETE FROM master_dropdown_options
      WHERE id NOT IN (
        SELECT MIN(id)
        FROM master_dropdown_options
        GROUP BY category, LOWER(TRIM(value))
      );
    ''');

    String whereClause = 'category = ?';
    List<dynamic> whereArgs = [category];
    if (activeOnly) {
      whereClause += ' AND is_active = 1';
    }

    final res = await db.query(
      'master_dropdown_options',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'display_order ASC, id ASC',
    );
    final List<MasterDropdownOption> list = [];
    final Set<String> seen = {};
    for (var map in res) {
      final opt = MasterDropdownOption.fromMap(map);
      final norm = opt.value.toLowerCase().trim();
      if (!seen.contains(norm)) {
        seen.add(norm);
        list.add(opt);
      }
    }
    return list;
  }

  Future<List<String>> getOptionValues(
    String category, {
    bool activeOnly = true,
  }) async {
    final list = await getOptions(category, activeOnly: activeOnly);
    final Set<String> set = {};
    for (var item in list) {
      if (item.value.trim().isNotEmpty) set.add(item.value.trim());
    }
    return set.toList();
  }

  Future<int> checkUsageCount(String category, String value) async {
    final db = await _dbHelper.database;
    final normVal = value.trim().toLowerCase();
    int count = 0;

    if (category == 'MeasurementUnit') {
      final res = await db.rawQuery(
        'SELECT COUNT(*) as c FROM uniform_items WHERE LOWER(TRIM(unit)) = ?',
        [normVal],
      );
      count += (res.first['c'] as num?)?.toInt() ?? 0;
    } else if (category == 'RulingType') {
      final res = await db.rawQuery(
        'SELECT COUNT(*) as c FROM notebook_items WHERE LOWER(TRIM(ruling_type)) = ?',
        [normVal],
      );
      count += (res.first['c'] as num?)?.toInt() ?? 0;
    } else if (category == 'Gender') {
      final res1 = await db.rawQuery(
        'SELECT COUNT(*) as c FROM uniform_configurations WHERE LOWER(TRIM(gender)) = ?',
        [normVal],
      );
      final res2 = await db.rawQuery(
        'SELECT COUNT(*) as c FROM tailoring_costs WHERE LOWER(TRIM(gender)) = ?',
        [normVal],
      );
      count += ((res1.first['c'] as num?)?.toInt() ?? 0) +
          ((res2.first['c'] as num?)?.toInt() ?? 0);
    } else if (category == 'Subject') {
      final res = await db.rawQuery(
        'SELECT COUNT(*) as c FROM textbooks WHERE LOWER(TRIM(subject)) = ?',
        [normVal],
      );
      count += (res.first['c'] as num?)?.toInt() ?? 0;
    } else if (category == 'Medium') {
      final res = await db.rawQuery(
        'SELECT COUNT(*) as c FROM textbooks WHERE LOWER(TRIM(medium)) = ?',
        [normVal],
      );
      count += (res.first['c'] as num?)?.toInt() ?? 0;
    } else if (category == 'ClassLevel') {
      final clRes = await db.query(
        'class_levels',
        where: 'LOWER(TRIM(name)) = ?',
        whereArgs: [normVal],
      );
      if (clRes.isNotEmpty) {
        final clId = clRes.first['id'] as int;
        final res = await db.rawQuery(
          'SELECT COUNT(*) as c FROM student_counts WHERE class_level_id = ?',
          [clId],
        );
        count += (res.first['c'] as num?)?.toInt() ?? 0;
      }
    }
    return count;
  }

  Future<int> toggleActive(int id, bool isActive) async {
    final db = await _dbHelper.database;
    final oldOpt = await db.query(
      'master_dropdown_options',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (oldOpt.isNotEmpty) {
      final category = oldOpt.first['category'] as String;
      final oldVal = oldOpt.first['value'] as String;
      await db.update(
        'master_dropdown_options',
        {'is_active': isActive ? 1 : 0},
        where: 'category = ? AND LOWER(TRIM(value)) = ?',
        whereArgs: [category, oldVal.trim().toLowerCase()],
      );
    }
    return await db.update(
      'master_dropdown_options',
      {'is_active': isActive ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> addOption(String category, String value) async {
    await _dbHelper.ensureMasterDropdownSchemaPublic();
    final db = await _dbHelper.database;
    final cleanVal = value.trim();
    if (cleanVal.isEmpty) return -1;

    // Check duplicate
    final existing = await db.query(
      'master_dropdown_options',
      where: 'category = ? AND LOWER(TRIM(value)) = ?',
      whereArgs: [category, cleanVal.toLowerCase()],
    );
    if (existing.isNotEmpty) {
      return (existing.first['id']
          as int); // Already exists, return existing ID
    }

    final maxOrderRes = await db.rawQuery(
      'SELECT MAX(display_order) as max_o FROM master_dropdown_options WHERE category = ?',
      [category],
    );
    final maxOrder = (maxOrderRes.first['max_o'] as int? ?? 0);
    final nextOrder = maxOrder + 1;

    if (category == 'ClassLevel') {
      final clExist = await db.query(
        'class_levels',
        where: 'LOWER(TRIM(name)) = ?',
        whereArgs: [cleanVal.toLowerCase()],
      );
      if (clExist.isEmpty) {
        await db.insert('class_levels', {
          'name': cleanVal,
          'display_order': nextOrder,
        });
      }
    }

    return await db.insert('master_dropdown_options', {
      'category': category,
      'value': cleanVal,
      'display_order': nextOrder,
    });
  }

  Future<int> updateOption(int id, String newValue) async {
    await _dbHelper.ensureMasterDropdownSchemaPublic();
    final db = await _dbHelper.database;
    final cleanVal = newValue.trim();
    if (cleanVal.isEmpty) return -1;

    final oldOpt = await db.query(
      'master_dropdown_options',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (oldOpt.isNotEmpty) {
      final category = oldOpt.first['category'] as String;
      final oldVal = oldOpt.first['value'] as String;
      if (category == 'ClassLevel') {
        await db.update(
          'class_levels',
          {'name': cleanVal},
          where: 'LOWER(TRIM(name)) = ?',
          whereArgs: [oldVal.toLowerCase()],
        );
      }
      await db.update(
        'master_dropdown_options',
        {'value': cleanVal},
        where: 'category = ? AND LOWER(TRIM(value)) = ?',
        whereArgs: [category, oldVal.trim().toLowerCase()],
      );
    }

    return await db.update(
      'master_dropdown_options',
      {'value': cleanVal},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteOption(int id) async {
    await _dbHelper.ensureMasterDropdownSchemaPublic();
    final db = await _dbHelper.database;

    final oldOpt = await db.query(
      'master_dropdown_options',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (oldOpt.isNotEmpty) {
      final category = oldOpt.first['category'] as String;
      final oldVal = oldOpt.first['value'] as String;
      if (category == 'ClassLevel') {
        await db.delete(
          'class_levels',
          where: 'LOWER(TRIM(name)) = ?',
          whereArgs: [oldVal.toLowerCase()],
        );
      }
      await db.delete(
        'master_dropdown_options',
        where: 'category = ? AND LOWER(TRIM(value)) = ?',
        whereArgs: [category, oldVal.trim().toLowerCase()],
      );
    }

    return await db.delete(
      'master_dropdown_options',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
