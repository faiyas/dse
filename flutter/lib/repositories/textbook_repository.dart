import 'dart:convert';
import '../database/database_helper.dart';

class TextbookItemModel {
  final int id;
  final String name;
  final String code;
  final String syllabus; // 'NCERT' or 'Samacheer'
  final int classLevelId;
  final String className;
  final String subject;
  final String medium; // 'English', 'Tamil', 'Hindi'
  final double rate;
  final int totalStock;
  final String bookType; // 'GENERAL', 'LANGUAGE'
  final bool crossSyllabusAllowed; // true/false
  final String? applicableClasses; // 'Class 6, Class 7, Class 8'
  final bool isElective;
  final int class11Count;
  final int class11AccCount;
  final int class12Count;
  final int class12AccCount;
  final String electiveRegions; // 'All Regions' or 'Puducherry, Karaikal' etc.
  final String?
  electiveRegionCounts; // JSON string e.g. '{"Puducherry": {"class_11": 15, "class_11_acc": 10, "class_12": 20, "class_12_acc": 12}}'
  final bool isVocational;

  TextbookItemModel({
    required this.id,
    required this.name,
    required this.code,
    required this.syllabus,
    required this.classLevelId,
    required this.className,
    required this.subject,
    required this.medium,
    required this.rate,
    required this.totalStock,
    this.bookType = 'GENERAL',
    this.crossSyllabusAllowed = false,
    this.applicableClasses,
    this.isElective = false,
    this.class11Count = 0,
    this.class11AccCount = 0,
    this.class12Count = 0,
    this.class12AccCount = 0,
    this.electiveRegions = 'All Regions',
    this.electiveRegionCounts,
    this.isVocational = false,
  });

  bool get isLanguage =>
      bookType.toUpperCase() == 'LANGUAGE' ||
      subject.toLowerCase().contains('tamil') ||
      name.toLowerCase().contains('tamil') ||
      subject.toLowerCase().contains('language');

  bool get isElectiveSubject =>
      isElective ||
      ((applicableClasses != null &&
              (applicableClasses!.contains('11') ||
                  applicableClasses!.contains('12'))) &&
          !isLanguage);

  bool get isCrossSyllabusEligible =>
      (syllabus.toLowerCase().contains('samacheer') &&
      (crossSyllabusAllowed || isLanguage));

  String get displayClassName =>
      (applicableClasses != null && applicableClasses!.trim().isNotEmpty)
      ? applicableClasses!
      : className;

  List<String> get classList {
    if (applicableClasses != null && applicableClasses!.trim().isNotEmpty) {
      return applicableClasses!
          .split(',')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
    }
    return [className];
  }

  Map<String, Map<String, int>> get parsedElectiveRegionCounts {
    if (electiveRegionCounts == null || electiveRegionCounts!.trim().isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecode(electiveRegionCounts!);
      if (decoded is Map) {
        final Map<String, Map<String, int>> result = {};
        decoded.forEach((key, val) {
          if (val is Map) {
            final c11 = (val['class_11'] as num? ?? val['11'] as num? ?? 0)
                .toInt();
            final c11Acc =
                (val['class_11_acc'] as num? ??
                        val['11_acc'] as num? ??
                        val['11acc'] as num? ??
                        0)
                    .toInt();
            final c12 = (val['class_12'] as num? ?? val['12'] as num? ?? 0)
                .toInt();
            final c12Acc =
                (val['class_12_acc'] as num? ??
                        val['12_acc'] as num? ??
                        val['12acc'] as num? ??
                        0)
                    .toInt();
            final rawKey = key.toString().trim();
            final lowerKey = rawKey.toLowerCase();
            String standardRegion = rawKey;
            if (lowerKey.contains('pudu')) {
              standardRegion = 'Puducherry';
            } else if (lowerKey.contains('karai')) {
              standardRegion = 'Karaikal';
            } else if (lowerKey.contains('mahe')) {
              standardRegion = 'Mahe';
            } else if (lowerKey.contains('yanam')) {
              standardRegion = 'Yanam';
            } else if (rawKey.isNotEmpty) {
              standardRegion = rawKey[0].toUpperCase() + rawKey.substring(1);
            }
            result[standardRegion] = {
              'class_11': c11,
              'class_11_acc': c11Acc,
              'class_12': c12,
              'class_12_acc': c12Acc,
            };
          }
        });
        return result;
      }
    } catch (_) {}
    return {};
  }

  factory TextbookItemModel.fromMap(Map<String, dynamic> map) {
    final bType = (map['book_type'] as String?) ?? 'GENERAL';
    final crossAllowed = (map['cross_syllabus_allowed'] as int? ?? 0) == 1;
    final subj = (map['subject'] as String?) ?? '';
    final name = (map['name'] as String?) ?? '';
    final syl = (map['syllabus'] as String?) ?? 'NCERT';
    final isElec = (map['is_elective'] as int? ?? 0) == 1;
    final c11 = (map['class_11_count'] as num? ?? 0).toInt();
    final c11Acc = (map['class_11_acc_count'] as num? ?? 0).toInt();
    final c12 = (map['class_12_count'] as num? ?? 0).toInt();
    final c12Acc = (map['class_12_acc_count'] as num? ?? 0).toInt();
    final elecRegions = (map['elective_regions'] as String?) ?? 'All Regions';
    final elecRegionCounts = map['elective_region_counts'] as String?;
    final isVoc = (map['is_vocational'] as int? ?? 0) == 1 ||
        syl.toUpperCase() == 'VOCATIONAL';

    final isLang =
        bType.toUpperCase() == 'LANGUAGE' ||
        subj.toLowerCase().contains('tamil') ||
        name.toLowerCase().contains('tamil');

    final isCross =
        syl.toLowerCase().contains('samacheer') && (crossAllowed || isLang);

    return TextbookItemModel(
      id: map['id'] as int,
      name: name,
      code: (map['code'] as String?) ?? '',
      syllabus: syl,
      classLevelId: map['class_level_id'] as int? ?? 1,
      className: (map['class_name'] as String?) ?? 'Class',
      subject: subj,
      medium: (map['medium'] as String?) ?? 'English',
      rate: (map['rate'] as num? ?? 0.0).toDouble(),
      totalStock: (map['total_stock'] as num? ?? 0).toInt(),
      bookType: isLang ? 'LANGUAGE' : bType,
      crossSyllabusAllowed: isCross,
      applicableClasses: map['applicable_classes'] as String?,
      isElective: isElec,
      class11Count: c11,
      class11AccCount: c11Acc,
      class12Count: c12,
      class12AccCount: c12Acc,
      electiveRegions: elecRegions,
      electiveRegionCounts: elecRegionCounts,
      isVocational: isVoc,
    );
  }
}

class TextbookDistributionModel {
  final int id;
  final int academicYearId;
  final int schoolId;
  final String schoolName;
  final int textbookId;
  final String textbookName;
  final String syllabus;
  final double rate;
  final int scBeneficiaries;
  final int oebcBeneficiaries;
  final int oldStock;
  final int distributedQuantity;
  final String? className;
  final bool crossSyllabus;

  TextbookDistributionModel({
    required this.id,
    required this.academicYearId,
    required this.schoolId,
    required this.schoolName,
    required this.textbookId,
    required this.textbookName,
    required this.syllabus,
    required this.rate,
    required this.scBeneficiaries,
    required this.oebcBeneficiaries,
    required this.oldStock,
    required this.distributedQuantity,
    this.className,
    this.crossSyllabus = false,
  });

  int get targetQuantity => scBeneficiaries + oebcBeneficiaries;

  int get netProcurementQuantity {
    final net = targetQuantity - oldStock;
    return net > 0 ? net : 0;
  }

  int get pendingQuantity {
    final p = targetQuantity - (oldStock + distributedQuantity);
    return p > 0 ? p : 0;
  }

  double get targetCost => targetQuantity * rate;
  double get netProcurementCost => netProcurementQuantity * rate;

  factory TextbookDistributionModel.fromMap(Map<String, dynamic> map) {
    final cross = (map['cross_syllabus'] as int? ?? 0) == 1;
    return TextbookDistributionModel(
      id: map['id'] as int,
      academicYearId: map['academic_year_id'] as int,
      schoolId: map['school_id'] as int,
      schoolName: (map['school_name'] as String?) ?? 'School',
      textbookId: map['textbook_id'] as int,
      textbookName: (map['textbook_name'] as String?) ?? 'Textbook',
      syllabus: (map['syllabus'] as String?) ?? 'NCERT',
      rate: (map['rate'] as num? ?? 0.0).toDouble(),
      scBeneficiaries: map['sc_beneficiaries'] as int? ?? 0,
      oebcBeneficiaries: map['oebc_beneficiaries'] as int? ?? 0,
      oldStock: map['old_stock'] as int? ?? 0,
      distributedQuantity: map['distributed_quantity'] as int? ?? 0,
      className: map['class_name'] as String?,
      crossSyllabus: cross,
    );
  }
}

class TextbookRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  // Textbook Master Catalog CRUD
  Future<List<TextbookItemModel>> getTextbooks({
    String? syllabusFilter,
    String? searchQuery,
    bool includeCrossSyllabusForNcert = false,
    bool excludeCrossSyllabusForSamacheer = false,
    String? classFilter,
    int? classLevelId,
  }) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;
    String sql = '''
      SELECT tb.*, cl.name as class_name, cl.display_order,
             COALESCE(
               (SELECT (wse.opening_stock + wse.received_stock)
                FROM warehouse_stock_entries wse 
                WHERE (wse.scheme_type = 'TEXTBOOK' OR wse.scheme_type = 'NCERT' OR wse.scheme_type = 'SAMACHEER') AND wse.item_id = tb.id 
                ORDER BY wse.id DESC LIMIT 1),
               tb.total_stock, 
               0
             ) as total_stock
      FROM textbooks tb
      JOIN class_levels cl ON tb.class_level_id = cl.id
    ''';

    List<dynamic> args = [];
    List<String> whereClauses = [];

    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      if (syllabusFilter == 'NCERT' && includeCrossSyllabusForNcert) {
        whereClauses.add('''
          (tb.syllabus LIKE '%NCERT%' 
           OR tb.cross_syllabus_allowed = 1 
           OR (tb.syllabus LIKE '%Samacheer%' AND (tb.book_type = 'LANGUAGE' OR LOWER(tb.subject) LIKE '%tamil%' OR LOWER(tb.name) LIKE '%tamil%')))
        ''');
      } else if (syllabusFilter == 'Samacheer' &&
          excludeCrossSyllabusForSamacheer) {
        whereClauses.add('''
          (tb.syllabus LIKE '%Samacheer%' 
           AND tb.cross_syllabus_allowed = 0 
           AND tb.book_type != 'LANGUAGE' 
           AND LOWER(tb.subject) NOT LIKE '%tamil%' 
           AND LOWER(tb.name) NOT LIKE '%tamil%')
        ''');
      } else {
        whereClauses.add('tb.syllabus LIKE ?');
        args.add('%$syllabusFilter%');
      }
    }
    if (classLevelId != null) {
      whereClauses.add('tb.class_level_id = ?');
      args.add(classLevelId);
    } else if (classFilter != null &&
        classFilter.isNotEmpty &&
        classFilter != 'All Classes') {
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') ||
          cfLower.contains('lkg') && cfLower.contains('ukg')) {
        whereClauses.add(
          "(LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')",
        );
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        whereClauses.add("(cl.display_order BETWEEN 3 AND 7)");
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        whereClauses.add("(cl.display_order BETWEEN 8 AND 10)");
      } else if (cfLower.contains('elementary') ||
          cfLower.contains('i to viii')) {
        whereClauses.add("(cl.display_order BETWEEN 3 AND 10)");
      } else if (cfLower.contains('secondary (ix & x)') ||
          cfLower == 'secondary') {
        whereClauses.add("(cl.display_order BETWEEN 11 AND 12)");
      } else if (cfLower.contains('higher sec') ||
          cfLower.contains('xi & xii')) {
        whereClauses.add("(cl.display_order BETWEEN 13 AND 16)");
      } else {
        whereClauses.add(
          '(LOWER(cl.name) = ? OR LOWER(COALESCE(tb.applicable_classes, "")) LIKE ?)',
        );
        args.add(classFilter.toLowerCase());
        args.add('%${classFilter.toLowerCase()}%');
      }
    }
    if (searchQuery != null && searchQuery.isNotEmpty) {
      whereClauses.add(
        '(tb.name LIKE ? OR tb.code LIKE ? OR tb.subject LIKE ?)',
      );
      args.addAll(['%$searchQuery%', '%$searchQuery%', '%$searchQuery%']);
    }

    if (whereClauses.isNotEmpty) {
      sql += ' WHERE ${whereClauses.join(' AND ')}';
    }
    sql += ' ORDER BY cl.display_order ASC, tb.name ASC';

    final res = await db.rawQuery(sql, args);
    return res.map((e) => TextbookItemModel.fromMap(e)).toList();
  }

  Future<int> addTextbook({
    required String name,
    required String code,
    required String syllabus,
    required int classLevelId,
    required String subject,
    required String medium,
    required double rate,
    required int totalStock,
    String bookType = 'GENERAL',
    bool crossSyllabusAllowed = false,
    String? applicableClasses,
    List<int>? classLevelIds,
    bool isElective = false,
    int class11Count = 0,
    int class11AccCount = 0,
    int class12Count = 0,
    int class12AccCount = 0,
    String electiveRegions = 'All Regions',
    String? electiveRegionCounts,
    bool isVocational = false,
  }) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;
    final isLang =
        bookType.toUpperCase() == 'LANGUAGE' ||
        subject.toLowerCase().contains('tamil') ||
        name.toLowerCase().contains('tamil');
    final isCross =
        syllabus.toLowerCase().contains('samacheer') &&
        (crossSyllabusAllowed || isLang);

    final tbId = await db.insert('textbooks', {
      'name': name,
      'code': code,
      'syllabus': syllabus,
      'class_level_id': classLevelId,
      'subject': subject,
      'medium': medium,
      'rate': rate,
      'total_stock': totalStock,
      'book_type': isLang ? 'LANGUAGE' : bookType,
      'cross_syllabus_allowed': isCross ? 1 : 0,
      'applicable_classes': applicableClasses,
      'is_elective': isElective ? 1 : 0,
      'class_11_count': class11Count,
      'class_11_acc_count': class11AccCount,
      'class_12_count': class12Count,
      'class_12_acc_count': class12AccCount,
      'elective_regions': electiveRegions,
      'elective_region_counts': electiveRegionCounts,
      'is_vocational': isVocational ? 1 : 0,
    });

    final effectiveClassIds =
        (classLevelIds != null && classLevelIds.isNotEmpty)
        ? classLevelIds
        : [classLevelId];
    for (var cId in effectiveClassIds) {
      await saveTextbookConfiguration(
        classLevelId: cId,
        textbookId: tbId,
        quantityPerStudent: 1,
      );
    }

    return tbId;
  }

  Future<int> updateTextbook({
    required int id,
    required String name,
    required String code,
    required String syllabus,
    required int classLevelId,
    required String subject,
    required String medium,
    required double rate,
    required int totalStock,
    String bookType = 'GENERAL',
    bool crossSyllabusAllowed = false,
    String? applicableClasses,
    List<int>? classLevelIds,
    bool isElective = false,
    int class11Count = 0,
    int class11AccCount = 0,
    int class12Count = 0,
    int class12AccCount = 0,
    String electiveRegions = 'All Regions',
    String? electiveRegionCounts,
    bool isVocational = false,
  }) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;
    final isLang =
        bookType.toUpperCase() == 'LANGUAGE' ||
        subject.toLowerCase().contains('tamil') ||
        name.toLowerCase().contains('tamil');
    final isCross =
        syllabus.toLowerCase().contains('samacheer') &&
        (crossSyllabusAllowed || isLang);

    final affected = await db.update(
      'textbooks',
      {
        'name': name,
        'code': code,
        'syllabus': syllabus,
        'class_level_id': classLevelId,
        'subject': subject,
        'medium': medium,
        'rate': rate,
        'total_stock': totalStock,
        'book_type': isLang ? 'LANGUAGE' : bookType,
        'cross_syllabus_allowed': isCross ? 1 : 0,
        'applicable_classes': applicableClasses,
        'is_elective': isElective ? 1 : 0,
        'class_11_count': class11Count,
        'class_11_acc_count': class11AccCount,
        'class_12_count': class12Count,
        'class_12_acc_count': class12AccCount,
        'elective_regions': electiveRegions,
        'elective_region_counts': electiveRegionCounts,
        'is_vocational': isVocational ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    if (classLevelIds != null && classLevelIds.isNotEmpty) {
      await db.delete(
        'textbook_configurations',
        where: 'textbook_id = ?',
        whereArgs: [id],
      );
      for (var cId in classLevelIds) {
        await saveTextbookConfiguration(
          classLevelId: cId,
          textbookId: id,
          quantityPerStudent: 1,
        );
      }
    }

    return affected;
  }

  Future<int> deleteTextbook(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('textbooks', where: 'id = ?', whereArgs: [id]);
  }

  // Textbook Distributions CRUD
  Future<List<TextbookDistributionModel>> getTextbookDistributions({
    required int academicYearId,
    String? syllabusFilter,
    bool includeCrossSyllabusForNcert = false,
    int? schoolId,
    String? schoolFilter,
    int? classLevelId,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
  }) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;
    String sql = '''
      SELECT td.*, s.name as school_name, tb.name as textbook_name, tb.syllabus, tb.rate
      FROM textbook_distributions td
      JOIN schools s ON td.school_id = s.id
      JOIN textbooks tb ON td.textbook_id = tb.id
      JOIN class_levels cl ON tb.class_level_id = cl.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      WHERE td.academic_year_id = ?
    ''';

    List<dynamic> args = [academicYearId];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      if (syllabusFilter == 'NCERT' && includeCrossSyllabusForNcert) {
        sql +=
            ''' AND (tb.syllabus LIKE '%NCERT%' OR tb.cross_syllabus_allowed = 1 OR td.cross_syllabus = 1 OR (tb.syllabus LIKE '%Samacheer%' AND (tb.book_type = 'LANGUAGE' OR LOWER(tb.subject) LIKE '%tamil%' OR LOWER(tb.subject) LIKE '%language%')))''';
      } else if (syllabusFilter == 'Samacheer') {
        sql +=
            ''' AND tb.syllabus LIKE '%Samacheer%' AND tb.cross_syllabus_allowed = 0 AND tb.book_type != 'LANGUAGE' AND LOWER(tb.subject) NOT LIKE '%tamil%' AND LOWER(tb.name) NOT LIKE '%tamil%' ''';
      } else {
        sql += ' AND tb.syllabus = ?';
        args.add(syllabusFilter);
      }
    }
    if (schoolId != null) {
      sql += ' AND td.school_id = ?';
      args.add(schoolId);
    } else if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      args.add(schoolFilter);
    }
    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      args.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      args.add(zoneFilter);
    }
    if (classLevelId != null) {
      sql += ' AND tb.class_level_id = ?';
      args.add(classLevelId);
    } else if (classFilter != null &&
        classFilter.isNotEmpty &&
        classFilter != 'All Classes') {
      final cfLower = classFilter.toLowerCase();
      if (cfLower.contains('pre-primary') ||
          cfLower.contains('lkg') && cfLower.contains('ukg')) {
        sql +=
            " AND (LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        sql += " AND (cl.display_order BETWEEN 3 AND 7)";
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        sql += " AND (cl.display_order BETWEEN 8 AND 10)";
      } else if (cfLower.contains('elementary') ||
          cfLower.contains('i to viii')) {
        sql += " AND (cl.display_order BETWEEN 3 AND 10)";
      } else if (cfLower.contains('secondary (ix & x)') ||
          cfLower == 'secondary') {
        sql += " AND (cl.display_order BETWEEN 11 AND 12)";
      } else if (cfLower.contains('higher sec') ||
          cfLower.contains('xi & xii')) {
        sql += " AND (cl.display_order BETWEEN 13 AND 16)";
      } else {
        sql +=
            ' AND (LOWER(cl.name) = ? OR LOWER(COALESCE(tb.applicable_classes, "")) LIKE ?)';
        args.add(classFilter.toLowerCase());
        args.add('%${classFilter.toLowerCase()}%');
      }
    }
    sql += ' ORDER BY s.name ASC, tb.name ASC';

    final res = await db.rawQuery(sql, args);
    return res.map((e) => TextbookDistributionModel.fromMap(e)).toList();
  }

  Future<void> saveTextbookDistribution({
    required int academicYearId,
    required int schoolId,
    required int textbookId,
    required int scBeneficiaries,
    required int oebcBeneficiaries,
    required int oldStock,
    required int distributedQuantity,
    String? className,
    bool crossSyllabus = false,
  }) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;
    final exist = await db.query(
      'textbook_distributions',
      where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
      whereArgs: [academicYearId, schoolId, textbookId],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'textbook_distributions',
        {
          'sc_beneficiaries': scBeneficiaries,
          'oebc_beneficiaries': oebcBeneficiaries,
          'old_stock': oldStock,
          'distributed_quantity': distributedQuantity,
          'class_name': className,
          'cross_syllabus': crossSyllabus ? 1 : 0,
        },
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert('textbook_distributions', {
        'academic_year_id': academicYearId,
        'school_id': schoolId,
        'textbook_id': textbookId,
        'sc_beneficiaries': scBeneficiaries,
        'oebc_beneficiaries': oebcBeneficiaries,
        'old_stock': oldStock,
        'distributed_quantity': distributedQuantity,
        'class_name': className,
        'cross_syllabus': crossSyllabus ? 1 : 0,
      });
    }
  }

  Future<int> deleteTextbookDistribution(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'textbook_distributions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Dynamically computes SC and OEBC beneficiary demand from student_counts table
  Future<Map<String, int>> getSchoolCensusBeneficiariesForTextbook({
    required int schoolId,
    required int academicYearId,
    required int textbookId,
  }) async {
    final db = await _dbHelper.database;
    final tbRes = await db.query(
      'textbooks',
      where: 'id = ?',
      whereArgs: [textbookId],
      limit: 1,
    );
    if (tbRes.isEmpty) {
      return {'sc_count': 0, 'oebc_count': 0, 'total_count': 0};
    }

    final configs = await db.query(
      'textbook_configurations',
      where: 'textbook_id = ?',
      whereArgs: [textbookId],
    );

    final Set<int> classIds = <int>{
      for (var c in configs)
        if (c['class_level_id'] != null) (c['class_level_id'] as num).toInt(),
    };
    classIds.add(tbRes.first['class_level_id'] as int);

    final Set<int> effectiveClassIds = Set<int>.from(classIds);

    int totalSc = 0;
    int totalOebc = 0;
    int totalStudents = 0;

    final scRes = await db.query(
      'student_counts',
      where: 'school_id = ? AND academic_year_id = ?',
      whereArgs: [schoolId, academicYearId],
    );

    for (var row in scRes) {
      final cId = row['class_level_id'] as int;
      if (effectiveClassIds.contains(cId)) {
        final bCount = row['boys_count'] as int? ?? 0;
        final gCount = row['girls_count'] as int? ?? 0;
        final t = bCount + gCount;
        final sc = (t / 2).floor();
        final oebc = t - sc;
        totalSc += sc;
        totalOebc += oebc;
        totalStudents += t;
      }
    }

    if (totalStudents > 0) {
      return {
        'sc_count': totalSc,
        'oebc_count': totalOebc,
        'total_count': totalStudents,
      };
    }

    return {'sc_count': 0, 'oebc_count': 0, 'total_count': 0};
  }

  // Textbook Configurations CRUD
  Future<List<TextbookConfigModel>> getTextbookConfigurations({
    String? syllabusFilter,
  }) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;

    String sql = '''
      SELECT tc.*, cl.name as class_name, tb.name as textbook_name, tb.code as textbook_code, tb.syllabus
      FROM textbook_configurations tc
      JOIN class_levels cl ON tc.class_level_id = cl.id
      JOIN textbooks tb ON tc.textbook_id = tb.id
    ''';

    List<dynamic> args = [];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      sql += ' WHERE LOWER(tb.syllabus) LIKE ?';
      args.add('%${syllabusFilter.toLowerCase()}%');
    }
    sql += ' ORDER BY cl.display_order ASC, tb.name ASC';

    final res = await db.rawQuery(sql, args);
    return res.map((e) => TextbookConfigModel.fromMap(e)).toList();
  }

  Future<void> saveTextbookConfiguration({
    required int classLevelId,
    required int textbookId,
    required int quantityPerStudent,
  }) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;

    final exist = await db.query(
      'textbook_configurations',
      where: 'class_level_id = ? AND textbook_id = ?',
      whereArgs: [classLevelId, textbookId],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'textbook_configurations',
        {'quantity_per_student': quantityPerStudent},
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert('textbook_configurations', {
        'class_level_id': classLevelId,
        'textbook_id': textbookId,
        'quantity_per_student': quantityPerStudent,
      });
    }
  }

  Future<int> deleteTextbookConfiguration(int id) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final db = await _dbHelper.database;
    return await db.delete(
      'textbook_configurations',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<Map<int, Map<String, dynamic>>> getTextbookWarehouseStockSummary(
    int academicYearId, {
    String? syllabus,
  }) async {
    final db = await _dbHelper.database;
    final books = await getTextbooks(syllabusFilter: syllabus);
    final dists = await db.rawQuery(
      '''
      SELECT textbook_id, SUM(sc_beneficiaries + oebc_beneficiaries) as total_target, SUM(distributed_quantity) as total_dist
      FROM textbook_distributions
      WHERE academic_year_id = ?
      GROUP BY textbook_id
    ''',
      [academicYearId],
    );

    final Map<int, Map<String, dynamic>> result = {};
    for (var b in books) {
      final match = dists.firstWhere(
        (d) => d['textbook_id'] == b.id,
        orElse: () => {},
      );
      final totalTarget = (match['total_target'] as num? ?? 0).toInt();
      final totalDist = (match['total_dist'] as num? ?? 0).toInt();
      final available = b.totalStock - totalDist;
      result[b.id] = {
        'item_id': b.id,
        'item_name': b.name,
        'total_stock': b.totalStock,
        'allocated_qty': totalTarget,
        'distributed_qty': totalDist,
        'available_stock': available > 0 ? available : 0,
      };
    }
    return result;
  }

  Future<int> bulkDeleteTextbooks(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'textbooks',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> bulkDeleteTextbookConfigurations(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'textbook_configurations',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> bulkDeleteTextbookDistributions(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'textbook_distributions',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}

class TextbookConfigModel {
  final int id;
  final int classLevelId;
  final String className;
  final int textbookId;
  final String textbookName;
  final String textbookCode;
  final String syllabus;
  final int quantityPerStudent;

  TextbookConfigModel({
    required this.id,
    required this.classLevelId,
    required this.className,
    required this.textbookId,
    required this.textbookName,
    required this.textbookCode,
    required this.syllabus,
    required this.quantityPerStudent,
  });

  factory TextbookConfigModel.fromMap(Map<String, dynamic> map) {
    return TextbookConfigModel(
      id: map['id'] as int,
      classLevelId: map['class_level_id'] as int,
      className: (map['class_name'] as String?) ?? 'Class',
      textbookId: map['textbook_id'] as int,
      textbookName: (map['textbook_name'] as String?) ?? 'Textbook',
      textbookCode: (map['textbook_code'] as String?) ?? 'TB_CODE',
      syllabus: (map['syllabus'] as String?) ?? 'NCERT',
      quantityPerStudent: map['quantity_per_student'] as int,
    );
  }
}
