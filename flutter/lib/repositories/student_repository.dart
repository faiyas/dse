import '../database/database_helper.dart';

class ClassLevelItem {
  final int id;
  final String name;
  final int displayOrder;

  ClassLevelItem({
    required this.id,
    required this.name,
    required this.displayOrder,
  });

  factory ClassLevelItem.fromMap(Map<String, dynamic> map) {
    return ClassLevelItem(
      id: map['id'] as int,
      name: map['name'] as String,
      displayOrder: map['display_order'] as int,
    );
  }
}

class CasteCategoryItem {
  final int id;
  final String name;
  final String code;

  CasteCategoryItem({required this.id, required this.name, required this.code});

  factory CasteCategoryItem.fromMap(Map<String, dynamic> map) {
    return CasteCategoryItem(
      id: map['id'] as int,
      name: map['name'] as String,
      code: map['code'] as String,
    );
  }
}

class StudentCountRow {
  final int? id;
  final int schoolId;
  final int academicYearId;
  final int classLevelId;
  final String className;
  int boysCount;
  int girlsCount;
  Map<int, Map<String, int>>
  casteCounts; // { casteCategoryId: { 'boys': X, 'girls': Y } }

  StudentCountRow({
    this.id,
    required this.schoolId,
    required this.academicYearId,
    required this.classLevelId,
    required this.className,
    this.boysCount = 0,
    this.girlsCount = 0,
    Map<int, Map<String, int>>? casteCounts,
  }) : casteCounts = casteCounts ?? {};

  int get totalStudents => boysCount + girlsCount;
}

class StudentSummaryMetrics {
  final int totalBoys;
  final int totalGirls;
  final int totalStudents;
  final int scStudents;
  final int oebcStudents;
  final int genStudents;
  final int activeSchoolsCount;
  final Map<String, int> classBreakdown;
  final Map<String, int> zoneBreakdown;
  final Map<String, int> regionBreakdown;

  StudentSummaryMetrics({
    required this.totalBoys,
    required this.totalGirls,
    required this.totalStudents,
    required this.scStudents,
    required this.oebcStudents,
    required this.genStudents,
    this.activeSchoolsCount = 0,
    required this.classBreakdown,
    Map<String, int>? zoneBreakdown,
    Map<String, int>? regionBreakdown,
  })  : zoneBreakdown = zoneBreakdown ?? {},
        regionBreakdown = regionBreakdown ?? {};
}

class StudentRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ClassLevelItem>> getClassLevels() async {
    final db = await _dbHelper.database;
    await _dbHelper.ensureMasterDropdownSchemaPublic();

    // Sync master dropdown ClassLevel entries into class_levels table if missing
    final masterRes = await db.query(
      'master_dropdown_options',
      where: 'category = ?',
      whereArgs: ['ClassLevel'],
      orderBy: 'display_order ASC, id ASC',
    );

    for (var m in masterRes) {
      final name = (m['value'] as String).trim();
      final order = (m['display_order'] as int? ?? 0);
      if (name.isNotEmpty) {
        final clExist = await db.query(
          'class_levels',
          where: 'LOWER(TRIM(name)) = ?',
          whereArgs: [name.toLowerCase()],
        );
        if (clExist.isEmpty) {
          await db.insert('class_levels', {
            'name': name,
            'display_order': order,
          });
        }
      }
    }

    // Default seed if empty
    final existingCl = await db.query('class_levels');
    if (existingCl.isEmpty) {
      final defaultClasses = [
        'LKG',
        'UKG',
        'Class 1',
        'Class 2',
        'Class 3',
        'Class 4',
        'Class 5',
        'Class 6',
        'Class 7',
        'Class 8',
        'Class 9',
        'Class 10',
        'Class 11',
        'Class 11 (Acc)',
        'Class 12',
        'Class 12 (Acc)',
      ];
      for (int i = 0; i < defaultClasses.length; i++) {
        await db.insert('class_levels', {
          'name': defaultClasses[i],
          'display_order': i + 1,
        });
      }
    }

    await db.execute('''
      DELETE FROM class_levels
      WHERE id NOT IN (
        SELECT MIN(id)
        FROM class_levels
        GROUP BY LOWER(TRIM(name))
      );
    ''');

    final res = await db.query(
      'class_levels',
      orderBy: 'display_order ASC, id ASC',
    );
    final List<ClassLevelItem> list = [];
    final Set<String> seen = {};
    for (var map in res) {
      final item = ClassLevelItem.fromMap(map);
      final norm = item.name.toLowerCase().trim();
      // Exclude stream-specific duplicate classes in UI matrix
      if (norm.contains('acc')) continue;
      if (!seen.contains(norm)) {
        seen.add(norm);
        list.add(item);
      }
    }

    // Pedagogical sort order: LKG -> 0, UKG -> 1, Class 1..12 -> 2..13
    int pedagogicalOrder(String name) {
      final n = name.trim().toLowerCase();
      if (n == 'lkg') return 0;
      if (n == 'ukg') return 1;
      final match = RegExp(r'\d+').firstMatch(n);
      if (match != null) {
        return int.parse(match.group(0)!) + 1;
      }
      return 99;
    }

    list.sort((a, b) => pedagogicalOrder(a.name).compareTo(pedagogicalOrder(b.name)));
    return list;
  }

  Future<List<CasteCategoryItem>> getCasteCategories() async {
    final db = await _dbHelper.database;
    final res = await db.query('caste_categories', orderBy: 'id ASC');
    return res.map((e) => CasteCategoryItem.fromMap(e)).toList();
  }

  Future<List<StudentCountRow>> getStudentCountsForSchool({
    required int schoolId,
    required int academicYearId,
  }) async {
    final db = await _dbHelper.database;
    final classLevels = await getClassLevels();
    final casteCategories = await getCasteCategories();

    final existingCounts = await db.query(
      'student_counts',
      where: 'school_id = ? AND academic_year_id = ?',
      whereArgs: [schoolId, academicYearId],
    );

    final Map<int, Map<String, dynamic>> countMap = {};
    for (var row in existingCounts) {
      countMap[row['class_level_id'] as int] = row;
    }

    final List<StudentCountRow> rows = [];
    final c11 = classLevels.where((cl) => cl.name.toLowerCase() == 'class 11').firstOrNull;
    final c12 = classLevels.where((cl) => cl.name.toLowerCase() == 'class 12').firstOrNull;

    for (var cl in classLevels) {
      final existing = countMap[cl.id];
      int scId = 0;
      int boys = 0;
      int girls = 0;

      if (existing != null) {
        scId = existing['id'] as int;
        boys = existing['boys_count'] as int;
        girls = existing['girls_count'] as int;
      }

      // Merge legacy Acc counts if this is Class 11 or Class 12
      int legacyScId = 0;
      if (cl.id == c11?.id && countMap.containsKey(45)) {
        boys += (countMap[45]!['boys_count'] as int? ?? 0);
        girls += (countMap[45]!['girls_count'] as int? ?? 0);
        legacyScId = countMap[45]!['id'] as int? ?? 0;
      } else if (cl.id == c12?.id && countMap.containsKey(46)) {
        boys += (countMap[46]!['boys_count'] as int? ?? 0);
        girls += (countMap[46]!['girls_count'] as int? ?? 0);
        legacyScId = countMap[46]!['id'] as int? ?? 0;
      }

      final Map<int, Map<String, int>> casteCountsMap = {};
      for (var c in casteCategories) {
        casteCountsMap[c.id] = {'boys': 0, 'girls': 0};
      }

      if (scId > 0) {
        final casteRes = await db.query(
          'caste_student_counts',
          where: 'student_count_id = ?',
          whereArgs: [scId],
        );
        for (var crow in casteRes) {
          final cId = crow['caste_category_id'] as int;
          casteCountsMap[cId] = {
            'boys': crow['boys_count'] as int,
            'girls': crow['girls_count'] as int,
          };
        }
      }

      if (legacyScId > 0) {
        final legacyCasteRes = await db.query(
          'caste_student_counts',
          where: 'student_count_id = ?',
          whereArgs: [legacyScId],
        );
        for (var crow in legacyCasteRes) {
          final cId = crow['caste_category_id'] as int;
          casteCountsMap[cId] = {
            'boys': (casteCountsMap[cId]?['boys'] ?? 0) + (crow['boys_count'] as int? ?? 0),
            'girls': (casteCountsMap[cId]?['girls'] ?? 0) + (crow['girls_count'] as int? ?? 0),
          };
        }
      }

      int totalCasteB = 0;
      int totalCasteG = 0;
      for (var map in casteCountsMap.values) {
        totalCasteB += map['boys'] ?? 0;
        totalCasteG += map['girls'] ?? 0;
      }

      if (totalCasteB == 0 && totalCasteG == 0 && (boys > 0 || girls > 0) && casteCategories.isNotEmpty) {
        final scCat = casteCategories.firstWhere(
          (c) => c.code.toUpperCase() == 'SC' || c.name.toUpperCase().contains('SCHEDULED'),
          orElse: () => casteCategories.first,
        );
        final oebcCat = casteCategories.firstWhere(
          (c) => c.code.toUpperCase() == 'OEBC' || c.name.toUpperCase().contains('OTHER') || c.name.toUpperCase().contains('OEBC'),
          orElse: () => casteCategories.length > 1 ? casteCategories[1] : casteCategories.first,
        );

        final scB = (boys / 2).floor();
        final oebcB = boys - scB;
        final scG = (girls / 2).floor();
        final oebcG = girls - scG;

        casteCountsMap[scCat.id] = {'boys': scB, 'girls': scG};
        if (oebcCat.id != scCat.id) {
          casteCountsMap[oebcCat.id] = {'boys': oebcB, 'girls': oebcG};
        }
      }

      rows.add(
        StudentCountRow(
          id: scId > 0 ? scId : null,
          schoolId: schoolId,
          academicYearId: academicYearId,
          classLevelId: cl.id,
          className: cl.name,
          boysCount: boys,
          girlsCount: girls,
          casteCounts: casteCountsMap,
        ),
      );
    }

    return rows;
  }

  Future<List<StudentCountRow>> getStudentCountsForAllSchools({
    required int academicYearId,
    List<int>? schoolIdsFilter,
  }) async {
    final db = await _dbHelper.database;
    final classLevels = await getClassLevels();
    final casteCategories = await getCasteCategories();

    String whereClause = 'academic_year_id = ?';
    List<dynamic> whereArgs = [academicYearId];
    if (schoolIdsFilter != null && schoolIdsFilter.isNotEmpty) {
      whereClause += ' AND school_id IN (${schoolIdsFilter.join(',')})';
    }

    final counts = await db.query(
      'student_counts',
      where: whereClause,
      whereArgs: whereArgs,
    );

    final Map<int, int> boysByClass = {};
    final Map<int, int> girlsByClass = {};
    final Map<int, Map<int, Map<String, int>>> casteByClass = {};

    final c11Id = classLevels.where((cl) => cl.name.toLowerCase() == 'class 11').firstOrNull?.id;
    final c12Id = classLevels.where((cl) => cl.name.toLowerCase() == 'class 12').firstOrNull?.id;

    for (var c in counts) {
      final scId = c['id'] as int;
      int clId = c['class_level_id'] as int;
      if (clId == 45 && c11Id != null) clId = c11Id;
      if (clId == 46 && c12Id != null) clId = c12Id;

      final b = c['boys_count'] as int;
      final g = c['girls_count'] as int;

      boysByClass[clId] = (boysByClass[clId] ?? 0) + b;
      girlsByClass[clId] = (girlsByClass[clId] ?? 0) + g;

      final casteRes = await db.query(
        'caste_student_counts',
        where: 'student_count_id = ?',
        whereArgs: [scId],
      );

      casteByClass[clId] ??= {};
      for (var crow in casteRes) {
        final cId = crow['caste_category_id'] as int;
        casteByClass[clId]![cId] ??= {'boys': 0, 'girls': 0};
        casteByClass[clId]![cId]!['boys'] = (casteByClass[clId]![cId]!['boys'] ?? 0) + (crow['boys_count'] as int);
        casteByClass[clId]![cId]!['girls'] = (casteByClass[clId]![cId]!['girls'] ?? 0) + (crow['girls_count'] as int);
      }
    }

    final List<StudentCountRow> rows = [];
    for (var cl in classLevels) {
      final b = boysByClass[cl.id] ?? 0;
      final g = girlsByClass[cl.id] ?? 0;

      final Map<int, Map<String, int>> casteCountsMap = {};
      for (var c in casteCategories) {
        casteCountsMap[c.id] = {
          'boys': casteByClass[cl.id]?[c.id]?['boys'] ?? 0,
          'girls': casteByClass[cl.id]?[c.id]?['girls'] ?? 0,
        };
      }

      int totalCasteB = 0;
      int totalCasteG = 0;
      for (var map in casteCountsMap.values) {
        totalCasteB += map['boys'] ?? 0;
        totalCasteG += map['girls'] ?? 0;
      }

      if (totalCasteB == 0 && totalCasteG == 0 && (b > 0 || g > 0) && casteCategories.isNotEmpty) {
        final scCat = casteCategories.firstWhere(
          (c) => c.code.toUpperCase() == 'SC' || c.name.toUpperCase().contains('SCHEDULED'),
          orElse: () => casteCategories.first,
        );
        final oebcCat = casteCategories.firstWhere(
          (c) => c.code.toUpperCase() == 'OEBC' || c.name.toUpperCase().contains('OTHER') || c.name.toUpperCase().contains('OEBC'),
          orElse: () => casteCategories.length > 1 ? casteCategories[1] : casteCategories.first,
        );

        final scB = (b / 2).floor();
        final oebcB = b - scB;
        final scG = (g / 2).floor();
        final oebcG = g - scG;

        casteCountsMap[scCat.id] = {'boys': scB, 'girls': scG};
        if (oebcCat.id != scCat.id) {
          casteCountsMap[oebcCat.id] = {'boys': oebcB, 'girls': oebcG};
        }
      }

      rows.add(
        StudentCountRow(
          schoolId: 0,
          academicYearId: academicYearId,
          classLevelId: cl.id,
          className: cl.name,
          boysCount: b,
          girlsCount: g,
          casteCounts: casteCountsMap,
        ),
      );
    }
    return rows;
  }

  Future<void> saveStudentCountsMatrix({
    required int schoolId,
    required int academicYearId,
    required List<StudentCountRow> rows,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      // Clean up legacy 45/46 rows for this school if any
      await txn.delete(
        'student_counts',
        where: 'school_id = ? AND academic_year_id = ? AND class_level_id IN (45, 46)',
        whereArgs: [schoolId, academicYearId],
      );

      for (var row in rows) {
        int studentCountId = 0;

        final exist = await txn.query(
          'student_counts',
          where:
              'school_id = ? AND academic_year_id = ? AND class_level_id = ?',
          whereArgs: [schoolId, academicYearId, row.classLevelId],
        );

        if (exist.isNotEmpty) {
          studentCountId = exist.first['id'] as int;
          await txn.update(
            'student_counts',
            {
              'boys_count': row.boysCount,
              'girls_count': row.girlsCount,
              'updated_at': now,
            },
            where: 'id = ?',
            whereArgs: [studentCountId],
          );
        } else {
          studentCountId = await txn.insert('student_counts', {
            'school_id': schoolId,
            'academic_year_id': academicYearId,
            'class_level_id': row.classLevelId,
            'boys_count': row.boysCount,
            'girls_count': row.girlsCount,
            'created_at': now,
            'updated_at': now,
          });
        }

        // Save Caste Student Counts
        for (var entry in row.casteCounts.entries) {
          final casteId = entry.key;
          final cBoys = entry.value['boys'] ?? 0;
          final cGirls = entry.value['girls'] ?? 0;

          final cExist = await txn.query(
            'caste_student_counts',
            where: 'student_count_id = ? AND caste_category_id = ?',
            whereArgs: [studentCountId, casteId],
          );

          if (cExist.isNotEmpty) {
            await txn.update(
              'caste_student_counts',
              {'boys_count': cBoys, 'girls_count': cGirls},
              where: 'id = ?',
              whereArgs: [cExist.first['id']],
            );
          } else {
            await txn.insert('caste_student_counts', {
              'student_count_id': studentCountId,
              'caste_category_id': casteId,
              'boys_count': cBoys,
              'girls_count': cGirls,
            });
          }
        }
      }
    });
  }

  Future<StudentSummaryMetrics> getOverallSummaryMetrics(
    int academicYearId, {
    String regionFilter = 'All Regions',
    String zoneFilter = 'All Zones',
    String schoolFilter = 'All Schools',
    String classFilter = 'All Classes',
    int? classLevelId,
    String managementTypeFilter = 'All Management Types',
    String genderFilter = 'All Genders',
    String casteFilter = 'All Castes',
    String schemeFilter = 'All Schemes',
  }) async {
    final db = await _dbHelper.database;

    String whereSql = ' WHERE sc.academic_year_id = ?';
    List<dynamic> args = [academicYearId];

    if (regionFilter != 'All Regions') {
      whereSql += ' AND r.name = ?';
      args.add(regionFilter);
    }
    if (zoneFilter != 'All Zones') {
      whereSql += ' AND z.name = ?';
      args.add(zoneFilter);
    }
    if (schoolFilter != 'All Schools') {
      whereSql += ' AND s.name = ?';
      args.add(schoolFilter);
    }
    if (classLevelId != null) {
      whereSql += ' AND sc.class_level_id = ?';
      args.add(classLevelId);
    } else if (classFilter != 'All Classes' && classFilter.isNotEmpty) {
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') || cfLower.contains('lkg') && cfLower.contains('ukg')) {
        whereSql += " AND (LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        whereSql += " AND (cl.display_order BETWEEN 3 AND 7)";
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        whereSql += " AND (cl.display_order BETWEEN 8 AND 10)";
      } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
        whereSql += " AND (cl.display_order BETWEEN 3 AND 10)";
      } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
        whereSql += " AND (cl.display_order BETWEEN 11 AND 12)";
      } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
        whereSql += " AND (cl.display_order BETWEEN 13 AND 16)";
      } else {
        whereSql += ' AND LOWER(cl.name) = ?';
        args.add(classFilter.toLowerCase());
      }
    }
    if (managementTypeFilter != 'All Management Types') {
      if (managementTypeFilter.contains('Aided')) {
        whereSql += " AND (s.management_type = 'Government-Aided' OR s.management_type = 'Govt Aided')";
      } else {
        whereSql += ' AND s.management_type = ?';
        args.add(managementTypeFilter);
      }
    }

    if (schemeFilter != 'All Schemes') {
      final sfLower = schemeFilter.toLowerCase();
      if (sfLower.contains('uniform')) {
        whereSql += ''' AND COALESCE(sbs.uniform_enabled, 1) = 1 
          AND (sbs.uniform_classes IS NULL OR sbs.uniform_classes = '' OR LOWER(sbs.uniform_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.uniform_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('ncert')) {
        whereSql += ''' AND COALESCE(sbs.ncert_enabled, 1) = 1 
          AND (r.name IN ('MAHE', 'YANAM', 'PY002', 'PY003') OR cl.display_order >= 13)
          AND (sbs.ncert_classes IS NULL OR sbs.ncert_classes = '' OR LOWER(sbs.ncert_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.ncert_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('samacheer')) {
        whereSql += ''' AND COALESCE(sbs.samacheer_enabled, 1) = 1 
          AND r.name NOT IN ('MAHE', 'YANAM', 'PY002', 'PY003') AND cl.display_order BETWEEN 3 AND 12
          AND (sbs.samacheer_classes IS NULL OR sbs.samacheer_classes = '' OR LOWER(sbs.samacheer_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.samacheer_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('shoe') || sfLower.contains('bag')) {
        whereSql += ''' AND COALESCE(sbs.uniform_enabled, 1) = 1 
          AND (sbs.uniform_classes IS NULL OR sbs.uniform_classes = '' OR LOWER(sbs.uniform_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.uniform_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('exercise')) {
        whereSql += ''' AND (COALESCE(sbs.exercise_notebook_enabled, 1) = 1 OR COALESCE(sbs.notebook_enabled, 1) = 1) 
          AND cl.display_order BETWEEN 3 AND 16
          AND (sbs.exercise_notebook_classes IS NULL OR sbs.exercise_notebook_classes = '' OR LOWER(sbs.exercise_notebook_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.exercise_notebook_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('cursive')) {
        whereSql += ''' AND COALESCE(sbs.cursive_notebook_enabled, 1) = 1 
          AND cl.display_order BETWEEN 3 AND 7
          AND (sbs.cursive_notebook_classes IS NULL OR sbs.cursive_notebook_classes = '' OR LOWER(sbs.cursive_notebook_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.cursive_notebook_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      }
    }

    final bool isCasteFiltered = casteFilter == 'SC' || casteFilter == 'OEBC';
    final String casteJoin = isCasteFiltered
        ? " JOIN caste_student_counts csc ON csc.student_count_id = sc.id JOIN caste_categories cc ON csc.caste_category_id = cc.id AND (LOWER(cc.code) = '${casteFilter.toLowerCase()}' OR LOWER(cc.name) LIKE '%${casteFilter == 'SC' ? 'scheduled' : 'other'}%') "
        : "";

    final String boysCol = isCasteFiltered ? "csc.boys_count" : "sc.boys_count";
    final String girlsCol = isCasteFiltered ? "csc.girls_count" : "sc.girls_count";

    // 1. Total Boys, Girls, Active Schools
    final totalsSql = '''
      SELECT 
        SUM($boysCol) as total_boys, 
        SUM($girlsCol) as total_girls,
        COUNT(DISTINCT sc.school_id) as school_count
      FROM student_counts sc
      $casteJoin
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      $whereSql
    ''';
    final scRes = await db.rawQuery(totalsSql, args);

    int totalBoys = (scRes.first['total_boys'] as num?)?.toInt() ?? 0;
    int totalGirls = (scRes.first['total_girls'] as num?)?.toInt() ?? 0;
    final activeSchoolsCount = (scRes.first['school_count'] as num?)?.toInt() ?? 0;

    if (genderFilter == 'Boys') {
      totalGirls = 0;
    } else if (genderFilter == 'Girls') {
      totalBoys = 0;
    }
    final totalStudents = totalBoys + totalGirls;

    // 2. Caste Distribution
    final casteSql = '''
      SELECT cc.code, SUM(csc.boys_count) as c_boys, SUM(csc.girls_count) as c_girls
      FROM caste_student_counts csc
      JOIN student_counts sc ON csc.student_count_id = sc.id
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      JOIN caste_categories cc ON csc.caste_category_id = cc.id
      $whereSql
      GROUP BY cc.code
    ''';
    final casteRes = await db.rawQuery(casteSql, args);

    int scSum = 0;
    int oebcSum = 0;
    int genSum = 0;

    for (var r in casteRes) {
      final code = r['code'] as String;
      int cBoys = (r['c_boys'] as num?)?.toInt() ?? 0;
      int cGirls = (r['c_girls'] as num?)?.toInt() ?? 0;
      if (genderFilter == 'Boys') cGirls = 0;
      if (genderFilter == 'Girls') cBoys = 0;
      final sum = cBoys + cGirls;

      if (code == 'SC') scSum += sum;
      if (code == 'OEBC') oebcSum += sum;
      if (code == 'GEN') genSum += sum;
    }

    if (casteFilter == 'SC') {
      oebcSum = 0;
      genSum = 0;
    } else if (casteFilter == 'OEBC') {
      scSum = 0;
      genSum = 0;
    }

    // 3. Class-wise Breakdown
    final classSql = '''
      SELECT cl.name, SUM($boysCol) as c_boys, SUM($girlsCol) as c_girls
      FROM student_counts sc
      $casteJoin
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      $whereSql
      GROUP BY cl.name, cl.display_order
      ORDER BY cl.display_order ASC
    ''';
    final classRes = await db.rawQuery(classSql, args);
    final Map<String, int> classMap = {};
    for (var r in classRes) {
      int cBoys = (r['c_boys'] as num?)?.toInt() ?? 0;
      int cGirls = (r['c_girls'] as num?)?.toInt() ?? 0;
      if (genderFilter == 'Boys') cGirls = 0;
      if (genderFilter == 'Girls') cBoys = 0;
      String cName = r['name'] as String;
      if (cName.toLowerCase().contains('acc')) {
        if (cName.contains('11')) cName = 'Class 11';
        if (cName.contains('12')) cName = 'Class 12';
      }
      classMap[cName] = (classMap[cName] ?? 0) + cBoys + cGirls;
    }

    // 4. Zone Breakdown
    final zoneSql = '''
      SELECT z.name, SUM($boysCol) as c_boys, SUM($girlsCol) as c_girls
      FROM student_counts sc
      $casteJoin
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      $whereSql
      GROUP BY z.name
      ORDER BY z.name ASC
    ''';
    final zoneRes = await db.rawQuery(zoneSql, args);
    final Map<String, int> zoneMap = {};
    for (var r in zoneRes) {
      int cBoys = (r['c_boys'] as num?)?.toInt() ?? 0;
      int cGirls = (r['c_girls'] as num?)?.toInt() ?? 0;
      if (genderFilter == 'Boys') cGirls = 0;
      if (genderFilter == 'Girls') cBoys = 0;
      zoneMap[r['name'] as String] = cBoys + cGirls;
    }

    // 5. Region Breakdown
    final regionSql = '''
      SELECT r.name, SUM($boysCol) as c_boys, SUM($girlsCol) as c_girls
      FROM student_counts sc
      $casteJoin
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      $whereSql
      GROUP BY r.name
      ORDER BY r.name ASC
    ''';
    final regionRes = await db.rawQuery(regionSql, args);
    final Map<String, int> regionMap = {};
    for (var r in regionRes) {
      int cBoys = (r['c_boys'] as num?)?.toInt() ?? 0;
      int cGirls = (r['c_girls'] as num?)?.toInt() ?? 0;
      if (genderFilter == 'Boys') cGirls = 0;
      if (genderFilter == 'Girls') cBoys = 0;
      regionMap[r['name'] as String] = cBoys + cGirls;
    }

    return StudentSummaryMetrics(
      totalBoys: totalBoys,
      totalGirls: totalGirls,
      totalStudents: totalStudents,
      scStudents: scSum,
      oebcStudents: oebcSum,
      genStudents: genSum,
      activeSchoolsCount: activeSchoolsCount,
      classBreakdown: classMap,
      zoneBreakdown: zoneMap,
      regionBreakdown: regionMap,
    );
  }
}
