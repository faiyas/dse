import '../database/database_helper.dart';

class RegionItem {
  final int id;
  final String name;
  final String code;
  final String? description;
  final String status;
  final String createdAt;
  final String updatedAt;

  RegionItem({
    required this.id,
    required this.name,
    required this.code,
    this.description,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  factory RegionItem.fromMap(Map<String, dynamic> map) {
    return RegionItem(
      id: map['id'] as int,
      name: map['name'] as String,
      code: map['code'] as String,
      description: map['description'] as String?,
      status: map['status'] as String,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }
}

class RegionRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<RegionItem>> getRegions({String? searchQuery}) async {
    final db = await _dbHelper.database;
    List<Map<String, dynamic>> res;
    if (searchQuery != null && searchQuery.isNotEmpty) {
      res = await db.query(
        'regions',
        where: 'name LIKE ? OR code LIKE ?',
        whereArgs: ['%$searchQuery%', '%$searchQuery%'],
        orderBy: 'code ASC, id ASC',
      );
    } else {
      res = await db.query('regions', orderBy: 'code ASC, id ASC');
    }
    return res.map((e) => RegionItem.fromMap(e)).toList();
  }

  Future<int> addRegion({
    required String name,
    required String code,
    String? description,
    String status = 'Active',
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    return await db.insert('regions', {
      'name': name,
      'code': code,
      'description': description,
      'status': status,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateRegion({
    required int id,
    required String name,
    required String code,
    String? description,
    required String status,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      'regions',
      {
        'name': name,
        'code': code,
        'description': description,
        'status': status,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteRegion(int id) async {
    final db = await _dbHelper.database;
    await db.delete('regions', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> bulkDeleteRegions(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'regions',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}
