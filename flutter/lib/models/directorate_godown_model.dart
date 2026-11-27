class DirectorateGodownStock {
  final int? id;
  final int academicYearId;
  final String schemeType;
  final int itemId;
  final String itemCode;
  final String itemName;
  final String? className;
  final String? subject;
  final String regionName;
  final String? zoneName;
  final double previousGodownStock;
  final double reportBufferQty;
  final double manualAdditionQty;
  final double totalAvailableQty;
  final double issuedQty;
  final double currentBalanceQty;
  final String? notes;
  final String createdAt;
  final String updatedAt;

  // Backward compatibility alias:
  double get sanctionedBufferQty => reportBufferQty;
  bool get isBufferManualOverride => manualAdditionQty > 0;

  DirectorateGodownStock({
    this.id,
    required this.academicYearId,
    required this.schemeType,
    required this.itemId,
    required this.itemCode,
    required this.itemName,
    this.className,
    this.subject,
    this.regionName = 'Puducherry',
    this.zoneName,
    this.previousGodownStock = 0.0,
    this.reportBufferQty = 0.0,
    this.manualAdditionQty = 0.0,
    this.totalAvailableQty = 0.0,
    this.issuedQty = 0.0,
    this.currentBalanceQty = 0.0,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DirectorateGodownStock.fromMap(Map<String, dynamic> map) {
    final prev = (map['previous_godown_stock'] as num? ?? 0.0).toDouble();
    final repBuf = (map['report_buffer_qty'] as num? ?? map['sanctioned_buffer_qty'] as num? ?? 0.0).toDouble();
    final manAdd = (map['manual_addition_qty'] as num? ?? 0.0).toDouble();
    final issued = (map['issued_qty'] as num? ?? 0.0).toDouble();

    final totalAvail = (map['total_available_qty'] as num?)?.toDouble() ?? (prev + repBuf + manAdd);
    final curBal = (map['current_balance_qty'] as num?)?.toDouble() ?? ((totalAvail - issued) > 0 ? (totalAvail - issued) : 0.0);

    return DirectorateGodownStock(
      id: map['id'] as int?,
      academicYearId: map['academic_year_id'] as int,
      schemeType: map['scheme_type'] as String,
      itemId: map['item_id'] as int,
      itemCode: map['item_code'] as String,
      itemName: map['item_name'] as String,
      className: map['class_name'] as String?,
      subject: map['subject'] as String?,
      regionName: map['region_name'] as String? ?? 'Puducherry',
      zoneName: map['zone_name'] as String?,
      previousGodownStock: prev,
      reportBufferQty: repBuf,
      manualAdditionQty: manAdd,
      totalAvailableQty: totalAvail,
      issuedQty: issued,
      currentBalanceQty: curBal,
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
      'class_name': className,
      'subject': subject,
      'region_name': regionName,
      'zone_name': zoneName,
      'previous_godown_stock': previousGodownStock,
      'report_buffer_qty': reportBufferQty,
      'manual_addition_qty': manualAdditionQty,
      'sanctioned_buffer_qty': reportBufferQty, // Keep synchronized
      'is_buffer_manual_override': manualAdditionQty > 0 ? 1 : 0,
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
    String? className,
    String? subject,
    String? regionName,
    String? zoneName,
    double? previousGodownStock,
    double? reportBufferQty,
    double? manualAdditionQty,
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
      className: className ?? this.className,
      subject: subject ?? this.subject,
      regionName: regionName ?? this.regionName,
      zoneName: zoneName ?? this.zoneName,
      previousGodownStock: previousGodownStock ?? this.previousGodownStock,
      reportBufferQty: reportBufferQty ?? this.reportBufferQty,
      manualAdditionQty: manualAdditionQty ?? this.manualAdditionQty,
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
  final double totalReportBuffer;
  final double totalManualAddition;
  final double totalAvailable;
  final double totalIssued;
  final double currentBalance;
  final int totalItemCount;

  // Backward compatibility alias
  double get totalSanctionedBuffer => totalReportBuffer;

  DirectorateGodownSummary({
    required this.totalPreviousStock,
    required this.totalReportBuffer,
    this.totalManualAddition = 0.0,
    required this.totalAvailable,
    required this.totalIssued,
    required this.currentBalance,
    required this.totalItemCount,
  });
}
