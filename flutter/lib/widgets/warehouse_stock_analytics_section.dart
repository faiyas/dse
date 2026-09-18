import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../utils/dashboard_formatters.dart';
import '../providers/data_mode_provider.dart';
import '../providers/navigation_provider.dart';
import '../repositories/warehouse_stock_repository.dart';
import '../services/statistics_print_service.dart';
import 'horizontal_table_nav_wrapper.dart';
import 'print_share_statistics_button.dart';

class WarehouseStockAnalyticsSection extends StatefulWidget {
  final String schemeType; // 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'
  final int academicYearId;
  final String academicYearName;
  final AppTab targetStockTab;
  final bool? isActual;

  const WarehouseStockAnalyticsSection({
    super.key,
    required this.schemeType,
    required this.academicYearId,
    required this.academicYearName,
    required this.targetStockTab,
    this.isActual,
  });

  @override
  State<WarehouseStockAnalyticsSection> createState() => _WarehouseStockAnalyticsSectionState();
}

class _WarehouseStockAnalyticsSectionState extends State<WarehouseStockAnalyticsSection> {
  final WarehouseStockRepository _repo = WarehouseStockRepository();
  List<WarehouseStockItemModel> _items = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedClass = 'All Classes';

  final List<String> _classOptions = const [
    'All Classes',
    'Pre-Primary (LKG & UKG)',
    'Primary (I to V)',
    'Middle (VI to VIII)',
    'Elementary (I to VIII)',
    'Secondary (IX & X)',
    'Higher Sec (XI & XII)',
    'Class 1',
    'Class 2',
    'Class 3',
    'Class 4',
    'Class 5',
    'Class 6',
    'Class 7',
    'Class 8',
    'Class 9',
    'Class 10',
    'Class 11',
    'Class 11 (Acc)',
    'Class 12',
    'Class 12 (Acc)',
  ];

  @override
  void initState() {
    super.initState();
    _loadStockData();
  }

  @override
  void didUpdateWidget(covariant WarehouseStockAnalyticsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.academicYearId != widget.academicYearId ||
        oldWidget.schemeType != widget.schemeType ||
        oldWidget.isActual != widget.isActual) {
      _loadStockData();
    }
  }

  Future<void> _loadStockData() async {
    setState(() => _isLoading = true);
    final isAct = widget.isActual ??
        (Provider.of<DataModeProvider>(context, listen: false).isActual);
    try {
      final data = await _repo.getWarehouseStockSummary(
        academicYearId: widget.academicYearId,
        schemeType: widget.schemeType,
        isActual: isAct,
      );
      if (mounted) {
        setState(() {
          _items = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSchoolRequirementBreakdown(WarehouseStockItemModel item) {
    final isAct = widget.isActual ??
        (Provider.of<DataModeProvider>(context, listen: false).isActual);
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return FutureBuilder<List<SchoolStockRequirementModel>>(
            future: _repo.getItemSchoolBreakdown(
              academicYearId: widget.academicYearId,
              schemeType: widget.schemeType,
              itemId: item.itemId,
              isActual: isAct,
            ),
            builder: (context, snapshot) {
              final list = snapshot.data ?? [];
              final isLoading = snapshot.connectionState == ConnectionState.waiting;

              return _SchoolRequirementDialog(
                title: 'School Demand Breakdown: ${item.itemName} (${item.itemCode})',
                unit: item.specification,
                isUniform: widget.schemeType == 'UNIFORM',
                totalNeeded: item.neededStock,
                totalNeededMeters: item.neededMeters,
                totalDistributed: item.distributedStock.round(),
                totalAvailable: item.totalAvailableStock.round(),
                isLoading: isLoading,
                schools: list,
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(),
      );
    }

    final isUniform = widget.schemeType == 'UNIFORM';
    final unitSuffix = isUniform ? 'Mtrs' : (widget.schemeType == 'NOTEBOOK' ? 'Notebooks' : 'Books');

    // Aggregate metrics
    int totalNeededSets = 0;
    double totalNeededQty = 0.0;
    double totalOpening = 0.0;
    double totalReceived = 0.0;
    double totalAvailable = 0.0;
    double totalDistributed = 0.0;
    double totalClosing = 0.0;

    for (var i in _items) {
      totalNeededSets += i.neededStock;
      totalNeededQty += isUniform ? i.neededMeters : i.neededStock.toDouble();
      totalOpening += i.openingStock;
      totalReceived += i.receivedStock;
      totalAvailable += i.totalAvailableStock;
      totalDistributed += i.distributedStock;
      totalClosing += i.closingBalance;
    }

    final double netDeficit = totalNeededQty > totalAvailable ? (totalNeededQty - totalAvailable) : 0.0;

    final filteredItems = _items.where((i) {
      if (_selectedClass != 'All Classes') {
        final cfLower = _selectedClass.toLowerCase();
        final cat = i.itemCategoryOrClass.toLowerCase();
        final name = i.itemName.toLowerCase();
        bool match = false;
        if (cfLower.contains('pre-primary') || cfLower.contains('lkg') && cfLower.contains('ukg')) {
          match = cat.contains('lkg') || cat.contains('ukg') || name.contains('lkg') || name.contains('ukg');
        } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
          match = cat.contains('primary') || cat.contains('i to v') || cat.contains('class 1') || cat.contains('class 2') || cat.contains('class 3') || cat.contains('class 4') || cat.contains('class 5');
        } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
          match = cat.contains('middle') || cat.contains('vi to viii') || cat.contains('class 6') || cat.contains('class 7') || cat.contains('class 8');
        } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
          match = cat.contains('elementary') || cat.contains('i to viii') || cat.contains('primary') || cat.contains('middle');
        } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
          match = cat.contains('secondary') || cat.contains('ix & x') || cat.contains('class 9') || cat.contains('class 10');
        } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
          match = cat.contains('higher sec') || cat.contains('xi') || cat.contains('xii') || cat.contains('class 11') || cat.contains('class 12');
        } else {
          match = cat.contains(cfLower) || name.contains(cfLower);
        }
        if (!match) return false;
      }
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return i.itemCode.toLowerCase().contains(q) ||
          i.itemName.toLowerCase().contains(q) ||
          i.itemCategoryOrClass.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.indigo.shade100),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryNavy.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.warehouse, color: AppTheme.primaryNavy, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Central Warehouse Stock vs School Demand Analytics (${widget.schemeType})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Session: ${widget.academicYearName} • Real-time Warehouse Inventory & Shortage Tracking',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              PrintShareStatisticsButton(
                onGetPayload: () {
                  final isAct = widget.isActual ??
                      (Provider.of<DataModeProvider>(context, listen: false).isActual);
                  return StatisticsPrintPayload(
                    title: 'Central Warehouse Stock vs School Demand Analytics (${widget.schemeType})',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: widget.academicYearName,
                    modeName: isAct ? 'Actual Sanction' : 'Expected Estimation',
                    kpis: [
                      StatisticMetricItem(
                        label: 'Needed Demand (Schools)',
                        value: isUniform ? '${totalNeededQty.toStringAsFixed(1)} Mtrs' : '${totalNeededQty.toInt()} $unitSuffix',
                        subtitle: isUniform ? '$totalNeededSets sets' : 'All schools',
                      ),
                      StatisticMetricItem(
                        label: 'Total Warehouse Stock',
                        value: isUniform ? '${totalAvailable.toStringAsFixed(1)} Mtrs' : '${totalAvailable.toInt()} $unitSuffix',
                        subtitle: 'Opening + Inward',
                      ),
                      StatisticMetricItem(
                        label: 'Dispatched to Schools',
                        value: isUniform ? '${totalDistributed.toStringAsFixed(1)} Mtrs' : '${totalDistributed.toInt()} $unitSuffix',
                        subtitle: 'Delivered',
                      ),
                      StatisticMetricItem(
                        label: 'Warehouse Balance',
                        value: isUniform ? '${totalClosing.toStringAsFixed(1)} Mtrs' : '${totalClosing.toInt()} $unitSuffix',
                        subtitle: netDeficit > 0 ? 'Deficit: -${netDeficit.toStringAsFixed(1)}' : 'Sufficient',
                      ),
                    ],
                    tableHeaders: [
                      'Item Code',
                      'Category',
                      'Item Title & Specification',
                      isUniform ? 'Needed (Mtrs)' : 'Needed Demand',
                      'Opening Stock',
                      'Inward Received',
                      'Total Available',
                      'Dispatched',
                      'Closing Balance',
                      'Status',
                    ],
                    tableRows: _items.map<List<String>>((i) {
                      return [
                        i.itemCode,
                        i.itemCategoryOrClass,
                        i.itemName,
                        isUniform ? i.neededMeters.toStringAsFixed(1) : i.neededStock.toString(),
                        i.openingStock.toStringAsFixed(1),
                        i.receivedStock.toStringAsFixed(1),
                        i.totalAvailableStock.toStringAsFixed(1),
                        i.distributedStock.toStringAsFixed(1),
                        i.closingBalance.toStringAsFixed(1),
                        i.deficit > 0 ? 'SHORTAGE (-${i.deficit.toStringAsFixed(1)})' : 'SUFFICIENT',
                      ];
                    }).toList(),
                    grandTotalRow: [
                      'GRAND TOTAL',
                      '—',
                      'All Items Consolidated',
                      isUniform ? totalNeededQty.toStringAsFixed(1) : totalNeededQty.toInt().toString(),
                      totalOpening.toStringAsFixed(1),
                      totalReceived.toStringAsFixed(1),
                      totalAvailable.toStringAsFixed(1),
                      totalDistributed.toStringAsFixed(1),
                      totalClosing.toStringAsFixed(1),
                      netDeficit > 0 ? 'DEFICIT (-${netDeficit.toStringAsFixed(1)})' : 'SUFFICIENT',
                    ],
                  );
                },
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () {
                  Provider.of<NavigationProvider>(context, listen: false).setTab(widget.targetStockTab);
                },
                icon: const Icon(Icons.edit_note, size: 18),
                label: const Text('Manage Central Stock'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4 Key Stat Cards
        Row(
          children: [
            _buildStatCard(
              title: 'Needed Demand (Schools)',
              value: isUniform ? '${totalNeededQty.toStringAsFixed(1)} Mtrs' : '${totalNeededQty.toInt()} $unitSuffix',
              subtitle: isUniform ? '$totalNeededSets sets required' : 'Across all schools & zones',
              icon: Icons.assignment_outlined,
              color: Colors.amber.shade900,
              bgColor: Colors.amber.shade50,
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              title: 'Total Warehouse Stock',
              value: isUniform ? '${totalAvailable.toStringAsFixed(1)} Mtrs' : '${totalAvailable.toInt()} $unitSuffix',
              subtitle: isUniform
                  ? 'Old: ${totalOpening.toStringAsFixed(1)} | Inward: +${totalReceived.toStringAsFixed(1)}'
                  : 'Old: ${totalOpening.toInt()} | Inward: +${totalReceived.toInt()}',
              icon: Icons.move_to_inbox,
              color: Colors.blue.shade700,
              bgColor: Colors.blue.shade50,
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              title: 'Dispatched to Schools',
              value: isUniform ? '${totalDistributed.toStringAsFixed(1)} Mtrs' : '${totalDistributed.toInt()} $unitSuffix',
              subtitle: 'Delivered to school points',
              icon: Icons.local_shipping_outlined,
              color: AppTheme.successGreen,
              bgColor: Colors.green.shade50,
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              title: 'Warehouse Balance Remaining',
              value: isUniform ? '${totalClosing.toStringAsFixed(1)} Mtrs' : '${totalClosing.toInt()} $unitSuffix',
              subtitle: netDeficit > 0
                  ? (isUniform ? 'Shortage vs Demand: -${netDeficit.toStringAsFixed(1)} Mtrs' : 'Shortage vs Demand: -${netDeficit.toInt()} $unitSuffix')
                  : 'Sufficient Warehouse Stock',
              icon: Icons.warehouse,
              color: netDeficit > 0 ? Colors.red.shade700 : Colors.teal.shade800,
              bgColor: netDeficit > 0 ? Colors.red.shade50 : Colors.teal.shade50,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Itemized Comparison Matrix Card
        Card(
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.table_chart_outlined, color: AppTheme.primaryNavy, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Item-wise Warehouse Stock vs School Demand Breakdown',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Class: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87)),
                          DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _classOptions.contains(_selectedClass) ? _selectedClass : _classOptions.first,
                              style: const TextStyle(color: Colors.black87, fontSize: 11),
                              items: _classOptions.map((it) => DropdownMenuItem(value: it, child: Text(it))).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _selectedClass = val);
                                }
                              },
                              isDense: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 220,
                      height: 38,
                      child: TextField(
                        onChanged: (val) => setState(() => _searchQuery = val),
                        decoration: InputDecoration(
                          hintText: 'Search items...',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          fillColor: Colors.grey.shade50,
                          filled: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                HorizontalTableNavWrapper(
                  title: 'Item-wise Stock Breakdown',
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(AppTheme.primaryNavy.withValues(alpha: 0.06)),
                    horizontalMargin: 16,
                    columnSpacing: 22,
                    columns: [
                      const DataColumn(label: Text('Item Code', style: TextStyle(fontWeight: FontWeight.bold))),
                      const DataColumn(label: Text('Category', style: TextStyle(fontWeight: FontWeight.bold))),
                      const DataColumn(label: Text('Item Title & Specification', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                        label: Text(
                          isUniform ? 'Needed Demand\n(Units / Mtrs)' : 'Needed Demand',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        numeric: true,
                      ),
                      const DataColumn(label: Text('Opening Stock', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                      const DataColumn(label: Text('Inward Received', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                      const DataColumn(label: Text('Total Available', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                      const DataColumn(label: Text('Dispatched', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                      const DataColumn(label: Text('Closing Balance', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                      const DataColumn(label: Text('Stock Status', style: TextStyle(fontWeight: FontWeight.bold))),
                      const DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: filteredItems.map((item) {
                      final isS = item.isShoe;
                      final isB = item.isBag;
                      final isG = item.isGarment;

                      final isUniform = widget.schemeType == 'UNIFORM';
                      final isNotebook = widget.schemeType == 'NOTEBOOK';

                      String formatVal(double val) {
                        if (isS) return '${DashboardFormatters.formatNumber(val.round())} Pairs';
                        if (isB) return '${DashboardFormatters.formatNumber(val.round())} Pieces';
                        if (isG && isUniform) return DashboardFormatters.formatQuantityWithUnit(val, 'Mtrs');
                        return DashboardFormatters.formatNumber(val.round());
                      }

                      Widget demandWidget;
                      if (isUniform) {
                        if (isS) {
                          demandWidget = Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('${DashboardFormatters.formatNumber(item.neededStock)} Pairs', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber.shade900)),
                              Text('1 pair/student', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.amber.shade800)),
                            ],
                          );
                        } else if (isB) {
                          demandWidget = Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('${DashboardFormatters.formatNumber(item.neededStock)} Pieces', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber.shade900)),
                              Text('1 bag/student', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.amber.shade800)),
                            ],
                          );
                        } else {
                          demandWidget = Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(DashboardFormatters.formatQuantityWithUnit(item.neededMeters, 'Mtrs'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber.shade900)),
                              Text('${DashboardFormatters.formatNumber(item.neededStock)} sets (2x)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.amber.shade800)),
                            ],
                          );
                        }
                      } else {
                        demandWidget = Text(DashboardFormatters.formatNumber(item.neededStock), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber.shade900));
                      }

                      return DataRow(
                        cells: [
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.indigo.shade50,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Colors.indigo.shade200),
                              ),
                              child: Text(
                                item.itemCode,
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.indigo.shade900),
                              ),
                            ),
                          ),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isUniform
                                    ? (isS
                                        ? Colors.brown.shade50
                                        : isB
                                            ? Colors.teal.shade50
                                            : Colors.blue.shade50)
                                    : (isNotebook
                                        ? Colors.purple.shade50
                                        : Colors.indigo.shade50),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isUniform
                                      ? (isS
                                          ? Colors.brown.shade300
                                          : isB
                                              ? Colors.teal.shade300
                                              : Colors.blue.shade300)
                                      : (isNotebook
                                          ? Colors.purple.shade300
                                          : Colors.indigo.shade300),
                                ),
                              ),
                              child: Text(
                                isUniform
                                    ? (isS
                                        ? '👞 Shoe'
                                        : isB
                                            ? '🎒 Bag'
                                            : '👔 Garment')
                                    : (isNotebook
                                        ? '📓 Notebook'
                                        : '📖 Textbook'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isUniform
                                      ? (isS
                                          ? Colors.brown.shade900
                                          : isB
                                              ? Colors.teal.shade900
                                              : Colors.blue.shade900)
                                      : (isNotebook
                                          ? Colors.purple.shade900
                                          : Colors.indigo.shade900),
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(item.itemName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                Text(
                                  '${item.itemCategoryOrClass} • ${item.specification}',
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                          DataCell(demandWidget),
                          DataCell(
                            Text(
                              formatVal(item.openingStock),
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.blueGrey),
                            ),
                          ),
                          DataCell(
                            Text(
                              '+${formatVal(item.receivedStock)}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blue),
                            ),
                          ),
                          DataCell(
                            Text(
                              formatVal(item.totalAvailableStock),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                            ),
                          ),
                          DataCell(
                            Text(
                              formatVal(item.distributedStock),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.successGreen),
                            ),
                          ),
                          DataCell(
                            Text(
                              formatVal(item.closingBalance),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: item.hasShortage ? Colors.red.shade800 : Colors.teal.shade800,
                              ),
                            ),
                          ),
                          DataCell(
                            item.isOutOfStock
                                ? Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.red.shade200)),
                                    child: const Text('NO STOCK', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red)),
                                  )
                                : (item.hasShortage
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.amber.shade300)),
                                        child: Text(
                                          'SHORTAGE (-${formatVal(item.deficit)})',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                        ),
                                      )
                                    : Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.green.shade300)),
                                        child: const Text('IN STOCK', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)),
                                      )),
                          ),
                          DataCell(
                            IconButton(
                              icon: const Icon(Icons.apartment_outlined, color: Colors.amber, size: 18),
                              tooltip: 'View School Requirements Breakdown',
                              onPressed: () => _showSchoolRequirementBreakdown(item),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: Colors.grey.shade600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SchoolRequirementDialog extends StatefulWidget {
  final String title;
  final String unit;
  final bool isUniform;
  final int totalNeeded;
  final double totalNeededMeters;
  final int totalDistributed;
  final int totalAvailable;
  final bool isLoading;
  final List<SchoolStockRequirementModel> schools;

  const _SchoolRequirementDialog({
    required this.title,
    required this.unit,
    required this.isUniform,
    required this.totalNeeded,
    this.totalNeededMeters = 0.0,
    required this.totalDistributed,
    required this.totalAvailable,
    required this.isLoading,
    required this.schools,
  });

  @override
  State<_SchoolRequirementDialog> createState() => _SchoolRequirementDialogState();
}

class _SchoolRequirementDialogState extends State<_SchoolRequirementDialog> {
  String _searchQuery = '';
  String _selectedZone = 'ALL';

  @override
  Widget build(BuildContext context) {
    final zones = {'ALL', ...widget.schools.map((s) => s.taluk).where((t) => t.isNotEmpty)};

    final filtered = widget.schools.where((s) {
      final matchesSearch = _searchQuery.isEmpty ||
          s.schoolName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.schoolCode.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesZone = _selectedZone == 'ALL' || s.taluk == _selectedZone;
      return matchesSearch && matchesZone;
    }).toList();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Row(
        children: [
          const Icon(Icons.apartment_outlined, color: Colors.indigo),
          const SizedBox(width: 8),
          Expanded(child: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.grey, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: SizedBox(
        width: 880,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.indigo.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Builder(
                builder: (context) {
                  final dynamicTotalNeeded = widget.schools.isNotEmpty
                      ? widget.schools.fold<int>(0, (sum, s) => sum + s.neededQty)
                      : widget.totalNeeded;
                  final dynamicTotalMeters = widget.schools.isNotEmpty && widget.isUniform
                      ? widget.schools.fold<double>(0.0, (sum, s) => sum + s.neededMeters)
                      : widget.totalNeededMeters;
                  final dynamicTotalDist = widget.schools.isNotEmpty
                      ? widget.schools.fold<int>(0, (sum, s) => sum + s.distributedQty)
                      : widget.totalDistributed;

                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildSummaryBadge(
                        'Total School Demand',
                        widget.isUniform
                            ? '${dynamicTotalMeters.toStringAsFixed(1)} Mtrs ($dynamicTotalNeeded sets)'
                            : '$dynamicTotalNeeded ${widget.unit}',
                        Colors.amber.shade900,
                      ),
                      _buildSummaryBadge(
                        'Warehouse Available',
                        widget.isUniform ? '${widget.totalAvailable} Mtrs' : '${widget.totalAvailable} ${widget.unit}',
                        AppTheme.primaryNavy,
                      ),
                      _buildSummaryBadge(
                        'Dispatched to Schools',
                        '$dynamicTotalDist ${widget.unit}',
                        AppTheme.successGreen,
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search school name or code...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _selectedZone,
                  items: zones.map((z) => DropdownMenuItem(value: z, child: Text(z == 'ALL' ? 'All Zones' : z))).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedZone = val);
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 340,
              child: widget.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? const Center(child: Text('No school requirements recorded.'))
                      : SingleChildScrollView(
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(Colors.indigo.shade50),
                            columnSpacing: 16,
                            columns: const [
                              DataColumn(label: Text('School Code', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('School Name', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Zone / Taluk', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Needed Demand', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                              DataColumn(label: Text('Dispatched', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                              DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                            ],
                            rows: filtered.map((s) {
                              return DataRow(
                                cells: [
                                  DataCell(Text(s.schoolCode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                                  DataCell(Text(s.schoolName, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                  DataCell(Text(s.taluk, style: const TextStyle(fontSize: 12, color: Colors.blueGrey))),
                                  DataCell(
                                    widget.isUniform && s.neededMeters > 0
                                        ? Text('${s.neededMeters.toStringAsFixed(1)} Mtrs (${s.neededQty} sets)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))
                                        : Text('${s.neededQty}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                  DataCell(Text('${s.distributedQty}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.successGreen))),
                                  DataCell(
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: s.isFulfilled ? Colors.green.shade50 : (s.distributedQty > 0 ? Colors.blue.shade50 : Colors.amber.shade50),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        s.isFulfilled ? 'FULFILLED' : (s.distributedQty > 0 ? 'PARTIAL' : 'PENDING'),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: s.isFulfilled ? Colors.green.shade800 : (s.distributedQty > 0 ? Colors.blue.shade800 : Colors.amber.shade900),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
            ),
          ],
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildSummaryBadge(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}
