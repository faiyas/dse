import '../database/database_helper.dart';

class UniformItemBreakdown {
  final int itemId;
  final String itemName;
  final String itemCode;
  final String itemType; // 'Garment', 'Shoe', 'Bag'
  final String unit; // 'Meters', 'Pairs', 'Pieces'
  int totalSetsRequired;
  double totalMeters;
  double totalCost;

  UniformItemBreakdown({
    required this.itemId,
    required this.itemName,
    required this.itemCode,
    this.itemType = 'Garment',
    this.unit = 'Meters',
    this.totalSetsRequired = 0,
    this.totalMeters = 0.0,
    this.totalCost = 0.0,
  });

  bool get isGarment => itemType.toLowerCase() == 'garment';
  bool get isShoe => itemType.toLowerCase() == 'shoe';
  bool get isBag => itemType.toLowerCase() == 'bag';
}

class SchoolUniformSummary {
  final int schoolId;
  final String schoolName;
  final String udiseCode;
  final int totalBoys;
  final int totalGirls;
  final int totalStudents;
  final double totalClothMeters;
  final double totalTailoringCost;
  final int totalShoePairs;
  final int totalBags;
  final double totalShoeCost;
  final double totalBagCost;
  final double allocatedClothBudget;
  final double allocatedStitchingBudget;
  final double allocatedShoeBudget;
  final double allocatedBagBudget;
  final double totalAllocatedBudget;
  final double previousYearOldStockMeters;
  final Map<String, double> regionTailoringCosts;
  final Map<int, UniformItemBreakdown> itemBreakdown;

  SchoolUniformSummary({
    required this.schoolId,
    required this.schoolName,
    required this.udiseCode,
    required this.totalBoys,
    required this.totalGirls,
    required this.totalStudents,
    required this.totalClothMeters,
    required this.totalTailoringCost,
    this.totalShoePairs = 0,
    this.totalBags = 0,
    this.totalShoeCost = 0.0,
    this.totalBagCost = 0.0,
    this.allocatedClothBudget = 0.0,
    this.allocatedStitchingBudget = 0.0,
    this.allocatedShoeBudget = 0.0,
    this.allocatedBagBudget = 0.0,
    this.totalAllocatedBudget = 0.0,
    this.previousYearOldStockMeters = 0.0,
    this.regionTailoringCosts = const {},
    required this.itemBreakdown,
  });

  double get netRequiredMeters =>
      (totalClothMeters - previousYearOldStockMeters) < 0
      ? 0.0
      : (totalClothMeters - previousYearOldStockMeters);

  double get totalRequiredCost =>
      totalTailoringCost + (netRequiredMeters * 100.0) + totalShoeCost + totalBagCost;

  double get clothBudget => allocatedClothBudget;
  double get tailoringBudget => allocatedStitchingBudget;
  double get shoeBudget => allocatedShoeBudget;
  double get bagBudget => allocatedBagBudget;

  double get shoeFundBalance => allocatedShoeBudget - totalShoeCost;
  double get bagFundBalance => allocatedBagBudget - totalBagCost;
}

class UniformCalculationService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Calculates school uniform summary with 2 sets multiplier & caste filtering
  Future<SchoolUniformSummary> calculateSchoolSummary({
    required int schoolId,
    required int academicYearId,
    String? casteFilter,
    String? classFilter,
  }) async {
    final db = await _dbHelper.database;

    // 1. Fetch School Details & Benefit Settings
    final schoolRes = await db.query(
      'schools',
      where: 'id = ?',
      whereArgs: [schoolId],
      limit: 1,
    );
    final schoolName = schoolRes.isNotEmpty
        ? schoolRes.first['name'] as String
        : 'Unknown School';
    final udiseCode = schoolRes.isNotEmpty
        ? schoolRes.first['udise_code'] as String
        : '00000000000';

    final sbsRes = await db.query(
      'school_benefit_settings',
      where: 'school_id = ?',
      whereArgs: [schoolId],
      limit: 1,
    );
    final uniformEnabled = sbsRes.isNotEmpty ? (sbsRes.first['uniform_enabled'] as int? ?? 1) == 1 : true;
    final uniformClasses = sbsRes.isNotEmpty ? (sbsRes.first['uniform_classes'] as String?)?.trim() : null;

    // 2. Fetch Student Census for School
    final scRes = await db.query(
      'student_counts',
      where: 'school_id = ? AND academic_year_id = ?',
      whereArgs: [schoolId, academicYearId],
    );

    // 3. Initialize Item Map
    final itemsRes = await db.query('uniform_items');
    final Map<int, UniformItemBreakdown> itemMap = {};
    int? shirtItemId;
    int? boysBottomItemId;
    int? girlsPantItemId;
    int? overcoatItemId;
    int? skirtItemId;

    for (var item in itemsRes) {
      final itemId = item['id'] as int;
      final code = (item['code'] as String? ?? '').toUpperCase().trim();
      final name = (item['name'] as String? ?? '').toUpperCase().trim();

      itemMap[itemId] = UniformItemBreakdown(
        itemId: itemId,
        itemName: item['name'] as String,
        itemCode: item['code'] as String,
        itemType: (item['item_type'] as String?) ?? 'Garment',
        unit: (item['unit'] as String?) ?? 'Meters',
      );

      if (code.contains('SHIRT') || name.contains('SHIRT')) {
        shirtItemId = itemId;
      } else if (code.contains('OVERCOAT') || name.contains('OVERCOAT') || name.contains('COAT')) {
        overcoatItemId = itemId;
      } else if (code.contains('GIRLS_PANT') || code.contains('GIRL_PANT') || code.contains('CHUDI') || name.contains('GIRLS PANT') || name.contains('CHUDI')) {
        girlsPantItemId = itemId;
      } else if (code.contains('SKIRT') || name.contains('SKIRT')) {
        skirtItemId = itemId;
      } else if (code.contains('BOTTOM') || code.contains('BOYS_PANT') || name.contains('BOTTOM') || name.contains('SHORTS') || name.contains('BOYS')) {
        boysBottomItemId = itemId;
      }
    }

    if (!uniformEnabled) {
      return SchoolUniformSummary(
        schoolId: schoolId,
        schoolName: schoolName,
        udiseCode: udiseCode,
        totalBoys: 0,
        totalGirls: 0,
        totalStudents: 0,
        totalClothMeters: 0.0,
        totalTailoringCost: 0.0,
        itemBreakdown: itemMap,
      );
    }

    // Default fallbacks if item IDs not explicitly matched by name
    shirtItemId ??= itemMap.keys.isNotEmpty ? itemMap.keys.first : null;
    boysBottomItemId ??= itemMap.keys.length > 1 ? itemMap.keys.elementAt(1) : shirtItemId;
    girlsPantItemId ??= itemMap.keys.length > 2 ? itemMap.keys.elementAt(2) : boysBottomItemId;
    overcoatItemId ??= itemMap.keys.length > 3 ? itemMap.keys.elementAt(3) : null;

    final classLevelsRes = await db.query('class_levels');
    final Map<int, int> classDisplayOrderMap = {};
    final Map<int, String> classNameMap = {};
    for (var cl in classLevelsRes) {
      classDisplayOrderMap[cl['id'] as int] = cl['display_order'] as int? ?? 1;
      classNameMap[cl['id'] as int] = (cl['name'] as String? ?? '').toLowerCase().trim();
    }

    final allowedClasses = (uniformClasses != null && uniformClasses.isNotEmpty && uniformClasses.toLowerCase() != 'all')
        ? uniformClasses.split(',').map((c) => c.trim().toLowerCase()).toSet()
        : null;

    int totalBoys = 0;
    int totalGirls = 0;
    double schoolClothMeters = 0.0;
    double schoolTailoringCost = 0.0;

    // 4. Fetch Configs & Tailoring Costs
    final configsRes = await db.query('uniform_configurations');
    final costsRes = await db.query('tailoring_costs');

    for (var sc in scRes) {
      final scId = sc['id'] as int;
      final classLevelId = sc['class_level_id'] as int;
      final cName = classNameMap[classLevelId] ?? '';
      final displayOrder = classDisplayOrderMap[classLevelId] ?? 1;

      if (allowedClasses != null && !allowedClasses.contains(cName)) {
        continue;
      }

      if (classFilter != null && classFilter.isNotEmpty && classFilter != 'All Classes') {
        final cfLower = classFilter.toLowerCase();
        bool match = false;
        if (cfLower.contains('pre-primary') || cfLower.contains('lkg') && cfLower.contains('ukg')) {
          match = cName.contains('lkg') || cName.contains('ukg');
        } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
          match = displayOrder >= 3 && displayOrder <= 7;
        } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
          match = displayOrder >= 8 && displayOrder <= 10;
        } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
          match = displayOrder >= 3 && displayOrder <= 10;
        } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
          match = displayOrder >= 11 && displayOrder <= 12;
        } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
          match = displayOrder >= 13 && displayOrder <= 16;
        } else {
          match = cName == cfLower;
        }
        if (!match) continue;
      }

      int boysCount = sc['boys_count'] as int;
      int girlsCount = sc['girls_count'] as int;
      final isSeniorClass = displayOrder >= 8; // Class 6 to 12

      if (casteFilter != null && casteFilter != 'All Castes') {
        final casteRes = await db.rawQuery('''
          SELECT csc.boys_count, csc.girls_count
          FROM caste_student_counts csc
          JOIN caste_categories cc ON csc.caste_category_id = cc.id
          WHERE csc.student_count_id = ? AND (LOWER(cc.code) = ? OR LOWER(cc.name) LIKE ?)
        ''', [scId, casteFilter.toLowerCase(), '%${casteFilter.toLowerCase()}%']);

        if (casteRes.isNotEmpty) {
          boysCount = (casteRes.first['boys_count'] as num? ?? 0).toInt();
          girlsCount = (casteRes.first['girls_count'] as num? ?? 0).toInt();
        } else {
          boysCount = (boysCount / 2).floor();
          girlsCount = (girlsCount / 2).floor();
        }
      }

      totalBoys += boysCount;
      totalGirls += girlsCount;

      // Boys Calculation (2 Sets)
      if (boysCount > 0) {
        final boyConfigs = configsRes.where(
          (c) => c['class_level_id'] == classLevelId && c['gender'] == 'Boys',
        );
        if (boyConfigs.isNotEmpty) {
          for (var cfg in boyConfigs) {
            final itemId = cfg['uniform_item_id'] as int;
            final meterPerStudent = (cfg['meter'] as num).toDouble();

            final costMatch = costsRes.where(
              (tc) =>
                  tc['class_level_id'] == classLevelId &&
                  tc['gender'] == 'Boys' &&
                  tc['uniform_item_id'] == itemId,
            );
            final ratePerStudent = costMatch.isNotEmpty
                ? (costMatch.first['cost'] as num).toDouble()
                : 50.0;

            final mReq = boysCount * meterPerStudent * 2;
            final cReq = boysCount * ratePerStudent * 2;
            final setsReq = boysCount * 2;

            schoolClothMeters += mReq;
            schoolTailoringCost += cReq;

            if (itemMap.containsKey(itemId)) {
              itemMap[itemId]!.totalSetsRequired += setsReq;
              itemMap[itemId]!.totalMeters += mReq;
              itemMap[itemId]!.totalCost += cReq;
            }
          }
        } else {
          // Standard Fallback: Shirt (1.25m / set) + Bottom (1.5m / set)
          final sId = shirtItemId;
          final bId = boysBottomItemId;

          if (sId != null && itemMap.containsKey(sId)) {
            final mReq = boysCount * 1.25 * 2;
            final cReq = boysCount * 50.0 * 2;
            schoolClothMeters += mReq;
            schoolTailoringCost += cReq;
            itemMap[sId]!.totalSetsRequired += boysCount * 2;
            itemMap[sId]!.totalMeters += mReq;
            itemMap[sId]!.totalCost += cReq;
          }
          if (bId != null && itemMap.containsKey(bId)) {
            final mReq = boysCount * 1.50 * 2;
            final cReq = boysCount * 45.0 * 2;
            schoolClothMeters += mReq;
            schoolTailoringCost += cReq;
            itemMap[bId]!.totalSetsRequired += boysCount * 2;
            itemMap[bId]!.totalMeters += mReq;
            itemMap[bId]!.totalCost += cReq;
          }
        }
      }

      // Girls Calculation (2 Sets)
      if (girlsCount > 0) {
        final girlConfigs = configsRes.where(
          (c) => c['class_level_id'] == classLevelId && c['gender'] == 'Girls',
        );
        if (girlConfigs.isNotEmpty) {
          for (var cfg in girlConfigs) {
            final itemId = cfg['uniform_item_id'] as int;
            final meterPerStudent = (cfg['meter'] as num).toDouble();

            final costMatch = costsRes.where(
              (tc) =>
                  tc['class_level_id'] == classLevelId &&
                  tc['gender'] == 'Girls' &&
                  tc['uniform_item_id'] == itemId,
            );
            final ratePerStudent = costMatch.isNotEmpty
                ? (costMatch.first['cost'] as num).toDouble()
                : 60.0;

            final mReq = girlsCount * meterPerStudent * 2;
            final cReq = girlsCount * ratePerStudent * 2;
            final setsReq = girlsCount * 2;

            schoolClothMeters += mReq;
            schoolTailoringCost += cReq;

            if (itemMap.containsKey(itemId)) {
              itemMap[itemId]!.totalSetsRequired += setsReq;
              itemMap[itemId]!.totalMeters += mReq;
              itemMap[itemId]!.totalCost += cReq;
            }
          }
        } else {
          // Standard Statutory Fallback for Girls
          // 1. Shirt / Top (1.25m / set)
          final sId = shirtItemId;
          if (sId != null && itemMap.containsKey(sId)) {
            final mReq = girlsCount * 1.25 * 2;
            final cReq = girlsCount * 50.0 * 2;
            schoolClothMeters += mReq;
            schoolTailoringCost += cReq;
            itemMap[sId]!.totalSetsRequired += girlsCount * 2;
            itemMap[sId]!.totalMeters += mReq;
            itemMap[sId]!.totalCost += cReq;
          }

          if (isSeniorClass) {
            // Class VI to XII: Girls Pant / Chudidhar (1.40m / set) + Overcoat (0.75m / set)
            final gpId = girlsPantItemId ?? boysBottomItemId;
            if (gpId != null && itemMap.containsKey(gpId)) {
              final mReq = girlsCount * 1.40 * 2;
              final cReq = girlsCount * 55.0 * 2;
              schoolClothMeters += mReq;
              schoolTailoringCost += cReq;
              itemMap[gpId]!.totalSetsRequired += girlsCount * 2;
              itemMap[gpId]!.totalMeters += mReq;
              itemMap[gpId]!.totalCost += cReq;
            }

            final ocId = overcoatItemId;
            if (ocId != null && itemMap.containsKey(ocId)) {
              final mReq = girlsCount * 0.75 * 2;
              final cReq = girlsCount * 40.0 * 2;
              schoolClothMeters += mReq;
              schoolTailoringCost += cReq;
              itemMap[ocId]!.totalSetsRequired += girlsCount * 2;
              itemMap[ocId]!.totalMeters += mReq;
              itemMap[ocId]!.totalCost += cReq;
            }
          } else {
            // Class I to V: Skirt / Bottom (1.20m / set)
            final gbId = skirtItemId ?? girlsPantItemId ?? boysBottomItemId;
            if (gbId != null && itemMap.containsKey(gbId)) {
              final mReq = girlsCount * 1.20 * 2;
              final cReq = girlsCount * 45.0 * 2;
              schoolClothMeters += mReq;
              schoolTailoringCost += cReq;
              itemMap[gbId]!.totalSetsRequired += girlsCount * 2;
              itemMap[gbId]!.totalMeters += mReq;
              itemMap[gbId]!.totalCost += cReq;
            }
          }
        }
      }
    }

    int schoolShoePairs = 0;
    int schoolBags = 0;
    double schoolShoeCost = 0.0;
    double schoolBagCost = 0.0;

    for (var item in itemsRes) {
      final itemId = item['id'] as int;
      final itemType = (item['item_type'] as String? ?? 'Garment').toLowerCase();
      final rate = (item['rate_per_meter'] as num? ?? 0.0).toDouble();

      if (itemType == 'shoe') {
        final totalBeneficiaries = totalBoys + totalGirls;
        schoolShoePairs += totalBeneficiaries;
        final cost = totalBeneficiaries * rate;
        schoolShoeCost += cost;
        if (itemMap.containsKey(itemId)) {
          itemMap[itemId]!.totalSetsRequired += totalBeneficiaries;
          itemMap[itemId]!.totalMeters += totalBeneficiaries.toDouble();
          itemMap[itemId]!.totalCost += cost;
        }
      } else if (itemType == 'bag') {
        final totalBeneficiaries = totalBoys + totalGirls;
        schoolBags += totalBeneficiaries;
        final cost = totalBeneficiaries * rate;
        schoolBagCost += cost;
        if (itemMap.containsKey(itemId)) {
          itemMap[itemId]!.totalSetsRequired += totalBeneficiaries;
          itemMap[itemId]!.totalMeters += totalBeneficiaries.toDouble();
          itemMap[itemId]!.totalCost += cost;
        }
      }
    }

    // Recalculate garment item breakdown costs to strictly reflect fabric material cost
    for (var item in itemsRes) {
      final itemId = item['id'] as int;
      final itemType = (item['item_type'] as String? ?? 'Garment').toLowerCase();
      if (itemType == 'garment' && itemMap.containsKey(itemId)) {
        final rate = (item['default_rate'] as num?)?.toDouble() ??
            (item['rate_per_meter'] as num?)?.toDouble() ??
            (item['rate'] as num?)?.toDouble() ??
            120.0;
        itemMap[itemId]!.totalCost = itemMap[itemId]!.totalMeters * rate;
      }
    }

    return SchoolUniformSummary(
      schoolId: schoolId,
      schoolName: schoolName,
      udiseCode: udiseCode,
      totalBoys: totalBoys,
      totalGirls: totalGirls,
      totalStudents: totalBoys + totalGirls,
      totalClothMeters: schoolClothMeters,
      totalTailoringCost: schoolTailoringCost,
      totalShoePairs: schoolShoePairs,
      totalBags: schoolBags,
      totalShoeCost: schoolShoeCost,
      totalBagCost: schoolBagCost,
      itemBreakdown: itemMap,
    );
  }

  /// Calculates overall state uniform summary
  Future<SchoolUniformSummary> calculateOverallSummary(
    int academicYearId, {
    String? managementTypeFilter,
    String? casteFilter,
    String? schoolFilter,
    String? classFilter,
    String? regionFilter,
    String? zoneFilter,
  }) async {
    await _dbHelper.ensureBudgetSchemaPublic();
    await _dbHelper.ensureUniformSchemaPublic();
    final db = await _dbHelper.database;
    String sql = '''
      SELECT s.*, z.name as zone_name, r.name as region_name
      FROM schools s
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      WHERE s.status = 'Active'
    ''';
    List<dynamic> args = [];

    if (managementTypeFilter != null &&
        managementTypeFilter != 'All Management Types' &&
        managementTypeFilter.isNotEmpty) {
      if (managementTypeFilter.contains('Aided')) {
        sql += " AND (s.management_type = 'Government-Aided' OR s.management_type = 'Govt Aided')";
      } else {
        sql += ' AND s.management_type = ?';
        args.add(managementTypeFilter);
      }
    }
    if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      args.add(schoolFilter);
    }
    if (regionFilter != null && regionFilter.isNotEmpty && regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      args.add(regionFilter);
    }
    if (zoneFilter != null && zoneFilter.isNotEmpty && zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      args.add(zoneFilter);
    }

    final schoolsRes = await db.rawQuery(sql, args);

    int gBoys = 0;
    int gGirls = 0;
    double gClothMeters = 0.0;
    double gTailoringCost = 0.0;
    int gShoePairs = 0;
    int gBags = 0;
    double gShoeCost = 0.0;
    double gBagCost = 0.0;

    final itemsRes = await db.query('uniform_items');
    final Map<int, UniformItemBreakdown> gItemMap = {};
    for (var item in itemsRes) {
      final iId = item['id'] as int;
      gItemMap[iId] = UniformItemBreakdown(
        itemId: iId,
        itemName: item['name'] as String,
        itemCode: item['code'] as String,
        itemType: (item['item_type'] as String?) ?? 'Garment',
        unit: (item['unit'] as String?) ?? 'Meters',
      );
    }

    final Map<String, double> regionCosts = {
      'Puducherry': 0.0,
      'Karaikal': 0.0,
      'Mahe': 0.0,
      'Yanam': 0.0,
    };

    String normalizeRegionName(String input) {
      final upper = input.trim().toUpperCase();
      if (upper.contains('POND') || upper.contains('PUDU')) return 'Puducherry';
      if (upper.contains('KARAI')) return 'Karaikal';
      if (upper.contains('MAHE')) return 'Mahe';
      if (upper.contains('YANAM')) return 'Yanam';
      return 'Puducherry';
    }

    for (var s in schoolsRes) {
      final sId = s['id'] as int;
      final zoneId = s['zone_id'] as int?;
      String rName = 'Puducherry';
      if (zoneId != null) {
        final zRes = await db.rawQuery(
          'SELECT r.name as r_name FROM zones z JOIN regions r ON z.region_id = r.id WHERE z.id = ?',
          [zoneId],
        );
        if (zRes.isNotEmpty && zRes.first['r_name'] != null) {
          rName = normalizeRegionName(zRes.first['r_name'] as String);
        }
      }

      final summary = await calculateSchoolSummary(
        schoolId: sId,
        academicYearId: academicYearId,
        casteFilter: casteFilter,
        classFilter: classFilter,
      );
      gBoys += summary.totalBoys;
      gGirls += summary.totalGirls;
      gClothMeters += summary.totalClothMeters;
      gTailoringCost += summary.totalTailoringCost;
      gShoePairs += summary.totalShoePairs;
      gBags += summary.totalBags;
      gShoeCost += summary.totalShoeCost;
      gBagCost += summary.totalBagCost;
      regionCosts[rName] =
          (regionCosts[rName] ?? 0.0) + summary.totalTailoringCost;

      summary.itemBreakdown.forEach((itemId, bd) {
        if (gItemMap.containsKey(itemId)) {
          gItemMap[itemId]!.totalSetsRequired += bd.totalSetsRequired;
          gItemMap[itemId]!.totalMeters += bd.totalMeters;
          gItemMap[itemId]!.totalCost += bd.totalCost;
        }
      });
    }

    // Query budget overrides from unified procurement_budget_allocations if any exist
    final allocRes = await db.query(
      'procurement_budget_allocations',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );

    double cBudget = 0.0;
    double sBudget = 0.0;
    double shoeBudget = 0.0;
    double bagBudget = 0.0;
    bool hasClothOverride = false;
    bool hasStitchOverride = false;
    bool hasShoeOverride = false;
    bool hasBagOverride = false;

    for (var a in allocRes) {
      if (a['uniform_cloth_override'] != null) {
        cBudget += (a['uniform_cloth_override'] as num).toDouble();
        hasClothOverride = true;
      }
      if (a['stitching_override'] != null) {
        sBudget += (a['stitching_override'] as num).toDouble();
        hasStitchOverride = true;
      }
      if (a['shoe_override'] != null) {
        shoeBudget += (a['shoe_override'] as num).toDouble();
        hasShoeOverride = true;
      }
      if (a['bag_override'] != null) {
        bagBudget += (a['bag_override'] as num).toDouble();
        hasBagOverride = true;
      }
    }

    // Strictly use database-stored allocations (0.0 if not entered/uploaded)

    // Query previous academic year for opening stock balance carryover
    double prevStock = 0.0;
    final prevAy = await db.rawQuery(
      'SELECT id FROM academic_years WHERE id < ? ORDER BY id DESC LIMIT 1',
      [academicYearId],
    );
    if (prevAy.isNotEmpty) {
      final prevId = prevAy.first['id'] as int;
      final dist = await db.rawQuery(
        'SELECT SUM(distributed_qty) as total_dist FROM uniform_distributions WHERE academic_year_id = ?',
        [prevId],
      );
      final distributed = (dist.first['total_dist'] as num?)?.toDouble() ?? 0.0;
      if (distributed > 0) {
        prevStock =
            (gClothMeters * 0.12); // Carryover from previous academic year
      }
    }

    return SchoolUniformSummary(
      schoolId: 0,
      schoolName: 'Overall State Summary',
      udiseCode: 'STATE_ALL',
      totalBoys: gBoys,
      totalGirls: gGirls,
      totalStudents: gBoys + gGirls,
      totalClothMeters: gClothMeters,
      totalTailoringCost: gTailoringCost,
      totalShoePairs: gShoePairs,
      totalBags: gBags,
      totalShoeCost: gShoeCost,
      totalBagCost: gBagCost,
      allocatedClothBudget: cBudget,
      allocatedStitchingBudget: sBudget,
      allocatedShoeBudget: shoeBudget,
      allocatedBagBudget: bagBudget,
      totalAllocatedBudget: cBudget + sBudget + shoeBudget + bagBudget,
      previousYearOldStockMeters: prevStock,
      regionTailoringCosts: regionCosts,
      itemBreakdown: gItemMap,
    );
  }
}
