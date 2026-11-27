import 'dart:io';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../database/database_helper.dart';
import '../models/directorate_godown_model.dart';
import 'excel_service.dart';
import 'report_service.dart';

class DirectorateGodownService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ReportService _reportService = ReportService();

  Future<Database> get _db async => await _dbHelper.database;

  /// Retrieves Godown Stock rows filtered by academic year, scheme, region, zone, class, subject, and search query
  Future<List<DirectorateGodownStock>> getGodownStocks(
    int academicYearId, {
    String? schemeType,
    String? regionName,
    String? zoneName,
    String? className,
    String? subject,
    String? searchQuery,
  }) async {
    await _dbHelper.ensureDirectorateGodownSchemaPublic();
    final db = await _db;

    String whereSql = 'academic_year_id = ?';
    List<dynamic> whereArgs = [academicYearId];

    if (schemeType != null && schemeType.isNotEmpty && schemeType != 'ALL') {
      final st = schemeType.toUpperCase();
      if (st == 'EXERCISE_NOTEBOOK') {
        whereSql += " AND (UPPER(scheme_type) = ? OR (UPPER(scheme_type) = 'NOTEBOOK' AND item_id IN (SELECT id FROM notebook_items WHERE LOWER(type) = 'exercise')))";
        whereArgs.add('EXERCISE_NOTEBOOK');
      } else if (st == 'CURSIVE_NOTEBOOK') {
        whereSql += " AND (UPPER(scheme_type) = ? OR (UPPER(scheme_type) = 'NOTEBOOK' AND item_id IN (SELECT id FROM notebook_items WHERE LOWER(type) = 'cursive')))";
        whereArgs.add('CURSIVE_NOTEBOOK');
      } else {
        whereSql += ' AND UPPER(scheme_type) = ?';
        whereArgs.add(st);
      }
    }

    if (regionName != null && regionName.isNotEmpty && regionName != 'ALL' && regionName != 'All Regions') {
      whereSql += ' AND LOWER(region_name) = ?';
      whereArgs.add(regionName.toLowerCase());
    }

    if (zoneName != null && zoneName.isNotEmpty && zoneName != 'ALL' && zoneName != 'All Zones') {
      whereSql += ' AND LOWER(zone_name) = ?';
      whereArgs.add(zoneName.toLowerCase());
    }

    if (className != null && className.isNotEmpty && className != 'ALL' && className != 'All Classes') {
      whereSql += ' AND LOWER(class_name) = ?';
      whereArgs.add(className.toLowerCase());
    }

    if (subject != null && subject.isNotEmpty && subject != 'ALL' && subject != 'All Subjects') {
      whereSql += ' AND LOWER(subject) = ?';
      whereArgs.add(subject.toLowerCase());
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      whereSql += ' AND (LOWER(item_code) LIKE ? OR LOWER(item_name) LIKE ? OR LOWER(COALESCE(subject, "")) LIKE ? OR LOWER(COALESCE(class_name, "")) LIKE ? OR LOWER(COALESCE(notes, "")) LIKE ?)';
      final q = '%${searchQuery.trim().toLowerCase()}%';
      whereArgs.addAll([q, q, q, q, q]);
    }

    final rows = await db.query(
      'directorate_godown_stocks',
      where: whereSql,
      whereArgs: whereArgs,
      orderBy: 'scheme_type ASC, item_code ASC, region_name ASC',
    );

    return rows.map((r) => DirectorateGodownStock.fromMap(r)).toList();
  }

  /// Helper to fetch distinct classes available in godown stocks
  Future<List<String>> getDistinctClasses(int academicYearId, {String? schemeType}) async {
    final db = await _db;
    String sql = 'SELECT DISTINCT class_name FROM directorate_godown_stocks WHERE academic_year_id = ? AND class_name IS NOT NULL AND class_name != ""';
    List<dynamic> args = [academicYearId];
    if (schemeType != null && schemeType.isNotEmpty && schemeType != 'ALL') {
      final st = schemeType.toUpperCase();
      if (st == 'EXERCISE_NOTEBOOK') {
        sql += " AND (UPPER(scheme_type) = ? OR (UPPER(scheme_type) = 'NOTEBOOK' AND item_id IN (SELECT id FROM notebook_items WHERE LOWER(type) = 'exercise')))";
        args.add('EXERCISE_NOTEBOOK');
      } else if (st == 'CURSIVE_NOTEBOOK') {
        sql += " AND (UPPER(scheme_type) = ? OR (UPPER(scheme_type) = 'NOTEBOOK' AND item_id IN (SELECT id FROM notebook_items WHERE LOWER(type) = 'cursive')))";
        args.add('CURSIVE_NOTEBOOK');
      } else {
        sql += ' AND UPPER(scheme_type) = ?';
        args.add(st);
      }
    }
    sql += ' ORDER BY class_name ASC';
    final res = await db.rawQuery(sql, args);
    return res.map((r) => r['class_name'] as String).toList();
  }

  /// Helper to fetch distinct subjects available in godown stocks
  Future<List<String>> getDistinctSubjects(int academicYearId, {String? schemeType}) async {
    final db = await _db;
    String sql = 'SELECT DISTINCT subject FROM directorate_godown_stocks WHERE academic_year_id = ? AND subject IS NOT NULL AND subject != ""';
    List<dynamic> args = [academicYearId];
    if (schemeType != null && schemeType.isNotEmpty && schemeType != 'ALL') {
      final st = schemeType.toUpperCase();
      if (st == 'EXERCISE_NOTEBOOK') {
        sql += " AND (UPPER(scheme_type) = ? OR (UPPER(scheme_type) = 'NOTEBOOK' AND item_id IN (SELECT id FROM notebook_items WHERE LOWER(type) = 'exercise')))";
        args.add('EXERCISE_NOTEBOOK');
      } else if (st == 'CURSIVE_NOTEBOOK') {
        sql += " AND (UPPER(scheme_type) = ? OR (UPPER(scheme_type) = 'NOTEBOOK' AND item_id IN (SELECT id FROM notebook_items WHERE LOWER(type) = 'cursive')))";
        args.add('CURSIVE_NOTEBOOK');
      } else {
        sql += ' AND UPPER(scheme_type) = ?';
        args.add(st);
      }
    }
    sql += ' ORDER BY subject ASC';
    final res = await db.rawQuery(sql, args);
    return res.map((r) => r['subject'] as String).toList();
  }

  /// Helper to fetch distinct zones available in godown stocks
  Future<List<String>> getDistinctZones(int academicYearId, {String? regionName}) async {
    final db = await _db;
    String sql = 'SELECT DISTINCT name FROM zones';
    List<dynamic> args = [];
    if (regionName != null && regionName.isNotEmpty && regionName != 'ALL' && regionName != 'All Regions') {
      sql += ' WHERE region_id IN (SELECT id FROM regions WHERE LOWER(name) = ?)';
      args.add(regionName.toLowerCase());
    }
    sql += ' ORDER BY name ASC';
    final res = await db.rawQuery(sql, args);
    return res.map((r) => r['name'] as String).toList();
  }

  /// Synchronizes the contingency buffer from the statutory report engine into the Directorate Godown
  /// NOTE: Preserves existing manual additions and past year stock!
  Future<void> syncBufferFromReports(int academicYearId, String schemeType) async {
    await _dbHelper.ensureDirectorateGodownSchemaPublic();
    final db = await _db;
    final now = DateTime.now().toIso8601String();

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam', 'All Regions'];

    // Map class_level_id to class names
    final classRows = await db.query('class_levels');
    final Map<int, String> classMap = {};
    for (var cl in classRows) {
      classMap[cl['id'] as int] = cl['name'] as String;
    }

    if (schemeType.toUpperCase() == 'EXERCISE_NOTEBOOK') {
      try {
        final rep = await _reportService.generateRegionalNotebookRequirementReport(
          academicYearId: academicYearId,
          notebookType: 'Exercise',
          community: 'TOTAL',
          additionalBufferPct: 3.0,
        );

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
          final cId = itemMeta?['class_level_id'] as int?;
          final cName = cId != null ? (classMap[cId] ?? 'Class') : (itemMeta?['applicable_classes'] as String? ?? 'General');
          final subj = (itemMeta?['ruling_type'] as String? ?? itemMeta?['type'] as String? ?? 'Exercise Notebook').trim();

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
              schemeType: 'EXERCISE_NOTEBOOK',
              itemId: itemId,
              itemCode: code,
              itemName: itemName,
              className: cName,
              subject: subj,
              regionName: entry.key,
              bufferQty: entry.value.toDouble(),
              now: now,
            );
          }
        }
      } catch (_) {}
    } else if (schemeType.toUpperCase() == 'CURSIVE_NOTEBOOK') {
      try {
        final rep = await _reportService.generateRegionalNotebookRequirementReport(
          academicYearId: academicYearId,
          notebookType: 'Cursive',
          community: 'TOTAL',
          additionalBufferPct: 3.0,
        );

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
          final cId = itemMeta?['class_level_id'] as int?;
          final cName = cId != null ? (classMap[cId] ?? 'Class') : (itemMeta?['applicable_classes'] as String? ?? 'General');
          final subj = (itemMeta?['ruling_type'] as String? ?? itemMeta?['type'] as String? ?? 'Cursive Notebook').trim();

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
              schemeType: 'CURSIVE_NOTEBOOK',
              itemId: itemId,
              itemCode: code,
              itemName: itemName,
              className: cName,
              subject: subj,
              regionName: entry.key,
              bufferQty: entry.value.toDouble(),
              now: now,
            );
          }
        }
      } catch (_) {}
    } else if (schemeType.toUpperCase() == 'NOTEBOOK') {
      await syncBufferFromReports(academicYearId, 'EXERCISE_NOTEBOOK');
      await syncBufferFromReports(academicYearId, 'CURSIVE_NOTEBOOK');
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
          final cId = itemMeta?['class_level_id'] as int?;
          final cName = cId != null ? (classMap[cId] ?? 'Class') : 'Class';
          final subj = (itemMeta?['subject'] as String? ?? 'General').trim();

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
              className: cName,
              subject: subj,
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
          final subj = (itemMeta?['item_type'] as String? ?? 'Shoe/Bag').toUpperCase();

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
              className: 'Classes I to VIII',
              subject: subj,
              regionName: entry.key,
              bufferQty: entry.value.toDouble(),
              now: now,
            );
          }
        }
      } catch (_) {}
    } else if (schemeType.toUpperCase() == 'UNIFORM') {
      try {
        final uItems = await db.query('uniform_items', where: "LOWER(item_type) NOT IN ('shoe', 'bag')");
        for (var item in uItems) {
          final itemId = item['id'] as int;
          final code = (item['code'] as String? ?? '').trim().toUpperCase();
          final name = (item['name'] as String? ?? '').trim();
          final subj = (item['item_type'] as String? ?? 'Cloth').toUpperCase();

          for (var r in regions) {
            await _upsertBufferEntry(
              db: db,
              academicYearId: academicYearId,
              schemeType: 'UNIFORM',
              itemId: itemId,
              itemCode: code,
              itemName: name,
              className: 'Classes I to XII',
              subject: subj,
              regionName: r,
              bufferQty: 0.0,
              now: now,
            );
          }
        }
      } catch (_) {}
    }
  }

  /// Internal helper to insert or update buffer qty without overwriting manual additions
  Future<void> _upsertBufferEntry({
    required Database db,
    required int academicYearId,
    required String schemeType,
    required int itemId,
    required String itemCode,
    required String itemName,
    String? className,
    String? subject,
    required String regionName,
    String? zoneName,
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
        'class_name': className,
        'subject': subject,
        'region_name': regionName,
        'zone_name': zoneName,
        'previous_godown_stock': 0.0,
        'report_buffer_qty': bufferQty,
        'manual_addition_qty': 0.0,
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
      final prevStock = (row['previous_godown_stock'] as num? ?? 0.0).toDouble();
      final manualAdd = (row['manual_addition_qty'] as num? ?? 0.0).toDouble();
      final issued = (row['issued_qty'] as num? ?? 0.0).toDouble();

      // Buffer from report ALWAYS updates report_buffer_qty cleanly for this year
      final totalAvail = prevStock + bufferQty + manualAdd;
      final currentBal = (totalAvail - issued) > 0 ? (totalAvail - issued) : 0.0;

      await db.update(
        'directorate_godown_stocks',
        {
          'class_name': className ?? row['class_name'],
          'subject': subject ?? row['subject'],
          'zone_name': zoneName ?? row['zone_name'],
          'report_buffer_qty': bufferQty,
          'sanctioned_buffer_qty': bufferQty,
          'total_available_qty': totalAvail,
          'current_balance_qty': currentBal,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// Officer enters separate manual additions (Directorate Excess Stock)
  Future<void> updateManualAddition({
    required int stockId,
    required double manualAdditionQty,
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
    final repBuffer = (row['report_buffer_qty'] as num? ?? row['sanctioned_buffer_qty'] as num? ?? 0.0).toDouble();
    final issued = (row['issued_qty'] as num? ?? 0.0).toDouble();

    final totalAvail = prevStock + repBuffer + manualAdditionQty;
    final currentBal = (totalAvail - issued) > 0 ? (totalAvail - issued) : 0.0;

    await db.update(
      'directorate_godown_stocks',
      {
        'manual_addition_qty': manualAdditionQty,
        'is_buffer_manual_override': manualAdditionQty > 0 ? 1 : 0,
        'total_available_qty': totalAvail,
        'current_balance_qty': currentBal,
        if (notes != null) 'notes': notes,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [stockId],
    );
  }

  /// Backward-compatibility alias
  Future<void> updateManualBuffer({
    required int stockId,
    required double manualBufferQty,
    String? notes,
  }) async {
    await updateManualAddition(stockId: stockId, manualAdditionQty: manualBufferQty, notes: notes);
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
      return false;
    }

    final ayId = row['academic_year_id'] as int;
    final sType = row['scheme_type'] as String;
    final iId = row['item_id'] as int;
    final issued = (row['issued_qty'] as num? ?? 0.0).toDouble() + quantity;
    final newBal = currentBal - quantity;

    await db.transaction((txn) async {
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
      final cls = s['class_name'] as String?;
      final subj = s['subject'] as String?;
      final reg = s['region_name'] as String;
      final zone = s['zone_name'] as String?;
      final closingBal = (s['current_balance_qty'] as num? ?? 0.0).toDouble();

      final existingNext = await db.query(
        'directorate_godown_stocks',
        where: 'academic_year_id = ? AND scheme_type = ? AND item_id = ? AND region_name = ?',
        whereArgs: [nextAyId, sType, iId, reg],
      );

      if (existingNext.isNotEmpty) {
        final nextRow = existingNext.first;
        final nextRepBuf = (nextRow['report_buffer_qty'] as num? ?? 0.0).toDouble();
        final nextManAdd = (nextRow['manual_addition_qty'] as num? ?? 0.0).toDouble();
        final nextIssued = (nextRow['issued_qty'] as num? ?? 0.0).toDouble();
        final totalAvail = closingBal + nextRepBuf + nextManAdd;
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
          'class_name': cls,
          'subject': subj,
          'region_name': reg,
          'zone_name': zone,
          'previous_godown_stock': closingBal,
          'report_buffer_qty': 0.0,
          'manual_addition_qty': 0.0,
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
    String? zoneName,
    String? className,
    String? subject,
    String? searchQuery,
  }) async {
    final stocks = await getGodownStocks(
      academicYearId,
      schemeType: schemeType,
      regionName: regionName,
      zoneName: zoneName,
      className: className,
      subject: subject,
      searchQuery: searchQuery,
    );

    double totalPrevious = 0.0;
    double totalReportBuf = 0.0;
    double totalManAdd = 0.0;
    double totalAvail = 0.0;
    double totalIssued = 0.0;
    double currentBal = 0.0;

    for (var s in stocks) {
      totalPrevious += s.previousGodownStock;
      totalReportBuf += s.reportBufferQty;
      totalManAdd += s.manualAdditionQty;
      totalAvail += s.totalAvailableQty;
      totalIssued += s.issuedQty;
      currentBal += s.currentBalanceQty;
    }

    return DirectorateGodownSummary(
      totalPreviousStock: totalPrevious,
      totalReportBuffer: totalReportBuf,
      totalManualAddition: totalManAdd,
      totalAvailable: totalAvail,
      totalIssued: totalIssued,
      currentBalance: currentBal,
      totalItemCount: stocks.length,
    );
  }

  /// Export Godown Stock to Excel (.xlsx) with all data columns
  Future<String?> exportGodownStockToExcel({
    required int academicYearId,
    required String academicYearName,
    String? schemeType,
    String? regionName,
    String? zoneName,
    String? className,
    String? subject,
    String? searchQuery,
  }) async {
    final stocks = await getGodownStocks(
      academicYearId,
      schemeType: schemeType,
      regionName: regionName,
      zoneName: zoneName,
      className: className,
      subject: subject,
      searchQuery: searchQuery,
    );

    final excel = Excel.createExcel();
    final sheetName = 'Directorate_Godown_Stock';
    excel.rename('Sheet1', sheetName);
    final sheet = excel[sheetName];

    // Title Row
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).value =
        TextCellValue('DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
        TextCellValue('DIRECTORATE GODOWN INVENTORY & EXCESS STOCK LEDGER - ACADEMIC SESSION: $academicYearName');

    // Header Columns
    final headers = [
      'Academic Year',
      'Scheme Type',
      'Item Code',
      'Specification / Name',
      'Standard / Class',
      'Subject',
      'Region',
      'Zone',
      'Previous Godown Stock',
      'Report Buffer',
      'Manual Addition',
      'Total Available Stock',
      'Issued to Date',
      'Current Balance Stock',
      'Officer Notes',
    ];

    for (int col = 0; col < headers.length; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 3)).value =
          TextCellValue(headers[col]);
    }

    // Data Rows
    for (int r = 0; r < stocks.length; r++) {
      final s = stocks[r];
      final rowIdx = r + 4;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx)).value = TextCellValue(academicYearName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx)).value = TextCellValue(s.schemeType);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIdx)).value = TextCellValue(s.itemCode);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIdx)).value = TextCellValue(s.itemName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIdx)).value = TextCellValue(s.className ?? '');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIdx)).value = TextCellValue(s.subject ?? '');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIdx)).value = TextCellValue(s.regionName);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIdx)).value = TextCellValue(s.zoneName ?? '');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIdx)).value = DoubleCellValue(s.previousGodownStock);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rowIdx)).value = DoubleCellValue(s.reportBufferQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: rowIdx)).value = DoubleCellValue(s.manualAdditionQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: rowIdx)).value = DoubleCellValue(s.totalAvailableQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: rowIdx)).value = DoubleCellValue(s.issuedQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 13, rowIndex: rowIdx)).value = DoubleCellValue(s.currentBalanceQty);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 14, rowIndex: rowIdx)).value = TextCellValue(s.notes ?? '');
    }

    final bytes = excel.save();
    if (bytes == null) return null;

    final defaultFileName = 'Directorate_Godown_Stock_${academicYearName.replaceAll("-", "_")}.xlsx';
    String? selectedPath;

    try {
      selectedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Directorate Godown Excel File',
        fileName: defaultFileName,
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
    } catch (_) {}

    if (selectedPath == null) {
      final dir = await getApplicationDocumentsDirectory();
      selectedPath = '${dir.path}${Platform.pathSeparator}$defaultFileName';
    }

    final file = File(selectedPath);
    await file.writeAsBytes(bytes);
    return selectedPath;
  }

  /// Import Godown Stock from Excel and replace values
  /// Replaces Previous Godown Stock, Manual Additions, and Notes based on Item Code & Region Name
  Future<ExcelImportResult> importGodownStockFromExcel({
    required int academicYearId,
  }) async {
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
      );
    } catch (e) {
      return ExcelImportResult(totalRowsProcessed: 0, rowsFailed: 1, errorMessages: ['File selection error: $e']);
    }

    if (picked == null || picked.files.isEmpty || picked.files.single.path == null) {
      return ExcelImportResult(totalRowsProcessed: 0, rowsFailed: 0, errorMessages: []);
    }

    final filePath = picked.files.single.path!;
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int rowsProcessed = 0;
    int rowsUpdated = 0;
    int rowsFailed = 0;
    List<String> errors = [];

    final db = await _db;
    final now = DateTime.now().toIso8601String();

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.maxRows <= 1) continue;

      // Find header row (search first 10 rows for 'Item Code')
      int headerRowIndex = -1;
      Map<String, int> colMap = {};

      for (int r = 0; r < sheet.maxRows && r < 10; r++) {
        final row = sheet.rows[r];
        for (int c = 0; c < row.length; c++) {
          final val = (row[c]?.value?.toString() ?? '').toLowerCase().trim();
          if (val.contains('item code') || val == 'code') {
            headerRowIndex = r;
            break;
          }
        }
        if (headerRowIndex != -1) {
          for (int c = 0; c < row.length; c++) {
            final val = (row[c]?.value?.toString() ?? '').toLowerCase().trim();
            colMap[val] = c;
          }
          break;
        }
      }

      if (headerRowIndex == -1) continue;

      int? findCol(List<String> variants) {
        for (var v in variants) {
          for (var entry in colMap.entries) {
            if (entry.key.contains(v)) return entry.value;
          }
        }
        return null;
      }

      final codeCol = findCol(['item code', 'code']);
      final regCol = findCol(['region']);
      final prevCol = findCol(['previous godown stock', 'previous stock', 'prev stock']);
      final manAddCol = findCol(['manual addition', 'manual stock', 'excess stock']);
      final notesCol = findCol(['notes', 'remarks']);

      if (codeCol == null) {
        errors.add('Header row in sheet "$table" does not contain an "Item Code" column.');
        continue;
      }

      for (int r = headerRowIndex + 1; r < sheet.maxRows; r++) {
        final row = sheet.rows[r];
        if (row.isEmpty || codeCol >= row.length) continue;

        final itemCode = (row[codeCol]?.value?.toString() ?? '').trim().toUpperCase();
        if (itemCode.isEmpty || itemCode == 'TOTAL') continue;

        final region = (regCol != null && regCol < row.length && row[regCol]?.value != null)
            ? row[regCol]!.value.toString().trim()
            : 'All Regions';

        double? newPrevStock;
        if (prevCol != null && prevCol < row.length && row[prevCol]?.value != null) {
          newPrevStock = double.tryParse(row[prevCol]!.value.toString().trim());
        }

        double? newManAdd;
        if (manAddCol != null && manAddCol < row.length && row[manAddCol]?.value != null) {
          newManAdd = double.tryParse(row[manAddCol]!.value.toString().trim());
        }

        String? newNotes;
        if (notesCol != null && notesCol < row.length && row[notesCol]?.value != null) {
          newNotes = row[notesCol]!.value.toString().trim();
        }

        rowsProcessed++;

        try {
          final existingRows = await db.query(
            'directorate_godown_stocks',
            where: 'academic_year_id = ? AND UPPER(item_code) = ? AND LOWER(region_name) = ?',
            whereArgs: [academicYearId, itemCode, region.toLowerCase()],
          );

          if (existingRows.isNotEmpty) {
            final existing = existingRows.first;
            final effectivePrev = newPrevStock ?? (existing['previous_godown_stock'] as num? ?? 0.0).toDouble();
            final effectiveRepBuf = (existing['report_buffer_qty'] as num? ?? existing['sanctioned_buffer_qty'] as num? ?? 0.0).toDouble();
            final effectiveManAdd = newManAdd ?? (existing['manual_addition_qty'] as num? ?? 0.0).toDouble();
            final issued = (existing['issued_qty'] as num? ?? 0.0).toDouble();

            final totalAvail = effectivePrev + effectiveRepBuf + effectiveManAdd;
            final currentBal = (totalAvail - issued) > 0 ? (totalAvail - issued) : 0.0;

            await db.update(
              'directorate_godown_stocks',
              {
                'previous_godown_stock': effectivePrev,
                'manual_addition_qty': effectiveManAdd,
                'is_buffer_manual_override': effectiveManAdd > 0 ? 1 : 0,
                'total_available_qty': totalAvail,
                'current_balance_qty': currentBal,
                if (newNotes != null && newNotes.isNotEmpty) 'notes': newNotes,
                'updated_at': now,
              },
              where: 'id = ?',
              whereArgs: [existing['id']],
            );
            rowsUpdated++;
          }
        } catch (e) {
          rowsFailed++;
          errors.add('Row ${r + 1} ($itemCode): $e');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: rowsProcessed,
      rowsUpdated: rowsUpdated,
      rowsFailed: rowsFailed,
      errorMessages: errors,
    );
  }
}
