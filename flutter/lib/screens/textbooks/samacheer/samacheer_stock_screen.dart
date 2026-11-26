import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/academic_year_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/warehouse_stock_repository.dart';
import '../../../services/excel_service.dart';
import '../../../widgets/app_data_table.dart';
import '../../../widgets/excel_action_toolbar.dart';
import '../../../widgets/samacheer_section_stepper_header.dart';

class SamacheerStockScreen extends StatefulWidget {
  const SamacheerStockScreen({super.key});

  @override
  State<SamacheerStockScreen> createState() => _SamacheerStockScreenState();
}

class _SamacheerStockScreenState extends State<SamacheerStockScreen> {
  final WarehouseStockRepository _repo = WarehouseStockRepository();
  final ExcelService _excelService = ExcelService();

  List<WarehouseStockItemModel> _items = [];
  List<WarehouseStockItemModel> _allItems = [];
  bool _isLoading = true;
  int? _activeAyId;
  String _activeAyName = '';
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
    _activeAyName = ayProvider.activeYearName;

    if (_activeAyId != null) {
      final data = await _repo.getWarehouseStockSummary(
        academicYearId: _activeAyId!,
        schemeType: 'SAMACHEER',
      );
      if (mounted) {
        setState(() {
          _allItems = data;
          _items = _applySearch(data);
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<WarehouseStockItemModel> _applySearch(List<WarehouseStockItemModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((i) {
      if (i.itemCode.toLowerCase().contains(q)) return true;
      if (i.itemName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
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
              schemeType: 'SAMACHEER',
              itemId: item.itemId,
            ),
            builder: (context, snapshot) {
              final list = snapshot.data ?? [];
              final isLoading = snapshot.connectionState == ConnectionState.waiting;

              return _SchoolRequirementDialog(
                title: 'School Requirement Breakdown: ${item.itemName} (${item.itemCode})',
                unit: 'books',
                totalNeeded: item.neededStock,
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
    final openingCtrl = TextEditingController(text: item.openingStock.toInt().toString());
    final receivedCtrl = TextEditingController(text: item.receivedStock.toInt().toString());
    final remarksCtrl = TextEditingController(text: item.remarks ?? '');
    String selectedRegion = item.regionName.isNotEmpty ? item.regionName : 'Puducherry';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final op = int.tryParse(openingCtrl.text.trim()) ?? 0;
          final rec = int.tryParse(receivedCtrl.text.trim()) ?? 0;
          final tot = op + rec;
          final distInt = item.distributedStock.round();
          final bal = (tot - distInt) > 0 ? (tot - distInt) : 0;
          final deficit = item.neededStock > tot ? (item.neededStock - tot) : (distInt > tot ? (distInt - tot) : 0);

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.auto_stories, color: Colors.teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Update Stock: ${item.itemName} (${item.itemCode})'),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.teal.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.teal, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Session: $_activeAyName | Class: ${item.itemCategoryOrClass} | ${item.specification}\nTotal Needed (Demand): ${item.neededStock} books\nDispatched to schools: ${item.distributedStock} books',
                            style: TextStyle(fontSize: 12, color: Colors.teal.shade900, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: openingCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Opening Old Stock (Carryover from Previous Session)*',
                      helperText: 'Surplus copies carried forward from previous session',
                      isDense: true,
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: receivedCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Fresh Government Press / Supplier Inward Received*',
                      helperText: 'Newly delivered shipments to central warehouse',
                      isDense: true,
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedRegion,
                    decoration: const InputDecoration(
                      labelText: 'Stock Assigned Region',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.location_on_outlined),
                      isDense: true,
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
                      labelText: 'Inward Consignment / Batch Remarks',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: deficit > 0 ? Colors.red.shade50 : Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: deficit > 0 ? Colors.red.shade200 : Colors.teal.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Total Available: $tot books', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        Text(
                          deficit > 0 ? 'Deficit vs Demand: -$deficit books' : 'Available Balance: $bal books',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: deficit > 0 ? Colors.red.shade800 : Colors.teal.shade900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton.icon(
                icon: const Icon(Icons.check, size: 16),
                label: const Text('Save Stock Changes'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                onPressed: () async {
                  if (_activeAyId == null) return;
                  await _repo.saveStockEntry(
                    academicYearId: _activeAyId!,
                    schemeType: 'SAMACHEER',
                    itemId: item.itemId,
                    openingStock: int.tryParse(openingCtrl.text.trim()) ?? 0,
                    receivedStock: int.tryParse(receivedCtrl.text.trim()) ?? 0,
                    regionName: selectedRegion,
                    remarks: remarksCtrl.text.trim().isEmpty ? null : remarksCtrl.text.trim(),
                  );
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    int totalItems = _items.length;
    int totalNeeded = 0;
    int totalOpening = 0;
    int totalReceived = 0;
    int totalAvailable = 0;
    int totalDistributed = 0;
    int totalClosing = 0;

    for (var i in _items) {
      totalNeeded += i.neededStock;
      totalOpening += i.openingStock.round();
      totalReceived += i.receivedStock.round();
      totalAvailable += i.totalAvailableStock.round();
      totalDistributed += i.distributedStock.round();
      totalClosing += i.closingBalance.round();
    }

    final int netDeficit = totalNeeded > totalAvailable ? (totalNeeded - totalAvailable) : 0;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SamacheerSectionStepperHeader(activeTab: AppTab.samacheerStock),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildStatCard(
                  'Samacheer Catalog',
                  '$totalItems Titles',
                  'Active textbook editions',
                  Icons.auto_stories,
                  Colors.teal,
                ),
                const SizedBox(width: 12),
                _buildStatCard(
                  'Needed Stock (Demand)',
                  '$totalNeeded books',
                  'Total requirement across schools',
                  Icons.assignment_outlined,
                  Colors.amber.shade900,
                ),
                const SizedBox(width: 12),
                _buildStatCard(
                  'Total Warehouse Stock',
                  '$totalAvailable books',
                  'Old: $totalOpening | Inward: +$totalReceived books',
                  Icons.move_to_inbox,
                  Colors.blue.shade700,
                ),
                const SizedBox(width: 12),
                _buildStatCard(
                  'Warehouse Balance',
                  '$totalClosing books',
                  netDeficit > 0 ? 'Shortage vs Demand: -$netDeficit books' : 'Dispatched: $totalDistributed books',
                  Icons.warehouse,
                  netDeficit > 0 ? Colors.red.shade700 : AppTheme.primaryNavy,
                ),
              ],
            ),
            const SizedBox(height: 14),
            ExcelActionToolbar(
              title: 'Central Warehouse Stock Excel Operations (Samacheer Kalvi)',
              onGenerateTemplate: () => _excelService.generateWarehouseStockTemplate(
                schemeType: 'SAMACHEER',
                academicYearId: _activeAyId ?? 1,
              ),
              onImportExcel: (path) => _excelService.importWarehouseStockFromExcel(
                filePath: path,
                schemeType: 'SAMACHEER',
                academicYearId: _activeAyId ?? 1,
              ),
              onExportData: () => _excelService.exportWarehouseStockToExcel(
                schemeType: 'SAMACHEER',
                academicYearId: _activeAyId ?? 1,
              ),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 14),
            AppDataTable<WarehouseStockItemModel>(
              isLoading: _isLoading,
              data: _items,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 56,
              dataRowMaxHeight: 74,
              headingRowHeight: 50,
              searchHint: 'Search Samacheer book code, title, term...',
              onSearchChanged: (q) => setState(() {
                _searchQuery = q;
                _items = _applySearch(_allItems);
              }),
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
                      Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.samacheerCatalog);
                    },
                    icon: const Icon(Icons.auto_stories_outlined, size: 18),
                    label: const Text('Samacheer Catalog', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentAmber,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ],
              ),
              columns: [
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Book Code',
                  builder: (d) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.teal.shade300, width: 1.2),
                    ),
                    child: Text(
                      d.itemCode,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal.shade900),
                    ),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Textbook Title',
                  builder: (d) => Text(
                    d.itemName,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.primaryNavy),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Class & Term',
                  builder: (d) => Text(
                    '${d.itemCategoryOrClass} (${d.specification})',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Needed Stocks (Demand)',
                  isNumeric: true,
                  builder: (d) => InkWell(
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
                          Text(
                            '${d.neededStock}',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.amber.shade900),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.visibility_outlined, size: 16, color: Colors.amber.shade900),
                        ],
                      ),
                    ),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Opening Old Stock',
                  isNumeric: true,
                  builder: (d) => Text(
                    '${d.openingStock.round()}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: Colors.blueGrey),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Inward / Received',
                  isNumeric: true,
                  builder: (d) => Text(
                    '+${d.receivedStock.round()}',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.blue.shade800),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Total Available',
                  isNumeric: true,
                  builder: (d) => Text(
                    '${d.totalAvailableStock.round()}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: AppTheme.primaryNavy),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Dispatched to Schools',
                  isNumeric: true,
                  builder: (d) => Text(
                    '${d.distributedStock.round()}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.successGreen),
                  ),
                ),
                AppDataTableColumn<WarehouseStockItemModel>(
                  label: 'Closing Stock Balance',
                  isNumeric: true,
                  builder: (d) => Text(
                    '${d.closingBalance.round()}',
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
                        child: Text('SHORTAGE (-${d.deficit.round()})', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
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
                        tooltip: 'View School Requirements Dialog',
                        onPressed: () => _showSchoolRequirementBreakdownDialog(d),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.teal, size: 22),
                        tooltip: 'Update Inward / Opening Stock',
                        onPressed: () => _showEditStockDialog(d),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const SamacheerSectionFooterNav(currentTab: AppTab.samacheerStock),
          ],
        ),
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
                  Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color)),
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
  final int totalNeeded;
  final int totalDistributed;
  final int totalAvailable;
  final bool isLoading;
  final List<SchoolStockRequirementModel> schools;

  const _SchoolRequirementDialog({
    required this.title,
    required this.unit,
    required this.totalNeeded,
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
                  _buildSummaryBadge('Needed Demand', '${widget.totalNeeded} ${widget.unit}', Colors.amber.shade900),
                  _buildSummaryBadge('Dispatched', '${widget.totalDistributed} ${widget.unit}', AppTheme.successGreen),
                  _buildSummaryBadge('Pending Issue', '$pending ${widget.unit}', Colors.red.shade800),
                  _buildSummaryBadge('Warehouse Stock', '${widget.totalAvailable} ${widget.unit}', AppTheme.primaryNavy),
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
                                        columns: const [
                                          DataColumn(label: SizedBox(width: 120, child: Text('School Code', style: TextStyle(fontWeight: FontWeight.bold)))),
                                          DataColumn(label: SizedBox(width: 250, child: Text('School Name', style: TextStyle(fontWeight: FontWeight.bold)))),
                                          DataColumn(label: SizedBox(width: 130, child: Text('Taluk / Zone', style: TextStyle(fontWeight: FontWeight.bold)))),
                                          DataColumn(label: SizedBox(width: 110, child: Text('Needed Demand', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold))), numeric: true),
                                          DataColumn(label: SizedBox(width: 90, child: Text('Dispatched', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold))), numeric: true),
                                          DataColumn(label: SizedBox(width: 90, child: Text('Pending', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold))), numeric: true),
                                          DataColumn(label: SizedBox(width: 100, child: Text('Status', style: TextStyle(fontWeight: FontWeight.bold)))),
                                        ],
                                        rows: filtered.map((s) {
                                          return DataRow(
                                            cells: [
                                              DataCell(SizedBox(width: 120, child: Text(s.schoolCode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)))),
                                              DataCell(SizedBox(width: 250, child: Text(s.schoolName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500), maxLines: 2, overflow: TextOverflow.ellipsis))),
                                              DataCell(SizedBox(width: 130, child: Text(s.taluk, style: const TextStyle(fontSize: 12, color: Colors.blueGrey), maxLines: 1, overflow: TextOverflow.ellipsis))),
                                              DataCell(SizedBox(width: 110, child: Text('${s.neededQty}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)))),
                                              DataCell(SizedBox(width: 90, child: Text('${s.distributedQty}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.successGreen)))),
                                              DataCell(SizedBox(width: 90, child: Text('${s.pendingQty}', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: s.pendingQty > 0 ? Colors.red : Colors.grey)))),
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
        Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}


