import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/warehouse_stock_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/dynamic_charts.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/uniform_section_stepper_header.dart';

class UniformStockScreen extends StatefulWidget {
  const UniformStockScreen({super.key});

  @override
  State<UniformStockScreen> createState() => _UniformStockScreenState();
}

class _UniformStockScreenState extends State<UniformStockScreen> {
  final WarehouseStockRepository _repo = WarehouseStockRepository();
  final ExcelService _excelService = ExcelService();

  List<WarehouseStockItemModel> _items = [];
  bool _isLoading = true;
  int? _activeAyId;
  String _selectedCategory = 'ALL'; // 'ALL', 'GARMENT', 'SHOE', 'BAG'
  String _viewMode = 'TABLE'; // 'TABLE', 'ANALYTICS'
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    if (_activeAyId != ayProvider.activeYearId) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    _activeAyId = ayProvider.activeYearId;

    if (_activeAyId != null) {
      final data = await _repo.getWarehouseStockSummary(
        academicYearId: _activeAyId!,
        schemeType: 'UNIFORM',
      );
      if (mounted) {
        setState(() {
          _items = data;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<WarehouseStockItemModel> get _displayedItems {
    List<WarehouseStockItemModel> list;
    if (_selectedCategory == 'ALL') {
      list = _items;
    } else if (_selectedCategory == 'GARMENT') {
      list = _items.where((i) => i.isGarment).toList();
    } else if (_selectedCategory == 'SHOE') {
      list = _items.where((i) => i.isShoe).toList();
    } else if (_selectedCategory == 'BAG') {
      list = _items.where((i) => i.isBag).toList();
    } else {
      list = _items;
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((i) {
        if (i.itemCode.toLowerCase().contains(q)) return true;
        if (i.itemName.toLowerCase().contains(q)) return true;
        return false;
      }).toList();
    }
    return list;
  }

  void _showSchoolRequirementBreakdownDialog(WarehouseStockItemModel item) async {
    if (_activeAyId == null) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return FutureBuilder<List<SchoolStockRequirementModel>>(
            future: _repo.getItemSchoolBreakdown(
              academicYearId: _activeAyId!,
              schemeType: 'UNIFORM',
              itemId: item.itemId,
            ),
            builder: (context, snapshot) {
              final list = snapshot.data ?? [];
              final isLoading = snapshot.connectionState == ConnectionState.waiting;

              return _SchoolRequirementDialog(
                title: 'School Demand Breakdown: ${item.itemName} (${item.itemCode})',
                unit: item.specification,
                isGarment: item.isGarment,
                isShoe: item.isShoe,
                isBag: item.isBag,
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

  void _showEditStockDialog([WarehouseStockItemModel? item]) {
    if (item == null) return;
    final isShoe = item.isShoe;
    final isBag = item.isBag;
    final isGarment = item.isGarment;
    final unitLabel = isShoe ? 'Pairs' : (isBag ? 'Pieces' : 'Meters');

    final openingCtrl = TextEditingController(
      text: item.openingStock == item.openingStock.roundToDouble()
          ? item.openingStock.toInt().toString()
          : item.openingStock.toString(),
    );
    final receivedCtrl = TextEditingController(
      text: item.receivedStock == item.receivedStock.roundToDouble()
          ? item.receivedStock.toInt().toString()
          : item.receivedStock.toString(),
    );
    final remarksCtrl = TextEditingController(text: item.remarks ?? '');
    String selectedRegion = item.regionName.isNotEmpty ? item.regionName : 'Puducherry';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final op = double.tryParse(openingCtrl.text.trim()) ?? 0.0;
          final rec = double.tryParse(receivedCtrl.text.trim()) ?? 0.0;
          final tot = op + rec;
          final bal = (tot - item.distributedStock) > 0 ? (tot - item.distributedStock) : 0.0;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title: Row(
              children: [
                Icon(
                  isShoe
                      ? Icons.ice_skating_outlined
                      : (isBag ? Icons.backpack_outlined : Icons.warehouse),
                  color: AppTheme.primaryNavy,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Stock Entry: ${item.itemName} (${item.itemCode})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Summary of School Requirements
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Item Category:', style: TextStyle(color: Colors.grey, fontSize: 12)),
                              Text(
                                isShoe ? '👞 Footwear / Shoe' : (isBag ? '🎒 School Bag' : '👔 Fabric Garment'),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.primaryNavy),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('School Needed Demand:', style: TextStyle(color: Colors.grey, fontSize: 12)),
                              Text(
                                isGarment
                                    ? '${item.neededMeters.toStringAsFixed(1)} Meters (${item.neededStock} sets)'
                                    : '${item.neededStock} $unitLabel (1 per student)',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.amber.shade900),
                              ),
                            ],
                          ),
                          if (isGarment) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Standard Fabric Ratio:', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                Text(
                                  '${item.meterPerSetRatio.toStringAsFixed(2)} Meters / set',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blueGrey),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Dispatched Quantity:', style: TextStyle(color: Colors.grey, fontSize: 12)),
                              Text(
                                isGarment
                                    ? '${item.distributedStock.toStringAsFixed(1)} Meters'
                                    : '${item.distributedStock.toInt()} $unitLabel',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.successGreen),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: openingCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Opening Old Stock ($unitLabel)',
                        hintText: 'e.g. 0',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.history),
                        suffixText: unitLabel,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: receivedCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Inward / Received Fresh Stock ($unitLabel)',
                        hintText: isGarment ? 'e.g. 10000' : 'e.g. 500',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.add_shopping_cart),
                        suffixText: unitLabel,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedRegion,
                      decoration: const InputDecoration(
                        labelText: 'Stock Assigned Region (Deducts in this region only)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Puducherry', child: Text('Puducherry')),
                        DropdownMenuItem(value: 'Karaikal', child: Text('Karaikal')),
                        DropdownMenuItem(value: 'Mahe', child: Text('Mahe')),
                        DropdownMenuItem(value: 'Yanam', child: Text('Yanam')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedRegion = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: remarksCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Warehouse Notes / Source remarks',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.note_alt_outlined),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Summary Box
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.indigo.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.indigo.shade100),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total Warehouse Available:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy)),
                              Text(
                                isGarment
                                    ? '${tot.toStringAsFixed(1)} Meters'
                                    : '${tot.toInt()} $unitLabel',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Available Closing Balance:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.blueGrey)),
                              Text(
                                isGarment
                                    ? '${bal.toStringAsFixed(1)} Meters'
                                    : '${bal.toInt()} $unitLabel',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.teal),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  await _repo.saveStockEntry(
                    academicYearId: _activeAyId!,
                    schemeType: 'UNIFORM',
                    itemId: item.itemId,
                    openingStock: op,
                    receivedStock: rec,
                    stockUnit: unitLabel,
                    regionName: selectedRegion,
                    remarks: remarksCtrl.text.trim(),
                  );
                  if (context.mounted) Navigator.pop(context);
                  _loadData();
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
                child: const Text('Save Stock Details'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final garments = _items.where((i) => i.isGarment).toList();
    final shoes = _items.where((i) => i.isShoe).toList();
    final bags = _items.where((i) => i.isBag).toList();

    // Garment Aggregates
    double totalGarmentMeters = 0.0;
    double totalGarmentAvailable = 0.0;
    double totalGarmentDistributed = 0.0;
    for (var g in garments) {
      totalGarmentMeters += g.neededMeters;
      totalGarmentAvailable += g.totalAvailableStock;
      totalGarmentDistributed += g.distributedStock;
    }
    final garmentDeficit = totalGarmentMeters > totalGarmentAvailable ? (totalGarmentMeters - totalGarmentAvailable) : 0.0;

    // Shoe Aggregates
    int totalShoeDemand = 0;
    double totalShoeAvailable = 0.0;
    double totalShoeDistributed = 0.0;
    for (var s in shoes) {
      totalShoeDemand += s.neededStock;
      totalShoeAvailable += s.totalAvailableStock;
      totalShoeDistributed += s.distributedStock;
    }
    final shoeDeficit = totalShoeDemand > totalShoeAvailable ? (totalShoeDemand - totalShoeAvailable) : 0.0;

    // Bag Aggregates
    int totalBagDemand = 0;
    double totalBagAvailable = 0.0;
    double totalBagDistributed = 0.0;
    for (var b in bags) {
      totalBagDemand += b.neededStock;
      totalBagAvailable += b.totalAvailableStock;
      totalBagDistributed += b.distributedStock;
    }
    final bagDeficit = totalBagDemand > totalBagAvailable ? (totalBagDemand - totalBagAvailable) : 0.0;

    final displayed = _displayedItems;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UniformSectionStepperHeader(activeTab: AppTab.uniformStock),
            const SizedBox(height: 12),

            // Top Multi-Category KPI Overview Cards
            _buildMultiCategoryHeaderCards(
              totalItems: _items.length,
              garmentCount: garments.length,
              shoeCount: shoes.length,
              bagCount: bags.length,
              garmentMeters: totalGarmentMeters,
              garmentAvailable: totalGarmentAvailable,
              garmentDistributed: totalGarmentDistributed,
              garmentDeficit: garmentDeficit,
              shoeDemand: totalShoeDemand,
              shoeAvailable: totalShoeAvailable,
              shoeDistributed: totalShoeDistributed,
              shoeDeficit: shoeDeficit,
              bagDemand: totalBagDemand,
              bagAvailable: totalBagAvailable,
              bagDistributed: totalBagDistributed,
              bagDeficit: bagDeficit,
            ),
            const SizedBox(height: 14),

            // Category & View Switcher Bar
            _buildFilterAndToolbar(
              garmentCount: garments.length,
              shoeCount: shoes.length,
              bagCount: bags.length,
            ),
            const SizedBox(height: 12),

            // Main Body: Table or Interactive Visual Analytics Graphs
            _viewMode == 'ANALYTICS'
                ? _buildVisualAnalyticsSection(
                    garments: garments,
                    shoes: shoes,
                    bags: bags,
                    garmentMeters: totalGarmentMeters,
                    garmentAvailable: totalGarmentAvailable,
                    garmentDistributed: totalGarmentDistributed,
                    garmentDeficit: garmentDeficit,
                    shoeDemand: totalShoeDemand,
                    shoeAvailable: totalShoeAvailable,
                    shoeDistributed: totalShoeDistributed,
                    shoeDeficit: shoeDeficit,
                    bagDemand: totalBagDemand,
                    bagAvailable: totalBagAvailable,
                    bagDistributed: totalBagDistributed,
                    bagDeficit: bagDeficit,
                  )
                : _buildStockLedgerTable(displayed),
            const SizedBox(height: 16),
            const UniformSectionFooterNav(currentTab: AppTab.uniformStock),
          ],
        ),
      ),
    );
  }

  Widget _buildMultiCategoryHeaderCards({
    required int totalItems,
    required int garmentCount,
    required int shoeCount,
    required int bagCount,
    required double garmentMeters,
    required double garmentAvailable,
    required double garmentDistributed,
    required double garmentDeficit,
    required int shoeDemand,
    required double shoeAvailable,
    required double shoeDistributed,
    required double shoeDeficit,
    required int bagDemand,
    required double bagAvailable,
    required double bagDistributed,
    required double bagDeficit,
  }) {
    String card1Val = '$totalItems Items';
    String card1Sub = '$garmentCount Garments • $shoeCount Shoes • $bagCount Bags';

    String card2Val;
    String card2Sub;
    String card3Val;
    String card3Sub;
    String card4Val;
    String card4Sub;
    Color card4Color = AppTheme.primaryNavy;

    if (_selectedCategory == 'GARMENT') {
      card1Val = '$garmentCount Garments';
      card1Sub = 'Active Uniform Fabrics';
      card2Val = '${garmentMeters.toStringAsFixed(1)} Mtrs';
      card2Sub = 'Needed Fabric Demand';
      card3Val = '${garmentAvailable.toStringAsFixed(1)} Mtrs';
      card3Sub = 'Dispatched: ${garmentDistributed.toStringAsFixed(1)} Mtrs';
      card4Val = '${(garmentAvailable - garmentDistributed).toStringAsFixed(1)} Mtrs';
      card4Sub = garmentDeficit > 0
          ? 'Shortage: -${garmentDeficit.toStringAsFixed(1)} Mtrs'
          : 'Stock Adequate';
      if (garmentDeficit > 0) card4Color = Colors.red.shade700;
    } else if (_selectedCategory == 'SHOE') {
      card1Val = '$shoeCount Models';
      card1Sub = 'Footwear Catalog';
      card2Val = '$shoeDemand Pairs';
      card2Sub = '1 Pair per Beneficiary';
      card3Val = '${shoeAvailable.toInt()} Pairs';
      card3Sub = 'Dispatched: ${shoeDistributed.toInt()} Pairs';
      card4Val = '${(shoeAvailable - shoeDistributed).toInt()} Pairs';
      card4Sub = shoeDeficit > 0 ? 'Shortage: -${shoeDeficit.toInt()} Pairs' : 'Stock Adequate';
      if (shoeDeficit > 0) card4Color = Colors.red.shade700;
    } else if (_selectedCategory == 'BAG') {
      card1Val = '$bagCount Models';
      card1Sub = 'School Bag Catalog';
      card2Val = '$bagDemand Pieces';
      card2Sub = '1 Bag per Beneficiary';
      card3Val = '${bagAvailable.toInt()} Pieces';
      card3Sub = 'Dispatched: ${bagDistributed.toInt()} Pieces';
      card4Val = '${(bagAvailable - bagDistributed).toInt()} Pieces';
      card4Sub = bagDeficit > 0 ? 'Shortage: -${bagDeficit.toInt()} Pieces' : 'Stock Adequate';
      if (bagDeficit > 0) card4Color = Colors.red.shade700;
    } else {
      // ALL
      card2Val = '${garmentMeters.toStringAsFixed(1)} Mtrs';
      card2Sub = 'Shoes: $shoeDemand Pairs | Bags: $bagDemand Pcs';
      card3Val = '${garmentAvailable.toStringAsFixed(1)} Mtrs';
      card3Sub = 'Shoes: ${shoeAvailable.toInt()} Pairs | Bags: ${bagAvailable.toInt()} Pcs';
      final totalDeficitCount = (garmentDeficit > 0 ? 1 : 0) + (shoeDeficit > 0 ? 1 : 0) + (bagDeficit > 0 ? 1 : 0);
      card4Val = totalDeficitCount > 0 ? '$totalDeficitCount Shortages' : 'All In Stock';
      card4Sub = totalDeficitCount > 0 ? 'Shortage in scheme items' : 'Warehouse stock healthy';
      if (totalDeficitCount > 0) card4Color = Colors.red.shade700;
    }

    return Row(
      children: [
        _buildStatCard(
          'Scheme Catalog',
          card1Val,
          card1Sub,
          Icons.inventory_2_outlined,
          Colors.indigo,
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          'Needed Demand (Schools)',
          card2Val,
          card2Sub,
          Icons.assignment_outlined,
          Colors.amber.shade900,
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          'Warehouse Stock Available',
          card3Val,
          card3Sub,
          Icons.move_to_inbox,
          Colors.blue.shade700,
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          'Stock Balance & Health',
          card4Val,
          card4Sub,
          Icons.warehouse,
          card4Color,
        ),
      ],
    );
  }

  Widget _buildFilterAndToolbar({
    required int garmentCount,
    required int shoeCount,
    required int bagCount,
  }) {
    return Column(
      children: [
        ExcelActionToolbar(
          title: 'Central Warehouse Stock Excel Operations (Garments, Shoes & Bags)',
          onGenerateTemplate: () => _excelService.generateWarehouseStockTemplate(
            schemeType: 'UNIFORM',
            academicYearId: _activeAyId ?? 1,
          ),
          onImportExcel: (path) => _excelService.importWarehouseStockFromExcel(
            filePath: path,
            schemeType: 'UNIFORM',
            academicYearId: _activeAyId ?? 1,
          ),
          onExportData: () => _excelService.exportWarehouseStockToExcel(
            schemeType: 'UNIFORM',
            academicYearId: _activeAyId ?? 1,
          ),
          onRefresh: _loadData,
        ),
        const SizedBox(height: 8),
        // Filter Chips and View Toggle
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              // Category Chips
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.apps, size: 16),
                    label: Text('All Items (${_items.length})'),
                    selected: _selectedCategory == 'ALL',
                    onSelected: (val) => setState(() => _selectedCategory = 'ALL'),
                    selectedColor: AppTheme.primaryNavy.withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      fontWeight: _selectedCategory == 'ALL' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedCategory == 'ALL' ? AppTheme.primaryNavy : Colors.black87,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.checkroom, size: 16),
                    label: Text('Garments ($garmentCount)'),
                    selected: _selectedCategory == 'GARMENT',
                    onSelected: (val) => setState(() => _selectedCategory = 'GARMENT'),
                    selectedColor: Colors.blue.withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      fontWeight: _selectedCategory == 'GARMENT' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedCategory == 'GARMENT' ? Colors.blue.shade900 : Colors.black87,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.ice_skating_outlined, size: 16),
                    label: Text('Shoes ($shoeCount)'),
                    selected: _selectedCategory == 'SHOE',
                    onSelected: (val) => setState(() => _selectedCategory = 'SHOE'),
                    selectedColor: Colors.brown.withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      fontWeight: _selectedCategory == 'SHOE' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedCategory == 'SHOE' ? Colors.brown.shade900 : Colors.black87,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.backpack_outlined, size: 16),
                    label: Text('School Bags ($bagCount)'),
                    selected: _selectedCategory == 'BAG',
                    onSelected: (val) => setState(() => _selectedCategory = 'BAG'),
                    selectedColor: Colors.teal.withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      fontWeight: _selectedCategory == 'BAG' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedCategory == 'BAG' ? Colors.teal.shade900 : Colors.black87,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              // View Switcher (Ledger Table vs Graphical Analytics)
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'TABLE',
                    icon: Icon(Icons.table_chart_outlined, size: 16),
                    label: Text('Stock Ledger', style: TextStyle(fontSize: 12)),
                  ),
                  ButtonSegment(
                    value: 'ANALYTICS',
                    icon: Icon(Icons.bar_chart, size: 16),
                    label: Text('Graphs & Analytics', style: TextStyle(fontSize: 12)),
                  ),
                ],
                selected: {_viewMode},
                onSelectionChanged: (set) => setState(() => _viewMode = set.first),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStockLedgerTable(List<WarehouseStockItemModel> displayed) {
    return AppDataTable<WarehouseStockItemModel>(
      isLoading: _isLoading,
      data: displayed,
      shrinkWrap: true,
      minTableHeight: 480,
      dataRowMinHeight: 58,
      dataRowMaxHeight: 76,
      headingRowHeight: 50,
      searchHint: 'Search item code, garment, shoe, bag name...',
      onSearchChanged: (q) => setState(() => _searchQuery = q),
      headerAction: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ElevatedButton.icon(
            onPressed: () {
              Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.warehouseAdministration);
            },
            icon: const Icon(Icons.account_tree_outlined, size: 18),
            label: const Text('Zone Head Allocations', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade800,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: () {
              Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.uniformItems);
            },
            icon: const Icon(Icons.style_outlined, size: 18),
            label: const Text('Manage Catalog', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.primaryNavy, size: 22),
            tooltip: 'Reload Stock',
            onPressed: _loadData,
          ),
        ],
      ),
      columns: [
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Item Code',
          builder: (d) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.indigo.shade50,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.indigo.shade300, width: 1.2),
            ),
            child: Text(
              d.itemCode,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
            ),
          ),
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Category',
          builder: (d) {
            final isS = d.isShoe;
            final isB = d.isBag;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isS
                    ? Colors.brown.shade50
                    : isB
                        ? Colors.teal.shade50
                        : Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isS
                      ? Colors.brown.shade300
                      : isB
                          ? Colors.teal.shade300
                          : Colors.blue.shade300,
                  width: 1.2,
                ),
              ),
              child: Text(
                isS
                    ? '👞 Shoe'
                    : isB
                        ? '🎒 Bag'
                        : '👔 Garment',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isS
                      ? Colors.brown.shade900
                      : isB
                          ? Colors.teal.shade900
                          : Colors.blue.shade900,
                ),
              ),
            );
          },
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Item Name & Specification',
          builder: (d) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                d.itemName,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.primaryNavy),
              ),
              const SizedBox(height: 2),
              Text(
                d.isGarment
                    ? 'Unit: ${d.specification} (Ratio: ${d.meterPerSetRatio.toStringAsFixed(2)}m/set)'
                    : 'Unit: ${d.specification} (1 unit/beneficiary)',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Needed Demand (Schools)',
          isNumeric: true,
          builder: (d) {
            final isS = d.isShoe;
            final isB = d.isBag;
            return InkWell(
              onTap: () => _showSchoolRequirementBreakdownDialog(d),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.amber.shade400, width: 1.2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isS
                              ? '${d.neededStock} Pairs'
                              : isB
                                  ? '${d.neededStock} Pieces'
                                  : '${d.neededMeters.toStringAsFixed(1)} Mtrs',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.amber.shade900),
                        ),
                        Text(
                          isS || isB ? '1x per student' : '${d.neededStock} sets',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: Colors.amber.shade800),
                        ),
                      ],
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.visibility_outlined, size: 16, color: Colors.amber.shade900),
                  ],
                ),
              ),
            );
          },
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Opening Old Stock',
          isNumeric: true,
          builder: (d) => Text(
            d.isShoe
                ? '${d.openingStock.toInt()} Pairs'
                : d.isBag
                    ? '${d.openingStock.toInt()} Pieces'
                    : '${d.openingStock.toStringAsFixed(1)} Mtrs',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: Colors.blueGrey),
          ),
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Inward / Received',
          isNumeric: true,
          builder: (d) => Text(
            d.isShoe
                ? '+${d.receivedStock.toInt()} Pairs'
                : d.isBag
                    ? '+${d.receivedStock.toInt()} Pieces'
                    : '+${d.receivedStock.toStringAsFixed(1)} Mtrs',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.blue.shade800),
          ),
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Total Available Stock',
          isNumeric: true,
          builder: (d) => Text(
            d.isShoe
                ? '${d.totalAvailableStock.toInt()} Pairs'
                : d.isBag
                    ? '${d.totalAvailableStock.toInt()} Pieces'
                    : '${d.totalAvailableStock.toStringAsFixed(1)} Mtrs',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: AppTheme.primaryNavy),
          ),
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Dispatched to Schools',
          isNumeric: true,
          builder: (d) => Text(
            d.isShoe
                ? '${d.distributedStock.toInt()} Pairs'
                : d.isBag
                    ? '${d.distributedStock.toInt()} Pieces'
                    : '${d.distributedStock.toStringAsFixed(1)} Mtrs',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.successGreen),
          ),
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Closing Stock Balance',
          isNumeric: true,
          builder: (d) => Text(
            d.isShoe
                ? '${d.closingBalance.toInt()} Pairs'
                : d.isBag
                    ? '${d.closingBalance.toInt()} Pieces'
                    : '${d.closingBalance.toStringAsFixed(1)} Mtrs',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14.5,
              color: d.hasShortage ? Colors.red.shade800 : Colors.teal.shade800,
            ),
          ),
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Status',
          builder: (d) {
            final unitLabel = d.isShoe ? 'Pairs' : (d.isBag ? 'Pieces' : 'Mtrs');
            final defStr = d.isShoe || d.isBag ? '${d.deficit.toInt()} $unitLabel' : '${d.deficit.toStringAsFixed(1)} $unitLabel';
            if (d.isOutOfStock) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.red.shade300)),
                child: const Text('NO STOCK', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.red)),
              );
            } else if (d.hasShortage) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.amber.shade400)),
                child: Text('SHORTAGE (-$defStr)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
              );
            } else {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.green.shade300)),
                child: const Text('IN STOCK', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green)),
              );
            }
          },
        ),
        AppDataTableColumn<WarehouseStockItemModel>(
          label: 'Actions',
          builder: (d) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.apartment_outlined, color: Colors.amber, size: 22),
                tooltip: 'View School Requirements Breakdown',
                onPressed: () => _showSchoolRequirementBreakdownDialog(d),
              ),
              IconButton(
                icon: const Icon(Icons.edit, color: Colors.purple, size: 22),
                tooltip: 'Update Inward / Opening Stock',
                onPressed: () => _showEditStockDialog(d),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVisualAnalyticsSection({
    required List<WarehouseStockItemModel> garments,
    required List<WarehouseStockItemModel> shoes,
    required List<WarehouseStockItemModel> bags,
    required double garmentMeters,
    required double garmentAvailable,
    required double garmentDistributed,
    required double garmentDeficit,
    required int shoeDemand,
    required double shoeAvailable,
    required double shoeDistributed,
    required double shoeDeficit,
    required int bagDemand,
    required double bagAvailable,
    required double bagDistributed,
    required double bagDeficit,
  }) {
    final displayed = _displayedItems;

    // Fulfillment Percentages
    final garmentFulfillment = garmentMeters > 0 ? ((garmentAvailable / garmentMeters) * 100).clamp(0.0, 100.0) : 100.0;
    final shoeFulfillment = shoeDemand > 0 ? ((shoeAvailable / shoeDemand) * 100).clamp(0.0, 100.0) : 100.0;
    final bagFulfillment = bagDemand > 0 ? ((bagAvailable / bagDemand) * 100).clamp(0.0, 100.0) : 100.0;

    // Multi-Item Bar Groups
    final barGroups = displayed.map((item) {
      final demandVal = item.isGarment ? item.neededMeters : item.neededStock.toDouble();
      final availVal = item.totalAvailableStock;
      final distVal = item.distributedStock;
      final defVal = item.deficit;
      return BarGroup(
        label: item.itemCode,
        values: [demandVal, availVal, distVal, defVal],
      );
    }).toList();

    // Stock Status Distribution Segments
    int inStockCount = 0;
    int shortageCount = 0;
    int outOfStockCount = 0;
    for (var i in _items) {
      if (i.isOutOfStock) {
        outOfStockCount++;
      } else if (i.hasShortage) {
        shortageCount++;
      } else {
        inStockCount++;
      }
    }

    final statusSegments = [
      ChartSegment(label: 'In Stock ($inStockCount)', value: inStockCount.toDouble(), color: Colors.green),
      ChartSegment(label: 'Shortage ($shortageCount)', value: shortageCount.toDouble(), color: Colors.amber.shade800),
      ChartSegment(label: 'No Stock ($outOfStockCount)', value: outOfStockCount.toDouble(), color: Colors.red),
    ];

    // Category Distribution Segments
    final categorySegments = [
      ChartSegment(label: 'Garments (${garments.length})', value: garments.length.toDouble(), color: Colors.blue.shade700),
      ChartSegment(label: 'Shoes (${shoes.length})', value: shoes.length.toDouble(), color: Colors.brown.shade600),
      ChartSegment(label: 'School Bags (${bags.length})', value: bags.length.toDouble(), color: Colors.teal.shade600),
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Category Fulfillment Progress & Health Cards
          Row(
            children: [
              _buildFulfillmentCard(
                categoryTitle: '👔 Fabric Garments',
                unit: 'Meters',
                demand: garmentMeters,
                available: garmentAvailable,
                dispatched: garmentDistributed,
                deficit: garmentDeficit,
                fulfillmentRate: garmentFulfillment,
                color: Colors.blue.shade700,
              ),
              const SizedBox(width: 12),
              _buildFulfillmentCard(
                categoryTitle: '👞 Shoes & Footwear',
                unit: 'Pairs',
                demand: shoeDemand.toDouble(),
                available: shoeAvailable,
                dispatched: shoeDistributed,
                deficit: shoeDeficit,
                fulfillmentRate: shoeFulfillment,
                color: Colors.brown.shade700,
              ),
              const SizedBox(width: 12),
              _buildFulfillmentCard(
                categoryTitle: '🎒 School Bags',
                unit: 'Pieces',
                demand: bagDemand.toDouble(),
                available: bagAvailable,
                dispatched: bagDistributed,
                deficit: bagDeficit,
                fulfillmentRate: bagFulfillment,
                color: Colors.teal.shade700,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 2. Bar Chart: Demand vs Stock vs Dispatched vs Shortage
          if (barGroups.isNotEmpty)
            DynamicBarChart(
              title: '📊 Multi-Item Demand vs Available Stock vs Dispatched vs Shortage (${_selectedCategory.toUpperCase()})',
              groups: barGroups,
              seriesNames: const [
                'School Demand',
                'Warehouse Stock',
                'Dispatched',
                'Shortage / Deficit',
              ],
              seriesColors: [
                Colors.amber.shade800,
                Colors.blue.shade700,
                AppTheme.successGreen,
                Colors.red.shade700,
              ],
              height: 260,
            ),
          const SizedBox(height: 16),

          // 3. Side-by-Side Donut / Pie Charts
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DynamicDonutChart(
                  title: '🥧 Stock Inventory Health Status',
                  centerText: '${_items.length}',
                  centerSubtext: 'Total Items',
                  segments: statusSegments,
                  height: 220,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DynamicDonutChart(
                  title: '🎒 Category Composition Distribution',
                  centerText: '${_items.length}',
                  centerSubtext: 'Catalog Models',
                  segments: categorySegments,
                  height: 220,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 4. Critical Shortage Alerts Banner
          _buildShortageAlertBanner(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildFulfillmentCard({
    required String categoryTitle,
    required String unit,
    required double demand,
    required double available,
    required double dispatched,
    required double deficit,
    required double fulfillmentRate,
    required Color color,
  }) {
    final isInt = unit == 'Pairs' || unit == 'Pieces';
    String fmt(double val) => isInt ? val.toInt().toString() : val.toStringAsFixed(1);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  categoryTitle,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: fulfillmentRate >= 100 ? Colors.green.shade50 : (fulfillmentRate > 50 ? Colors.amber.shade50 : Colors.red.shade50),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: fulfillmentRate >= 100 ? Colors.green.shade300 : (fulfillmentRate > 50 ? Colors.amber.shade300 : Colors.red.shade300),
                    ),
                  ),
                  child: Text(
                    '${fulfillmentRate.toStringAsFixed(1)}% Fulfilled',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: fulfillmentRate >= 100 ? Colors.green.shade800 : (fulfillmentRate > 50 ? Colors.amber.shade900 : Colors.red.shade800),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (fulfillmentRate / 100.0).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(
                  fulfillmentRate >= 100 ? AppTheme.successGreen : (fulfillmentRate > 50 ? Colors.amber.shade700 : Colors.red.shade700),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Demand', style: TextStyle(fontSize: 11, color: Colors.grey)),
                    Text('${fmt(demand)} $unit', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.amber)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text('Stock Inward', style: TextStyle(fontSize: 11, color: Colors.grey)),
                    Text('${fmt(available)} $unit', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blue)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Dispatched', style: TextStyle(fontSize: 11, color: Colors.grey)),
                    Text('${fmt(dispatched)} $unit', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.successGreen)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShortageAlertBanner() {
    final shortageItems = _items.where((i) => i.hasShortage || i.isOutOfStock).toList();
    if (shortageItems.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.green.shade200),
        ),
        child: const Row(
          children: [
            Icon(Icons.check_circle, color: AppTheme.successGreen),
            SizedBox(width: 10),
            Text(
              'All Uniform Fabrics, Footwear & School Bags have adequate warehouse stock!',
              style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.red),
              const SizedBox(width: 8),
              Text(
                'Critical Warehouse Shortages Detected (${shortageItems.length} Items Need Inward Stock)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.red.shade900),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: shortageItems.map((item) {
              final unitLabel = item.isShoe ? 'Pairs' : (item.isBag ? 'Pieces' : 'Mtrs');
              final defStr = item.isShoe || item.isBag ? '${item.deficit.toInt()} $unitLabel' : '${item.deficit.toStringAsFixed(1)} $unitLabel';
              return ActionChip(
                avatar: const Icon(Icons.add_shopping_cart, size: 14, color: Colors.red),
                label: Text(
                  '${item.itemName} (${item.itemCode}): Deficit -$defStr',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red.shade900),
                ),
                backgroundColor: Colors.white,
                side: BorderSide(color: Colors.red.shade300),
                onPressed: () => _showEditStockDialog(item),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String value, String subtitle, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 10, color: Colors.grey.shade500), maxLines: 1, overflow: TextOverflow.ellipsis),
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
  final bool isGarment;
  final bool isShoe;
  final bool isBag;
  final int totalNeeded;
  final double totalNeededMeters;
  final int totalDistributed;
  final int totalAvailable;
  final bool isLoading;
  final List<SchoolStockRequirementModel> schools;

  const _SchoolRequirementDialog({
    required this.title,
    required this.unit,
    this.isGarment = false,
    this.isShoe = false,
    this.isBag = false,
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
  String _filterMode = 'ALL'; // ALL, WITH_DEMAND, PENDING

  @override
  Widget build(BuildContext context) {
    final unitLabel = widget.isShoe ? 'Pairs' : (widget.isBag ? 'Pieces' : (widget.isGarment ? 'Mtrs' : widget.unit));
    final filtered = widget.schools.where((s) {
      if (_filterMode == 'WITH_DEMAND' && s.neededQty == 0) return false;
      if (_filterMode == 'PENDING' && s.pendingQty == 0) return false;
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return s.schoolName.toLowerCase().contains(q) ||
          s.schoolCode.toLowerCase().contains(q) ||
          s.taluk.toLowerCase().contains(q);
    }).toList();

    final pending = widget.totalNeeded > widget.totalDistributed ? (widget.totalNeeded - widget.totalDistributed) : 0;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: 1000,
        height: 680,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.school, color: AppTheme.primaryNavy, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.grey),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Header stats row
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildSummaryBadge(
                    'Needed Demand',
                    widget.isGarment && widget.totalNeededMeters > 0
                        ? '${widget.totalNeeded} sets\n(${widget.totalNeededMeters.toStringAsFixed(1)} Mtrs)'
                        : '${widget.totalNeeded} $unitLabel',
                    Colors.amber.shade900,
                  ),
                  _buildSummaryBadge('Dispatched', '${widget.totalDistributed} $unitLabel', AppTheme.successGreen),
                  _buildSummaryBadge('Pending Issue', '$pending $unitLabel', Colors.red.shade800),
                  _buildSummaryBadge('Warehouse Stock', '${widget.totalAvailable} $unitLabel', AppTheme.primaryNavy),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Search and filter row
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search school name, UDISE code, taluk...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  ),
                ),
                const SizedBox(width: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('All Schools (${widget.schools.length})', style: const TextStyle(fontSize: 11)),
                      selected: _filterMode == 'ALL',
                      onSelected: (sel) => setState(() => _filterMode = 'ALL'),
                    ),
                    ChoiceChip(
                      label: const Text('With Demand', style: TextStyle(fontSize: 11)),
                      selected: _filterMode == 'WITH_DEMAND',
                      onSelected: (sel) => setState(() => _filterMode = 'WITH_DEMAND'),
                    ),
                    ChoiceChip(
                      label: const Text('Pending Only', style: TextStyle(fontSize: 11)),
                      selected: _filterMode == 'PENDING',
                      onSelected: (sel) => setState(() => _filterMode = 'PENDING'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Table with 2D Scrolling
            Expanded(
              child: widget.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? Center(
                          child: Text(
                            widget.schools.isEmpty
                                ? 'No schools registered in system for this session.'
                                : 'No matching schools found for the selected filter.',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade200),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Scrollbar(
                              thumbVisibility: true,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Scrollbar(
                                  thumbVisibility: true,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.vertical,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(minWidth: 920),
                                      child: DataTable(
                                        columnSpacing: 20,
                                        horizontalMargin: 16,
                                        headingRowHeight: 46,
                                        dataRowMinHeight: 48,
                                        dataRowMaxHeight: 64,
                                        headingRowColor: WidgetStateProperty.all(Colors.indigo.shade50),
                                        columns: [
                                          const DataColumn(label: SizedBox(width: 120, child: Text('School Code', style: TextStyle(fontWeight: FontWeight.bold)))),
                                          const DataColumn(label: SizedBox(width: 250, child: Text('School Name', style: TextStyle(fontWeight: FontWeight.bold)))),
                                          const DataColumn(label: SizedBox(width: 130, child: Text('Taluk / Zone', style: TextStyle(fontWeight: FontWeight.bold)))),
                                          DataColumn(
                                            label: SizedBox(
                                              width: 120,
                                              child: Text(
                                                widget.isGarment ? 'Needed Demand\n(Sets / Mtrs)' : 'Needed Demand\n($unitLabel)',
                                                textAlign: TextAlign.right,
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                                              ),
                                            ),
                                            numeric: true,
                                          ),
                                          DataColumn(label: SizedBox(width: 90, child: Text('Dispatched\n($unitLabel)', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11))), numeric: true),
                                          DataColumn(label: SizedBox(width: 90, child: Text('Pending\n($unitLabel)', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11))), numeric: true),
                                          const DataColumn(label: SizedBox(width: 100, child: Text('Status', style: TextStyle(fontWeight: FontWeight.bold)))),
                                        ],
                                        rows: filtered.map((s) {
                                          return DataRow(
                                            cells: [
                                              DataCell(SizedBox(width: 120, child: Text(s.schoolCode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)))),
                                              DataCell(SizedBox(width: 250, child: Text(s.schoolName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500), maxLines: 2, overflow: TextOverflow.ellipsis))),
                                              DataCell(SizedBox(width: 130, child: Text(s.taluk, style: const TextStyle(fontSize: 12, color: Colors.blueGrey), maxLines: 1, overflow: TextOverflow.ellipsis))),
                                              DataCell(
                                                SizedBox(
                                                  width: 120,
                                                  child: Column(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    crossAxisAlignment: CrossAxisAlignment.end,
                                                    children: [
                                                      Text('${s.neededQty} $unitLabel', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                                      if (widget.isGarment && s.neededMeters > 0)
                                                        Text(
                                                          '${s.neededMeters.toStringAsFixed(1)} Mtrs',
                                                          textAlign: TextAlign.right,
                                                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 10, color: Colors.amber.shade900),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              DataCell(SizedBox(width: 90, child: Text('${s.distributedQty} $unitLabel', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.successGreen)))),
                                              DataCell(SizedBox(width: 90, child: Text('${s.pendingQty} $unitLabel', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: s.pendingQty > 0 ? Colors.red : Colors.grey)))),
                                              DataCell(
                                                SizedBox(
                                                  width: 100,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: s.isFulfilled ? Colors.green.shade50 : (s.distributedQty > 0 ? Colors.blue.shade50 : (s.neededQty > 0 ? Colors.amber.shade50 : Colors.grey.shade100)),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      s.isFulfilled ? 'FULFILLED' : (s.distributedQty > 0 ? 'PARTIAL' : (s.neededQty > 0 ? 'PENDING' : 'NO DEMAND')),
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold,
                                                        color: s.isFulfilled ? Colors.green.shade800 : (s.distributedQty > 0 ? Colors.blue.shade800 : (s.neededQty > 0 ? Colors.amber.shade900 : Colors.grey.shade600)),
                                                      ),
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
                                ),
                              ),
                            ),
                          ),
                        ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Showing ${filtered.length} of ${widget.schools.length} schools', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
                  child: const Text('Close'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryBadge(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(value, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}
