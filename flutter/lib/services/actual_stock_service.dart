import '../database/database_helper.dart';
import '../repositories/actual_stock_repository.dart';

class ActualStockSummaryItem {
  final String materialType;
  final int itemId;
  final String name;
  final String code;
  final int openingStock;
  final int receivedQuantity;
  final int distributedQuantity;
  final int closingStock;
  final int shortage;
  final int excessStock;
  final String stockSource;
  final int? sourceAcademicYearId;

  ActualStockSummaryItem({
    required this.materialType,
    required this.itemId,
    required this.name,
    required this.code,
    required this.openingStock,
    required this.receivedQuantity,
    required this.distributedQuantity,
    required this.closingStock,
    required this.shortage,
    required this.excessStock,
    required this.stockSource,
    this.sourceAcademicYearId,
  });
}

class ActualStockService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ActualStockRepository _stockRepo = ActualStockRepository();

  /// Calculates actual stock summary for all materials in an academic year
  Future<List<ActualStockSummaryItem>> calculateActualStockSummary(
    int academicYearId,
  ) async {
    final db = await _dbHelper.database;
    final List<ActualStockSummaryItem> items = [];

    // 1. Textbooks (NCERT & Samacheer)
    final textbooks = await db.query('textbooks');
    for (var tb in textbooks) {
      final tbId = tb['id'] as int;
      final syllabus = (tb['syllabus'] as String?) ?? 'NCERT';
      final materialType = syllabus.toUpperCase().contains('SAMACHEER')
          ? 'SAMACHEER_BOOK'
          : 'NCERT_BOOK';

      // Opening stock from transaction table
      final opening = await _stockRepo.getOpeningStockForItem(
        academicYearId: academicYearId,
        materialType: materialType,
        itemId: tbId,
      );

      // Total received from distributions or procurements
      final distRes = await db.rawQuery('''
        SELECT 
          COALESCE(SUM(received_quantity), 0) as total_recv,
          COALESCE(SUM(distributed_quantity), 0) as total_dist
        FROM actual_textbook_distributions
        WHERE academic_year_id = ? AND textbook_id = ?
      ''', [academicYearId, tbId]);

      final procRes = await db.rawQuery('''
        SELECT COALESCE(SUM(received_quantity), 0) as total_proc_recv
        FROM actual_procurements
        WHERE academic_year_id = ? AND material_type LIKE ? AND item_id = ?
      ''', [academicYearId, '%BOOK%', tbId]);

      int recv = (distRes.first['total_recv'] as num? ?? 0).toInt();
      final procRecv = (procRes.first['total_proc_recv'] as num? ?? 0).toInt();
      if (procRecv > recv) recv = procRecv;

      final dist = (distRes.first['total_dist'] as num? ?? 0).toInt();
      final rawClosing = opening + recv - dist;
      final closing = rawClosing > 0 ? rawClosing : 0;
      final shortage = rawClosing < 0 ? (-rawClosing) : 0;

      items.add(ActualStockSummaryItem(
        materialType: materialType,
        itemId: tbId,
        name: (tb['name'] as String?) ?? '',
        code: (tb['code'] as String?) ?? '',
        openingStock: opening,
        receivedQuantity: recv,
        distributedQuantity: dist,
        closingStock: closing,
        shortage: shortage,
        excessStock: closing,
        stockSource: opening > 0 ? 'CARRIED_FORWARD' : 'FRESH_YEAR',
        sourceAcademicYearId: null,
      ));
    }

    // 2. Notebooks
    final notebooks = await db.query('notebook_items');
    for (var nb in notebooks) {
      final nbId = nb['id'] as int;
      final materialType = 'NOTEBOOK';

      final opening = await _stockRepo.getOpeningStockForItem(
        academicYearId: academicYearId,
        materialType: materialType,
        itemId: nbId,
      );

      final distRes = await db.rawQuery('''
        SELECT 
          COALESCE(SUM(received_quantity), 0) as total_recv,
          COALESCE(SUM(distributed_quantity), 0) as total_dist
        FROM actual_notebook_distributions
        WHERE academic_year_id = ? AND notebook_item_id = ?
      ''', [academicYearId, nbId]);

      final procRes = await db.rawQuery('''
        SELECT COALESCE(SUM(received_quantity), 0) as total_proc_recv
        FROM actual_procurements
        WHERE academic_year_id = ? AND material_type = 'NOTEBOOK' AND item_id = ?
      ''', [academicYearId, nbId]);

      int recv = (distRes.first['total_recv'] as num? ?? 0).toInt();
      final procRecv = (procRes.first['total_proc_recv'] as num? ?? 0).toInt();
      if (procRecv > recv) recv = procRecv;

      final dist = (distRes.first['total_dist'] as num? ?? 0).toInt();
      final rawClosing = opening + recv - dist;
      final closing = rawClosing > 0 ? rawClosing : 0;
      final shortage = rawClosing < 0 ? (-rawClosing) : 0;

      items.add(ActualStockSummaryItem(
        materialType: materialType,
        itemId: nbId,
        name: (nb['name'] as String?) ?? '',
        code: (nb['code'] as String?) ?? '',
        openingStock: opening,
        receivedQuantity: recv,
        distributedQuantity: dist,
        closingStock: closing,
        shortage: shortage,
        excessStock: closing,
        stockSource: opening > 0 ? 'CARRIED_FORWARD' : 'FRESH_YEAR',
        sourceAcademicYearId: null,
      ));
    }

    // 3. Uniform Items
    final uniforms = await db.query('uniform_items');
    for (var u in uniforms) {
      final uId = u['id'] as int;
      final materialType = 'UNIFORM_ITEM';

      final opening = await _stockRepo.getOpeningStockForItem(
        academicYearId: academicYearId,
        materialType: materialType,
        itemId: uId,
      );

      final distRes = await db.rawQuery('''
        SELECT 
          COALESCE(SUM(received_qty), 0) as total_recv,
          COALESCE(SUM(distributed_qty), 0) as total_dist
        FROM actual_uniform_distributions
        WHERE academic_year_id = ? AND uniform_item_id = ?
      ''', [academicYearId, uId]);

      final recv = (distRes.first['total_recv'] as num? ?? 0).toInt();
      final dist = (distRes.first['total_dist'] as num? ?? 0).toInt();
      final rawClosing = opening + recv - dist;
      final closing = rawClosing > 0 ? rawClosing : 0;
      final shortage = rawClosing < 0 ? (-rawClosing) : 0;

      items.add(ActualStockSummaryItem(
        materialType: materialType,
        itemId: uId,
        name: (u['name'] as String?) ?? '',
        code: (u['code'] as String?) ?? '',
        openingStock: opening,
        receivedQuantity: recv,
        distributedQuantity: dist,
        closingStock: closing,
        shortage: shortage,
        excessStock: closing,
        stockSource: opening > 0 ? 'CARRIED_FORWARD' : 'FRESH_YEAR',
        sourceAcademicYearId: null,
      ));
    }

    return items;
  }

  /// Carries forward actual closing stock from previous year to new year.
  /// Strictly idempotent: if already carried forward for newAcademicYearId, does nothing.
  Future<void> carryForwardActualStock({
    required int previousAcademicYearId,
    required int newAcademicYearId,
  }) async {
    final db = await _dbHelper.database;

    // Check if carry forward transactions already exist for the new year
    final existingTx = await db.query(
      'actual_stock_transactions',
      where: 'academic_year_id = ? AND transaction_type = ?',
      whereArgs: [newAcademicYearId, 'OPENING_CARRY_FORWARD'],
    );
    if (existingTx.isNotEmpty) {
      return; // Already carried forward
    }

    final prevSummary = await calculateActualStockSummary(previousAcademicYearId);

    for (var item in prevSummary) {
      if (item.closingStock > 0) {
        await _stockRepo.recordStockTransaction(
          academicYearId: newAcademicYearId,
          materialType: item.materialType,
          itemId: item.itemId,
          transactionType: 'OPENING_CARRY_FORWARD',
          quantity: item.closingStock,
          balanceAfter: item.closingStock,
          stockSource: 'CARRIED_FORWARD',
          sourceAcademicYearId: previousAcademicYearId,
          notes: 'Carried forward from ${item.name} (${item.code}) closing stock of prev session',
        );
      }
    }
  }
}
