import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../database/database_helper.dart';

class WarehouseStockItemModel {
  final int itemId;
  final String itemCode;
  final String itemName;
  final String itemCategoryOrClass;
  final String specification; // 'Meters' for uniforms, 'books' for textbooks, 'notebooks' for notebooks, 'Pairs' for shoes, 'Pieces' for bags
  final String itemType; // 'Garment', 'Shoe', 'Bag', 'Textbook', 'Notebook'
  final int neededStock; // sets / books / notebooks / pairs / bags
  final double neededMeters; // total cloth fabric demand in meters
  final double openingStock; // opening stock in meters (or units)
  final double receivedStock; // inward / received stock in meters (or units)
  final double distributedStock; // dispatched stock in meters (or units)
  final String stockUnit; // 'Meters', 'Pairs', 'Pieces', 'Books', 'Notebooks'
  final String regionName; // 'Puducherry', 'Karaikal', 'Mahe', 'Yanam'
  final String? remarks;
  final String updatedAt;

  WarehouseStockItemModel({
    required this.itemId,
    required this.itemCode,
    required this.itemName,
    required this.itemCategoryOrClass,
    required this.specification,
    this.itemType = 'Garment',
    required this.neededStock,
    this.neededMeters = 0.0,
    required this.openingStock,
    required this.receivedStock,
    required this.distributedStock,
    this.stockUnit = 'Meters',
    this.regionName = 'Puducherry',
    this.remarks,
    required this.updatedAt,
  });

  bool get isGarment => itemType.toLowerCase() == 'garment';
  bool get isShoe => itemType.toLowerCase() == 'shoe';
  bool get isBag => itemType.toLowerCase() == 'bag';

  int get neededSets => neededStock;
  double get meterPerSetRatio => (neededSets > 0 && neededMeters > 0) ? (neededMeters / neededSets) : 1.25;

  double get totalAvailableStock => openingStock + receivedStock;
  double get closingBalance => (totalAvailableStock - distributedStock) > 0
      ? (totalAvailableStock - distributedStock)
      : 0.0;

  double get deficit => (neededMeters > 0)
      ? ((neededMeters > totalAvailableStock) ? (neededMeters - totalAvailableStock) : 0.0)
      : ((neededStock > totalAvailableStock) ? (neededStock - totalAvailableStock).toDouble() : 0.0);

  double get pendingDispatch => (neededMeters > 0)
      ? ((neededMeters > distributedStock) ? (neededMeters - distributedStock) : 0.0)
      : ((neededStock > distributedStock) ? (neededStock - distributedStock).toDouble() : 0.0);

  bool get isOutOfStock => totalAvailableStock == 0;
  bool get hasShortage => deficit > 0;
  bool get isInStock => totalAvailableStock > 0 && !hasShortage;
}

class SchoolStockRequirementModel {
  final int schoolId;
  final String schoolCode;
  final String schoolName;
  final String taluk;
  final String zone;
  final int neededQty;
  final double neededMeters;
  final int distributedQty;

  SchoolStockRequirementModel({
    required this.schoolId,
    required this.schoolCode,
    required this.schoolName,
    required this.taluk,
    required this.zone,
    required this.neededQty,
    this.neededMeters = 0.0,
    required this.distributedQty,
  });

  int get pendingQty => (neededQty - distributedQty) > 0 ? (neededQty - distributedQty) : 0;
  bool get isFulfilled => distributedQty >= neededQty && neededQty > 0;
}

class WarehouseStockRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Gets all catalog items for a scheme populated with warehouse stock for [academicYearId]
  Future<List<WarehouseStockItemModel>> getWarehouseStockSummary({
    required int academicYearId,
    required String schemeType, // 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'
    bool isActual = false,
  }) async {
    await _dbHelper.ensureWarehouseStockSchemaPublic();
    await _dbHelper.ensureUniformSchemaPublic();
    final db = await _dbHelper.database;
    final List<WarehouseStockItemModel> list = [];

    // Find previous academic year for auto-carryover if available
    int? prevAyId;
    final currentAyRes = await db.query('academic_years', where: 'id = ?', whereArgs: [academicYearId]);
    if (currentAyRes.isNotEmpty) {
      final prevAyRes = await db.rawQuery(
        'SELECT id FROM academic_years WHERE id < ? ORDER BY id DESC LIMIT 1',
        [academicYearId],
      );
      if (prevAyRes.isNotEmpty) {
        prevAyId = prevAyRes.first['id'] as int?;
      }
    }

    if (schemeType == 'UNIFORM') {
      final items = await db.query('uniform_items', orderBy: 'id ASC');
      final distTable = isActual ? 'actual_uniform_distributions' : 'uniform_distributions';
      
      for (var item in items) {
        final itemId = item['id'] as int;
        final iCode = item['code'] as String? ?? '';
        final iName = item['name'] as String? ?? '';
        final iType = (item['item_type'] as String? ?? 'Garment');
        final isG = iType.toLowerCase() == 'garment';
        final isS = iType.toLowerCase() == 'shoe';
        final isB = iType.toLowerCase() == 'bag';
        final unit = item['unit'] as String? ?? (isS ? 'Pairs' : (isB ? 'Pieces' : 'Meters'));

        // 1. Stock entry
        final entryRes = await db.query(
          'warehouse_stock_entries',
          where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ?',
          whereArgs: [academicYearId, schemeType, itemId],
        );

        double opening = 0.0;
        double received = 0.0;
        String stockUnit = unit;
        String regName = 'Puducherry';
        String? remarks;
        String updatedAt = '';

        if (entryRes.isNotEmpty) {
          for (var row in entryRes) {
            opening += (row['opening_stock'] as num? ?? 0.0).toDouble();
            received += (row['received_stock'] as num? ?? 0.0).toDouble();
          }
          final row = entryRes.first;
          stockUnit = (row['stock_unit'] as String?) ?? unit;
          regName = (row['region_name'] as String?) ?? 'Puducherry';
          remarks = entryRes.map((r) => r['remarks'] as String?).where((r) => r != null && r.isNotEmpty).join('; ');
          updatedAt = (row['updated_at'] as String?) ?? '';
        } else if (prevAyId != null) {
          opening = (await _getPreviousYearClosing(db, prevAyId, schemeType, itemId)).toDouble();
          if (opening == 0.0) {
            opening = (item['total_stock'] as num? ?? 0.0).toDouble();
          }
        } else {
          opening = (item['total_stock'] as num? ?? 0.0).toDouble();
        }

        // 2. Needed sets & meters, and distributed sets
        final neededUnits = await _calculateUniformItemNeeded(db, academicYearId, itemId, iCode, iName, itemType: iType, isActual: isActual);
        final neededM = isG
            ? await _calculateUniformItemMeters(db, academicYearId, itemId, iCode, iName, neededUnits, isActual: isActual)
            : 0.0;
        final distRes = await db.rawQuery('''
          SELECT COALESCE(SUM(distributed_qty), 0) as total_dist
          FROM $distTable
          WHERE academic_year_id = ? AND uniform_item_id = ?
        ''', [academicYearId, itemId]);
        final distributed = (distRes.first['total_dist'] as num? ?? 0).toDouble();

        String itemCategory = isS
            ? 'Shoe / Footwear'
            : (isB ? 'School Bag' : 'Garment Piece');

        list.add(WarehouseStockItemModel(
          itemId: itemId,
          itemCode: iCode,
          itemName: iName,
          itemCategoryOrClass: itemCategory,
          specification: unit,
          itemType: iType,
          neededStock: neededUnits,
          neededMeters: neededM,
          openingStock: opening,
          receivedStock: received,
          distributedStock: distributed,
          stockUnit: stockUnit,
          regionName: regName,
          remarks: remarks,
          updatedAt: updatedAt,
        ));
      }
    } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
      final syllabusFilter = schemeType == 'NCERT' ? 'NCERT' : 'Samacheer';
      final distTable = isActual ? 'actual_textbook_distributions' : 'textbook_distributions';
      final books = await db.rawQuery('''
        SELECT tb.*, cl.name as class_name
        FROM textbooks tb
        LEFT JOIN class_levels cl ON tb.class_level_id = cl.id
        WHERE tb.syllabus = ?
        ORDER BY cl.display_order ASC, tb.name ASC
      ''', [syllabusFilter]);

      for (var b in books) {
        final itemId = b['id'] as int;
        final bCode = b['code'] as String? ?? '';
        final bName = b['name'] as String? ?? '';
        final className = b['class_name'] as String? ?? 'Class';
        final appClasses = b['applicable_classes'] as String?;
        final displayClass = (appClasses != null && appClasses.trim().isNotEmpty) ? appClasses : className;
        final term = b['term'] as String? ?? 'Full Year';

        final entryRes = await db.query(
          'warehouse_stock_entries',
          where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ?',
          whereArgs: [academicYearId, schemeType, itemId],
        );

        int opening = 0;
        int received = 0;
        String? remarks;
        String updatedAt = '';

        if (entryRes.isNotEmpty) {
          for (var row in entryRes) {
            opening += (row['opening_stock'] as num? ?? 0).toInt();
            received += (row['received_stock'] as num? ?? 0).toInt();
          }
          final row = entryRes.first;
          remarks = entryRes.map((r) => r['remarks'] as String?).where((r) => r != null && r.isNotEmpty).join('; ');
          updatedAt = (row['updated_at'] as String?) ?? '';
        } else if (prevAyId != null) {
          opening = await _getPreviousYearClosing(db, prevAyId, schemeType, itemId);
          if (opening == 0) {
            opening = (b['total_stock'] as num? ?? 0).toInt();
          }
        } else {
          opening = (b['total_stock'] as num? ?? 0).toInt();
        }

        final needed = await _calculateTextbookNeeded(db, academicYearId, itemId, isActual: isActual);
        final distRes = await db.rawQuery('''
          SELECT COALESCE(SUM(distributed_quantity), 0) as total_dist
          FROM $distTable
          WHERE academic_year_id = ? AND textbook_id = ?
        ''', [academicYearId, itemId]);
        final distributed = (distRes.first['total_dist'] as num? ?? 0).toInt();

        list.add(WarehouseStockItemModel(
          itemId: itemId,
          itemCode: bCode,
          itemName: bName,
          itemCategoryOrClass: displayClass,
          specification: '$syllabusFilter ($term)',
          itemType: 'Textbook',
          neededStock: needed,
          openingStock: opening.toDouble(),
          receivedStock: received.toDouble(),
          distributedStock: distributed.toDouble(),
          stockUnit: 'Books',
          remarks: remarks,
          updatedAt: updatedAt,
        ));
      }
    } else if (schemeType == 'NOTEBOOK') {
      final distTable = isActual ? 'actual_notebook_distributions' : 'notebook_distributions';
      final notes = await db.rawQuery('''
        SELECT ni.*, cl.name as class_name
        FROM notebook_items ni
        LEFT JOIN class_levels cl ON ni.class_level_id = cl.id
        ORDER BY cl.display_order ASC, ni.name ASC
      ''');

      for (var n in notes) {
        final itemId = n['id'] as int;
        final nCode = n['code'] as String? ?? '';
        final nName = n['name'] as String? ?? '';
        final className = n['class_name'] as String? ?? 'Class';
        final type = n['type'] as String? ?? 'Exercise';
        final pages = n['page_count'] as int? ?? 80;

        final entryRes = await db.query(
          'warehouse_stock_entries',
          where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ?',
          whereArgs: [academicYearId, schemeType, itemId],
        );

        int opening = 0;
        int received = 0;
        String? remarks;
        String updatedAt = '';

        if (entryRes.isNotEmpty) {
          for (var row in entryRes) {
            opening += (row['opening_stock'] as num? ?? 0).toInt();
            received += (row['received_stock'] as num? ?? 0).toInt();
          }
          final row = entryRes.first;
          remarks = entryRes.map((r) => r['remarks'] as String?).where((r) => r != null && r.isNotEmpty).join('; ');
          updatedAt = (row['updated_at'] as String?) ?? '';
        } else if (prevAyId != null) {
          opening = await _getPreviousYearClosing(db, prevAyId, schemeType, itemId);
          if (opening == 0) {
            opening = (n['total_stock'] as num? ?? 0).toInt();
          }
        } else {
          opening = (n['total_stock'] as num? ?? 0).toInt();
        }

        final needed = await _calculateNotebookNeeded(db, academicYearId, itemId, isActual: isActual);
        final distRes = await db.rawQuery('''
          SELECT COALESCE(SUM(distributed_quantity), 0) as total_dist
          FROM $distTable
          WHERE academic_year_id = ? AND notebook_item_id = ?
        ''', [academicYearId, itemId]);
        final distributed = (distRes.first['total_dist'] as num? ?? 0).toInt();

        list.add(WarehouseStockItemModel(
          itemId: itemId,
          itemCode: nCode,
          itemName: nName,
          itemCategoryOrClass: className,
          specification: '$type ($pages Pgs)',
          itemType: 'Notebook',
          neededStock: needed,
          openingStock: opening.toDouble(),
          receivedStock: received.toDouble(),
          distributedStock: distributed.toDouble(),
          stockUnit: 'Notebooks',
          remarks: remarks,
          updatedAt: updatedAt,
        ));
      }
    }

    return list;
  }

  bool _isClassEnabled(String? configuredClasses, String className) {
    if (configuredClasses == null) return true;
    final trimmed = configuredClasses.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'all') return true;
    final allowed = trimmed.split(',').map((c) => c.trim().toLowerCase()).toSet();
    final lowerName = className.trim().toLowerCase();
    if (allowed.contains(lowerName)) return true;

    // Accountancy & Stream aliasing:
    // If school has 'Class 11' enabled, it covers 'Class 11 (Acc)' / 'XI (Acc)'
    if ((lowerName.contains('11 (acc)') || lowerName.contains('xi (acc)')) &&
        (allowed.contains('class 11') || allowed.contains('11') || allowed.contains('xi'))) {
      return true;
    }
    // If school has 'Class 12' enabled, it covers 'Class 12 (Acc)' / 'XII (Acc)'
    if ((lowerName.contains('12 (acc)') || lowerName.contains('xii (acc)')) &&
        (allowed.contains('class 12') || allowed.contains('12') || allowed.contains('xii'))) {
      return true;
    }

    return false;
  }

  Future<int> _calculateUniformItemNeeded(
    dynamic db,
    int academicYearId,
    int itemId,
    String code,
    String name, {
    String itemType = 'Garment',
    bool isActual = false,
  }) async {
    final codeUpper = code.toUpperCase();
    final nameUpper = name.toUpperCase();
    final typeLower = itemType.toLowerCase();
    final distTable = isActual ? 'actual_uniform_distributions' : 'uniform_distributions';
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';

    final distRes = await db.rawQuery('''
      SELECT COALESCE(SUM(target_qty), 0) as total_needed
      FROM $distTable
      WHERE academic_year_id = ? AND uniform_item_id = ?
    ''', [academicYearId, itemId]);
    final explicitTarget = (distRes.first['total_needed'] as num? ?? 0).toInt();
    if (explicitTarget > 0) return explicitTarget;

    // Fetch all student count rows for active schools where uniform_enabled = 1
    final rows = await db.rawQuery('''
      SELECT sc.boys_count, sc.girls_count, cl.name as class_name, cl.display_order, sbs.uniform_classes
      FROM $studentTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN school_benefit_settings sbs ON sc.school_id = sbs.school_id
      WHERE sc.academic_year_id = ? AND COALESCE(sbs.uniform_enabled, 1) = 1
    ''', [academicYearId]);

    int totalBoys = 0;
    int totalGirls = 0;
    int totalSeniorGirls = 0;
    int elementaryBoys = 0;
    int elementaryGirls = 0;

    for (var r in rows) {
      final className = r['class_name'] as String? ?? '';
      final uClasses = r['uniform_classes'] as String?;
      if (!_isClassEnabled(uClasses, className)) continue;

      final b = (r['boys_count'] as num? ?? 0).toInt();
      final g = (r['girls_count'] as num? ?? 0).toInt();
      final displayOrder = (r['display_order'] as num? ?? 1).toInt();

      totalBoys += b;
      totalGirls += g;
      if (displayOrder >= 8) {
        totalSeniorGirls += g;
      }
      final cNameLower = className.toLowerCase().trim();
      final isElementary = (displayOrder >= 1 &&
          displayOrder <= 8 &&
          cNameLower.startsWith('class') &&
          !cNameLower.contains('9') &&
          !cNameLower.contains('10') &&
          !cNameLower.contains('11') &&
          !cNameLower.contains('12'));
      if (isElementary) {
        elementaryBoys += b;
        elementaryGirls += g;
      }
    }

    // For Shoes: 1 pair per student beneficiary in enabled elementary classes (Classes I to VIII)
    // For Shoes: 1 pair per student beneficiary in uniform-enabled classes
    if (typeLower == 'shoe') {
      if (codeUpper.contains('BOY') || nameUpper.contains('BOY')) {
        return elementaryBoys;
        return totalBoys;
      } else if (codeUpper.contains('GIRL') || nameUpper.contains('GIRL')) {
        return elementaryGirls;
        return totalGirls;
      } else {
        return elementaryBoys + elementaryGirls;
        return totalBoys + totalGirls;
      }
    }

    // For Bags: 1 piece per student beneficiary in enabled elementary classes (Classes I to VIII)
    // For Bags: 1 piece per student beneficiary in uniform-enabled classes
    if (typeLower == 'bag') {
      return elementaryBoys + elementaryGirls;
      return totalBoys + totalGirls;
    }

    // Dynamic estimation from student counts (2 sets per student for garments)
    if (codeUpper.contains('SHIRT') || nameUpper.contains('SHIRT')) {
      return (totalBoys + totalGirls) * 2;
    } else if (codeUpper.contains('BOYS') || codeUpper.contains('BOTTOM') || nameUpper.contains('BOYS') || nameUpper.contains('SHORTS')) {
      return totalBoys * 2;
    } else if (codeUpper.contains('GIRL') || codeUpper.contains('SKIRT') || codeUpper.contains('CHUDI') || nameUpper.contains('GIRL') || nameUpper.contains('SKIRT')) {
      return totalGirls * 2;
    } else if (codeUpper.contains('OVERCOAT') || nameUpper.contains('OVERCOAT') || nameUpper.contains('COAT')) {
      return totalSeniorGirls * 2;
    } else {
      return (totalBoys + totalGirls) * 2;
    }
  }

  Future<double> _calculateUniformItemMeters(dynamic db, int academicYearId, int itemId, String code, String name, int neededSets, {bool isActual = false}) async {
    final codeUpper = code.toUpperCase();
    final nameUpper = name.toUpperCase();
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';

    try {
      final cfgRes = await db.rawQuery('''
        SELECT sc.boys_count, sc.girls_count, cl.name as class_name, uc.gender, uc.meter, sbs.uniform_classes
        FROM $studentTable sc
        JOIN class_levels cl ON sc.class_level_id = cl.id
        JOIN uniform_configurations uc ON sc.class_level_id = uc.class_level_id AND uc.uniform_item_id = ?
        JOIN school_benefit_settings sbs ON sc.school_id = sbs.school_id
        WHERE sc.academic_year_id = ? AND COALESCE(sbs.uniform_enabled, 1) = 1
      ''', [itemId, academicYearId]);

      double totalConfiguredM = 0.0;
      for (var r in cfgRes) {
        final className = r['class_name'] as String? ?? '';
        final uClasses = r['uniform_classes'] as String?;
        if (!_isClassEnabled(uClasses, className)) continue;

        final b = (r['boys_count'] as num? ?? 0).toInt();
        final g = (r['girls_count'] as num? ?? 0).toInt();
        final gender = r['gender'] as String? ?? 'All';
        final meter = (r['meter'] as num? ?? 0.0).toDouble();

        final gLower = gender.toLowerCase().trim();
        if (gLower == 'boys') {
          totalConfiguredM += b * meter * 2;
        } else if (gLower == 'girls') {
          totalConfiguredM += g * meter * 2;
        } else {
          totalConfiguredM += (b + g) * meter * 2;
        }
      }
      if (totalConfiguredM > 0) return totalConfiguredM;
    } catch (_) {}

    // Fallback statutory multipliers per set
    if (codeUpper.contains('SHIRT') || nameUpper.contains('SHIRT')) {
      return neededSets * 1.25;
    } else if (codeUpper.contains('BOYS') || codeUpper.contains('BOTTOM') || nameUpper.contains('BOYS') || nameUpper.contains('SHORTS')) {
      return neededSets * 1.50;
    } else if (codeUpper.contains('GIRL') || codeUpper.contains('SKIRT') || codeUpper.contains('CHUDI') || nameUpper.contains('GIRL') || nameUpper.contains('SKIRT')) {
      return neededSets * 1.40;
    } else if (codeUpper.contains('OVERCOAT') || nameUpper.contains('OVERCOAT') || nameUpper.contains('COAT')) {
      return neededSets * 0.75;
    } else {
      return neededSets * 1.25;
    }
  }

  Future<int> _calculateTextbookNeeded(dynamic db, int academicYearId, int textbookId, {bool isActual = false}) async {
    final distTable = isActual ? 'actual_textbook_distributions' : 'textbook_distributions';
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';

    if (!isActual) {
      final distRes = await db.rawQuery('''
        SELECT COALESCE(SUM(sc_beneficiaries + oebc_beneficiaries), 0) as total_needed
        FROM $distTable
        WHERE academic_year_id = ? AND textbook_id = ?
      ''', [academicYearId, textbookId]);
      final explicitTarget = (distRes.first['total_needed'] as num? ?? 0).toInt();
      if (explicitTarget > 0) return explicitTarget;
    }

    final tbRes = await db.rawQuery('''
      SELECT tb.class_level_id, tb.syllabus, tb.is_elective, tb.class_11_count, tb.class_12_count, tb.applicable_classes, cl.name as class_name
      FROM textbooks tb
      LEFT JOIN class_levels cl ON tb.class_level_id = cl.id
      WHERE tb.id = ?
    ''', [textbookId]);

    if (tbRes.isNotEmpty) {
      final isElec = (tbRes.first['is_elective'] as int? ?? 0) == 1;
      final c11 = (tbRes.first['class_11_count'] as num? ?? 0).toInt();
      final c12 = (tbRes.first['class_12_count'] as num? ?? 0).toInt();
      final classLevelId = tbRes.first['class_level_id'] as int?;
      final className = tbRes.first['class_name'] as String? ?? '';
      final appClasses = (tbRes.first['applicable_classes'] as String? ?? className);
      final syllabus = (tbRes.first['syllabus'] as String? ?? 'NCERT').toUpperCase();
      final isNcert = syllabus.contains('NCERT');
      final enabledCol = isNcert ? 'ncert_enabled' : 'samacheer_enabled';
      final classesCol = isNcert ? 'ncert_classes' : 'samacheer_classes';

      // 1. Fetch all configured class level ids for this textbook
      final configRows = await db.query(
        'textbook_configurations',
        where: 'textbook_id = ?',
        whereArgs: [textbookId],
      );
      final configuredClassIds = <int>{
        for (var c in configRows)
          if (c['class_level_id'] != null) (c['class_level_id'] as num).toInt()
      };
      if (classLevelId != null) configuredClassIds.add(classLevelId);

      final classLevels = await db.query('class_levels');
      final Map<int, String> classIdToName = {
        for (var cl in classLevels) cl['id'] as int: cl['name'] as String
      };
      final appTokens = appClasses.split(',').map((c) => c.trim().toLowerCase()).where((c) => c.isNotEmpty).toSet();
      for (var cl in classLevels) {
        final cName = (cl['name'] as String).toLowerCase();
        if (appTokens.contains(cName)) {
          configuredClassIds.add(cl['id'] as int);
        }
      }

      int totalNeeded = 0;

      if (configuredClassIds.isNotEmpty) {
        final placeholders = List.filled(configuredClassIds.length, '?').join(',');
        final rows = await db.rawQuery('''
          SELECT sc.boys_count, sc.girls_count, cl.name as class_name, sbs.$classesCol as target_classes
          FROM $studentTable sc
          JOIN schools s ON sc.school_id = s.id
          LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id
          JOIN class_levels cl ON sc.class_level_id = cl.id
          WHERE sc.academic_year_id = ?
            AND s.status = 'Active'
            AND COALESCE(sbs.$enabledCol, 1) = 1
            AND sc.class_level_id IN ($placeholders)
        ''', [academicYearId, ...configuredClassIds]);

        for (var r in rows) {
          final cName = r['class_name'] as String? ?? '';
          final targetClasses = r['target_classes'] as String?;
          if (!_isClassEnabled(targetClasses, cName)) continue;

          final b = (r['boys_count'] as num? ?? 0).toInt();
          final g = (r['girls_count'] as num? ?? 0).toInt();
          totalNeeded += (b + g);
        }

        // For elective subjects with explicit manual allocations
        if (isElec && (c11 > 0 || c12 > 0) && totalNeeded == 0) {
          totalNeeded = c11 + c12;
        }
      }

      return totalNeeded;
    }
    return 0;
  }

  Future<int> _calculateNotebookNeeded(dynamic db, int academicYearId, int notebookId, {bool isActual = false}) async {
    final distTable = isActual ? 'actual_notebook_distributions' : 'notebook_distributions';
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';

    if (!isActual) {
      final distRes = await db.rawQuery('''
        SELECT COALESCE(SUM(sc_beneficiaries + oebc_beneficiaries), 0) as total_needed
        FROM $distTable
        WHERE academic_year_id = ? AND notebook_item_id = ?
      ''', [academicYearId, notebookId]);
      final explicitTarget = (distRes.first['total_needed'] as num? ?? 0).toInt();
      if (explicitTarget > 0) return explicitTarget;
    }

    final nbRes = await db.rawQuery('''
      SELECT nb.class_level_id, nb.type, nb.applicable_classes, nb.is_elective,
             nb.class_11_count, nb.class_11_acc_count, nb.class_12_count, nb.class_12_acc_count,
             cl.name as class_name
      FROM notebook_items nb
      LEFT JOIN class_levels cl ON nb.class_level_id = cl.id
      WHERE nb.id = ?
    ''', [notebookId]);

    if (nbRes.isNotEmpty) {
      final classLevelId = nbRes.first['class_level_id'] as int?;
      final className = nbRes.first['class_name'] as String? ?? '';
      final appClasses = nbRes.first['applicable_classes'] as String? ?? className;
      final type = (nbRes.first['type'] as String? ?? '').toLowerCase();
      final isCursive = type.contains('cursive');
      final isElec = (nbRes.first['is_elective'] as int? ?? 0) == 1;
      final enabledCol = isCursive ? 'cursive_notebook_enabled' : 'exercise_notebook_enabled';
      final classesCol = isCursive ? 'cursive_notebook_classes' : 'exercise_notebook_classes';

      final configRows = await db.query(
        'notebook_configurations',
        where: 'notebook_item_id = ?',
        whereArgs: [notebookId],
      );
      final Set<int> configuredClassIds = <int>{
        for (var c in configRows)
          if (c['class_level_id'] != null) (c['class_level_id'] as num).toInt()
      };
      if (classLevelId != null) configuredClassIds.add(classLevelId);

      // If elective with counts, sum them up as needed demand
      final c11 = (nbRes.first['class_11_count'] as num? ?? 0).toInt();
      final c11Acc = (nbRes.first['class_11_acc_count'] as num? ?? 0).toInt();
      final c12 = (nbRes.first['class_12_count'] as num? ?? 0).toInt();
      final c12Acc = (nbRes.first['class_12_acc_count'] as num? ?? 0).toInt();
      final electiveTotal = c11 + c11Acc + c12 + c12Acc;
      if (isElec && electiveTotal > 0) {
        return electiveTotal;
      }

      if (configuredClassIds.isNotEmpty) {
        final placeholders = List.filled(configuredClassIds.length, '?').join(',');
        final rows = await db.rawQuery('''
          SELECT sc.boys_count, sc.girls_count, cl.name as c_name, sbs.$classesCol as target_classes
          FROM $studentTable sc
          JOIN school_benefit_settings sbs ON sc.school_id = sbs.school_id
          JOIN class_levels cl ON sc.class_level_id = cl.id
          WHERE sc.academic_year_id = ? AND sc.class_level_id IN ($placeholders) AND COALESCE(sbs.$enabledCol, 1) = 1
        ''', [academicYearId, ...configuredClassIds]);

        int total = 0;
        for (var r in rows) {
          final tClasses = r['target_classes'] as String?;
          final cName = r['c_name'] as String? ?? '';
          if (!_isClassEnabled(tClasses, cName)) continue;

          final b = (r['boys_count'] as num? ?? 0).toInt();
          final g = (r['girls_count'] as num? ?? 0).toInt();
          total += (b + g);
        }
        return total;
      }
    }
    return 0;
  }

  /// Fetches the breakdown of needed and distributed stocks across all schools for a specific item
  Future<List<SchoolStockRequirementModel>> getItemSchoolBreakdown({
    required int academicYearId,
    required String schemeType,
    required int itemId,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final List<SchoolStockRequirementModel> breakdown = [];
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';

    try {
      if (schemeType == 'UNIFORM') {
        final itemRes = await db.query('uniform_items', where: 'id = ?', whereArgs: [itemId]);
        final code = itemRes.isNotEmpty ? (itemRes.first['code'] as String? ?? '') : '';
        final name = itemRes.isNotEmpty ? (itemRes.first['name'] as String? ?? '') : '';
        final itemType = itemRes.isNotEmpty ? (itemRes.first['item_type'] as String? ?? 'Garment') : 'Garment';
        final typeLower = itemType.toLowerCase();
        final codeUpper = code.toUpperCase();
        final nameUpper = name.toUpperCase();
        final distTable = isActual ? 'actual_uniform_distributions' : 'uniform_distributions';

        final schools = await db.rawQuery('''
          SELECT s.id as school_id, s.udise_code as school_code, s.name as school_name,
                 COALESCE(z.name, 'Default Zone') as taluk,
                 COALESCE(r.name, 'Default Region') as zone,
                 COALESCE(sbs.uniform_enabled, 1) as uniform_enabled,
                 sbs.uniform_classes,
                 COALESCE(ud.target_qty, 0) as explicit_target,
                 COALESCE(ud.distributed_qty, 0) as distributed_qty
          FROM schools s
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id
          LEFT JOIN $distTable ud ON s.id = ud.school_id AND ud.academic_year_id = ? AND ud.uniform_item_id = ?
          ORDER BY z.name ASC, s.name ASC
        ''', [academicYearId, itemId]);

        for (var r in schools) {
          final sId = r['school_id'] as int;
          final uniformEnabled = (r['uniform_enabled'] as int? ?? 1) == 1;
          final uClasses = r['uniform_classes'] as String?;
          int needed = (r['explicit_target'] as num? ?? 0).toInt();
          final distributed = (r['distributed_qty'] as num? ?? 0).toInt();

          if (!uniformEnabled && needed == 0 && distributed == 0) {
            continue;
          }

          double schoolM = 0.0;

          if (needed == 0 && uniformEnabled) {
            // Query class-wise counts for this school
            final scRows = await db.rawQuery('''
              SELECT sc.boys_count, sc.girls_count, cl.name as class_name, cl.display_order
              FROM $studentTable sc
              JOIN class_levels cl ON sc.class_level_id = cl.id
              WHERE sc.school_id = ? AND sc.academic_year_id = ?
            ''', [sId, academicYearId]);

            int schoolBoys = 0;
            int schoolGirls = 0;
            int schoolSeniorGirls = 0;
            int elemBoys = 0;
            int elemGirls = 0;

            for (var sc in scRows) {
              final cName = sc['class_name'] as String? ?? '';
              if (!_isClassEnabled(uClasses, cName)) continue;

              final b = (sc['boys_count'] as num? ?? 0).toInt();
              final g = (sc['girls_count'] as num? ?? 0).toInt();
              final dOrder = (sc['display_order'] as num? ?? 1).toInt();

              schoolBoys += b;
              schoolGirls += g;
              if (dOrder >= 8) {
                schoolSeniorGirls += g;
              }
              final scNameLower = cName.toLowerCase().trim();
              final isElementary = (dOrder >= 1 &&
                  dOrder <= 8 &&
                  scNameLower.startsWith('class') &&
                  !scNameLower.contains('9') &&
                  !scNameLower.contains('10') &&
                  !scNameLower.contains('11') &&
                  !scNameLower.contains('12'));
              if (isElementary) {
                elemBoys += b;
                elemGirls += g;
              }
            }

            final schoolTotal = schoolBoys + schoolGirls;
            final elemTotal = elemBoys + elemGirls;

            if (schoolTotal == 0 && distributed == 0) {
              continue;
            }

            if (typeLower == 'shoe') {
              if (codeUpper.contains('BOY') || nameUpper.contains('BOY')) {
                needed = elemBoys;
                needed = schoolBoys;
              } else if (codeUpper.contains('GIRL') || nameUpper.contains('GIRL')) {
                needed = elemGirls;
                needed = schoolGirls;
              } else {
                needed = elemTotal;
                needed = schoolTotal;
              }
            } else if (typeLower == 'bag') {
              needed = elemTotal;
              needed = schoolTotal;
            } else {
              if (codeUpper.contains('SHIRT') || nameUpper.contains('SHIRT')) {
                needed = schoolTotal * 2;
              } else if (codeUpper.contains('BOYS') || codeUpper.contains('BOTTOM') || nameUpper.contains('BOYS') || nameUpper.contains('SHORTS')) {
                needed = schoolBoys * 2;
              } else if (codeUpper.contains('GIRL') || codeUpper.contains('SKIRT') || codeUpper.contains('CHUDI') || nameUpper.contains('GIRL') || nameUpper.contains('SKIRT')) {
                needed = schoolGirls * 2;
              } else if (codeUpper.contains('OVERCOAT') || nameUpper.contains('OVERCOAT') || nameUpper.contains('COAT')) {
                needed = schoolSeniorGirls * 2;
              } else {
                needed = schoolTotal * 2;
              }
            }

            // Calculate meters for garment
            if (typeLower == 'garment') {
              try {
                final scCfgRes = await db.rawQuery('''
                  SELECT sc.boys_count, sc.girls_count, cl.name as class_name, uc.gender, uc.meter
                  FROM $studentTable sc
                  JOIN class_levels cl ON sc.class_level_id = cl.id
                  JOIN uniform_configurations uc ON sc.class_level_id = uc.class_level_id AND uc.uniform_item_id = ?
                  WHERE sc.school_id = ? AND sc.academic_year_id = ?
                ''', [itemId, sId, academicYearId]);

                for (var cfg in scCfgRes) {
                  final cName = cfg['class_name'] as String? ?? '';
                  if (!_isClassEnabled(uClasses, cName)) continue;

                  final b = (cfg['boys_count'] as num? ?? 0).toInt();
                  final g = (cfg['girls_count'] as num? ?? 0).toInt();
                  final gender = cfg['gender'] as String? ?? 'All';
                  final meter = (cfg['meter'] as num? ?? 0.0).toDouble();

                  final gLower = gender.toLowerCase().trim();
                  if (gLower == 'boys') {
                    schoolM += b * meter * 2;
                  } else if (gLower == 'girls') {
                    schoolM += g * meter * 2;
                  } else {
                    schoolM += (b + g) * meter * 2;
                  }
                }
              } catch (_) {}

              if (schoolM == 0.0 && needed > 0) {
                if (codeUpper.contains('SHIRT') || nameUpper.contains('SHIRT')) {
                  schoolM = needed * 1.25;
                } else if (codeUpper.contains('BOYS') || codeUpper.contains('BOTTOM') || nameUpper.contains('BOYS') || nameUpper.contains('SHORTS')) {
                  schoolM = needed * 1.50;
                } else if (codeUpper.contains('GIRL') || codeUpper.contains('SKIRT') || codeUpper.contains('CHUDI') || nameUpper.contains('GIRL') || nameUpper.contains('SKIRT')) {
                  schoolM = needed * 1.40;
                } else if (codeUpper.contains('OVERCOAT') || nameUpper.contains('OVERCOAT') || nameUpper.contains('COAT')) {
                  schoolM = needed * 0.75;
                } else {
                  schoolM = needed * 1.25;
                }
              }
            }
          }

          breakdown.add(SchoolStockRequirementModel(
            schoolId: sId,
            schoolCode: r['school_code'] as String? ?? '',
            schoolName: r['school_name'] as String? ?? '',
            taluk: r['taluk'] as String? ?? '',
            zone: r['zone'] as String? ?? '',
            neededQty: needed,
            neededMeters: schoolM,
            distributedQty: distributed,
          ));
        }
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final tbRes = await db.rawQuery('''
          SELECT tb.class_level_id, tb.syllabus, tb.is_elective, tb.class_11_count, tb.class_12_count, tb.applicable_classes, cl.name as class_name
          FROM textbooks tb
          LEFT JOIN class_levels cl ON tb.class_level_id = cl.id
          WHERE tb.id = ?
        ''', [itemId]);
        final classLevelId = tbRes.isNotEmpty ? (tbRes.first['class_level_id'] as int?) : null;
        final className = tbRes.isNotEmpty ? (tbRes.first['class_name'] as String? ?? '') : '';
        final appClasses = tbRes.isNotEmpty ? (tbRes.first['applicable_classes'] as String? ?? className) : className;
        final isElec = tbRes.isNotEmpty && (tbRes.first['is_elective'] as int? ?? 0) == 1;
        final c11 = tbRes.isNotEmpty ? (tbRes.first['class_11_count'] as num? ?? 0).toInt() : 0;
        final c12 = tbRes.isNotEmpty ? (tbRes.first['class_12_count'] as num? ?? 0).toInt() : 0;
        final distTable = isActual ? 'actual_textbook_distributions' : 'textbook_distributions';
        final isNcert = schemeType == 'NCERT';
        final enabledCol = isNcert ? 'ncert_enabled' : 'samacheer_enabled';
        final classesCol = isNcert ? 'ncert_classes' : 'samacheer_classes';

        final configRows = await db.query(
          'textbook_configurations',
          where: 'textbook_id = ?',
          whereArgs: [itemId],
        );
        final configuredClassIds = <int>{
          for (var c in configRows)
            if (c['class_level_id'] != null) (c['class_level_id'] as num).toInt()
        };
        if (classLevelId != null) configuredClassIds.add(classLevelId);

        final classLevels = await db.query('class_levels');
        final Map<int, String> classIdToName = {
          for (var cl in classLevels) cl['id'] as int: cl['name'] as String
        };
        final appTokens = appClasses.split(',').map((c) => c.trim().toLowerCase()).where((c) => c.isNotEmpty).toSet();
        for (var cl in classLevels) {
          final cName = (cl['name'] as String).toLowerCase();
          if (appTokens.contains(cName)) {
            configuredClassIds.add(cl['id'] as int);
          }
        }

        final schools = await db.rawQuery('''
          SELECT s.id as school_id, s.udise_code as school_code, s.name as school_name,
                 COALESCE(z.name, 'Default Zone') as taluk,
                 COALESCE(r.name, 'Default Region') as zone,
                 COALESCE(sbs.$enabledCol, 1) as scheme_enabled,
                 sbs.$classesCol as target_classes,
                 ${isActual ? '0 as explicit_target' : 'COALESCE(td.sc_beneficiaries + td.oebc_beneficiaries, 0) as explicit_target'},
                 COALESCE(td.distributed_quantity, 0) as distributed_qty
          FROM schools s
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id
          LEFT JOIN $distTable td ON s.id = td.school_id AND td.academic_year_id = ? AND td.textbook_id = ?
          ORDER BY z.name ASC, s.name ASC
        ''', [academicYearId, itemId]);

        for (var r in schools) {
          final sId = r['school_id'] as int;
          final schemeEnabled = (r['scheme_enabled'] as int? ?? 1) == 1;
          final targetClasses = r['target_classes'] as String?;
          int needed = (r['explicit_target'] as num? ?? 0).toInt();
          final distributed = (r['distributed_qty'] as num? ?? 0).toInt();

          bool anyClassAllowed = false;
          for (var cId in configuredClassIds) {
            final cName = classIdToName[cId] ?? '';
            if (_isClassEnabled(targetClasses, cName)) {
              anyClassAllowed = true;
              break;
            }
          }

          if ((!schemeEnabled || !anyClassAllowed) && needed == 0 && distributed == 0) {
            continue;
          }

          if (needed == 0 && schemeEnabled && anyClassAllowed) {
            for (var cId in configuredClassIds) {
              final cName = classIdToName[cId] ?? '';
              if (!_isClassEnabled(targetClasses, cName)) continue;

              if (isElec && (c11 > 0 || c12 > 0)) {
                if (cName.contains('11') && !cName.contains('12')) {
                  needed += (c11 > 0 ? c11 : (c11 + c12));
                } else if (cName.contains('12') && !cName.contains('11')) {
                  needed += (c12 > 0 ? c12 : (c11 + c12));
                } else {
                  needed += (c11 + c12);
                }
              } else {
                final censusClassIds = <int>[cId];
                final placeholders = List.filled(censusClassIds.length, '?').join(',');
                final scRes = await db.rawQuery('''
                  SELECT COALESCE(SUM(boys_count + girls_count), 0) as total
                  FROM $studentTable
                  WHERE school_id = ? AND academic_year_id = ? AND class_level_id IN ($placeholders)
                ''', [sId, academicYearId, ...censusClassIds]);
                needed += (scRes.first['total'] as num? ?? 0).toInt();
              }
            }
          }

          if (needed == 0 && distributed == 0) {
            continue;
          }

          breakdown.add(SchoolStockRequirementModel(
            schoolId: sId,
            schoolCode: r['school_code'] as String? ?? '',
            schoolName: r['school_name'] as String? ?? '',
            taluk: r['taluk'] as String? ?? '',
            zone: r['zone'] as String? ?? '',
            neededQty: needed,
            distributedQty: distributed,
          ));
        }
      } else if (schemeType == 'NOTEBOOK') {
        final nbRes = await db.rawQuery('''
          SELECT nb.class_level_id, nb.type, cl.name as class_name
          FROM notebook_items nb
          LEFT JOIN class_levels cl ON nb.class_level_id = cl.id
          WHERE nb.id = ?
        ''', [itemId]);
        final classLevelId = nbRes.isNotEmpty ? (nbRes.first['class_level_id'] as int?) : null;
        final className = nbRes.isNotEmpty ? (nbRes.first['class_name'] as String? ?? '') : '';
        final type = nbRes.isNotEmpty ? (nbRes.first['type'] as String? ?? '').toLowerCase() : '';
        final isCursive = type.contains('cursive');
        final enabledCol = isCursive ? 'cursive_notebook_enabled' : 'exercise_notebook_enabled';
        final classesCol = isCursive ? 'cursive_notebook_classes' : 'exercise_notebook_classes';
        final distTable = isActual ? 'actual_notebook_distributions' : 'notebook_distributions';

        final schools = await db.rawQuery('''
          SELECT s.id as school_id, s.udise_code as school_code, s.name as school_name,
                 COALESCE(z.name, 'Default Zone') as taluk,
                 COALESCE(r.name, 'Default Region') as zone,
                 COALESCE(sbs.$enabledCol, 1) as scheme_enabled,
                 sbs.$classesCol as target_classes,
                 ${isActual ? '0 as explicit_target' : 'COALESCE(nd.sc_beneficiaries + nd.oebc_beneficiaries, 0) as explicit_target'},
                 COALESCE(nd.distributed_quantity, 0) as distributed_qty
          FROM schools s
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id
          LEFT JOIN $distTable nd ON s.id = nd.school_id AND nd.academic_year_id = ? AND nd.notebook_item_id = ?
          ORDER BY z.name ASC, s.name ASC
        ''', [academicYearId, itemId]);

        for (var r in schools) {
          final sId = r['school_id'] as int;
          final schemeEnabled = (r['scheme_enabled'] as int? ?? 1) == 1;
          final targetClasses = r['target_classes'] as String?;
          int needed = (r['explicit_target'] as num? ?? 0).toInt();
          final distributed = (r['distributed_qty'] as num? ?? 0).toInt();

          final classAllowed = _isClassEnabled(targetClasses, className);

          if ((!schemeEnabled || !classAllowed) && needed == 0 && distributed == 0) {
            continue;
          }

          if (needed == 0 && schemeEnabled && classAllowed && classLevelId != null) {
            final censusClassIds = <int>[classLevelId];
            final placeholders = List.filled(censusClassIds.length, '?').join(',');
            final scRes = await db.rawQuery('SELECT COALESCE(SUM(boys_count + girls_count), 0) as total FROM $studentTable WHERE school_id = ? AND academic_year_id = ? AND class_level_id IN ($placeholders)', [sId, academicYearId, ...censusClassIds]);
            needed = (scRes.first['total'] as num? ?? 0).toInt();
          }

          if (needed == 0 && distributed == 0) {
            continue;
          }

          breakdown.add(SchoolStockRequirementModel(
            schoolId: sId,
            schoolCode: r['school_code'] as String? ?? '',
            schoolName: r['school_name'] as String? ?? '',
            taluk: r['taluk'] as String? ?? '',
            zone: r['zone'] as String? ?? '',
            neededQty: needed,
            distributedQty: distributed,
          ));
        }
      }
    } catch (e) {
      // Fallback in case of database error
    }

    return breakdown;
  }

  Future<int> _getPreviousYearClosing(dynamic db, int prevAyId, String schemeType, int itemId) async {
    try {
      final entryRes = await db.query(
        'warehouse_stock_entries',
        where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ?',
        whereArgs: [prevAyId, schemeType, itemId],
      );
      if (entryRes.isEmpty) return 0;
      final row = entryRes.first;
      final opening = (row['opening_stock'] as num? ?? 0).toInt();
      final received = (row['received_stock'] as num? ?? 0).toInt();
      final total = opening + received;

      int dist = 0;
      if (schemeType == 'UNIFORM') {
        final dRes = await db.rawQuery(
          'SELECT COALESCE(SUM(distributed_qty), 0) as d FROM uniform_distributions WHERE academic_year_id = ? AND uniform_item_id = ?',
          [prevAyId, itemId],
        );
        dist = (dRes.first['d'] as num? ?? 0).toInt();
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final dRes = await db.rawQuery(
          'SELECT COALESCE(SUM(distributed_quantity), 0) as d FROM textbook_distributions WHERE academic_year_id = ? AND textbook_id = ?',
          [prevAyId, itemId],
        );
        dist = (dRes.first['d'] as num? ?? 0).toInt();
      } else if (schemeType == 'NOTEBOOK') {
        final dRes = await db.rawQuery(
          'SELECT COALESCE(SUM(distributed_quantity), 0) as d FROM notebook_distributions WHERE academic_year_id = ? AND notebook_item_id = ?',
          [prevAyId, itemId],
        );
        dist = (dRes.first['d'] as num? ?? 0).toInt();
      }

      final closing = total - dist;
      return closing > 0 ? closing : 0;
    } catch (_) {
      return 0;
    }
  }

  /// Saves or updates a stock entry for an item
  Future<void> saveStockEntry({
    required int academicYearId,
    required String schemeType,
    required int itemId,
    required num openingStock,
    required num receivedStock,
    String stockUnit = 'Meters',
    String regionName = 'Puducherry',
    int regionId = 1,
    String? remarks,
  }) async {
    await _dbHelper.ensureWarehouseStockSchemaPublic();
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final exist = await db.query(
      'warehouse_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ? AND LOWER(TRIM(region_name)) = LOWER(TRIM(?))',
      whereArgs: [academicYearId, schemeType, itemId, regionName],
    );

    if (exist.isNotEmpty) {
      await db.update(
        'warehouse_stock_entries',
        {
          'opening_stock': openingStock,
          'received_stock': receivedStock,
          'stock_unit': stockUnit,
          'region_name': regionName,
          'region_id': regionId,
          'remarks': remarks,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      await db.insert(
        'warehouse_stock_entries',
        {
          'academic_year_id': academicYearId,
          'scheme_type': schemeType,
          'item_id': itemId,
          'opening_stock': openingStock,
          'received_stock': receivedStock,
          'stock_unit': stockUnit,
          'region_name': regionName,
          'region_id': regionId,
          'remarks': remarks,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    // Also sync the total_stock column in the catalog table for compatibility (sum of opening + received across all regions)
    final sumRes = await db.rawQuery('''
      SELECT SUM(opening_stock + received_stock) as total_stock
      FROM warehouse_stock_entries
      WHERE academic_year_id = ? AND scheme_type = ? AND item_id = ?
    ''', [academicYearId, schemeType, itemId]);
    final totalStock = sumRes.isNotEmpty && sumRes.first['total_stock'] != null
        ? (sumRes.first['total_stock'] as num).round()
        : (openingStock + receivedStock).round();
    if (schemeType == 'UNIFORM') {
      try {
        await db.update('uniform_items', {'total_stock': totalStock}, where: 'id = ?', whereArgs: [itemId]);
      } catch (_) {}
    } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
      try {
        await db.update('textbooks', {'total_stock': totalStock}, where: 'id = ?', whereArgs: [itemId]);
      } catch (_) {}
    } else if (schemeType == 'NOTEBOOK') {
      try {
        await db.update('notebook_items', {'total_stock': totalStock}, where: 'id = ?', whereArgs: [itemId]);
      } catch (_) {}
    }
  }

  /// Bulk update stock entries
  Future<void> batchSaveStock({
    required int academicYearId,
    required String schemeType,
    required List<Map<String, dynamic>> items,
  }) async {
    for (var item in items) {
      await saveStockEntry(
        academicYearId: academicYearId,
        schemeType: schemeType,
        itemId: item['itemId'] as int,
        openingStock: item['openingStock'] as int? ?? 0,
        receivedStock: item['receivedStock'] as int? ?? 0,
        remarks: item['remarks'] as String?,
      );
    }
  }
}
