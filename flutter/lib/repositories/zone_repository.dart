import '../database/database_helper.dart';

class ZoneItem {
  final int id;
  final int regionId;
  final String regionName;
  final String name;
  final String code;
  final String? headName;
  final String? headDesignation;
  final String? phone;
  final String status;
  final String createdAt;
  final String updatedAt;

  ZoneItem({
    required this.id,
    required this.regionId,
    required this.regionName,
    required this.name,
    required this.code,
    this.headName,
    this.headDesignation,
    this.phone,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ZoneItem.fromMap(Map<String, dynamic> map) {
    return ZoneItem(
      id: map['id'] as int,
      regionId: map['region_id'] as int,
      regionName: (map['region_name'] as String?) ?? 'Unknown Region',
      name: map['name'] as String,
      code: map['code'] as String,
      headName: map['head_name'] as String?,
      headDesignation: map['head_designation'] as String?,
      phone: map['phone'] as String?,
      status: map['status'] as String,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }
}

class ZoneRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ZoneItem>> getZones({String? searchQuery}) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT z.*, r.name as region_name 
      FROM zones z
      LEFT JOIN regions r ON z.region_id = r.id
    ''';

    List<dynamic> args = [];
    if (searchQuery != null && searchQuery.isNotEmpty) {
      sql +=
          ' WHERE z.name LIKE ? OR z.code LIKE ? OR r.name LIKE ? OR z.head_name LIKE ?';
      args = [
        '%$searchQuery%',
        '%$searchQuery%',
        '%$searchQuery%',
        '%$searchQuery%',
      ];
    }
    sql += ' ORDER BY z.code ASC, z.id ASC';

    final res = await db.rawQuery(sql, args);
    return res.map((e) => ZoneItem.fromMap(e)).toList();
  }

  Future<int> addZone({
    required int regionId,
    required String name,
    required String code,
    String? headName,
    String? headDesignation,
    String? phone,
    String status = 'Active',
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    return await db.insert('zones', {
      'region_id': regionId,
      'name': name,
      'code': code,
      'head_name': headName,
      'head_designation': headDesignation,
      'phone': phone,
      'status': status,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateZone({
    required int id,
    required int regionId,
    required String name,
    required String code,
    String? headName,
    String? headDesignation,
    String? phone,
    required String status,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      'zones',
      {
        'region_id': regionId,
        'name': name,
        'code': code,
        'head_name': headName,
        'head_designation': headDesignation,
        'phone': phone,
        'status': status,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteZone(int id) async {
    final db = await _dbHelper.database;
    await db.delete('zones', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> bulkDeleteZones(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'zones',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}
