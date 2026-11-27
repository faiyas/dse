import '../database/database_helper.dart';
import '../models/sanction_report_model.dart';

class SanctionReportService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<String> _getAcademicYearName(dynamic db, int academicYearId) async {
    final res = await db.query(
      'academic_years',
      columns: ['name'],
      where: 'id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    if (res.isNotEmpty && res.first['name'] != null) {
      return (res.first['name'] as String).trim();
    }
    return '2026-27';
  }

  Future<String> _getPreviousAcademicYearName(
    dynamic db,
    int academicYearId,
    String currentAyName,
  ) async {
    try {
      final prevAyRes = await db.rawQuery(
        'SELECT name FROM academic_years WHERE id < ? ORDER BY id DESC LIMIT 1',
        [academicYearId],
      );
      if (prevAyRes.isNotEmpty && prevAyRes.first['name'] != null) {
        final pName = (prevAyRes.first['name'] as String).trim();
        if (pName.isNotEmpty) return pName;
      }
    } catch (_) {}

    final parts = currentAyName.split(RegExp(r'[-/]'));
    if (parts.isNotEmpty) {
      final startYear = int.tryParse(parts[0].trim());
      if (startYear != null) {
        final prevStart = startYear - 1;
        if (parts.length > 1 && parts[1].trim().length == 2) {
          final prevEnd = (startYear % 100).toString().padLeft(2, '0');
          return '$prevStart-$prevEnd';
        } else if (parts.length > 1 && parts[1].trim().length == 4) {
          return '$prevStart-$startYear';
        }
        return '$prevStart-${startYear % 100}';
      }
    }
    return '2025-26';
  }

  int? _resolveClassIndex(String? rawName) {
    if (rawName == null || rawName.trim().isEmpty) return null;
    final clean = rawName.trim();
    final lower = clean.toLowerCase();

    if (lower == 'lkg' || lower == 'pre-kg' || lower == 'prekg') return 0;
    if (lower == 'ukg' || lower == 'kg') return 1;

    final romanMap = {
      'i': 2,
      'ii': 3,
      'iii': 4,
      'iv': 5,
      'v': 6,
      'vi': 7,
      'vii': 8,
      'viii': 9,
      'ix': 10,
      'x': 11,
      'xi': 12,
      'xii': 13,
    };
    final stripped = lower
        .replaceAll('class', '')
        .replaceAll('standard', '')
        .replaceAll('std', '')
        .replaceAll('st', '')
        .replaceAll('nd', '')
        .replaceAll('rd', '')
        .replaceAll('th', '')
        .trim();

    if (romanMap.containsKey(stripped)) {
      return romanMap[stripped];
    }

    final digits = RegExp(r'\d+').firstMatch(clean)?.group(0);
    if (digits != null) {
      final numVal = int.tryParse(digits);
      if (numVal != null && numVal >= 1 && numVal <= 12) {
        return numVal + 1; // 1->2, 2->3, ..., 12->13
      }
    }

    return null;
  }

  bool _isClassEligibleForSchool(String? allowedClassesStr, String className) {
    if (allowedClassesStr == null || allowedClassesStr.trim().isEmpty) return true;
    final allowed = allowedClassesStr.toLowerCase().split(',').map((c) => c.trim()).toSet();
    if (allowed.contains('all') || allowed.isEmpty) return true;
    final cLower = className.toLowerCase().trim();
    final norm = cLower.replaceAll('(acc)', '').replaceAll('acc', '').trim();
    return allowed.contains(cLower) || allowed.contains(norm);
  }

  bool _isRegionMatch(String? dbRegion, String targetRegion) {
    final raw = (dbRegion ?? '').toLowerCase().trim();
    final target = targetRegion.toLowerCase().trim();
    if (target.contains('puducherry') || target.contains('pondicherry') || target == 'pdy' || target == 'py001') {
      return raw.isEmpty ||
          raw.contains('puducherry') ||
          raw.contains('pondicherry') ||
          raw.contains('pondy') ||
          raw == 'pdy' ||
          raw == 'py001';
    }
    if (target.contains('karaikal') || target == 'kkl' || target == 'py004') {
      return raw.contains('karaikal') || raw == 'kkl' || raw == 'py004';
    }
    if (target.contains('mahe') || target == 'py002') {
      return raw.contains('mahe') || raw == 'py002';
    }
    if (target.contains('yanam') || target == 'py003') {
      return raw.contains('yanam') || raw == 'py003';
    }
    return raw == target;
  }

  /// Master Dynamic Sanction Report Generator for Uniform Materials
  /// Supports both Estimation (isActual = false) and Actual (isActual = true) modes
  Future<SanctionReportResult> generateOfficialUniformSanctionReport(
    int academicYearId, {
    int uniformSetCount = 2,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);
    final prevAyName = await _getPreviousAcademicYearName(db, academicYearId, ayName);

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    // 1. Fetch Dynamic Rates from uniform_items and Global Budget
    final itemRows = await db.query('uniform_items');
    final Map<String, Map<String, dynamic>> itemsMap = {};
    for (var r in itemRows) {
      final code = (r['code'] as String? ?? '').toLowerCase();
      final name = (r['name'] as String? ?? '').toLowerCase();
      itemsMap[code] = r;
      itemsMap[name] = r;
    }

    Map<String, dynamic>? findItem(List<String> keywords) {
      for (var kw in keywords) {
        final lkw = kw.toLowerCase();
        for (var entry in itemsMap.entries) {
          if (entry.key.contains(lkw)) return entry.value;
        }
      }
      return null;
    }

    final shirtItem = findItem(['shirt', 'shirting', 'top']);
    final pantItem = findItem(['pant', 'suiting', 'trouser', 'bottom']);
    final skirtItem = findItem(['skirt', 'suiting']);
    final chudiItem = findItem(['chudi', 'salwar', 'kurta', 'pant']);
    final overcoatItem = findItem(['coat', 'overcoat', 'waistcoat', 'jacket']);

    double getRate(Map<String, dynamic>? item) {
      if (item != null) {
        final r = (item['rate_per_meter'] as num?)?.toDouble() ??
            (item['rate'] as num?)?.toDouble() ??
            0.0;
        if (r > 0) return r;
      }
      return 0.0;
    }

    // Dynamic Rates (fetched live from database, 0.0 if not configured)
    final double shirtRate = getRate(shirtItem);
    final double pantSkirtRate = getRate(pantItem ?? skirtItem);
    final double chudiRate = getRate(chudiItem);
    final double overcoatRate = getRate(overcoatItem);

    // 2. Fetch Dynamic Meters from uniform_configurations
    final configRows = await db.rawQuery('''
      SELECT uc.uniform_item_id, uc.class_level_id, cl.name as class_name, uc.gender, uc.meter, ui.name as item_name, ui.code as item_code
      FROM uniform_configurations uc
      JOIN class_levels cl ON uc.class_level_id = cl.id
      JOIN uniform_items ui ON uc.uniform_item_id = ui.id
    ''');

    // Dynamic meters scaled by uniformSetCount (0.0 if unconfigured)
    final shirtBoysMeters = List<double>.filled(14, 0.0);
    final pantBoysMeters = List<double>.filled(14, 0.0);
    final shirtGirlsMeters = List<double>.filled(14, 0.0);
    final skirtGirlsMeters = List<double>.filled(14, 0.0);
    final chudiGirlsMeters = List<double>.filled(14, 0.0);
    final overcoatGirlsMeters = List<double>.filled(14, 0.0);

    for (var r in configRows) {
      final cName = r['class_name'] as String? ?? '';
      final g = (r['gender'] as String? ?? 'All').toLowerCase();
      final m = (r['meter'] as num?)?.toDouble() ?? 0.0;
      final iCode = (r['item_code'] as String? ?? '').toLowerCase();
      final iName = (r['item_name'] as String? ?? '').toLowerCase();
      final cIndex = _resolveClassIndex(cName);
      if (cIndex == null || m <= 0) continue;

      final mDynamic = m * uniformSetCount;
      if (g == 'boys' || g == 'all') {
        if (iCode.contains('shirt') || iName.contains('shirt')) {
          shirtBoysMeters[cIndex] = mDynamic;
        } else if (iCode.contains('pant') || iCode.contains('bottom') || iName.contains('pant') || iName.contains('bottom')) {
          pantBoysMeters[cIndex] = mDynamic;
        }
      }
      if (g == 'girls' || g == 'all') {
        if (iCode.contains('shirt') || iCode.contains('top') || iName.contains('shirt') || iName.contains('top')) {
          shirtGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('skirt') || iName.contains('skirt')) {
          skirtGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('chudi') || iCode.contains('pant') || iName.contains('chudi') || iName.contains('pant')) {
          chudiGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('coat') || iCode.contains('overcoat') || iName.contains('coat') || iName.contains('overcoat')) {
          overcoatGirlsMeters[cIndex] = mDynamic;
        }
      }
    }

    // 3. Query Student Strengths dynamically (Separated for SC and OEBC)
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    final Map<String, List<int>> boysScByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };
    final Map<String, List<int>> girlsScByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };

    final Map<String, List<int>> boysOebcByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };
    final Map<String, List<int>> girlsOebcByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };

    String sql = '''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        LOWER(r.name) as region_name,
        r.code as region_code,
        cl.name as class_name,
        sbs.uniform_classes,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
        AND COALESCE(sbs.uniform_enabled, 1) = 1
    ''';
    final List<dynamic> whereArgs = [academicYearId];

    if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' GROUP BY cc.code, r.name, r.code, cl.name, sbs.uniform_classes';
    final scRes = await db.rawQuery(sql, whereArgs);

    for (var r in scRes) {
      final uClasses = r['uniform_classes'] as String?;
      final cName = r['class_name'] as String? ?? '';
      if (!_isClassEligibleForSchool(uClasses, cName)) continue;

      final caste = (r['caste_code'] as String? ?? '').toUpperCase();
      final rName = r['region_name'] as String?;
      final rCode = r['region_code'] as String?;
      final bCount = (r['boys'] as num?)?.toInt() ?? 0;
      final gCount = (r['girls'] as num?)?.toInt() ?? 0;

      final cIndex = _resolveClassIndex(cName);
      if (cIndex == null) continue;

      final isSc = caste.contains('SC');

      for (var reg in regions) {
        if (_isRegionMatch(rName, reg) || _isRegionMatch(rCode, reg)) {
          if (isSc) {
            boysScByRegion[reg]![cIndex] += bCount;
            girlsScByRegion[reg]![cIndex] += gCount;
          } else {
            boysOebcByRegion[reg]![cIndex] += bCount;
            girlsOebcByRegion[reg]![cIndex] += gCount;
          }
          break;
        }
      }
    }

    // 4. Fetch Opening Stock on Hand from Central Warehouse
    final stockRows = await db.query(
      'warehouse_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ?',
      whereArgs: [academicYearId, 'UNIFORM'],
    );
    final Map<int, double> itemAvailableStock = {};
    for (var r in stockRows) {
      final itId = r['item_id'] as int;
      final st = (r['opening_stock'] as num? ?? 0.0).toDouble() +
          (r['received_stock'] as num? ?? 0.0).toDouble();
      itemAvailableStock[itId] = st;
    }

    // Regional Zonal & School Stock for Uniforms
    final Map<String, Map<int, double>> regionZonalItemStock = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    try {
      final zoneURows = await db.rawQuery('''
        SELECT LOWER(r.name) as region_name, zhse.item_id,
               SUM(COALESCE(zhse.opening_stock, 0) + COALESCE(zhse.allocated_stock, 0)) as total_stock
        FROM zone_head_stock_entries zhse
        JOIN zones z ON zhse.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE zhse.academic_year_id = ? AND zhse.scheme_type = 'UNIFORM'
        GROUP BY LOWER(r.name), zhse.item_id
      ''', [academicYearId]);
      for (var r in zoneURows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final iId = r['item_id'] as int;
        final st = (r['total_stock'] as num? ?? 0.0).toDouble();
        for (var k in regionZonalItemStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalItemStock[k]![iId] = (regionZonalItemStock[k]![iId] ?? 0.0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    final String uDistTable = isActual ? 'actual_uniform_distributions' : 'uniform_distributions';
    try {
      final schoolURows = await db.rawQuery('''
        SELECT LOWER(r.name) as region_name, ud.uniform_item_id as item_id,
               SUM(COALESCE(ud.old_stock, 0)) as total_school_stock
        FROM $uDistTable ud
        JOIN schools s ON ud.school_id = s.id
        JOIN zones z ON s.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE ud.academic_year_id = ?
        GROUP BY LOWER(r.name), ud.uniform_item_id
      ''', [academicYearId]);
      for (var r in schoolURows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final iId = r['item_id'] as int;
        final st = (r['total_school_stock'] as num? ?? 0.0).toDouble();
        for (var k in regionZonalItemStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalItemStock[k]![iId] = (regionZonalItemStock[k]![iId] ?? 0.0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    final int? shirtItemId = shirtItem?['id'] as int?;
    final int? pantItemId = (pantItem ?? skirtItem)?['id'] as int?;
    final int? chudiItemId = chudiItem?['id'] as int?;
    final int? overcoatItemId = overcoatItem?['id'] as int?;

    // Precompute total statewide meters per garment type to apportion stock accurately across statements
    double computeStateMetersForType(String gType, {bool oebcOnly = false}) {
      double total = 0.0;
      for (var reg in regions) {
        final bSc = oebcOnly ? <int>[] : boysScByRegion[reg]!;
        final gSc = oebcOnly ? <int>[] : girlsScByRegion[reg]!;
        final bOebc = boysOebcByRegion[reg]!;
        final gOebc = girlsOebcByRegion[reg]!;
        for (int idx = 0; idx < 14; idx++) {
          final b = (oebcOnly ? 0 : bSc[idx]) + bOebc[idx];
          final g = (oebcOnly ? 0 : gSc[idx]) + gOebc[idx];
          if (gType == 'shirt') {
            total += (b * shirtBoysMeters[idx]) + (g * shirtGirlsMeters[idx]);
          } else if (gType == 'pant_skirt') {
            total += (b * pantBoysMeters[idx]);
            if (idx >= 2 && idx <= 6) {
              total += (g * skirtGirlsMeters[idx]);
            } else if (idx < 7) {
              total += (g * pantBoysMeters[idx]);
            }
          } else if (gType == 'chudi') {
            if (idx >= 7) {
              total += (g * chudiGirlsMeters[idx]);
            }
          } else if (gType == 'overcoat') {
            if (idx >= 7) {
              total += (g * overcoatGirlsMeters[idx]);
            }
          }
        }
      }
      return total;
    }

    final stateTotalMeters = {
      'shirt': computeStateMetersForType('shirt'),
      'pant_skirt': computeStateMetersForType('pant_skirt'),
      'chudi': computeStateMetersForType('chudi'),
      'overcoat': computeStateMetersForType('overcoat'),
    };

    final stateTotalMetersOebc = {
      'shirt': computeStateMetersForType('shirt', oebcOnly: true),
      'pant_skirt': computeStateMetersForType('pant_skirt', oebcOnly: true),
      'chudi': computeStateMetersForType('chudi', oebcOnly: true),
      'overcoat': computeStateMetersForType('overcoat', oebcOnly: true),
    };

    // Helper: Compute Actual Requirement, Stock on Hand, Net Requirement, and Cost
    SanctionItemRow buildItemRow({
      required String label,
      required double rate,
      required List<int> classIndices,
      required String garmentType,
      required bool isScPool,
    }) {
      double computeMeters(String reg) {
        double m = 0.0;
        final boys = isScPool ? boysScByRegion[reg]! : boysOebcByRegion[reg]!;
        final girls = isScPool ? girlsScByRegion[reg]! : girlsOebcByRegion[reg]!;

        for (var idx in classIndices) {
          if (garmentType == 'shirt') {
            m += (boys[idx] * shirtBoysMeters[idx]) + (girls[idx] * shirtGirlsMeters[idx]);
          } else if (garmentType == 'pant_skirt') {
            m += (boys[idx] * pantBoysMeters[idx]);
            if (idx >= 2 && idx <= 6) {
              m += (girls[idx] * skirtGirlsMeters[idx]);
            } else {
              m += (girls[idx] * pantBoysMeters[idx]);
            }
          } else if (garmentType == 'chudi') {
            m += (girls[idx] * chudiGirlsMeters[idx]);
          } else if (garmentType == 'overcoat') {
            m += (girls[idx] * overcoatGirlsMeters[idx]);
          }
        }
        return m;
      }

      final pudReq = computeMeters('Puducherry');
      final karReq = computeMeters('Karaikal');
      final mahReq = computeMeters('Mahe');
      final yanReq = computeMeters('Yanam');
      final totReq = pudReq + karReq + mahReq + yanReq;

      // Identify corresponding warehouse item
      int? matchedItemId;
      if (garmentType == 'shirt') {
        matchedItemId = shirtItemId;
      } else if (garmentType == 'pant_skirt') {
        matchedItemId = pantItemId;
      } else if (garmentType == 'chudi') {
        matchedItemId = chudiItemId;
      } else if (garmentType == 'overcoat') {
        matchedItemId = overcoatItemId;
      }

      final double totalItemCentralStock = matchedItemId != null ? (itemAvailableStock[matchedItemId] ?? 0.0) : 0.0;
      final double stateTypeTotal = stateTotalMeters[garmentType] ?? 0.0;

      // Central warehouse stock is deducted ONLY for OEBC pool (SC pool receives zero stock on hand deduction)
      final double oebcTypeTotal = stateTotalMetersOebc[garmentType] ?? 0.0;
      final double centralStockForRow = (isScPool || oebcTypeTotal <= 0 || totalItemCentralStock <= 0)
          ? 0.0
          : (totalItemCentralStock * (totReq / oebcTypeTotal));

      final double pudStock = (!isScPool && totReq > 0 && centralStockForRow > 0)
          ? (centralStockForRow * (pudReq / totReq)).clamp(0.0, pudReq)
          : 0.0;
      final double karStock = (!isScPool && totReq > 0 && centralStockForRow > 0)
          ? (centralStockForRow * (karReq / totReq)).clamp(0.0, karReq)
          : 0.0;
      final double mahStock = (!isScPool && totReq > 0 && centralStockForRow > 0)
          ? (centralStockForRow * (mahReq / totReq)).clamp(0.0, mahReq)
          : 0.0;
      final double yanStock = (!isScPool && totReq > 0 && centralStockForRow > 0)
          ? (centralStockForRow * (yanReq / totReq)).clamp(0.0, yanReq)
          : 0.0;
      final double totStock = pudStock + karStock + mahStock + yanStock;

      final double pudNetReq = (pudReq - pudStock) < 0 ? 0.0 : (pudReq - pudStock);
      final double karNetReq = (karReq - karStock) < 0 ? 0.0 : (karReq - karStock);
      final double mahNetReq = (mahReq - mahStock) < 0 ? 0.0 : (mahReq - mahStock);
      final double yanNetReq = (yanReq - yanStock) < 0 ? 0.0 : (yanReq - yanStock);
      final double totNetReq = pudNetReq + karNetReq + mahNetReq + yanNetReq;

      // Expenditure Sanction Cost is calculated on Net Fresh Requirement
      final double pudCost = pudNetReq * rate;
      final double karCost = karNetReq * rate;
      final double mahCost = mahNetReq * rate;
      final double yanCost = yanNetReq * rate;
      final double totCost = pudCost + karCost + mahCost + yanCost;

      return SanctionItemRow(
        item: label,
        ratePerUnit: rate,
        puducherryReq: pudReq,
        puducherryStock: pudStock,
        puducherryNetReq: pudNetReq,
        puducherryCost: pudCost,
        karaikalReq: karReq,
        karaikalStock: karStock,
        karaikalNetReq: karNetReq,
        karaikalCost: karCost,
        maheReq: mahReq,
        maheStock: mahStock,
        maheNetReq: mahNetReq,
        maheCost: mahCost,
        yanamReq: yanReq,
        yanamStock: yanStock,
        yanamNetReq: yanNetReq,
        yanamCost: yanCost,
        totalRequirement: totReq,
        totalStock: totStock,
        totalNetRequirement: totNetReq,
        totalCost: totCost,
      );
    }

    // =========================================================================
    // STATEMENT 1: I TO VIII SC STUDENTS (EXACT VERBATIM FORMAT)
    // =========================================================================
    final stmt1Indices = [2, 3, 4, 5, 6, 7, 8, 9]; // Standards I to VIII
    final stmt1Girls6To8 = [7, 8, 9]; // Standards VI to VIII

    final stmt1Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (I to VIII)',
        rate: shirtRate,
        classIndices: stmt1Indices,
        garmentType: 'shirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Pant/Skiirt Material for boys and Girls (I to VIII)',
        rate: pantSkirtRate,
        classIndices: stmt1Indices,
        garmentType: 'pant_skirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (VI to VIII)',
        rate: chudiRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'chudi',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Overcoat for girls (VI to VIII)',
        rate: overcoatRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'overcoat',
        isScPool: true,
      ),
    ];
    final stmt1Total = SanctionItemRow.calculateTotal(stmt1Rows, label: 'Total');

    final statement1 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF I TO VIII SC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'I TO VIII SC STUDENTS',
      rows: stmt1Rows,
      totalRow: stmt1Total,
    );

    // =========================================================================
    // STATEMENT 2: LKG &UKG ,IX to XII std SC STUDENTS (EXACT VERBATIM FORMAT)
    // =========================================================================
    final stmt2Indices = [0, 1, 10, 11, 12, 13]; // LKG, UKG, IX, X, XI, XII
    final stmt2Girls9To12 = [10, 11, 12, 13]; // Standards IX to XII

    final stmt2Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: shirtRate,
        classIndices: stmt2Indices,
        garmentType: 'shirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Pant/Skiirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: pantSkirtRate,
        classIndices: stmt2Indices,
        garmentType: 'pant_skirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (IX to XII std)',
        rate: chudiRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'chudi',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Overcoat for girls (IX to XII std)',
        rate: overcoatRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'overcoat',
        isScPool: true,
      ),
    ];
    final stmt2Total = SanctionItemRow.calculateTotal(stmt2Rows, label: 'Total');

    final statement2 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF LKG &UKG ,IX to XII std SC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'LKG &UKG ,IX to XII std SC STUDENTS',
      rows: stmt2Rows,
      totalRow: stmt2Total,
    );

    // Combined SC Grand Total
    final scCombinedGrandTotal = SanctionItemRow.calculateTotal(
      [stmt1Total, stmt2Total],
      label: 'TOTAL (SC STUDENTS)',
    );

    // =========================================================================
    // SEPARATE OEBC STATEMENTS (STATEMENT 1: I to VIII & STATEMENT 2: LKG/UKG, IX-XII)
    // =========================================================================
    final oebcStmt1Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (I to VIII)',
        rate: shirtRate,
        classIndices: stmt1Indices,
        garmentType: 'shirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Pant/Skiirt Material for boys and Girls (I to VIII)',
        rate: pantSkirtRate,
        classIndices: stmt1Indices,
        garmentType: 'pant_skirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (VI to VIII)',
        rate: chudiRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'chudi',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Overcoat for girls (VI to VIII)',
        rate: overcoatRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'overcoat',
        isScPool: false,
      ),
    ];
    final oebcStmt1Total = SanctionItemRow.calculateTotal(oebcStmt1Rows, label: 'Total');

    final oebcStatement1 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF I TO VIII OEBC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'I TO VIII OEBC STUDENTS',
      rows: oebcStmt1Rows,
      totalRow: oebcStmt1Total,
    );

    final oebcStmt2Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: shirtRate,
        classIndices: stmt2Indices,
        garmentType: 'shirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Pant/Skiirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: pantSkirtRate,
        classIndices: stmt2Indices,
        garmentType: 'pant_skirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (IX to XII std)',
        rate: chudiRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'chudi',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Overcoat for girls (IX to XII std)',
        rate: overcoatRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'overcoat',
        isScPool: false,
      ),
    ];
    final oebcStmt2Total = SanctionItemRow.calculateTotal(oebcStmt2Rows, label: 'Total');

    final oebcStatement2 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF LKG &UKG ,IX to XII std OEBC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'LKG &UKG ,IX to XII std OEBC STUDENTS',
      rows: oebcStmt2Rows,
      totalRow: oebcStmt2Total,
    );

    // Combined OEBC Grand Total
    final oebcCombinedGrandTotal = SanctionItemRow.calculateTotal(
      [oebcStmt1Total, oebcStmt2Total],
      label: 'TOTAL (OEBC STUDENTS)',
    );

    // =========================================================================
    // ALL CATEGORIES COMBINED GRAND TOTAL (OEBC + SC)
    // =========================================================================
    final allCategoriesGrandTotal = SanctionItemRow.calculateTotal(
      [oebcCombinedGrandTotal, scCombinedGrandTotal],
      label: 'COMBINED GRAND TOTAL OF ALL STANDARDS & CATEGORIES',
    );

    // Query Unified Budget ceiling for cloth
    final totalSanctionCost = allCategoriesGrandTotal.totalCost;
    double allocatedClothBudget = totalSanctionCost;
    try {
      final allocRes = await db.query(
        'procurement_budget_allocations',
        where: 'academic_year_id = ?',
        whereArgs: [academicYearId],
      );
      double overrideSum = 0.0;
      bool hasOverride = false;
      for (var a in allocRes) {
        if (a['uniform_cloth_override'] != null) {
          overrideSum += (a['uniform_cloth_override'] as num).toDouble();
          hasOverride = true;
        }
      }
      if (hasOverride) {
        allocatedClothBudget = overrideSum;
      }
    } catch (_) {}

    final budgetBalance = allocatedClothBudget - totalSanctionCost;

    return SanctionReportResult(
      academicYearName: ayName,
      previousAcademicYearName: prevAyName,
      schemeType: SanctionSchemeType.uniform,
      isActualMode: isActual,
      oebcStatement1: oebcStatement1,
      oebcStatement2: oebcStatement2,
      oebcCombinedGrandTotalRow: oebcCombinedGrandTotal,
      statement1: statement1,
      statement2: statement2,
      scCombinedGrandTotalRow: scCombinedGrandTotal,
      allCategoriesCombinedGrandTotalRow: allCategoriesGrandTotal,
      bufferRow: null,
      grossSanctionRow: null,
      allocatedBudget: allocatedClothBudget,
      totalSanctionCost: totalSanctionCost,
      budgetBalance: budgetBalance,
    );
  }

  /// Official Statutory Sanction Report for School Shoes & Bags
  /// Matches the exact government format of Statutory Cloth Cost Report
  /// All values (item codes, specifications, units, rates, census, stock) load directly from the database
  Future<SanctionReportResult> generateOfficialShoeBagSanctionReport(
    int academicYearId, {
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);
    final prevAyName = await _getPreviousAcademicYearName(db, academicYearId, ayName);

    // 1. Fetch Dynamic Catalog Items from uniform_items table where item_type IN ('shoe', 'bag')
    final dbItems = await db.rawQuery('''
      SELECT id, code, name, unit, rate_per_meter, item_type
      FROM uniform_items
      WHERE LOWER(item_type) IN ('shoe', 'bag')
      ORDER BY CASE WHEN LOWER(item_type) = 'shoe' THEN 1 ELSE 2 END, id ASC
    ''');

    final List<Map<String, dynamic>> items = [];
    if (dbItems.isNotEmpty) {
      for (var r in dbItems) {
        final iType = (r['item_type'] as String? ?? '').toLowerCase();
        final isShoe = iType == 'shoe';
        final code = (r['code'] as String? ?? '').trim();
        final name = (r['name'] as String? ?? '').trim();
        final unit = (r['unit'] as String? ?? (isShoe ? 'Pairs' : 'Pieces')).trim();
        final rate = (r['rate_per_meter'] as num?)?.toDouble() ?? 0.0;

        items.add({
          'id': r['id'] as int,
          'code': code,
          'name': name.isNotEmpty ? name : (isShoe ? 'Shoes' : 'Bags'),
          'unit': unit,
          'rate': rate,
          'type': isShoe ? 'shoe' : 'bag',
        });
      }
    }

    // 2. Query Student Census grouped by Region and Caste (matching uniform-eligible classes)
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';
    final casteTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final casteFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    final Map<String, Map<String, int>> regionDemand = {
      'puducherry': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'karaikal': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'mahe': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'yanam': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
    };

    String censusSql = '''
      SELECT LOWER(r.name) as region_name, cc.code as caste_code, cl.name as class_name,
             sbs.uniform_enabled, sbs.uniform_classes,
             SUM(COALESCE(csc.boys_count, sc.boys_count, 0) + COALESCE(csc.girls_count, sc.girls_count, 0)) as total_students
      FROM $casteTable csc
      JOIN $studentTable sc ON csc.$casteFk = sc.id
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      JOIN caste_categories cc ON csc.caste_category_id = cc.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      WHERE sc.academic_year_id = ?
        AND COALESCE(sbs.uniform_enabled, 1) = 1
        AND cl.id != 45 AND cl.id != 46
    ''';
    List<dynamic> cArgs = [academicYearId];
    if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
      censusSql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      cArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      cArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }
    censusSql += ' GROUP BY LOWER(r.name), cc.code, cl.name, sbs.uniform_enabled, sbs.uniform_classes';

    final censusRows = await db.rawQuery(censusSql, cArgs);
    for (var row in censusRows) {
      final className = (row['class_name'] as String? ?? '').trim();
      final allowedClasses = row['uniform_classes'] as String?;
      if (!_isClassEligibleForSchool(allowedClasses, className)) {
        continue;
      }
      final cIdx = _resolveClassIndex(className);
      if (cIdx == null || cIdx < 2 || cIdx > 9) {
        // Statutory mandate: Free supply of Footwear/Shoes is strictly for Classes I to VIII
        continue;
      }

      final regRaw = (row['region_name'] as String? ?? 'puducherry').toLowerCase();
      String regKey = 'puducherry';
      if (regRaw.contains('karaikal')) {
        regKey = 'karaikal';
      } else if (regRaw.contains('mahe')) {
        regKey = 'mahe';
      } else if (regRaw.contains('yanam')) {
        regKey = 'yanam';
      }

      final caste = (row['caste_code'] as String? ?? '').toUpperCase();
      final count = (row['total_students'] as num? ?? 0).toInt();

      if (caste.contains('SC')) {
        regionDemand[regKey]!['SC'] = (regionDemand[regKey]!['SC'] ?? 0) + count;
      } else {
        regionDemand[regKey]!['OEBC'] = (regionDemand[regKey]!['OEBC'] ?? 0) + count;
      }
      regionDemand[regKey]!['TOTAL'] = (regionDemand[regKey]!['TOTAL'] ?? 0) + count;
    }

    // 3. Query Warehouse Stock for Shoe and Bag items
    final Map<String, Map<int, double>> stockByRegionItem = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    try {
      final stockRows = await db.rawQuery('''
        SELECT COALESCE(r.name, wse.region_name, 'Puducherry') as region_name, wse.item_id,
               SUM(COALESCE(wse.opening_stock, 0) + COALESCE(wse.received_stock, 0)) as total_stock
        FROM warehouse_stock_entries wse
        JOIN uniform_items ui ON wse.item_id = ui.id
        LEFT JOIN regions r ON wse.region_id = r.id
        WHERE wse.academic_year_id = ?
          AND wse.scheme_type = 'UNIFORM'
          AND LOWER(ui.item_type) IN ('shoe', 'bag')
        GROUP BY COALESCE(r.name, wse.region_name, 'Puducherry'), wse.item_id
      ''', [academicYearId]);

      for (var r in stockRows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final itemId = r['item_id'] as int;
        final st = (r['total_stock'] as num? ?? 0.0).toDouble();
        for (var k in stockByRegionItem.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            stockByRegionItem[k]![itemId] = (stockByRegionItem[k]![itemId] ?? 0.0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    // 4. Build Item Rows for OEBC and SC
    List<SanctionItemRow> buildStatementRows(String community) {
      final List<SanctionItemRow> rows = [];
      for (var item in items) {
        final itemId = item['id'] as int;
        final code = item['code'] as String;
        final name = item['name'] as String;
        final unit = item['unit'] as String;
        final rate = (item['rate'] as num).toDouble();
        final isShoe = item['type'] == 'shoe';

        final label = '$name ($code) - ${isShoe ? "Pairs" : "Pieces"}';

        final pReq = (regionDemand['puducherry']?[community] ?? 0).toDouble();
        final kReq = (regionDemand['karaikal']?[community] ?? 0).toDouble();
        final mReq = (regionDemand['mahe']?[community] ?? 0).toDouble();
        final yReq = (regionDemand['yanam']?[community] ?? 0).toDouble();

        final pStock = community == 'OEBC' ? (stockByRegionItem['puducherry']?[itemId] ?? 0.0) : 0.0;
        final kStock = community == 'OEBC' ? (stockByRegionItem['karaikal']?[itemId] ?? 0.0) : 0.0;
        final mStock = community == 'OEBC' ? (stockByRegionItem['mahe']?[itemId] ?? 0.0) : 0.0;
        final yStock = community == 'OEBC' ? (stockByRegionItem['yanam']?[itemId] ?? 0.0) : 0.0;

        final pNet = (pReq - pStock) > 0 ? (pReq - pStock) : 0.0;
        final kNet = (kReq - kStock) > 0 ? (kReq - kStock) : 0.0;
        final mNet = (mReq - mStock) > 0 ? (mReq - mStock) : 0.0;
        final yNet = (yReq - yStock) > 0 ? (yReq - yStock) : 0.0;

        final pCost = (pNet * rate).roundToDouble();
        final kCost = (kNet * rate).roundToDouble();
        final mCost = (mNet * rate).roundToDouble();
        final yCost = (yNet * rate).roundToDouble();

        final totReq = pReq + kReq + mReq + yReq;
        final totStock = pStock + kStock + mStock + yStock;
        final totNet = pNet + kNet + mNet + yNet;
        final totCost = pCost + kCost + mCost + yCost;

        rows.add(
          SanctionItemRow(
            item: label,
            ratePerUnit: rate,
            unitLabel: unit,
            puducherryReq: pReq,
            puducherryStock: pStock,
            puducherryNetReq: pNet,
            puducherryCost: pCost,
            karaikalReq: kReq,
            karaikalStock: kStock,
            karaikalNetReq: kNet,
            karaikalCost: kCost,
            maheReq: mReq,
            maheStock: mStock,
            maheNetReq: mNet,
            maheCost: mCost,
            yanamReq: yReq,
            yanamStock: yStock,
            yanamNetReq: yNet,
            yanamCost: yCost,
            totalRequirement: totReq,
            totalStock: totStock,
            totalNetRequirement: totNet,
            totalCost: totCost,
          ),
        );
      }
      return rows;
    }

    final oebcRows = buildStatementRows('OEBC');
    final oebcTotal = SanctionItemRow.calculateTotal(oebcRows, label: 'Total');

    final scRows = buildStatementRows('SC');
    final scTotal = SanctionItemRow.calculateTotal(scRows, label: 'Total');

    final List<SanctionItemRow> consolidatedRows = [];
    for (int i = 0; i < items.length; i++) {
      final o = oebcRows[i];
      final s = scRows[i];
      consolidatedRows.add(
        SanctionItemRow(
          item: o.item,
          ratePerUnit: o.ratePerUnit,
          unitLabel: o.unitLabel,
          puducherryReq: o.puducherryReq + s.puducherryReq,
          puducherryStock: o.puducherryStock + s.puducherryStock,
          puducherryNetReq: o.puducherryNetReq + s.puducherryNetReq,
          puducherryCost: o.puducherryCost + s.puducherryCost,
          karaikalReq: o.karaikalReq + s.karaikalReq,
          karaikalStock: o.karaikalStock + s.karaikalStock,
          karaikalNetReq: o.karaikalNetReq + s.karaikalNetReq,
          karaikalCost: o.karaikalCost + s.karaikalCost,
          maheReq: o.maheReq + s.maheReq,
          maheStock: o.maheStock + s.maheStock,
          maheNetReq: o.maheNetReq + s.maheNetReq,
          maheCost: o.maheCost + s.maheCost,
          yanamReq: o.yanamReq + s.yanamReq,
          yanamStock: o.yanamStock + s.yanamStock,
          yanamNetReq: o.yanamNetReq + s.yanamNetReq,
          yanamCost: o.yanamCost + s.yanamCost,
          totalRequirement: o.totalRequirement + s.totalRequirement,
          totalStock: o.totalStock + s.totalStock,
          totalNetRequirement: o.totalNetRequirement + s.totalNetRequirement,
          totalCost: o.totalCost + s.totalCost,
        ),
      );
    }
    final allCategoriesGrandTotal = SanctionItemRow.calculateTotal(
      consolidatedRows,
      label: 'Combined Grand Total (OEBC + SC)',
    );

    final oebcStatement = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF SCHOOL SHOES & BAGS IN RESPECT OF OEBC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'OEBC (All Classes)',
      rows: oebcRows,
      totalRow: oebcTotal,
    );

    final scStatement = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF SCHOOL SHOES & BAGS IN RESPECT OF SC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'SC (All Classes)',
      rows: scRows,
      totalRow: scTotal,
    );

    return SanctionReportResult(
      academicYearName: ayName,
      previousAcademicYearName: prevAyName,
      schemeType: SanctionSchemeType.shoesAndBags,
      isActualMode: isActual,
      oebcStatement1: oebcStatement,
      oebcStatement2: SanctionStatementData(
        heading: '',
        categoryOrClassGroup: '',
        rows: [],
        totalRow: SanctionItemRow.calculateTotal([], label: ''),
      ),
      oebcCombinedGrandTotalRow: oebcTotal,
      statement1: scStatement,
      statement2: SanctionStatementData(
        heading: '',
        categoryOrClassGroup: '',
        rows: [],
        totalRow: SanctionItemRow.calculateTotal([], label: ''),
      ),
      scCombinedGrandTotalRow: scTotal,
      allCategoriesCombinedGrandTotalRow: allCategoriesGrandTotal,
      totalSanctionCost: allCategoriesGrandTotal.totalCost,
    );
  }
}
