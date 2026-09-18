import '../database/database_helper.dart';

class SchoolItem {
  final int id;
  final int zoneId;
  final String zoneName;
  final String regionName;
  final String name;
  final String udiseCode;
  final String managementType; // 'Government' or 'Govt Aided'
  final String? address;
  final String? headmasterName;
  final String? phone;
  final String status;

  final bool uniformEnabled;
  final String? uniformClasses;

  final bool ncertEnabled;
  final String? ncertClasses;

  final bool samacheerEnabled;
  final String? samacheerClasses;

  final bool cursiveNotebookEnabled;
  final String? cursiveNotebookClasses;

  final bool exerciseNotebookEnabled;
  final String? exerciseNotebookClasses;

  SchoolItem({
    required this.id,
    required this.zoneId,
    required this.zoneName,
    required this.regionName,
    required this.name,
    required this.udiseCode,
    this.managementType = 'Government',
    this.address,
    this.headmasterName,
    this.phone,
    required this.status,
    required this.uniformEnabled,
    this.uniformClasses,
    required this.ncertEnabled,
    this.ncertClasses,
    required this.samacheerEnabled,
    this.samacheerClasses,
    required this.cursiveNotebookEnabled,
    this.cursiveNotebookClasses,
    required this.exerciseNotebookEnabled,
    this.exerciseNotebookClasses,
  });

  factory SchoolItem.fromMap(Map<String, dynamic> map) {
    return SchoolItem(
      id: map['id'] as int,
      zoneId: map['zone_id'] as int,
      zoneName: (map['zone_name'] as String?) ?? 'Unknown Zone',
      regionName: (map['region_name'] as String?) ?? 'Unknown Region',
      name: map['name'] as String,
      udiseCode: map['udise_code'] as String,
      managementType: (map['management_type'] as String?) ?? 'Government',
      address: map['address'] as String?,
      headmasterName: map['headmaster_name'] as String?,
      phone: map['phone'] as String?,
      status: map['status'] as String,
      uniformEnabled: (map['uniform_enabled'] as int? ?? 1) == 1,
      uniformClasses: map['uniform_classes'] as String?,
      ncertEnabled: (map['ncert_enabled'] as int? ?? 1) == 1,
      ncertClasses: map['ncert_classes'] as String?,
      samacheerEnabled: (map['samacheer_enabled'] as int? ?? 1) == 1,
      samacheerClasses: map['samacheer_classes'] as String?,
      cursiveNotebookEnabled:
          (map['cursive_notebook_enabled'] as int? ?? 1) == 1,
      cursiveNotebookClasses: map['cursive_notebook_classes'] as String?,
      exerciseNotebookEnabled:
          (map['exercise_notebook_enabled'] as int? ?? 1) == 1,
      exerciseNotebookClasses: map['exercise_notebook_classes'] as String?,
    );
  }
}

class SchoolRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<SchoolItem>> getSchools({String? searchQuery}) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    final db = await _dbHelper.database;
    String sql = '''
      SELECT s.*, z.name as zone_name, r.name as region_name,
             b.uniform_enabled, b.uniform_classes,
             b.ncert_enabled, b.ncert_classes,
             b.samacheer_enabled, b.samacheer_classes,
             b.cursive_notebook_enabled, b.cursive_notebook_classes,
             b.exercise_notebook_enabled, b.exercise_notebook_classes
      FROM schools s
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN school_benefit_settings b ON s.id = b.school_id
    ''';

    List<dynamic> args = [];
    if (searchQuery != null && searchQuery.isNotEmpty) {
      sql +=
          ' WHERE s.name LIKE ? OR s.udise_code LIKE ? OR z.name LIKE ? OR r.name LIKE ?';
      args = [
        '%$searchQuery%',
        '%$searchQuery%',
        '%$searchQuery%',
        '%$searchQuery%',
      ];
    }
    sql += ' ORDER BY s.udise_code ASC, s.name ASC, s.id ASC';

    try {
      final res = await db.rawQuery(sql, args);
      return res.map((e) => SchoolItem.fromMap(e)).toList();
    } catch (_) {
      await _dbHelper.ensureSchoolBenefitSchemaPublic();
      final res = await db.rawQuery(sql, args);
      return res.map((e) => SchoolItem.fromMap(e)).toList();
    }
  }

  Future<int> addSchool({
    required int zoneId,
    required String name,
    required String udiseCode,
    String managementType = 'Government',
    String? address,
    String? headmasterName,
    String? phone,
    String status = 'Active',
    bool uniformEnabled = true,
    String? uniformClasses,
    bool ncertEnabled = true,
    String? ncertClasses,
    bool samacheerEnabled = true,
    String? samacheerClasses,
    bool? notebookEnabled,
    bool cursiveNotebookEnabled = true,
    String? cursiveNotebookClasses,
    bool exerciseNotebookEnabled = true,
    String? exerciseNotebookClasses,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final cEnabled = notebookEnabled ?? cursiveNotebookEnabled;
    final eEnabled = notebookEnabled ?? exerciseNotebookEnabled;

    int schoolId = 0;
    await db.transaction((txn) async {
      schoolId = await txn.insert('schools', {
        'zone_id': zoneId,
        'name': name,
        'udise_code': udiseCode,
        'management_type': managementType,
        'address': address,
        'headmaster_name': headmasterName,
        'phone': phone,
        'status': status,
        'created_at': now,
        'updated_at': now,
      });

      await txn.insert('school_benefit_settings', {
        'school_id': schoolId,
        'uniform_enabled': uniformEnabled ? 1 : 0,
        'uniform_classes': uniformClasses,
        'ncert_enabled': ncertEnabled ? 1 : 0,
        'ncert_classes': ncertClasses,
        'samacheer_enabled': samacheerEnabled ? 1 : 0,
        'samacheer_classes': samacheerClasses,
        'cursive_notebook_enabled': cEnabled ? 1 : 0,
        'cursive_notebook_classes': cursiveNotebookClasses,
        'exercise_notebook_enabled': eEnabled ? 1 : 0,
        'exercise_notebook_classes': exerciseNotebookClasses,
      });
    });

    return schoolId;
  }

  Future<void> updateSchool({
    required int id,
    required int zoneId,
    required String name,
    required String udiseCode,
    String managementType = 'Government',
    String? address,
    String? headmasterName,
    String? phone,
    required String status,
    required bool uniformEnabled,
    String? uniformClasses,
    required bool ncertEnabled,
    String? ncertClasses,
    required bool samacheerEnabled,
    String? samacheerClasses,
    bool? notebookEnabled,
    bool cursiveNotebookEnabled = true,
    String? cursiveNotebookClasses,
    bool exerciseNotebookEnabled = true,
    String? exerciseNotebookClasses,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final cEnabled = notebookEnabled ?? cursiveNotebookEnabled;
    final eEnabled = notebookEnabled ?? exerciseNotebookEnabled;

    await db.transaction((txn) async {
      await txn.update(
        'schools',
        {
          'zone_id': zoneId,
          'name': name,
          'udise_code': udiseCode,
          'management_type': managementType,
          'address': address,
          'headmaster_name': headmasterName,
          'phone': phone,
          'status': status,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );

      final existSetting = await txn.query(
        'school_benefit_settings',
        where: 'school_id = ?',
        whereArgs: [id],
      );
      if (existSetting.isNotEmpty) {
        await txn.update(
          'school_benefit_settings',
          {
            'uniform_enabled': uniformEnabled ? 1 : 0,
            'uniform_classes': uniformClasses,
            'ncert_enabled': ncertEnabled ? 1 : 0,
            'ncert_classes': ncertClasses,
            'samacheer_enabled': samacheerEnabled ? 1 : 0,
            'samacheer_classes': samacheerClasses,
            'cursive_notebook_enabled': cursiveNotebookEnabled ? 1 : 0,
            'cursive_notebook_classes': cursiveNotebookClasses,
            'exercise_notebook_enabled': exerciseNotebookEnabled ? 1 : 0,
            'exercise_notebook_classes': exerciseNotebookClasses,
          },
          where: 'school_id = ?',
          whereArgs: [id],
        );
      } else {
        await txn.insert('school_benefit_settings', {
          'school_id': id,
          'uniform_enabled': uniformEnabled ? 1 : 0,
          'uniform_classes': uniformClasses,
          'ncert_enabled': ncertEnabled ? 1 : 0,
          'ncert_classes': ncertClasses,
          'samacheer_enabled': samacheerEnabled ? 1 : 0,
          'samacheer_classes': samacheerClasses,
          'cursive_notebook_enabled': cursiveNotebookEnabled ? 1 : 0,
          'cursive_notebook_classes': cursiveNotebookClasses,
          'exercise_notebook_enabled': exerciseNotebookEnabled ? 1 : 0,
          'exercise_notebook_classes': exerciseNotebookClasses,
        });
      }
    });
  }

  Future<void> deleteSchool(int id) async {
    final db = await _dbHelper.database;
    await db.delete('schools', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> bulkDeleteSchools(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'schools',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}
