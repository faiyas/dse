import '../database/database_helper.dart';

class ActualStockTransactionModel {
  final int id;
  final int academicYearId;
  final String materialType;
  final int itemId;
  final String transactionType; // 'OPENING_CARRY_FORWARD', 'PROCUREMENT_IN', 'DISTRIBUTION_OUT', 'ADJUSTMENT'
  final int quantity;
  final int balanceAfter;
  final String stockSource; // 'CARRIED_FORWARD', 'NEW_PURCHASE', 'MANUAL'
  final int? sourceAcademicYearId;
  final String? notes;
  final String createdAt;

  ActualStockTransactionModel({
    required this.id,
    required this.academicYearId,
    required this.materialType,
    required this.itemId,
    required this.transactionType,
    required this.quantity,
    required this.balanceAfter,
    required this.stockSource,
    this.sourceAcademicYearId,
    this.notes,
    required this.createdAt,
  });

  factory ActualStockTransactionModel.fromMap(Map<String, dynamic> map) {
    return ActualStockTransactionModel(
      id: map['id'] as int,
      academicYearId: map['academic_year_id'] as int,
      materialType: map['material_type'] as String,
      itemId: map['item_id'] as int,
      transactionType: map['transaction_type'] as String,
      quantity: map['quantity'] as int? ?? 0,
      balanceAfter: map['balance_after'] as int? ?? 0,
      stockSource: (map['stock_source'] as String?) ?? 'MANUAL',
      sourceAcademicYearId: map['source_academic_year_id'] as int?,
      notes: map['notes'] as String?,
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}

class MaterialStockLedgerSummary {
  final String materialType;
  final int itemId;
  final String itemName;
  final String itemCode;
  final int openingStock;
  final int procurementReceived;
  final int distributedQuantity;
  final int closingStock;
  final String stockSource;
  final int? sourceAcademicYearId;

  MaterialStockLedgerSummary({
    required this.materialType,
    required this.itemId,
    required this.itemName,
    required this.itemCode,
    required this.openingStock,
    required this.procurementReceived,
    required this.distributedQuantity,
    required this.closingStock,
    this.stockSource = 'MANUAL',
    this.sourceAcademicYearId,
  });
}

class ActualStockRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<void> recordStockTransaction({
    required int academicYearId,
    required String materialType,
    required int itemId,
    required String transactionType,
    required int quantity,
    required int balanceAfter,
    String stockSource = 'MANUAL',
    int? sourceAcademicYearId,
    String? notes,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.insert('actual_stock_transactions', {
      'academic_year_id': academicYearId,
      'material_type': materialType,
      'item_id': itemId,
      'transaction_type': transactionType,
      'quantity': quantity,
      'balance_after': balanceAfter,
      'stock_source': stockSource,
      'source_academic_year_id': sourceAcademicYearId,
      'notes': notes,
      'created_at': now,
    });
  }

  Future<List<ActualStockTransactionModel>> getTransactionsForYear({
    required int academicYearId,
    String? materialType,
    int? itemId,
  }) async {
    final db = await _dbHelper.database;
    String sql = 'SELECT * FROM actual_stock_transactions WHERE academic_year_id = ?';
    List<dynamic> args = [academicYearId];

    if (materialType != null && materialType.isNotEmpty) {
      sql += ' AND material_type = ?';
      args.add(materialType);
    }
    if (itemId != null) {
      sql += ' AND item_id = ?';
      args.add(itemId);
    }
    sql += ' ORDER BY id DESC';

    final res = await db.rawQuery(sql, args);
    return res.map((r) => ActualStockTransactionModel.fromMap(r)).toList();
  }

  Future<int> getOpeningStockForItem({
    required int academicYearId,
    required String materialType,
    required int itemId,
  }) async {
    final db = await _dbHelper.database;
    final res = await db.query(
      'actual_stock_transactions',
      where: 'academic_year_id = ? AND material_type = ? AND item_id = ? AND transaction_type = ?',
      whereArgs: [academicYearId, materialType, itemId, 'OPENING_CARRY_FORWARD'],
      limit: 1,
    );
    if (res.isNotEmpty) {
      return (res.first['quantity'] as int? ?? 0);
    }
    return 0;
  }
}
