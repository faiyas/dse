import '../database/database_helper.dart';

class UniformItemModel {
  final int id;
  final String name;
  final String code;
  final String? description;
  final String unit;
  final double ratePerMeter;
  final String itemType; // 'Garment', 'Shoe', 'Bag'

  UniformItemModel({
    required this.id,
    required this.name,
    required this.code,
    this.description,
    required this.unit,
    this.ratePerMeter = 0.0,
    this.itemType = 'Garment',
  });

  bool get isGarment => itemType.toLowerCase() == 'garment';
  bool get isShoe => itemType.toLowerCase() == 'shoe';
  bool get isBag => itemType.toLowerCase() == 'bag';

  factory UniformItemModel.fromMap(Map<String, dynamic> map) {
    return UniformItemModel(
      id: map['id'] as int,
      name: map['name'] as String,
      code: map['code'] as String,
      description: map['description'] as String?,
      unit: (map['unit'] as String?) ?? 'Meters',
      ratePerMeter: (map['rate_per_meter'] as num? ?? 0.0).toDouble(),
      itemType: (map['item_type'] as String?) ?? 'Garment',
    );
  }
}

class UniformConfigModel {
  final int id;
  final int classLevelId;
  final String className;
  final String gender;
  final int uniformItemId;
  final String itemName;
  final double meter;

  UniformConfigModel({
    required this.id,
    required this.classLevelId,
    required this.className,
    required this.gender,
    required this.uniformItemId,
    required this.itemName,
    required this.meter,
  });

  String get uniformItemName => itemName;

  factory UniformConfigModel.fromMap(Map<String, dynamic> map) {
    return UniformConfigModel(
      id: map['id'] as int,
      classLevelId: map['class_level_id'] as int,
      className: (map['class_name'] as String?) ?? 'Class',
      gender: map['gender'] as String,
      uniformItemId: map['uniform_item_id'] as int,
      itemName: (map['item_name'] as String?) ?? 'Item',
      meter: (map['meter'] as num).toDouble(),
    );
  }
}

class TailoringCostModel {
  final int id;
  final int classLevelId;
  final String className;
  final String gender;
  final int uniformItemId;
  final String itemName;
  final double cost;

  String get uniformItemName => itemName;

  TailoringCostModel({
    required this.id,
    required this.classLevelId,
    required this.className,
    required this.gender,
    required this.uniformItemId,
    required this.itemName,
    required this.cost,
  });

  factory TailoringCostModel.fromMap(Map<String, dynamic> map) {
    return TailoringCostModel(
      id: map['id'] as int,
      classLevelId: map['class_level_id'] as int,
      className: (map['class_name'] as String?) ?? 'Class',
      gender: map['gender'] as String,
      uniformItemId: map['uniform_item_id'] as int,
      itemName: (map['item_name'] as String?) ?? 'Item',
      cost: (map['cost'] as num).toDouble(),
    );
  }
}

class UniformDistributionModel {
  final int id;
  final int academicYearId;
  final int schoolId;
  final String schoolName;
  final int uniformItemId;
  final String itemName;
  final int targetQty;
  final int oldStock;
  final int distributedQty;

  String get uniformItemName => itemName;

  UniformDistributionModel({
    required this.id,
    required this.academicYearId,
    required this.schoolId,
    required this.schoolName,
    required this.uniformItemId,
    required this.itemName,
    required this.targetQty,
    required this.oldStock,
    required this.distributedQty,
  });

  int get pendingQty {
    final rem = targetQty - (oldStock + distributedQty);
    return rem > 0 ? rem : 0;
  }

  factory UniformDistributionModel.fromMap(Map<String, dynamic> map) {
    return UniformDistributionModel(
      id: map['id'] as int,
      academicYearId: map['academic_year_id'] as int,
      schoolId: map['school_id'] as int,
      schoolName: (map['school_name'] as String?) ?? 'School',
      uniformItemId: map['uniform_item_id'] as int,
      itemName: (map['item_name'] as String?) ?? 'Item',
      targetQty: map['target_qty'] as int,
      oldStock: map['old_stock'] as int,
      distributedQty: map['distributed_qty'] as int,
    );
  }
}

class UniformRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  // Item Master CRUD
  Future<Map<int, String>> getUniformItemGenderMap() async {
    final db = await _dbHelper.database;
    final configs = await db.query('uniform_configurations');
    final Map<int, Set<String>> itemGenders = {};
    for (var c in configs) {
      final itemId = c['uniform_item_id'] as int;
      final gender = (c['gender'] as String).trim();
      itemGenders.putIfAbsent(itemId, () => {}).add(gender);
    }

    final Map<int, String> result = {};
    for (var entry in itemGenders.entries) {
      final genders = entry.value;
      if (genders.length == 1 && genders.contains('Boys')) {
        result[entry.key] = 'Boys';
      } else if (genders.length == 1 && genders.contains('Girls')) {
        result[entry.key] = 'Girls';
      } else {
        result[entry.key] = 'Unisex';
      }
    }
    return result;
  }

  Future<List<UniformItemModel>> getUniformItems() async {
    final db = await _dbHelper.database;
    final res = await db.query('uniform_items', orderBy: 'id ASC');
    return res.map((e) => UniformItemModel.fromMap(e)).toList();
  }

  Future<int> addUniformItem({
    required String name,
    required String code,
    required String unit,
    String? description,
    double ratePerMeter = 0.0,
    String itemType = 'Garment',
  }) async {
    await _dbHelper.ensureUniformSchemaPublic();
    final db = await _dbHelper.database;
    return await db.insert('uniform_items', {
      'name': name,
      'code': code,
      'unit': unit,
      'description': description,
      'rate_per_meter': ratePerMeter,
      'item_type': itemType,
    });
  }

  Future<int> updateUniformItem({
    required int id,
    required String name,
    required String code,
    required String unit,
    String? description,
    double ratePerMeter = 0.0,
    String itemType = 'Garment',
  }) async {
    await _dbHelper.ensureUniformSchemaPublic();
    final db = await _dbHelper.database;
    return await db.update(
      'uniform_items',
      {
        'name': name,
        'code': code,
        'unit': unit,
        'description': description,
        'rate_per_meter': ratePerMeter,
        'item_type': itemType,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteUniformItem(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('uniform_items', where: 'id = ?', whereArgs: [id]);
  }

  // Uniform Configurations Rules
  Future<List<UniformConfigModel>> getUniformConfigurations() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT uc.*, COALESCE(cl.name, 'Class ' || uc.class_level_id) as class_name, COALESCE(ui.name, 'Item ' || uc.uniform_item_id) as item_name
      FROM uniform_configurations uc
      LEFT JOIN class_levels cl ON uc.class_level_id = cl.id
      LEFT JOIN uniform_items ui ON uc.uniform_item_id = ui.id
      ORDER BY COALESCE(cl.display_order, uc.class_level_id) ASC, uc.gender ASC
    ''';
    final res = await db.rawQuery(sql);
    return res.map((e) => UniformConfigModel.fromMap(e)).toList();
  }

  Future<void> saveUniformConfiguration({
    required int classLevelId,
    required String gender,
    required int uniformItemId,
    required double meter,
  }) async {
    final db = await _dbHelper.database;
    final exist = await db.query(
      'uniform_configurations',
      where: 'class_level_id = ? AND gender = ? AND uniform_item_id = ?',
      whereArgs: [classLevelId, gender, uniformItemId],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'uniform_configurations',
        {'meter': meter},
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert('uniform_configurations', {
        'class_level_id': classLevelId,
        'gender': gender,
        'uniform_item_id': uniformItemId,
        'meter': meter,
      });
    }
  }

  Future<int> deleteUniformConfiguration(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'uniform_configurations',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Tailoring Costs
  Future<List<TailoringCostModel>> getTailoringCosts() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT tc.*, COALESCE(cl.name, 'Class ' || tc.class_level_id) as class_name, COALESCE(ui.name, 'Item ' || tc.uniform_item_id) as item_name
      FROM tailoring_costs tc
      LEFT JOIN class_levels cl ON tc.class_level_id = cl.id
      LEFT JOIN uniform_items ui ON tc.uniform_item_id = ui.id
      ORDER BY COALESCE(cl.display_order, tc.class_level_id) ASC, tc.gender ASC
    ''';
    final res = await db.rawQuery(sql);
    return res.map((e) => TailoringCostModel.fromMap(e)).toList();
  }

  Future<void> saveTailoringCost({
    required int classLevelId,
    required String gender,
    required int uniformItemId,
    required double cost,
  }) async {
    final db = await _dbHelper.database;
    final exist = await db.query(
      'tailoring_costs',
      where: 'class_level_id = ? AND gender = ? AND uniform_item_id = ?',
      whereArgs: [classLevelId, gender, uniformItemId],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'tailoring_costs',
        {'cost': cost},
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert('tailoring_costs', {
        'class_level_id': classLevelId,
        'gender': gender,
        'uniform_item_id': uniformItemId,
        'cost': cost,
      });
    }
  }

  Future<int> deleteTailoringCost(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('tailoring_costs', where: 'id = ?', whereArgs: [id]);
  }

  // Uniform Distribution Registry
  Future<List<UniformDistributionModel>> getUniformDistributions({
    required int academicYearId,
    int? schoolId,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT ud.*, s.name as school_name, ui.name as item_name
      FROM uniform_distributions ud
      JOIN schools s ON ud.school_id = s.id
      JOIN uniform_items ui ON ud.uniform_item_id = ui.id
      WHERE ud.academic_year_id = ?
    ''';

    List<dynamic> args = [academicYearId];
    if (schoolId != null) {
      sql += ' AND ud.school_id = ?';
      args.add(schoolId);
    }
    sql += ' ORDER BY s.name ASC, ui.name ASC';

    final res = await db.rawQuery(sql, args);
    return res.map((e) => UniformDistributionModel.fromMap(e)).toList();
  }

  Future<void> saveUniformDistribution({
    required int academicYearId,
    required int schoolId,
    required int uniformItemId,
    required int targetQty,
    required int oldStock,
    required int distributedQty,
  }) async {
    final db = await _dbHelper.database;
    final exist = await db.query(
      'uniform_distributions',
      where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
      whereArgs: [academicYearId, schoolId, uniformItemId],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'uniform_distributions',
        {
          'target_qty': targetQty,
          'old_stock': oldStock,
          'distributed_qty': distributedQty,
        },
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert('uniform_distributions', {
        'academic_year_id': academicYearId,
        'school_id': schoolId,
        'uniform_item_id': uniformItemId,
        'target_qty': targetQty,
        'old_stock': oldStock,
        'distributed_qty': distributedQty,
      });
    }
  }

  Future<int> deleteUniformDistribution(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'uniform_distributions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<Map<int, Map<String, dynamic>>> getUniformWarehouseStockSummary(int academicYearId) async {
    final db = await _dbHelper.database;
    final items = await db.query('uniform_items');
    final dists = await db.rawQuery('''
      SELECT uniform_item_id, SUM(target_qty) as total_target, SUM(distributed_qty) as total_dist
      FROM uniform_distributions
      WHERE academic_year_id = ?
      GROUP BY uniform_item_id
    ''', [academicYearId]);

    final Map<int, Map<String, dynamic>> result = {};
    for (var i in items) {
      final id = i['id'] as int;
      final name = i['name'] as String;
      final totalStock = 10000;
      final match = dists.firstWhere((d) => d['uniform_item_id'] == id, orElse: () => {});
      final totalTarget = (match['total_target'] as num? ?? 0).toInt();
      final totalDist = (match['total_dist'] as num? ?? 0).toInt();
      final available = totalStock - totalDist;
      result[id] = {
        'item_id': id,
        'item_name': name,
        'total_stock': totalStock,
        'allocated_qty': totalTarget,
        'distributed_qty': totalDist,
        'available_stock': available > 0 ? available : 0,
      };
    }
    return result;
  }

  Future<int> bulkDeleteUniformItems(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'uniform_items',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> bulkDeleteUniformConfigurations(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'uniform_configurations',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> bulkDeleteTailoringCosts(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'tailoring_costs',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> bulkDeleteUniformDistributions(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'uniform_distributions',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}
