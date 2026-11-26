import '../database/database_helper.dart';
import 'warehouse_stock_repository.dart';

class ZoneHeadInfo {
  final int zoneId;
  final String zoneName;
  final String zoneCode;
  final int regionId;
  final String regionName;
  final String headName;
  final String headDesignation;
  final String phone;
  final int schoolCount;

  ZoneHeadInfo({
    required this.zoneId,
    required this.zoneName,
    required this.zoneCode,
    required this.regionId,
    required this.regionName,
    required this.headName,
    required this.headDesignation,
    required this.phone,
    required this.schoolCount,
  });

  String get displayName {
    if (headName.trim().isNotEmpty) {
      return '$zoneName (${headName.trim()})';
    }
    return zoneName;
  }
}

class CentralWarehouseStockOverviewModel {
  final int itemId;
  final String itemCode;
  final String itemName;
  final String specification;
  final String schemeType;
  final String unit;
  final double openingStock;
  final double receivedStock;
  final double totalAvailable;
  final double allocatedToHeads;
  final double remainingWarehouseStock;
  final double totalGivenToSchoolsStatewide;
  final String? remarks;
  final String updatedAt;

  CentralWarehouseStockOverviewModel({
    required this.itemId,
    required this.itemCode,
    required this.itemName,
    required this.specification,
    required this.schemeType,
    required this.unit,
    required this.openingStock,
    required this.receivedStock,
    required this.totalAvailable,
    required this.allocatedToHeads,
    required this.remainingWarehouseStock,
    required this.totalGivenToSchoolsStatewide,
    this.remarks,
    required this.updatedAt,
  });
}

class ZoneHeadStockItemModel {
  final int zoneId;
  final String zoneName;
  final String headName;
  final int itemId;
  final String itemCode;
  final String itemName;
  final String specification;
  final String unit;
  final String schemeType;
  final double headOpeningStock;
  final double headAllocatedStock;
  final double totalAvailable;
  final double distributedToSchools;
  final double remainingBalance;
  final double totalSchoolDemand;
  final String? remarks;
  final String updatedAt;

  ZoneHeadStockItemModel({
    required this.zoneId,
    required this.zoneName,
    required this.headName,
    required this.itemId,
    required this.itemCode,
    required this.itemName,
    required this.specification,
    required this.unit,
    required this.schemeType,
    required this.headOpeningStock,
    required this.headAllocatedStock,
    required this.totalAvailable,
    required this.distributedToSchools,
    required this.remainingBalance,
    required this.totalSchoolDemand,
    this.remarks,
    required this.updatedAt,
  });
}

class SchoolAllocationItemModel {
  final int schoolId;
  final String schoolName;
  final String udiseCode;
  final int zoneId;
  final String zoneName;
  final int studentCount;
  final double grossDemand;
  double carryforwardOldStock;
  double netRequirement;
  final double previouslyGiven;
  double enteredQty;
  final int itemId;
  final String itemCode;
  final String itemName;
  final String unit;

  SchoolAllocationItemModel({
    required this.schoolId,
    required this.schoolName,
    required this.udiseCode,
    required this.zoneId,
    required this.zoneName,
    required this.studentCount,
    required this.grossDemand,
    required this.carryforwardOldStock,
    required this.netRequirement,
    required this.previouslyGiven,
    required this.enteredQty,
    this.itemId = 0,
    this.itemCode = '',
    this.itemName = '',
    this.unit = '',
  });

  String get allocationKey => '${zoneId}_${schoolId}_$itemId';

  String get status {
    final effectiveTotal = enteredQty > 0 ? enteredQty : previouslyGiven;
    final effNet = (grossDemand - carryforwardOldStock) > 0
        ? (grossDemand - carryforwardOldStock)
        : 0.0;
    if (effNet <= 0 && effectiveTotal > 0) return 'Fully given';
    if (effectiveTotal >= effNet && effNet > 0) {
      return 'Fully given';
    } else if (effectiveTotal > 0) {
      return 'Partly given';
    } else {
      return 'Not given';
    }
  }
}

class ZoneHeadStockRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Loads all zones with head details and school counts
  Future<List<ZoneHeadInfo>> getZoneHeads({int? regionId}) async {
    final db = await _dbHelper.database;
    String query = '''
      SELECT z.id as zone_id, z.name as zone_name, z.code as zone_code,
             z.head_name, z.head_designation, z.phone,
             r.id as region_id, r.name as region_name,
             (SELECT COUNT(*) FROM schools s WHERE s.zone_id = z.id) as school_count
      FROM zones z
      LEFT JOIN regions r ON z.region_id = r.id
    ''';
    List<dynamic> args = [];
    if (regionId != null) {
      query += ' WHERE z.region_id = ?';
      args.add(regionId);
    }
    query += ' ORDER BY z.name ASC';

    final rows = await db.rawQuery(query, args);
    return rows.map((r) {
      return ZoneHeadInfo(
        zoneId: r['zone_id'] as int,
        zoneName: (r['zone_name'] as String? ?? '').trim(),
        zoneCode: (r['zone_code'] as String? ?? '').trim(),
        regionId: (r['region_id'] as int? ?? 0),
        regionName: (r['region_name'] as String? ?? 'Default Region').trim(),
        headName: (r['head_name'] as String? ?? '').trim(),
        headDesignation: (r['head_designation'] as String? ?? '').trim(),
        phone: (r['phone'] as String? ?? '').trim(),
        schoolCount: (r['school_count'] as num? ?? 0).toInt(),
      );
    }).toList();
  }

  /// Finds previous academic year ID for carryforward calculation
  Future<int?> getPreviousAcademicYearId(int currentYearId) async {
    final db = await _dbHelper.database;
    final res = await db.rawQuery(
      'SELECT id FROM academic_years WHERE id < ? ORDER BY id DESC LIMIT 1',
      [currentYearId],
    );
    if (res.isNotEmpty) {
      return res.first['id'] as int?;
    }
    return null;
  }

  /// Fetches central warehouse stock overview with sum of allocations to heads
  Future<List<CentralWarehouseStockOverviewModel>> getCentralWarehouseOverview({
    required int academicYearId,
    required String schemeType, // 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'
  }) async {
    await _dbHelper.ensureWarehouseStockSchemaPublic();
    await _dbHelper.ensureZoneHeadStockSchemaPublic();
    final db = await _dbHelper.database;
    final int? prevAyId = await getPreviousAcademicYearId(academicYearId);
    final List<CentralWarehouseStockOverviewModel> list = [];

    // Query catalog items based on scheme (auto-ensures materials/units from configuration if unseeded)
    final catalogItems = await _ensureCatalogItems(db, schemeType);

    for (var cat in catalogItems) {
      final itemId = cat['id'] as int;
      final code = (cat['code'] as String? ?? '').trim();
      final name = (cat['name'] as String? ?? '').trim();

      String spec = '';
      String unit = 'Units';
      if (schemeType == 'UNIFORM') {
        final itemType = (cat['item_type'] as String? ?? 'Garment').trim();
        spec = itemType;
        unit = itemType.toLowerCase() == 'shoe' ? 'Pairs' : (itemType.toLowerCase() == 'bag' ? 'Pieces' : 'Meters');
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final term = (cat['term'] as String? ?? 'Full Year').trim();
        spec = '$schemeType ($term)';
        unit = 'Books';
      } else if (schemeType == 'NOTEBOOK') {
        final type = (cat['type'] as String? ?? 'Exercise').trim();
        final pages = (cat['page_count'] as num? ?? 80).toInt();
        spec = '$type ($pages Pgs)';
        unit = 'Notebooks';
      }

      // Warehouse stock entry
      final stockRes = await db.query(
        'warehouse_stock_entries',
        where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ?',
        whereArgs: [academicYearId, schemeType, itemId],
      );

      double opening = 0.0;
      double received = 0.0;
      String? remarks;
      String updatedAt = '';

      if (stockRes.isNotEmpty) {
        final row = stockRes.first;
        opening = (row['opening_stock'] as num? ?? 0.0).toDouble();
        received = (row['received_stock'] as num? ?? 0.0).toDouble();
        remarks = row['remarks'] as String?;
        updatedAt = (row['updated_at'] as String? ?? '').trim();
      } else if (prevAyId != null) {
        // Automatic carryforward of previous year's central closing balance if unrecorded
        opening = await _getPrevYearWarehouseClosing(db, prevAyId, schemeType, itemId);
      }

      final totalAvailable = opening + received;

      // Sum allocations to Zone Heads for this item
      final headAllocRes = await db.rawQuery('''
        SELECT COALESCE(SUM(allocated_stock), 0) as total_head_alloc
        FROM zone_head_stock_entries
        WHERE academic_year_id = ? AND scheme_type = ? AND item_id = ?
      ''', [academicYearId, schemeType, itemId]);
      final allocatedToHeads = (headAllocRes.first['total_head_alloc'] as num? ?? 0.0).toDouble();

      final remainingWarehouse = (totalAvailable - allocatedToHeads) > 0
          ? (totalAvailable - allocatedToHeads)
          : 0.0;

      // Sum of school distributions statewide
      double statewideDist = 0.0;
      if (schemeType == 'UNIFORM') {
        final dRes = await db.rawQuery('''
          SELECT COALESCE(SUM(distributed_qty), 0) as dist
          FROM uniform_distributions
          WHERE academic_year_id = ? AND uniform_item_id = ?
        ''', [academicYearId, itemId]);
        statewideDist = (dRes.first['dist'] as num? ?? 0.0).toDouble();
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final dRes = await db.rawQuery('''
          SELECT COALESCE(SUM(distributed_quantity), 0) as dist
          FROM textbook_distributions
          WHERE academic_year_id = ? AND textbook_id = ?
        ''', [academicYearId, itemId]);
        statewideDist = (dRes.first['dist'] as num? ?? 0.0).toDouble();
      } else if (schemeType == 'NOTEBOOK') {
        final dRes = await db.rawQuery('''
          SELECT COALESCE(SUM(distributed_quantity), 0) as dist
          FROM notebook_distributions
          WHERE academic_year_id = ? AND notebook_item_id = ?
        ''', [academicYearId, itemId]);
        statewideDist = (dRes.first['dist'] as num? ?? 0.0).toDouble();
      }

      list.add(CentralWarehouseStockOverviewModel(
        itemId: itemId,
        itemCode: code,
        itemName: name,
        specification: spec,
        schemeType: schemeType,
        unit: unit,
        openingStock: opening,
        receivedStock: received,
        totalAvailable: totalAvailable,
        allocatedToHeads: allocatedToHeads,
        remainingWarehouseStock: remainingWarehouse,
        totalGivenToSchoolsStatewide: statewideDist,
        remarks: remarks,
        updatedAt: updatedAt,
      ));
    }

    return list;
  }

  /// Calculates previous year closing balance at Central Warehouse
  Future<double> _getPrevYearWarehouseClosing(
    dynamic db,
    int prevAyId,
    String schemeType,
    int itemId,
  ) async {
    final entryRes = await db.query(
      'warehouse_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ?',
      whereArgs: [prevAyId, schemeType, itemId],
    );
    if (entryRes.isEmpty) return 0.0;

    final open = (entryRes.first['opening_stock'] as num? ?? 0.0).toDouble();
    final rec = (entryRes.first['received_stock'] as num? ?? 0.0).toDouble();
    final totalAvail = open + rec;

    final headAllocRes = await db.rawQuery('''
      SELECT COALESCE(SUM(allocated_stock), 0) as total_head_alloc
      FROM zone_head_stock_entries
      WHERE academic_year_id = ? AND scheme_type = ? AND item_id = ?
    ''', [prevAyId, schemeType, itemId]);
    final headAlloc = (headAllocRes.first['total_head_alloc'] as num? ?? 0.0).toDouble();

    final closing = totalAvail - headAlloc;
    return closing > 0 ? closing : 0.0;
  }

  /// Fetches stock assigned to a specific Zone Head across all catalog items
  Future<List<ZoneHeadStockItemModel>> getZoneHeadStockSummary({
    required int academicYearId,
    required String schemeType,
    required int zoneId,
  }) async {
    await _dbHelper.ensureZoneHeadStockSchemaPublic();
    final db = await _dbHelper.database;
    final int? prevAyId = await getPreviousAcademicYearId(academicYearId);

    // Zone information
    final zRes = await db.query('zones', where: 'id = ?', whereArgs: [zoneId]);
    final zoneName = zRes.isNotEmpty ? (zRes.first['name'] as String? ?? 'Zone').trim() : 'Zone';
    final headName = zRes.isNotEmpty ? (zRes.first['head_name'] as String? ?? '').trim() : '';

    // Catalog items (auto-ensures materials/units from configurations if unseeded)
    final catalogItems = await _ensureCatalogItems(db, schemeType);

    final List<ZoneHeadStockItemModel> list = [];

    for (var cat in catalogItems) {
      final itemId = cat['id'] as int;
      final code = (cat['code'] as String? ?? '').trim();
      final name = (cat['name'] as String? ?? '').trim();

      String spec = '';
      String unit = 'Units';
      if (schemeType == 'UNIFORM') {
        final itemType = (cat['item_type'] as String? ?? 'Garment').trim();
        spec = itemType;
        unit = itemType.toLowerCase() == 'shoe' ? 'Pairs' : (itemType.toLowerCase() == 'bag' ? 'Pieces' : 'Meters');
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final term = (cat['term'] as String? ?? 'Full Year').trim();
        spec = '$schemeType ($term)';
        unit = 'Books';
      } else if (schemeType == 'NOTEBOOK') {
        final type = (cat['type'] as String? ?? 'Exercise').trim();
        final pages = (cat['page_count'] as num? ?? 80).toInt();
        spec = '$type ($pages Pgs)';
        unit = 'Notebooks';
      }

      // Zone Head entry
      final zhRes = await db.query(
        'zone_head_stock_entries',
        where: 'academic_year_id = ? AND scheme_type = ? AND zone_id = ? AND item_id = ?',
        whereArgs: [academicYearId, schemeType, zoneId, itemId],
      );

      double headOpening = 0.0;
      double headAllocated = 0.0;
      String? remarks;
      String updatedAt = '';

      if (zhRes.isNotEmpty) {
        headOpening = (zhRes.first['opening_stock'] as num? ?? 0.0).toDouble();
        headAllocated = (zhRes.first['allocated_stock'] as num? ?? 0.0).toDouble();
        remarks = zhRes.first['remarks'] as String?;
        updatedAt = (zhRes.first['updated_at'] as String? ?? '').trim();
      } else if (prevAyId != null) {
        // Carryforward excess from previous year's Head balance if any
        headOpening = await _getPrevYearHeadClosing(db, prevAyId, schemeType, zoneId, itemId);
      }

      // Aggregate dynamic old carryforward stock from all schools in this zone
      double schoolCarryforwardInZone = 0.0;
      final zoneSchoolsList = await db.query('schools', where: 'zone_id = ?', whereArgs: [zoneId]);
      final Map<int, double> schoolOldStockCurrent = {};

      if (schemeType == 'UNIFORM') {
        final dRows = await db.rawQuery('''
          SELECT ud.school_id, ud.old_stock
          FROM uniform_distributions ud
          JOIN schools s ON ud.school_id = s.id
          WHERE ud.academic_year_id = ? AND ud.uniform_item_id = ? AND s.zone_id = ?
        ''', [academicYearId, itemId, zoneId]);
        for (var r in dRows) {
          schoolOldStockCurrent[r['school_id'] as int] = (r['old_stock'] as num? ?? 0.0).toDouble();
        }
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final dRows = await db.rawQuery('''
          SELECT td.school_id, td.old_stock
          FROM textbook_distributions td
          JOIN schools s ON td.school_id = s.id
          WHERE td.academic_year_id = ? AND td.textbook_id = ? AND s.zone_id = ?
        ''', [academicYearId, itemId, zoneId]);
        for (var r in dRows) {
          schoolOldStockCurrent[r['school_id'] as int] = (r['old_stock'] as num? ?? 0.0).toDouble();
        }
      } else if (schemeType == 'NOTEBOOK') {
        final dRows = await db.rawQuery('''
          SELECT nd.school_id, nd.old_stock
          FROM notebook_distributions nd
          JOIN schools s ON nd.school_id = s.id
          WHERE nd.academic_year_id = ? AND nd.notebook_item_id = ? AND s.zone_id = ?
        ''', [academicYearId, itemId, zoneId]);
        for (var r in dRows) {
          schoolOldStockCurrent[r['school_id'] as int] = (r['old_stock'] as num? ?? 0.0).toDouble();
        }
      }

      for (var sRow in zoneSchoolsList) {
        final sId = sRow['id'] as int;
        double sOld = schoolOldStockCurrent[sId] ?? 0.0;
        if (sOld == 0.0 && prevAyId != null) {
          sOld = await _getPrevYearSchoolClosing(db, prevAyId, schemeType, sId, itemId);
        }
        schoolCarryforwardInZone += sOld;
      }

      final totalHeadOpening = headOpening + schoolCarryforwardInZone;
      final totalAvailable = totalHeadOpening + headAllocated;

      // Distributed to schools in this zone
      double distributedInZone = 0.0;
      if (schemeType == 'UNIFORM') {
        final dRes = await db.rawQuery('''
          SELECT COALESCE(SUM(ud.distributed_qty), 0) as dist
          FROM uniform_distributions ud
          JOIN schools s ON ud.school_id = s.id
          WHERE ud.academic_year_id = ? AND ud.uniform_item_id = ? AND s.zone_id = ?
        ''', [academicYearId, itemId, zoneId]);
        distributedInZone = (dRes.first['dist'] as num? ?? 0.0).toDouble();
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final dRes = await db.rawQuery('''
          SELECT COALESCE(SUM(td.distributed_quantity), 0) as dist
          FROM textbook_distributions td
          JOIN schools s ON td.school_id = s.id
          WHERE td.academic_year_id = ? AND td.textbook_id = ? AND s.zone_id = ?
        ''', [academicYearId, itemId, zoneId]);
        distributedInZone = (dRes.first['dist'] as num? ?? 0.0).toDouble();
      } else if (schemeType == 'NOTEBOOK') {
        final dRes = await db.rawQuery('''
          SELECT COALESCE(SUM(nd.distributed_quantity), 0) as dist
          FROM notebook_distributions nd
          JOIN schools s ON nd.school_id = s.id
          WHERE nd.academic_year_id = ? AND nd.notebook_item_id = ? AND s.zone_id = ?
        ''', [academicYearId, itemId, zoneId]);
        distributedInZone = (dRes.first['dist'] as num? ?? 0.0).toDouble();
      }

      final remainingBalance = (totalAvailable - distributedInZone) > 0
          ? (totalAvailable - distributedInZone)
          : 0.0;

      // School demand in this zone
      final warehouseRepo = WarehouseStockRepository();
      final breakdown = await warehouseRepo.getItemSchoolBreakdown(
        academicYearId: academicYearId,
        schemeType: schemeType,
        itemId: itemId,
      );
      final zoneSchools = breakdown.where((s) => s.taluk.toLowerCase() == zoneName.toLowerCase());
      double zoneDemand = 0.0;
      for (var zs in zoneSchools) {
        zoneDemand += zs.neededQty.toDouble();
      }

      list.add(ZoneHeadStockItemModel(
        zoneId: zoneId,
        zoneName: zoneName,
        headName: headName,
        itemId: itemId,
        itemCode: code,
        itemName: name,
        specification: spec,
        unit: unit,
        schemeType: schemeType,
        headOpeningStock: totalHeadOpening,
        headAllocatedStock: headAllocated,
        totalAvailable: totalAvailable,
        distributedToSchools: distributedInZone,
        remainingBalance: remainingBalance,
        totalSchoolDemand: zoneDemand,
        remarks: remarks,
        updatedAt: updatedAt,
      ));
    }

    return list;
  }

  /// Calculates previous year closing balance at Zone Head level
  Future<double> _getPrevYearHeadClosing(
    dynamic db,
    int prevAyId,
    String schemeType,
    int zoneId,
    int itemId,
  ) async {
    final entryRes = await db.query(
      'zone_head_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ? AND zone_id = ? AND item_id = ?',
      whereArgs: [prevAyId, schemeType, zoneId, itemId],
    );
    if (entryRes.isEmpty) return 0.0;

    final open = (entryRes.first['opening_stock'] as num? ?? 0.0).toDouble();
    final alloc = (entryRes.first['allocated_stock'] as num? ?? 0.0).toDouble();
    final totalAvail = open + alloc;

    double distInZone = 0.0;
    if (schemeType == 'UNIFORM') {
      final dRes = await db.rawQuery('''
        SELECT COALESCE(SUM(ud.distributed_qty), 0) as dist
        FROM uniform_distributions ud
        JOIN schools s ON ud.school_id = s.id
        WHERE ud.academic_year_id = ? AND ud.uniform_item_id = ? AND s.zone_id = ?
      ''', [prevAyId, itemId, zoneId]);
      distInZone = (dRes.first['dist'] as num? ?? 0.0).toDouble();
    } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
      final dRes = await db.rawQuery('''
        SELECT COALESCE(SUM(td.distributed_quantity), 0) as dist
        FROM textbook_distributions td
        JOIN schools s ON td.school_id = s.id
        WHERE td.academic_year_id = ? AND td.textbook_id = ? AND s.zone_id = ?
      ''', [prevAyId, itemId, zoneId]);
      distInZone = (dRes.first['dist'] as num? ?? 0.0).toDouble();
    } else if (schemeType == 'NOTEBOOK') {
      final dRes = await db.rawQuery('''
        SELECT COALESCE(SUM(nd.distributed_quantity), 0) as dist
        FROM notebook_distributions nd
        JOIN schools s ON nd.school_id = s.id
        WHERE nd.academic_year_id = ? AND nd.notebook_item_id = ? AND s.zone_id = ?
      ''', [prevAyId, itemId, zoneId]);
      distInZone = (dRes.first['dist'] as num? ?? 0.0).toDouble();
    }

    final closing = totalAvail - distInZone;
    return closing > 0 ? closing : 0.0;
  }

  /// Calculates previous year closing balance at School level (dynamic carryforward)
  Future<double> _getPrevYearSchoolClosing(
    dynamic db,
    int prevAyId,
    String schemeType,
    int schoolId,
    int itemId,
  ) async {
    if (schemeType == 'UNIFORM') {
      final res = await db.query(
        'uniform_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
        whereArgs: [prevAyId, schoolId, itemId],
      );
      if (res.isNotEmpty) {
        final old = (res.first['old_stock'] as num? ?? 0.0).toDouble();
        final dist = (res.first['distributed_qty'] as num? ?? 0.0).toDouble();
        final target = (res.first['target_qty'] as num? ?? 0.0).toDouble();
        if (target > 0) {
          final leftover = (old + dist) - target;
          if (leftover > 0) return leftover;
        } else if (dist > 0 || old > 0) {
          if (old > 0 && dist == 0) return old;
        }
      }
      final actRes = await db.query(
        'actual_uniform_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
        whereArgs: [prevAyId, schoolId, itemId],
      );
      if (actRes.isNotEmpty) {
        final old = (actRes.first['old_stock'] as num? ?? 0.0).toDouble();
        final rec = (actRes.first['received_qty'] as num? ?? 0.0).toDouble();
        final dist = (actRes.first['distributed_qty'] as num? ?? 0.0).toDouble();
        final leftover = (old + rec) - dist;
        if (leftover > 0) return leftover;
      }
    } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
      final res = await db.query(
        'textbook_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
        whereArgs: [prevAyId, schoolId, itemId],
      );
      if (res.isNotEmpty) {
        final old = (res.first['old_stock'] as num? ?? 0.0).toDouble();
        final dist = (res.first['distributed_quantity'] as num? ?? 0.0).toDouble();
        final sc = (res.first['sc_beneficiaries'] as num? ?? 0.0).toDouble();
        final oebc = (res.first['oebc_beneficiaries'] as num? ?? 0.0).toDouble();
        final totalB = sc + oebc;
        if (totalB > 0) {
          final leftover = (old + dist) - totalB;
          if (leftover > 0) return leftover;
        } else if (old > 0) {
          return old;
        }
      }
      final actRes = await db.query(
        'actual_textbook_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
        whereArgs: [prevAyId, schoolId, itemId],
      );
      if (actRes.isNotEmpty) {
        final old = (actRes.first['old_stock'] as num? ?? 0.0).toDouble();
        final rec = (actRes.first['received_quantity'] as num? ?? 0.0).toDouble();
        final dist = (actRes.first['distributed_quantity'] as num? ?? 0.0).toDouble();
        final leftover = (old + rec) - dist;
        if (leftover > 0) return leftover;
      }
    } else if (schemeType == 'NOTEBOOK') {
      final res = await db.query(
        'notebook_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
        whereArgs: [prevAyId, schoolId, itemId],
      );
      if (res.isNotEmpty) {
        final old = (res.first['old_stock'] as num? ?? 0.0).toDouble();
        final dist = (res.first['distributed_quantity'] as num? ?? 0.0).toDouble();
        final sc = (res.first['sc_beneficiaries'] as num? ?? 0.0).toDouble();
        final oebc = (res.first['oebc_beneficiaries'] as num? ?? 0.0).toDouble();
        final totalB = sc + oebc;
        if (totalB > 0) {
          final leftover = (old + dist) - totalB;
          if (leftover > 0) return leftover;
        } else if (old > 0) {
          return old;
        }
      }
      final actRes = await db.query(
        'actual_notebook_distributions',
        where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
        whereArgs: [prevAyId, schoolId, itemId],
      );
      if (actRes.isNotEmpty) {
        final old = (actRes.first['old_stock'] as num? ?? 0.0).toDouble();
        final rec = (actRes.first['received_quantity'] as num? ?? 0.0).toDouble();
        final dist = (actRes.first['distributed_quantity'] as num? ?? 0.0).toDouble();
        final leftover = (old + rec) - dist;
        if (leftover > 0) return leftover;
      }
    }
    return 0.0;
  }

  /// Fetches catalog items dynamically from the respective master tables
  Future<List<Map<String, dynamic>>> _ensureCatalogItems(dynamic db, String schemeType) async {
    if (schemeType == 'UNIFORM') {
      return await db.query('uniform_items', orderBy: 'id ASC');
    } else if (schemeType == 'NCERT') {
      return await db.query('textbooks', where: "syllabus = 'NCERT'", orderBy: 'id ASC');
    } else if (schemeType == 'SAMACHEER') {
      return await db.query('textbooks', where: "syllabus = 'Samacheer'", orderBy: 'id ASC');
    } else if (schemeType == 'NOTEBOOK') {
      return await db.query('notebook_items', orderBy: 'id ASC');
    }
    return [];
  }

  /// Fetches school-based counts & allocations for a specific item (or all items) under a Zone Head (or all zones)
  Future<List<SchoolAllocationItemModel>> getSchoolAllocationList({
    required int academicYearId,
    required String schemeType,
    int? zoneId,
    int? itemId,
  }) async {
    final db = await _dbHelper.database;
    final warehouseRepo = WarehouseStockRepository();
    final int? prevAyId = await getPreviousAcademicYearId(academicYearId);

    // 1. Resolve list of items to process
    List<Map<String, dynamic>> itemsToProcess = [];
    if (itemId != null) {
      if (schemeType == 'UNIFORM') {
        final res = await db.query('uniform_items', where: 'id = ?', whereArgs: [itemId], limit: 1);
        if (res.isNotEmpty) itemsToProcess.add(res.first);
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final res = await db.query('textbooks', where: 'id = ?', whereArgs: [itemId], limit: 1);
        if (res.isNotEmpty) itemsToProcess.add(res.first);
      } else if (schemeType == 'NOTEBOOK') {
        final res = await db.query('notebook_items', where: 'id = ?', whereArgs: [itemId], limit: 1);
        if (res.isNotEmpty) itemsToProcess.add(res.first);
      }
    } else {
      itemsToProcess = await _ensureCatalogItems(db, schemeType);
    }

    // 2. Resolve zones and schools
    final allZones = await db.query('zones');
    final Map<int, String> zoneNameMap = {
      for (var z in allZones) z['id'] as int: (z['name'] as String? ?? 'Zone').trim()
    };

    List<Map<String, dynamic>> schoolsList = [];
    if (zoneId != null) {
      schoolsList = await db.query(
        'schools',
        where: 'zone_id = ?',
        whereArgs: [zoneId],
        orderBy: 'name ASC',
      );
    } else {
      schoolsList = await db.query('schools', orderBy: 'zone_id ASC, name ASC');
    }

    final List<SchoolAllocationItemModel> list = [];

    // Pre-cache student counts for all schools
    final studentCountRes = await db.rawQuery('''
      SELECT school_id, COALESCE(SUM(boys_count + girls_count), 0) as total_students
      FROM student_counts
      WHERE academic_year_id = ?
      GROUP BY school_id
    ''', [academicYearId]);
    final Map<int, int> studentCounts = {
      for (var r in studentCountRes) (r['school_id'] as int): (r['total_students'] as num? ?? 0).toInt()
    };

    for (var catItem in itemsToProcess) {
      final currentItemId = catItem['id'] as int;
      final currentItemCode = (catItem['code'] as String? ?? '').trim();
      final currentItemName = (catItem['name'] as String? ?? '').trim();

      String unit = 'Units';
      if (schemeType == 'UNIFORM') {
        final itemType = (catItem['item_type'] as String? ?? 'Garment').trim();
        unit = itemType.toLowerCase() == 'shoe' ? 'Pairs' : (itemType.toLowerCase() == 'bag' ? 'Pieces' : 'Meters');
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        unit = 'Books';
      } else if (schemeType == 'NOTEBOOK') {
        unit = 'Notebooks';
      }

      // Fetch school demand breakdown for this specific item
      final allBreakdown = await warehouseRepo.getItemSchoolBreakdown(
        academicYearId: academicYearId,
        schemeType: schemeType,
        itemId: currentItemId,
      );
      final Map<int, SchoolStockRequirementModel> breakdownMap = {
        for (var b in allBreakdown) b.schoolId: b
      };

      // Fetch all old stock distributions for this item in this academic year
      final Map<int, double> oldStockMap = {};
      if (schemeType == 'UNIFORM') {
        final distRows = await db.query(
          'uniform_distributions',
          where: 'academic_year_id = ? AND uniform_item_id = ?',
          whereArgs: [academicYearId, currentItemId],
        );
        for (var d in distRows) {
          oldStockMap[d['school_id'] as int] = (d['old_stock'] as num? ?? 0.0).toDouble();
        }
      } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
        final distRows = await db.query(
          'textbook_distributions',
          where: 'academic_year_id = ? AND textbook_id = ?',
          whereArgs: [academicYearId, currentItemId],
        );
        for (var d in distRows) {
          oldStockMap[d['school_id'] as int] = (d['old_stock'] as num? ?? 0.0).toDouble();
        }
      } else if (schemeType == 'NOTEBOOK') {
        final distRows = await db.query(
          'notebook_distributions',
          where: 'academic_year_id = ? AND notebook_item_id = ?',
          whereArgs: [academicYearId, currentItemId],
        );
        for (var d in distRows) {
          oldStockMap[d['school_id'] as int] = (d['old_stock'] as num? ?? 0.0).toDouble();
        }
      }

      for (var sRow in schoolsList) {
        final sId = sRow['id'] as int;
        final sName = (sRow['name'] as String? ?? '').trim();
        final uCode = (sRow['udise_code'] as String? ?? '').trim();
        final sZoneId = (sRow['zone_id'] as int? ?? (zoneId ?? 0));
        final sZoneName = zoneNameMap[sZoneId] ?? 'Zone';

        final b = breakdownMap[sId];
        final grossDemand = b != null ? b.neededQty.toDouble() : 0.0;
        final previouslyGiven = b != null ? b.distributedQty.toDouble() : 0.0;
        final studentCount = studentCounts[sId] ?? 0;
        double carryforwardOldStock = oldStockMap[sId] ?? 0.0;
        if (carryforwardOldStock == 0.0 && prevAyId != null) {
          carryforwardOldStock = await _getPrevYearSchoolClosing(
            db,
            prevAyId,
            schemeType,
            sId,
            currentItemId,
          );
        }

        final netReq = (grossDemand - carryforwardOldStock) > 0
            ? (grossDemand - carryforwardOldStock)
            : 0.0;

        list.add(SchoolAllocationItemModel(
          schoolId: sId,
          schoolName: sName,
          udiseCode: uCode,
          zoneId: sZoneId,
          zoneName: sZoneName,
          studentCount: studentCount,
          grossDemand: grossDemand,
          carryforwardOldStock: carryforwardOldStock,
          netRequirement: netReq,
          previouslyGiven: previouslyGiven,
          enteredQty: previouslyGiven,
          itemId: currentItemId,
          itemCode: currentItemCode,
          itemName: currentItemName,
          unit: unit,
        ));
      }
    }

    return list;
  }

  /// Saves / allocates stock to a Zone Head
  Future<void> saveHeadStockAllocation({
    required int academicYearId,
    required String schemeType,
    required int zoneId,
    required int itemId,
    required double allocatedStock,
    double? openingStock,
    String? remarks,
  }) async {
    await _dbHelper.ensureZoneHeadStockSchemaPublic();
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final exist = await db.query(
      'zone_head_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ? AND zone_id = ? AND item_id = ?',
      whereArgs: [academicYearId, schemeType, zoneId, itemId],
    );

    if (exist.isNotEmpty) {
      final updateData = <String, dynamic>{
        'allocated_stock': allocatedStock,
        'remarks': remarks,
        'updated_at': now,
      };
      if (openingStock != null) {
        updateData['opening_stock'] = openingStock;
      }
      await db.update(
        'zone_head_stock_entries',
        updateData,
        where: 'id = ?',
        whereArgs: [exist.first['id']],
      );
    } else {
      double finalOpening = openingStock ?? 0.0;
      if (openingStock == null) {
        final prevAyId = await getPreviousAcademicYearId(academicYearId);
        if (prevAyId != null) {
          finalOpening = await _getPrevYearHeadClosing(db, prevAyId, schemeType, zoneId, itemId);
        }
      }
      await db.insert('zone_head_stock_entries', {
        'academic_year_id': academicYearId,
        'scheme_type': schemeType,
        'zone_id': zoneId,
        'item_id': itemId,
        'opening_stock': finalOpening,
        'allocated_stock': allocatedStock,
        'stock_unit': 'Units',
        'remarks': remarks,
        'updated_at': now,
      });
    }
  }

  /// Batch commits school stock distribution entries inside a single atomic transaction
  /// Validates that sum(schoolQuantities) <= headAvailableStock
  Future<void> saveSchoolAllocationsBatch({
    required int academicYearId,
    required String schemeType,
    required int zoneId,
    required int itemId,
    required Map<int, double> schoolQuantities, // schoolId -> quantity
    Map<int, double>? schoolOldStocks, // schoolId -> carryforward old stock
    required double headAvailableStock,
  }) async {
    // 1. Validation: check for over-allocation
    double totalEntered = 0.0;
    for (var q in schoolQuantities.values) {
      totalEntered += q;
    }

    if (totalEntered > (headAvailableStock + 0.01)) {
      throw Exception(
        'Over-allocation blocked: Sum of entered quantities ($totalEntered) exceeds Head available stock ($headAvailableStock).',
      );
    }

    final db = await _dbHelper.database;

    // 2. Atomic transaction save
    await db.transaction((txn) async {
      for (var entry in schoolQuantities.entries) {
        final schoolId = entry.key;
        final qty = entry.value.round();
        final oldStock = (schoolOldStocks?[schoolId] ?? 0.0).round();

        if (schemeType == 'UNIFORM') {
          final exist = await txn.query(
            'uniform_distributions',
            where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
            whereArgs: [academicYearId, schoolId, itemId],
          );
          if (exist.isNotEmpty) {
            final updateData = <String, dynamic>{'distributed_qty': qty};
            if (schoolOldStocks != null && schoolOldStocks.containsKey(schoolId)) {
              updateData['old_stock'] = oldStock;
            }
            await txn.update(
              'uniform_distributions',
              updateData,
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await txn.insert('uniform_distributions', {
              'academic_year_id': academicYearId,
              'school_id': schoolId,
              'uniform_item_id': itemId,
              'target_qty': 0,
              'old_stock': oldStock,
              'distributed_qty': qty,
            });
          }
        } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
          final exist = await txn.query(
            'textbook_distributions',
            where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
            whereArgs: [academicYearId, schoolId, itemId],
          );
          if (exist.isNotEmpty) {
            final updateData = <String, dynamic>{'distributed_quantity': qty};
            if (schoolOldStocks != null && schoolOldStocks.containsKey(schoolId)) {
              updateData['old_stock'] = oldStock;
            }
            await txn.update(
              'textbook_distributions',
              updateData,
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await txn.insert('textbook_distributions', {
              'academic_year_id': academicYearId,
              'school_id': schoolId,
              'textbook_id': itemId,
              'sc_beneficiaries': 0,
              'oebc_beneficiaries': 0,
              'old_stock': oldStock,
              'distributed_quantity': qty,
            });
          }
        } else if (schemeType == 'NOTEBOOK') {
          final exist = await txn.query(
            'notebook_distributions',
            where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
            whereArgs: [academicYearId, schoolId, itemId],
          );
          if (exist.isNotEmpty) {
            final updateData = <String, dynamic>{'distributed_quantity': qty};
            if (schoolOldStocks != null && schoolOldStocks.containsKey(schoolId)) {
              updateData['old_stock'] = oldStock;
            }
            await txn.update(
              'notebook_distributions',
              updateData,
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await txn.insert('notebook_distributions', {
              'academic_year_id': academicYearId,
              'school_id': schoolId,
              'notebook_item_id': itemId,
              'sc_beneficiaries': 0,
              'oebc_beneficiaries': 0,
              'old_stock': oldStock,
              'distributed_quantity': qty,
            });
          }
        }
      }
    });
  }
}
