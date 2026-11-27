class DirectorateGodownStock {
  final int? id;
  final int academicYearId;
  final String schemeType;
  final int itemId;
  final String itemCode;
  final String itemName;
  final String regionName;
  final double previousGodownStock;
  final double sanctionedBufferQty;
  final bool isBufferManualOverride;
  final double totalAvailableQty;
  final double issuedQty;
  final double currentBalanceQty;
  final String? notes;
  final String createdAt;
  final String updatedAt;

  DirectorateGodownStock({
    this.id,
    required this.academicYearId,
    required this.schemeType,
    required this.itemId,
    required this.itemCode,
    required this.itemName,
    this.regionName = 'Puducherry',
    this.previousGodownStock = 0.0,
    this.sanctionedBufferQty = 0.0,
    this.isBufferManualOverride = false,
    this.totalAvailableQty = 0.0,
    this.issuedQty = 0.0,
    this.currentBalanceQty = 0.0,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DirectorateGodownStock.fromMap(Map<String, dynamic> map) {
    return DirectorateGodownStock(
      id: map['id'] as int?,
      academicYearId: map['academic_year_id'] as int,
      schemeType: map['scheme_type'] as String,
      itemId: map['item_id'] as int,
      itemCode: map['item_code'] as String,
      itemName: map['item_name'] as String,
      regionName: map['region_name'] as String? ?? 'Puducherry',
      previousGodownStock: (map['previous_godown_stock'] as num? ?? 0.0).toDouble(),
      sanctionedBufferQty: (map['sanctioned_buffer_qty'] as num? ?? 0.0).toDouble(),
      isBufferManualOverride: (map['is_buffer_manual_override'] as int? ?? 0) == 1,
      totalAvailableQty: (map['total_available_qty'] as num? ?? 0.0).toDouble(),
      issuedQty: (map['issued_qty'] as num? ?? 0.0).toDouble(),
      currentBalanceQty: (map['current_balance_qty'] as num? ?? 0.0).toDouble(),
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String? ?? DateTime.now().toIso8601String(),
      updatedAt: map['updated_at'] as String? ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'academic_year_id': academicYearId,
      'scheme_type': schemeType,
      'item_id': itemId,
      'item_code': itemCode,
      'item_name': itemName,
      'region_name': regionName,
      'previous_godown_stock': previousGodownStock,
      'sanctioned_buffer_qty': sanctionedBufferQty,
      'is_buffer_manual_override': isBufferManualOverride ? 1 : 0,
      'total_available_qty': totalAvailableQty,
      'issued_qty': issuedQty,
      'current_balance_qty': currentBalanceQty,
      'notes': notes,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  DirectorateGodownStock copyWith({
    int? id,
    int? academicYearId,
    String? schemeType,
    int? itemId,
    String? itemCode,
    String? itemName,
    String? regionName,
    double? previousGodownStock,
    double? sanctionedBufferQty,
    bool? isBufferManualOverride,
    double? totalAvailableQty,
    double? issuedQty,
    double? currentBalanceQty,
    String? notes,
    String? createdAt,
    String? updatedAt,
  }) {
    return DirectorateGodownStock(
      id: id ?? this.id,
      academicYearId: academicYearId ?? this.academicYearId,
      schemeType: schemeType ?? this.schemeType,
      itemId: itemId ?? this.itemId,
      itemCode: itemCode ?? this.itemCode,
      itemName: itemName ?? this.itemName,
      regionName: regionName ?? this.regionName,
      previousGodownStock: previousGodownStock ?? this.previousGodownStock,
      sanctionedBufferQty: sanctionedBufferQty ?? this.sanctionedBufferQty,
      isBufferManualOverride: isBufferManualOverride ?? this.isBufferManualOverride,
      totalAvailableQty: totalAvailableQty ?? this.totalAvailableQty,
      issuedQty: issuedQty ?? this.issuedQty,
      currentBalanceQty: currentBalanceQty ?? this.currentBalanceQty,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class DirectorateGodownTransaction {
  final int? id;
  final int godownStockId;
  final int academicYearId;
  final String schemeType;
  final int itemId;
  final String transactionType; // 'ISSUE', 'RETURN_TO_GODOWN', 'CORRECTION'
  final double quantity;
  final String recipientType; // 'School', 'Individual / Person', 'Zonal Office', 'Other'
  final String recipientName;
  final int? schoolId;
  final String issueDate;
  final String? notes;
  final String createdAt;

  DirectorateGodownTransaction({
    this.id,
    required this.godownStockId,
    required this.academicYearId,
    required this.schemeType,
    required this.itemId,
    this.transactionType = 'ISSUE',
    required this.quantity,
    required this.recipientType,
    required this.recipientName,
    this.schoolId,
    required this.issueDate,
    this.notes,
    required this.createdAt,
  });

  factory DirectorateGodownTransaction.fromMap(Map<String, dynamic> map) {
    return DirectorateGodownTransaction(
      id: map['id'] as int?,
      godownStockId: map['godown_stock_id'] as int,
      academicYearId: map['academic_year_id'] as int,
      schemeType: map['scheme_type'] as String,
      itemId: map['item_id'] as int,
      transactionType: map['transaction_type'] as String? ?? 'ISSUE',
      quantity: (map['quantity'] as num? ?? 0.0).toDouble(),
      recipientType: map['recipient_type'] as String? ?? 'School',
      recipientName: map['recipient_name'] as String? ?? '',
      schoolId: map['school_id'] as int?,
      issueDate: map['issue_date'] as String? ?? '',
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String? ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'godown_stock_id': godownStockId,
      'academic_year_id': academicYearId,
      'scheme_type': schemeType,
      'item_id': itemId,
      'transaction_type': transactionType,
      'quantity': quantity,
      'recipient_type': recipientType,
      'recipient_name': recipientName,
      'school_id': schoolId,
      'issue_date': issueDate,
      'notes': notes,
      'created_at': createdAt,
    };
  }
}

class DirectorateGodownSummary {
  final double totalPreviousStock;
  final double totalSanctionedBuffer;
  final double totalAvailable;
  final double totalIssued;
  final double currentBalance;
  final int totalItemCount;

  DirectorateGodownSummary({
    required this.totalPreviousStock,
    required this.totalSanctionedBuffer,
    required this.totalAvailable,
    required this.totalIssued,
    required this.currentBalance,
    required this.totalItemCount,
  });
}
