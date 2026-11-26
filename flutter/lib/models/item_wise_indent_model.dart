import 'package:flutter/material.dart';

enum ItemWiseCategory {
  exerciseNotebooks,
  cursiveNotebooks,
  samacheer,
  ncert,
  vocationalTextbooks,
  uniforms,
}

extension ItemWiseCategoryExtension on ItemWiseCategory {
  String get title {
    switch (this) {
      case ItemWiseCategory.exerciseNotebooks:
        return 'Exercise Notebooks';
      case ItemWiseCategory.cursiveNotebooks:
        return 'Cursive Writing';
      case ItemWiseCategory.samacheer:
        return 'Samacheer Textbooks';
      case ItemWiseCategory.ncert:
        return 'NCERT Textbooks';
      case ItemWiseCategory.vocationalTextbooks:
        return 'Vocational Textbooks';
      case ItemWiseCategory.uniforms:
        return 'Uniforms & Accessories';
    }
  }

  String get shortCode {
    switch (this) {
      case ItemWiseCategory.exerciseNotebooks:
        return 'Exercise';
      case ItemWiseCategory.cursiveNotebooks:
        return 'Cursive';
      case ItemWiseCategory.samacheer:
        return 'Samacheer';
      case ItemWiseCategory.ncert:
        return 'NCERT';
      case ItemWiseCategory.vocationalTextbooks:
        return 'Vocational';
      case ItemWiseCategory.uniforms:
        return 'Uniforms';
    }
  }

  String get unitLabel {
    switch (this) {
      case ItemWiseCategory.exerciseNotebooks:
      case ItemWiseCategory.cursiveNotebooks:
      case ItemWiseCategory.samacheer:
      case ItemWiseCategory.ncert:
      case ItemWiseCategory.vocationalTextbooks:
        return 'Copies';
      case ItemWiseCategory.uniforms:
        return 'Units / Mtrs';
    }
  }

  IconData get icon {
    switch (this) {
      case ItemWiseCategory.exerciseNotebooks:
        return Icons.menu_book;
      case ItemWiseCategory.cursiveNotebooks:
        return Icons.edit_note;
      case ItemWiseCategory.samacheer:
        return Icons.auto_stories;
      case ItemWiseCategory.ncert:
        return Icons.book;
      case ItemWiseCategory.vocationalTextbooks:
        return Icons.work_outline;
      case ItemWiseCategory.uniforms:
        return Icons.checkroom;
    }
  }
}

class ItemWiseColumnItem {
  final String key;
  final String code;
  final String title;
  final String specification;
  final String standard;
  final String unit;
  final double rate;
  final int displayOrder;

  const ItemWiseColumnItem({
    required this.key,
    required this.code,
    required this.title,
    required this.specification,
    required this.standard,
    required this.unit,
    required this.rate,
    required this.displayOrder,
  });

  String get fullDisplayName => standard.isNotEmpty ? '$title ($standard)' : title;
}

class ItemWiseMatrixRow {
  final String categoryKey;
  final String? categoryTitle;
  final String metricType;
  final String rowLabel;
  final bool isCategoryHeader;
  final bool isSubtotal;
  final bool isGrandTotal;
  final Map<String, num> values;
  final num totalValue;

  const ItemWiseMatrixRow({
    required this.categoryKey,
    this.categoryTitle,
    required this.metricType,
    required this.rowLabel,
    this.isCategoryHeader = false,
    this.isSubtotal = false,
    this.isGrandTotal = false,
    required this.values,
    required this.totalValue,
  });
}

class ItemWiseLedgerRow {
  final int sNo;
  final String itemCode;
  final String itemName;
  final String standard;
  final String specification;
  final String unit;
  final double rate;
  final int oebcBoys;
  final int oebcGirls;
  final int oebcTotal;
  final int scBoys;
  final int scGirls;
  final int scTotal;
  final int govtBeneficiaries;
  final int aidedBeneficiaries;
  final int totalBeneficiaries;
  final double netDemand;
  final double netCost;
  final double bufferQty;
  final double grossDemand;
  final double grossCost;
  final double stockAvailable;
  final double netProcurement;

  const ItemWiseLedgerRow({
    required this.sNo,
    required this.itemCode,
    required this.itemName,
    required this.standard,
    required this.specification,
    required this.unit,
    required this.rate,
    required this.oebcBoys,
    required this.oebcGirls,
    required this.oebcTotal,
    required this.scBoys,
    required this.scGirls,
    required this.scTotal,
    required this.govtBeneficiaries,
    required this.aidedBeneficiaries,
    required this.totalBeneficiaries,
    required this.netDemand,
    required this.netCost,
    required this.bufferQty,
    required this.grossDemand,
    required this.grossCost,
    required this.stockAvailable,
    required this.netProcurement,
  });
}

class ItemWiseIndentReportData {
  final ItemWiseCategory category;
  final String academicYearName;
  final String regionFilter;
  final String schoolTypeFilter;
  final double bufferPct;
  final List<ItemWiseColumnItem> columns;
  final List<ItemWiseMatrixRow> matrixRows;
  final List<ItemWiseLedgerRow> ledgerRows;
  final int totalItems;
  final int totalBeneficiaries;
  final double totalNetDemand;
  final double totalGrossDemand;
  final double totalGrossCost;

  const ItemWiseIndentReportData({
    required this.category,
    required this.academicYearName,
    required this.regionFilter,
    required this.schoolTypeFilter,
    required this.bufferPct,
    required this.columns,
    required this.matrixRows,
    required this.ledgerRows,
    required this.totalItems,
    required this.totalBeneficiaries,
    required this.totalNetDemand,
    required this.totalGrossDemand,
    required this.totalGrossCost,
  });
}

