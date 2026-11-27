import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../database/database_helper.dart';
import '../models/directorate_godown_model.dart';
import 'report_service.dart';

class DirectorateGodownService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ReportService _reportService = ReportService();

  Future<Database> get _db async => await _dbHelper.database;

  /// Retrieves Godown Stock rows filtered by academic year, optional scheme and region
  Future<List<DirectorateGodownStock>> getGodownStocks(
    int academicYearId, {
    String? schemeType,
    String? regionName,
    String? searchQuery,
  }) async {
    await _dbHelper.ensureDirectorateGodownSchemaPublic();
    final db = await _db;

    String whereSql = 'academic_year_id = ?';
    List<dynamic> whereArgs = [academicYearId];

    if (schemeType != null && schemeType.isNotEmpty && schemeType != 'ALL') {
      whereSql += ' AND UPPER(scheme_type) = ?';
      whereArgs.add(schemeType.toUpperCase());
    }

    if (regionName != null && regionName.isNotEmpty && regionName != 'ALL' && regionName != 'All Regions') {
      whereSql += ' AND LOWER(region_name) = ?';
      whereArgs.add(regionName.toLowerCase());
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      whereSql += ' AND (LOWER(item_code) LIKE ? OR LOWER(item_name) LIKE ?)';
      final q = '%${searchQuery.trim().toLowerCase()}%';
      whereArgs.add(q);
      whereArgs.add(q);
    }

    final rows = await db.query(
      'directorate_godown_stocks',
      where: whereSql,
      whereArgs: whereArgs,
      orderBy: 'scheme_type ASC, item_code ASC, region_name ASC',
    );

    return rows.map((r) => DirectorateGodownStock.fromMap(r)).toList();
  }

  /// Synchronizes the contingency buffer from the statutory report engine into the Directorate Godown
  Future<void> syncBufferFromReports(int academicYearId, String schemeType) async {
    await _dbHelper.ensureDirectorateGodownSchemaPublic();
    final db = await _db;
    final now = DateTime.now().toIso8601String();

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam', 'All Regions'];

    if (schemeType.toUpperCase() == 'NOTEBOOK') {
      // 1. Process Exercise Notebooks & Cursive Notebooks
      for (var nbType in ['Exercise', 'Cursive']) {
        try {
          final rep = await _reportService.generateRegionalNotebookRequirementReport(
            academicYearId: academicYearId,
            notebookType: nbType,
            community: 'TOTAL',
            additionalBufferPct: 3.0,
          );

          // Get item metadata from notebook_items
          final nbItems = await db.query('notebook_items');
          final Map<String, Map<String, dynamic>> nbMap = {};
          for (var i in nbItems) {
            final code = (i['code'] as String? ?? '').trim().toUpperCase();
            if (code.isNotEmpty) nbMap[code] = i;
          }

          for (var row in rep.rows) {
            if (row.cells.isEmpty) continue;
            final code = row.cells[0].trim().toUpperCase();
            if (code == 'TOTAL' || code.isEmpty) continue;
            final itemMeta = nbMap[code];
            final itemId = itemMeta?['id'] as int? ?? 0;
            final itemName = (itemMeta?['name'] as String? ?? row.cells[1]).trim();

            // Extract regional buffer copies:
            // Col 6 = Puducherry Buffer, Col 12 = Karaikal, Col 18 = Mahe, Col 24 = Yanam
            final pBuf = int.tryParse(row.cells[6]) ?? 0;
            final kBuf = int.tryParse(row.cells[12]) ?? 0;
            final mBuf = int.tryParse(row.cells[18]) ?? 0;
            final yBuf = int.tryParse(row.cells[24]) ?? 0;
            final totBuf = pBuf + kBuf + mBuf + yBuf;

            final Map<String, int> regionBuffers = {
              'Puducherry': pBuf,
              'Karaikal': kBuf,
              'Mahe': mBuf,
              'Yanam': yBuf,
              'All Regions': totBuf,
            };

            for (var entry in regionBuffers.entries) {
              await _upsertBufferEntry(
                db: db,
                academicYearId: academicYearId,
                schemeType: 'NOTEBOOK',
                itemId: itemId,
                itemCode: code,
                itemName: itemName,
                regionName: entry.key,
                bufferQty: entry.value.toDouble(),
                now: now,
              );
            }
          }
        } catch (_) {}
      }
    } else if (schemeType.toUpperCase() == 'NCERT' || schemeType.toUpperCase() == 'SAMACHEER') {
      try {
        final syllabus = schemeType.toUpperCase();
        final rep = await _reportService.generateRegionalTextbookRequirementReport(
          academicYearId: academicYearId,
          syllabus: syllabus,
          community: 'TOTAL',
          additionalBufferPct: 3.0,
        );

        final tbItems = await db.query('textbooks', where: 'UPPER(syllabus) = ?', whereArgs: [syllabus]);
        final Map<String, Map<String, dynamic>> tbMap = {};
        for (var i in tbItems) {
          final code = (i['code'] as String? ?? '').trim().toUpperCase();
          if (code.isNotEmpty) tbMap[code] = i;
        }

        for (var row in rep.rows) {
          if (row.cells.length < 26) continue;
          final code = row.cells[1].trim().toUpperCase();
          if (code == 'TOTAL' || code.isEmpty) continue;
          final itemMeta = tbMap[code];
          final itemId = itemMeta?['id'] as int? ?? 0;
          final itemName = (itemMeta?['name'] as String? ?? row.cells[2]).trim();

          // Col 7 = Puducherry Buffer, Col 13 = Karaikal, Col 19 = Mahe, Col 25 = Yanam
          final pBuf = int.tryParse(row.cells[7]) ?? 0;
          final kBuf = int.tryParse(row.cells[13]) ?? 0;
          final mBuf = int.tryParse(row.cells[19]) ?? 0;
          final yBuf = int.tryParse(row.cells[25]) ?? 0;
          final totBuf = pBuf + kBuf + mBuf + yBuf;

          final Map<String, int> regionBuffers = {
            'Puducherry': pBuf,
            'Karaikal': kBuf,
            'Mahe': mBuf,
            'Yanam': yBuf,
            'All Regions': totBuf,
          };

          for (var entry in regionBuffers.entries) {
            await _upsertBufferEntry(
              db: db,
              academicYearId: academicYearId,
              schemeType: syllabus,
              itemId: itemId,
              itemCode: code,
              itemName: itemName,
              regionName: entry.key,
              bufferQty: entry.value.toDouble(),
              now: now,
            );
          }
        }
      } catch (_) {}
    } else if (schemeType.toUpperCase() == 'SHOE_BAG' || schemeType.toUpperCase() == 'SHOES_BAGS') {
      try {
        final rep = await _reportService.generateRegionalShoeBagRequirementReport(
          academicYearId: academicYearId,
          community: 'TOTAL',
          additionalBufferPct: 3.0,
        );

        final uItems = await db.query('uniform_items', where: "LOWER(item_type) IN ('shoe', 'bag')");
        final Map<String, Map<String, dynamic>> uMap = {};
        for (var i in uItems) {
          final code = (i['code'] as String? ?? '').trim().toUpperCase();
          if (code.isNotEmpty) uMap[code] = i;
        }

        for (var row in rep.rows) {
          if (row.cells.length < 26) continue;
          final code = row.cells[0].trim().toUpperCase();
          if (code == 'TOTAL' || code.isEmpty) continue;
          final itemMeta = uMap[code];
          final itemId = itemMeta?['id'] as int? ?? 0;
          final itemName = (itemMeta?['name'] as String? ?? row.cells[1]).trim();

          // Col 6 = Puducherry Buffer, Col 12 = Karaikal, Col 18 = Mahe, Col 24 = Yanam
          final pBuf = int.tryParse(row.cells[6]) ?? 0;
          final kBuf = int.tryParse(row.cells[12]) ?? 0;
          final mBuf = int.tryParse(row.cells[18]) ?? 0;
          final yBuf = int.tryParse(row.cells[24]) ?? 0;
          final totBuf = pBuf + kBuf + mBuf + yBuf;

          final Map<String, int> regionBuffers = {
            'Puducherry': pBuf,
            'Karaikal': kBuf,
            'Mahe': mBuf,
            'Yanam': yBuf,
            'All Regions': totBuf,
          };

          for (var entry in regionBuffers.entries) {
            await _upsertBufferEntry(
              db: db,
              academicYearId: academicYearId,
              schemeType: 'SHOE_BAG',
              itemId: itemId,
              itemCode: code,
              itemName: itemName,
              regionName: entry.key,
              bufferQty: entry.value.toDouble(),
              now: now,
            );
          }
        }
      } catch (_) {}
    } else if (schemeType.toUpperCase() == 'UNIFORM') {
      // Dynamic uniform cloth buffer items
      try {
        final uItems = await db.query('uniform_items', where: "LOWER(item_type) NOT IN ('shoe', 'bag')");
        for (var item in uItems) {
          final itemId = item['id'] as int;
          final code = (item['code'] as String? ?? '').trim().toUpperCase();
          final name = (item['name'] as String? ?? '').trim();

          for (var r in regions) {
            await _upsertBufferEntry(
              db: db,
              academicYearId: academicYearId,
              schemeType: 'UNIFORM',
              itemId: itemId,
              itemCode: code,
              itemName: name,
              regionName: r,
              bufferQty: 0.0, // Initialized ready for manual or sanction ingestion
              now: now,
            );
          }
        }
      } catch (_) {}
    }
  }

  /// Internal helper to insert or conditionally update buffer qty (respecting manual override)
  Future<void> _upsertBufferEntry({
    required Database db,
    required int academicYearId,
    required String schemeType,
    required int itemId,
    required String itemCode,
    required String itemName,
    required String regionName,
    required double bufferQty,
    required String now,
  }) async {
    final existing = await db.query(
      'directorate_godown_stocks',
      where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ? AND region_name = ?',
      whereArgs: [academicYearId, schemeType, itemId, regionName],
    );

    if (existing.isEmpty) {
      await db.insert('directorate_godown_stocks', {
        'academic_year_id': academicYearId,
        'scheme_type': schemeType,
        'item_id': itemId,
        'item_code': itemCode,
        'item_name': itemName,
        'region_name': regionName,
        'previous_godown_stock': 0.0,
        'sanctioned_buffer_qty': bufferQty,
        'is_buffer_manual_override': 0,
        'total_available_qty': bufferQty,
        'issued_qty': 0.0,
        'current_balance_qty': bufferQty,
        'notes': null,
        'created_at': now,
        'updated_at': now,
      });
    } else {
      final row = existing.first;
      final isManual = (row['is_buffer_manual_override'] as int? ?? 0) == 1;
      final prevStock = (row['previous_godown_stock'] as num? ?? 0.0).toDouble();
      final issued = (row['issued_qty'] as num? ?? 0.0).toDouble();

      final effectiveBuffer = isManual ? (row['sanctioned_buffer_qty'] as num? ?? 0.0).toDouble() : bufferQty;
      final totalAvail = prevStock + effectiveBuffer;
      final currentBal = (totalAvail - issued) > 0 ? (totalAvail - issued) : 0.0;

      await db.update(
        'directorate_godown_stocks',
        {
          'sanctioned_buffer_qty': effectiveBuffer,
          'total_available_qty': totalAvail,
          'current_balance_qty': currentBal,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// Officer manual override for buffer quantity
  Future<void> updateManualBuffer({
    required int stockId,
    required double manualBufferQty,
    String? notes,
  }) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();

    final rows = await db.query(
      'directorate_godown_stocks',
      where: 'id = ?',
      whereArgs: [stockId],
    );
    if (rows.isEmpty) return;

    final row = rows.first;
    final prevStock = (row['previous_godown_stock'] as num? ?? 0.0).toDouble();
    final issued = (row['issued_qty'] as num? ?? 0.0).toDouble();
    final totalAvail = prevStock + manualBufferQty;
    final currentBal = (totalAvail - issued) > 0 ? (totalAvail - issued) : 0.0;

    await db.update(
      'directorate_godown_stocks',
      {
        'sanctioned_buffer_qty': manualBufferQty,
        'is_buffer_manual_override': 1,
        'total_available_qty': totalAvail,
        'current_balance_qty': currentBal,
        if (notes != null) 'notes': notes,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [stockId],
    );
  }

  /// Issues stock from the Godown (Manual subtract with recipient and notes tracking)
  Future<bool> issueGodownStock({
    required int stockId,
    required double quantity,
    required String recipientType,
    required String recipientName,
    int? schoolId,
    required String issueDate,
    String? notes,
  }) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();

    final rows = await db.query(
      'directorate_godown_stocks',
      where: 'id = ?',
      whereArgs: [stockId],
    );
    if (rows.isEmpty) return false;

    final row = rows.first;
    final currentBal = (row['current_balance_qty'] as num? ?? 0.0).toDouble();
    if (quantity <= 0 || quantity > currentBal) {
      return false; // Cannot deduct more than available balance
    }

    final ayId = row['academic_year_id'] as int;
    final sType = row['scheme_type'] as String;
    final iId = row['item_id'] as int;
    final issued = (row['issued_qty'] as num? ?? 0.0).toDouble() + quantity;
    final newBal = currentBal - quantity;

    await db.transaction((txn) async {
      // 1. Insert Transaction audit record
      await txn.insert('directorate_godown_transactions', {
        'godown_stock_id': stockId,
        'academic_year_id': ayId,
        'scheme_type': sType,
        'item_id': iId,
        'transaction_type': 'ISSUE',
        'quantity': quantity,
        'recipient_type': recipientType,
        'recipient_name': recipientName,
        'school_id': schoolId,
        'issue_date': issueDate,
        'notes': notes,
        'created_at': now,
      });

      // 2. Decrement balance on Godown stock row
      await txn.update(
        'directorate_godown_stocks',
        {
          'issued_qty': issued,
          'current_balance_qty': newBal,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [stockId],
      );
    });

    return true;
  }

  /// Retrieves transaction log for a specific godown stock item
  Future<List<DirectorateGodownTransaction>> getTransactionsForStock(int godownStockId) async {
    final db = await _db;
    final rows = await db.query(
      'directorate_godown_transactions',
      where: 'godown_stock_id = ?',
      whereArgs: [godownStockId],
      orderBy: 'issue_date DESC, id DESC',
    );
    return rows.map((r) => DirectorateGodownTransaction.fromMap(r)).toList();
  }

  /// Retrieves all transaction history for an academic year
  Future<List<DirectorateGodownTransaction>> getAllTransactions(
    int academicYearId, {
    String? schemeType,
  }) async {
    final db = await _db;
    String whereSql = 'academic_year_id = ?';
    List<dynamic> whereArgs = [academicYearId];

    if (schemeType != null && schemeType.isNotEmpty && schemeType != 'ALL') {
      whereSql += ' AND UPPER(scheme_type) = ?';
      whereArgs.add(schemeType.toUpperCase());
    }

    final rows = await db.query(
      'directorate_godown_transactions',
      where: whereSql,
      whereArgs: whereArgs,
      orderBy: 'issue_date DESC, id DESC',
    );
    return rows.map((r) => DirectorateGodownTransaction.fromMap(r)).toList();
  }

  /// Rollover remaining unexhausted Godown balance into the Next Academic Year as Previous Godown Stock
  Future<int> rolloverToNextAcademicYear(int currentAyId, int nextAyId) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();

    final currentStocks = await db.query(
      'directorate_godown_stocks',
      where: 'academic_year_id = ? AND current_balance_qty > 0',
      whereArgs: [currentAyId],
    );

    int count = 0;
    for (var s in currentStocks) {
      final sType = s['scheme_type'] as String;
      final iId = s['item_id'] as int;
      final code = s['item_code'] as String;
      final name = s['item_name'] as String;
      final reg = s['region_name'] as String;
      final closingBal = (s['current_balance_qty'] as num? ?? 0.0).toDouble();

      final existingNext = await db.query(
        'directorate_godown_stocks',
        where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ? AND region_name = ?',
        whereArgs: [nextAyId, sType, iId, reg],
      );

      if (existingNext.isNotEmpty) {
        final nextRow = existingNext.first;
        final nextBuf = (nextRow['sanctioned_buffer_qty'] as num? ?? 0.0).toDouble();
        final nextIssued = (nextRow['issued_qty'] as num? ?? 0.0).toDouble();
        final totalAvail = closingBal + nextBuf;
        final newBal = (totalAvail - nextIssued) > 0 ? (totalAvail - nextIssued) : 0.0;

        await db.update(
          'directorate_godown_stocks',
          {
            'previous_godown_stock': closingBal,
            'total_available_qty': totalAvail,
            'current_balance_qty': newBal,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [nextRow['id']],
        );
      } else {
        await db.insert('directorate_godown_stocks', {
          'academic_year_id': nextAyId,
          'scheme_type': sType,
          'item_id': iId,
          'item_code': code,
          'item_name': name,
          'region_name': reg,
          'previous_godown_stock': closingBal,
          'sanctioned_buffer_qty': 0.0,
          'is_buffer_manual_override': 0,
          'total_available_qty': closingBal,
          'issued_qty': 0.0,
          'current_balance_qty': closingBal,
          'notes': 'Carried forward from previous academic session',
          'created_at': now,
          'updated_at': now,
        });
      }
      count++;
    }
    return count;
  }

  /// Calculates aggregate summary KPIs
  Future<DirectorateGodownSummary> getSummary(
    int academicYearId, {
    String? schemeType,
    String? regionName,
  }) async {
    final stocks = await getGodownStocks(academicYearId, schemeType: schemeType, regionName: regionName);

    double totalPrevious = 0.0;
    double totalSanctioned = 0.0;
    double totalAvail = 0.0;
    double totalIssued = 0.0;
    double currentBal = 0.0;

    for (var s in stocks) {
      totalPrevious += s.previousGodownStock;
      totalSanctioned += s.sanctionedBufferQty;
      totalAvail += s.totalAvailableQty;
      totalIssued += s.issuedQty;
      currentBal += s.currentBalanceQty;
    }

    return DirectorateGodownSummary(
      totalPreviousStock: totalPrevious,
      totalSanctionedBuffer: totalSanctioned,
      totalAvailable: totalAvail,
      totalIssued: totalIssued,
      currentBalance: currentBal,
      totalItemCount: stocks.length,
    );
  }
}
