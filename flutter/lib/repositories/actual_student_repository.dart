import '../database/database_helper.dart';

class ActualStudentCountRow {
  final int id;
  final int schoolId;
  final int academicYearId;
  final int classLevelId;
  final String className;
  final int boysCount;
  final int girlsCount;
  final Map<int, Map<String, int>> casteCounts; // casteCategoryId -> {'boys': X, 'girls': Y}

  ActualStudentCountRow({
    required this.id,
    required this.schoolId,
    required this.academicYearId,
    required this.classLevelId,
    required this.className,
    required this.boysCount,
    required this.girlsCount,
    this.casteCounts = const {},
  });

  int get totalCount => boysCount + girlsCount;
}

class ActualStudentRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ActualStudentCountRow>> getStudentCountsForSchoolAndYear({
    required int schoolId,
    required int academicYearId,
  }) async {
    final db = await _dbHelper.database;
    final res = await db.rawQuery('''
      SELECT asc_tbl.*, cl.name as class_name, cl.display_order
      FROM actual_student_counts asc_tbl
      JOIN class_levels cl ON asc_tbl.class_level_id = cl.id
      WHERE asc_tbl.school_id = ? AND asc_tbl.academic_year_id = ?
      ORDER BY cl.display_order ASC
    ''', [schoolId, academicYearId]);

    final List<ActualStudentCountRow> rows = [];
    for (var r in res) {
      final ascId = r['id'] as int;
      final casteRes = await db.query(
        'actual_caste_student_counts',
        where: 'actual_student_count_id = ?',
        whereArgs: [ascId],
      );

      final Map<int, Map<String, int>> casteMap = {};
      for (var c in casteRes) {
        final cId = c['caste_category_id'] as int;
        casteMap[cId] = {
          'boys': (c['boys_count'] as int? ?? 0),
          'girls': (c['girls_count'] as int? ?? 0),
        };
      }

      rows.add(ActualStudentCountRow(
        id: ascId,
        schoolId: r['school_id'] as int,
        academicYearId: r['academic_year_id'] as int,
        classLevelId: r['class_level_id'] as int,
        className: r['class_name'] as String,
        boysCount: r['boys_count'] as int,
        girlsCount: r['girls_count'] as int,
        casteCounts: casteMap,
      ));
    }
    return rows;
  }

  Future<void> saveStudentCount({
    required int schoolId,
    required int academicYearId,
    required int classLevelId,
    required int boysCount,
    required int girlsCount,
    Map<int, Map<String, int>>? casteCounts,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final existing = await txn.query(
        'actual_student_counts',
        where: 'school_id = ? AND academic_year_id = ? AND class_level_id = ?',
        whereArgs: [schoolId, academicYearId, classLevelId],
      );

      int ascId;
      if (existing.isNotEmpty) {
        ascId = existing.first['id'] as int;
        await txn.update(
          'actual_student_counts',
          {
            'boys_count': boysCount,
            'girls_count': girlsCount,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [ascId],
        );
      } else {
        ascId = await txn.insert('actual_student_counts', {
          'school_id': schoolId,
          'academic_year_id': academicYearId,
          'class_level_id': classLevelId,
          'boys_count': boysCount,
          'girls_count': girlsCount,
          'created_at': now,
          'updated_at': now,
        });
      }

      if (casteCounts != null) {
        await txn.delete(
          'actual_caste_student_counts',
          where: 'actual_student_count_id = ?',
          whereArgs: [ascId],
        );

        for (var entry in casteCounts.entries) {
          await txn.insert('actual_caste_student_counts', {
            'actual_student_count_id': ascId,
            'caste_category_id': entry.key,
            'boys_count': entry.value['boys'] ?? 0,
            'girls_count': entry.value['girls'] ?? 0,
          });
        }
      }
    });
  }

  Future<int> getTotalActualStudents(int academicYearId) async {
    final db = await _dbHelper.database;
    final res = await db.rawQuery('''
      SELECT SUM(boys_count + girls_count) as total
      FROM actual_student_counts
      WHERE academic_year_id = ?
    ''', [academicYearId]);
    return (res.first['total'] as num? ?? 0).toInt();
  }

  Future<Map<String, int>> getGenderCounts(int academicYearId) async {
    final db = await _dbHelper.database;
    final res = await db.rawQuery('''
      SELECT SUM(boys_count) as total_boys, SUM(girls_count) as total_girls
      FROM actual_student_counts
      WHERE academic_year_id = ?
    ''', [academicYearId]);

    final b = (res.first['total_boys'] as num? ?? 0).toInt();
    final g = (res.first['total_girls'] as num? ?? 0).toInt();
    return {'boys': b, 'girls': g, 'total': b + g};
  }

  Future<ActualStudentSummaryMetrics> getStudentSummaryMetrics(
    int academicYearId, {
    String schoolFilter = 'All Schools',
    String classFilter = 'All Classes',
  }) async {
    final db = await _dbHelper.database;
    String whereClause = ' WHERE asc_tbl.academic_year_id = ?';
    List<dynamic> args = [academicYearId];

    if (schoolFilter != 'All Schools' && schoolFilter.isNotEmpty) {
      whereClause += ' AND s.name = ?';
      args.add(schoolFilter);
    }
    if (classFilter != 'All Classes' && classFilter.isNotEmpty) {
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') || cfLower.contains('lkg') && cfLower.contains('ukg')) {
        whereClause += " AND (LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        whereClause += " AND (cl.display_order BETWEEN 3 AND 7)";
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        whereClause += " AND (cl.display_order BETWEEN 8 AND 10)";
      } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
        whereClause += " AND (cl.display_order BETWEEN 3 AND 10)";
      } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
        whereClause += " AND (cl.display_order BETWEEN 11 AND 12)";
      } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
        whereClause += " AND (cl.display_order BETWEEN 13 AND 16)";
      } else {
        whereClause += ' AND LOWER(cl.name) = ?';
        args.add(classFilter.toLowerCase());
      }
    }

    final res = await db.rawQuery('''
      SELECT 
        COALESCE(SUM(asc_tbl.boys_count), 0) as total_boys,
        COALESCE(SUM(asc_tbl.girls_count), 0) as total_girls,
        COALESCE(COUNT(DISTINCT asc_tbl.school_id), 0) as school_count
      FROM actual_student_counts asc_tbl
      JOIN schools s ON asc_tbl.school_id = s.id
      JOIN class_levels cl ON asc_tbl.class_level_id = cl.id
      $whereClause
    ''', args);

    final totalBoys = (res.first['total_boys'] as num? ?? 0).toInt();
    final totalGirls = (res.first['total_girls'] as num? ?? 0).toInt();
    final totalStudents = totalBoys + totalGirls;
    final schoolsCount = (res.first['school_count'] as num? ?? 0).toInt();

    // Caste breakdown
    final casteRes = await db.rawQuery('''
      SELECT cc.code, COALESCE(SUM(acsc.boys_count + acsc.girls_count), 0) as count
      FROM actual_caste_student_counts acsc
      JOIN actual_student_counts asc_tbl ON acsc.actual_student_count_id = asc_tbl.id
      JOIN schools s ON asc_tbl.school_id = s.id
      JOIN class_levels cl ON asc_tbl.class_level_id = cl.id
      JOIN caste_categories cc ON acsc.caste_category_id = cc.id
      $whereClause
      GROUP BY cc.code
    ''', args);

    int sc = 0;
    int oebc = 0;
    for (var r in casteRes) {
      final code = (r['code'] as String? ?? '').toUpperCase();
      final cnt = (r['count'] as num? ?? 0).toInt();
      if (code == 'SC') sc += cnt;
      if (code == 'OEBC' || code == 'OBC') oebc += cnt;
    }
    final gen = (totalStudents - sc - oebc) > 0 ? (totalStudents - sc - oebc) : 0;

    // Class Breakdown
    final classRes = await db.rawQuery('''
      SELECT cl.name as class_name, COALESCE(SUM(asc_tbl.boys_count + asc_tbl.girls_count), 0) as count
      FROM actual_student_counts asc_tbl
      JOIN schools s ON asc_tbl.school_id = s.id
      JOIN class_levels cl ON asc_tbl.class_level_id = cl.id
      $whereClause
      GROUP BY cl.id, cl.name, cl.display_order
      ORDER BY cl.display_order ASC
    ''', args);

    final Map<String, int> classMap = {};
    for (var r in classRes) {
      classMap[r['class_name'] as String] = (r['count'] as num? ?? 0).toInt();
    }

    return ActualStudentSummaryMetrics(
      totalBoys: totalBoys,
      totalGirls: totalGirls,
      totalStudents: totalStudents,
      scStudents: sc,
      oebcStudents: oebc,
      genStudents: gen,
      activeSchoolsCount: schoolsCount,
      classBreakdown: classMap,
    );
  }

  Future<int> bulkDeleteActualStudentCounts({
    required int academicYearId,
    int? schoolId,
  }) async {
    final db = await _dbHelper.database;
    return await db.transaction((txn) async {
      final whereClause = schoolId != null
          ? 'academic_year_id = ? AND school_id = ?'
          : 'academic_year_id = ?';
      final whereArgs = schoolId != null ? [academicYearId, schoolId] : [academicYearId];

      final matching = await txn.query(
        'actual_student_counts',
        columns: ['id'],
        where: whereClause,
        whereArgs: whereArgs,
      );
      if (matching.isEmpty) return 0;
      final ids = matching.map((r) => r['id'] as int).toList();
      final placeholders = List.filled(ids.length, '?').join(',');

      await txn.delete(
        'actual_caste_student_counts',
        where: 'actual_student_count_id IN ($placeholders)',
        whereArgs: ids,
      );

      return await txn.delete(
        'actual_student_counts',
        where: 'id IN ($placeholders)',
        whereArgs: ids,
      );
    });
  }
}

class ActualStudentSummaryMetrics {
  final int totalBoys;
  final int totalGirls;
  final int totalStudents;
  final int scStudents;
  final int oebcStudents;
  final int genStudents;
  final int activeSchoolsCount;
  final Map<String, int> classBreakdown;

  ActualStudentSummaryMetrics({
    required this.totalBoys,
    required this.totalGirls,
    required this.totalStudents,
    required this.scStudents,
    required this.oebcStudents,
    required this.genStudents,
    required this.activeSchoolsCount,
    required this.classBreakdown,
  });
}
