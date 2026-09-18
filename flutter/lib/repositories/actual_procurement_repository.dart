import '../database/database_helper.dart';

class ActualProcurementModel {
  final int id;
  final int academicYearId;
  final String materialType;
  final int itemId;
  final String itemName;
  final String itemCode;
  final int sanctionedQuantity;
  final int procuredQuantity;
  final int receivedQuantity;
  final double unitRate;
  final double totalCost;
  final String? vendorName;
  final String? invoiceNumber;
  final String? receivedDate;
  final String status;
  final String createdAt;

  ActualProcurementModel({
    required this.id,
    required this.academicYearId,
    required this.materialType,
    required this.itemId,
    required this.itemName,
    required this.itemCode,
    required this.sanctionedQuantity,
    required this.procuredQuantity,
    required this.receivedQuantity,
    required this.unitRate,
    required this.totalCost,
    this.vendorName,
    this.invoiceNumber,
    this.receivedDate,
    this.status = 'RECEIVED',
    required this.createdAt,
  });

  factory ActualProcurementModel.fromMap(Map<String, dynamic> map) {
    return ActualProcurementModel(
      id: map['id'] as int,
      academicYearId: map['academic_year_id'] as int,
      materialType: map['material_type'] as String,
      itemId: map['item_id'] as int,
      itemName: (map['item_name'] as String?) ?? 'Unknown',
      itemCode: (map['item_code'] as String?) ?? '',
      sanctionedQuantity: map['sanctioned_quantity'] as int? ?? 0,
      procuredQuantity: map['procured_quantity'] as int? ?? 0,
      receivedQuantity: map['received_quantity'] as int? ?? 0,
      unitRate: (map['unit_rate'] as num? ?? 0.0).toDouble(),
      totalCost: (map['total_cost'] as num? ?? 0.0).toDouble(),
      vendorName: map['vendor_name'] as String?,
      invoiceNumber: map['invoice_number'] as String?,
      receivedDate: map['received_date'] as String?,
      status: (map['status'] as String?) ?? 'RECEIVED',
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}

class ActualProcurementRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ActualProcurementModel>> getProcurementsForYear({
    required int academicYearId,
    String? materialType,
  }) async {
    final db = await _dbHelper.database;
    String sql = 'SELECT * FROM actual_procurements WHERE academic_year_id = ?';
    List<dynamic> args = [academicYearId];

    if (materialType != null && materialType.isNotEmpty) {
      sql += ' AND material_type = ?';
      args.add(materialType);
    }
    sql += ' ORDER BY id DESC';

    final res = await db.rawQuery(sql, args);
    return res.map((r) => ActualProcurementModel.fromMap(r)).toList();
  }

  Future<int> addProcurement({
    required int academicYearId,
    required String materialType,
    required int itemId,
    required String itemName,
    required String itemCode,
    required int sanctionedQuantity,
    required int procuredQuantity,
    required int receivedQuantity,
    required double unitRate,
    double? totalCost,
    String? vendorName,
    String? invoiceNumber,
    String? receivedDate,
    String status = 'RECEIVED',
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final cost = totalCost ?? (procuredQuantity * unitRate);

    return await db.insert('actual_procurements', {
      'academic_year_id': academicYearId,
      'material_type': materialType,
      'item_id': itemId,
      'item_name': itemName,
      'item_code': itemCode,
      'sanctioned_quantity': sanctionedQuantity,
      'procured_quantity': procuredQuantity,
      'received_quantity': receivedQuantity,
      'unit_rate': unitRate,
      'total_cost': cost,
      'vendor_name': vendorName,
      'invoice_number': invoiceNumber,
      'received_date': receivedDate ?? now.substring(0, 10),
      'status': status,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<double> getTotalProcurementSpend(int academicYearId) async {
    final db = await _dbHelper.database;
    final res = await db.rawQuery('''
      SELECT SUM(total_cost) as total
      FROM actual_procurements
      WHERE academic_year_id = ?
    ''', [academicYearId]);
    return (res.first['total'] as num? ?? 0.0).toDouble();
  }

  Future<int> bulkDeleteProcurements(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'actual_procurements',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}
