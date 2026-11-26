import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/warehouse_stock_repository.dart';
import '../../repositories/zone_head_stock_repository.dart';
import '../../services/excel_service.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/excel_action_toolbar.dart';

class AdminWarehouseStockScreen extends StatefulWidget {
  const AdminWarehouseStockScreen({super.key});

  @override
  State<AdminWarehouseStockScreen> createState() =>
      _AdminWarehouseStockScreenState();
}

class _AdminWarehouseStockScreenState extends State<AdminWarehouseStockScreen>
    with SingleTickerProviderStateMixin {
  final ZoneHeadStockRepository _repo = ZoneHeadStockRepository();
  final WarehouseStockRepository _warehouseRepo = WarehouseStockRepository();
  final ExcelService _excelService = ExcelService();

  late TabController _tabController;

  // Selected State
  String _selectedScheme = 'UNIFORM'; // 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'
  int? _selectedZoneId;
  int? _selectedItemId;
  int? _selectedSchoolId; // manual school selection (null = all schools in zone)

  // Data Lists
  List<ZoneHeadInfo> _zoneHeads = [];
  List<CentralWarehouseStockOverviewModel> _centralOverview = [];
  List<ZoneHeadStockItemModel> _headStockSummary = [];
  List<SchoolAllocationItemModel> _schoolAllocations = [];

  // Controllers for Tab 3 manual quantity typing (keyed by s.allocationKey)
  final Map<String, TextEditingController> _schoolQtyControllers = {};
  final Map<String, TextEditingController> _schoolOldStockControllers = {};
  final Set<String> _expandedSchoolKeys = {};

  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    _loadInitialData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (var c in _schoolQtyControllers.values) {
      c.dispose();
    }
    for (var c in _schoolOldStockControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;

    final zones = await _repo.getZoneHeads();
    if (zones.isNotEmpty && _selectedZoneId == null) {
      _selectedZoneId = zones.first.zoneId;
    }

    _zoneHeads = zones;
    await _loadTabData(ayId);
  }

  Future<void> _loadTabData(int? ayId) async {
    if (ayId == null) {
      setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);

    // 1. Central Overview
    final central = await _repo.getCentralWarehouseOverview(
      academicYearId: ayId,
      schemeType: _selectedScheme,
    );

    // 2. Head Stock Summary
    List<ZoneHeadStockItemModel> headSummary = [];
    if (_selectedZoneId != null) {
      headSummary = await _repo.getZoneHeadStockSummary(
        academicYearId: ayId,
        schemeType: _selectedScheme,
        zoneId: _selectedZoneId!,
      );
    } else {
      for (var z in _zoneHeads) {
        final zh = await _repo.getZoneHeadStockSummary(
          academicYearId: ayId,
          schemeType: _selectedScheme,
          zoneId: z.zoneId,
        );
        headSummary.addAll(zh);
      }
    }

    // 3. School Allocations for currently selected item/items in Tab 3
    List<SchoolAllocationItemModel> schoolAlloc = [];
    if (central.isNotEmpty) {
      schoolAlloc = await _repo.getSchoolAllocationList(
        academicYearId: ayId,
        schemeType: _selectedScheme,
        zoneId: _selectedZoneId,
        itemId: _selectedItemId,
      );

      // Reinitialize controllers
      for (var c in _schoolQtyControllers.values) {
        c.dispose();
      }
      _schoolQtyControllers.clear();
      for (var c in _schoolOldStockControllers.values) {
        c.dispose();
      }
      _schoolOldStockControllers.clear();
      for (var s in schoolAlloc) {
        _schoolQtyControllers[s.allocationKey] = TextEditingController(
          text: s.previouslyGiven == s.previouslyGiven.roundToDouble()
              ? s.previouslyGiven.toInt().toString()
              : s.previouslyGiven.toString(),
        );
        _schoolOldStockControllers[s.allocationKey] = TextEditingController(
          text: s.carryforwardOldStock == s.carryforwardOldStock.roundToDouble()
              ? s.carryforwardOldStock.toInt().toString()
              : s.carryforwardOldStock.toString(),
        );
      }
    }

    if (_selectedSchoolId != null && !schoolAlloc.any((s) => s.schoolId == _selectedSchoolId)) {
      _selectedSchoolId = null;
    }

    setState(() {
      _centralOverview = central;
      _headStockSummary = headSummary;
      _schoolAllocations = schoolAlloc;
      _isLoading = false;
    });
  }

  void _onSchemeChanged(String scheme) {
    setState(() {
      _selectedScheme = scheme;
      _selectedItemId = null;
      _selectedSchoolId = null;
    });
    final ayId = Provider.of<AcademicYearProvider>(context, listen: false).activeYearId;
    _loadTabData(ayId);
  }

  void _onZoneChanged(int? newZoneId) {
    setState(() {
      _selectedZoneId = newZoneId;
      _selectedSchoolId = null;
    });
    final ayId = Provider.of<AcademicYearProvider>(context, listen: false).activeYearId;
    _loadTabData(ayId);
  }

  void _onItemChanged(int? newItemId) async {
    setState(() {
      _selectedItemId = newItemId;
      _selectedSchoolId = null;
      _isLoading = true;
    });
    final ayId = Provider.of<AcademicYearProvider>(context, listen: false).activeYearId;
    if (ayId != null) {
      final alloc = await _repo.getSchoolAllocationList(
        academicYearId: ayId,
        schemeType: _selectedScheme,
        zoneId: _selectedZoneId,
        itemId: newItemId,
      );
      for (var c in _schoolQtyControllers.values) {
        c.dispose();
      }
      _schoolQtyControllers.clear();
      for (var c in _schoolOldStockControllers.values) {
        c.dispose();
      }
      _schoolOldStockControllers.clear();
      for (var s in alloc) {
        _schoolQtyControllers[s.allocationKey] = TextEditingController(
          text: s.previouslyGiven == s.previouslyGiven.roundToDouble()
              ? s.previouslyGiven.toInt().toString()
              : s.previouslyGiven.toString(),
        );
        _schoolOldStockControllers[s.allocationKey] = TextEditingController(
          text: s.carryforwardOldStock == s.carryforwardOldStock.roundToDouble()
              ? s.carryforwardOldStock.toInt().toString()
              : s.carryforwardOldStock.toString(),
        );
      }
      setState(() {
        _schoolAllocations = alloc;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _onSchoolChanged(int? schoolId) {
    setState(() {
      _selectedSchoolId = schoolId;
    });
  }

  double _getGroupEnteredSum(int zoneId, int itemId) {
    double sum = 0.0;
    for (var s in _schoolAllocations) {
      if (s.zoneId == zoneId && s.itemId == itemId) {
        final ctrl = _schoolQtyControllers[s.allocationKey];
        sum += double.tryParse(ctrl?.text.trim() ?? '') ?? s.enteredQty;
      }
    }
    return sum;
  }

  double _getHeadAvailableStock(int zoneId, int itemId) {
    for (var h in _headStockSummary) {
      if (h.zoneId == zoneId && h.itemId == itemId) {
        return h.totalAvailable;
      }
    }
    return 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    final ayId = ayProvider.activeYearId;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        children: [
          // Header Bar
          DashboardHeader(
            title: 'Central Warehouse & Zonal Stock Administration',
            subtitle:
                'PUDUCHERRY DIRECTORATE OF SCHOOL EDUCATION • MULTI-TIER STOCK & ALLOCATION ENGINE',
            actions: [
              // Scheme Pills Selector
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildSchemePill('UNIFORM', 'Uniforms', Icons.checkroom),
                    _buildSchemePill('NCERT', 'NCERT Books', Icons.menu_book),
                    _buildSchemePill('SAMACHEER', 'Samacheer', Icons.book_outlined),
                    _buildSchemePill('NOTEBOOK', 'Notebooks', Icons.note_alt_outlined),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.refresh, color: AppTheme.primaryNavy),
                tooltip: 'Refresh Stock Data',
                onPressed: () => _loadTabData(ayId),
              ),
            ],
          ),

          // Sub-Tabs Bar
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TabBar(
              controller: _tabController,
              labelColor: AppTheme.primaryNavy,
              unselectedLabelColor: Colors.grey.shade600,
              indicatorColor: AppTheme.primaryNavy,
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              tabs: const [
                Tab(
                  icon: Icon(Icons.warehouse_outlined, size: 20),
                  text: 'Central Warehouse Stock',
                ),
                Tab(
                  icon: Icon(Icons.account_tree_outlined, size: 20),
                  text: 'Zone Head Stock',
                ),
                Tab(
                  icon: Icon(Icons.school_outlined, size: 20),
                  text: 'School-Based Allocation by Count',
                ),
              ],
            ),
          ),

          // Tab Body
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildCentralWarehouseTab(ayId),
                      _buildZoneHeadTab(ayId),
                      _buildSchoolAllocationTab(ayId),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSchemePill(String code, String label, IconData icon) {
    final isSelected = _selectedScheme == code;
    return InkWell(
      onTap: () => _onSchemeChanged(code),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryNavy : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? Colors.white : Colors.grey.shade700,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey.shade800,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 1: CENTRAL WAREHOUSE STOCK
  // ===========================================================================
  Widget _buildCentralWarehouseTab(int? ayId) {
    double totalOpening = 0.0;
    double totalReceived = 0.0;
    double totalAvailable = 0.0;
    double totalAllocatedHeads = 0.0;
    double totalRemaining = 0.0;

    for (var i in _centralOverview) {
      totalOpening += i.openingStock;
      totalReceived += i.receivedStock;
      totalAvailable += i.totalAvailable;
      totalAllocatedHeads += i.allocatedToHeads;
      totalRemaining += i.remainingWarehouseStock;
    }

    final filtered = _centralOverview.where((i) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return i.itemCode.toLowerCase().contains(q) ||
          i.itemName.toLowerCase().contains(q);
    }).toList();

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Stat Cards
          Row(
            children: [
              _buildStatCard(
                'Opening Stock (Carryforward)',
                DashboardFormatters.formatNumber(totalOpening.round()),
                'Prior Cycle Excess',
                Colors.blue.shade800,
                Icons.history,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Inward Stock Received',
                '+${DashboardFormatters.formatNumber(totalReceived.round())}',
                'Vendor Deliveries',
                Colors.teal.shade800,
                Icons.input,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Total Central Available',
                DashboardFormatters.formatNumber(totalAvailable.round()),
                'Opening + Received',
                Colors.indigo.shade900,
                Icons.inventory_2,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Allocated to Zone Heads',
                DashboardFormatters.formatNumber(totalAllocatedHeads.round()),
                'Issued to Sub-Districts',
                Colors.amber.shade900,
                Icons.alt_route,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Central Warehouse Balance',
                DashboardFormatters.formatNumber(totalRemaining.round()),
                'Available - Allocated',
                Colors.green.shade800,
                Icons.account_balance,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Excel Toolbar
          ExcelActionToolbar(
            title: '$_selectedScheme Central Warehouse Inward & Ledger Operations',
            onGenerateTemplate: () => _excelService.generateWarehouseStockTemplate(
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
            ),
            onImportExcel: (path) => _excelService.importWarehouseStockFromExcel(
              filePath: path,
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
            ),
            onExportData: () => _excelService.exportWarehouseStockToExcel(
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
            ),
            onRefresh: () => _loadTabData(ayId),
          ),
          const SizedBox(height: 12),

          // Central Warehouse Table
          AppDataTable<CentralWarehouseStockOverviewModel>(
            shrinkWrap: true,
            minTableHeight: 340,
            onSearchChanged: (q) => setState(() => _searchQuery = q),
            searchHint: 'Search catalog item, code...',
              columns: [
                AppDataTableColumn(
                  label: 'Item Code',
                  width: 110,
                  builder: (i) => Text(
                    i.itemCode,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Product / Item Name',
                  width: 220,
                  builder: (i) => Text(
                    i.itemName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Specification',
                  width: 140,
                  builder: (i) => Text(i.specification),
                ),
                AppDataTableColumn(
                  label: 'Unit',
                  width: 90,
                  builder: (i) => Text(i.unit),
                ),
                AppDataTableColumn(
                  label: 'Opening (Carryforward)',
                  width: 130,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(i.openingStock.round()),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade900,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Inward Received',
                  width: 120,
                  isNumeric: true,
                  builder: (i) => Text(
                    '+${DashboardFormatters.formatNumber(i.receivedStock.round())}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.teal.shade800,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Total Available',
                  width: 120,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(i.totalAvailable.round()),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Allocated to Heads',
                  width: 130,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(i.allocatedToHeads.round()),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Warehouse Balance',
                  width: 130,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(
                      i.remainingWarehouseStock.round(),
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: i.remainingWarehouseStock > 0
                          ? Colors.green.shade800
                          : Colors.red.shade700,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Given Statewide',
                  width: 110,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(
                      i.totalGivenToSchoolsStatewide.round(),
                    ),
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Actions',
                  width: 110,
                  builder: (i) => IconButton(
                    icon: const Icon(Icons.edit, size: 18, color: AppTheme.primaryNavy),
                    tooltip: 'Edit Opening / Inward Stock',
                    onPressed: () => _showEditCentralStockDialog(i),
                  ),
                ),
              ],
              data: filtered,
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
    }

  void _showEditCentralStockDialog(CentralWarehouseStockOverviewModel item) {
    final ayId = Provider.of<AcademicYearProvider>(context, listen: false).activeYearId;
    if (ayId == null) return;

    final bool hasPriorData = item.openingStock > 0;
    bool overrideBaseline = !hasPriorData;
    int inwardMode = item.receivedStock > 0 ? 0 : 1;

    final openingCtrl = TextEditingController(
      text: item.openingStock > 0
          ? (item.openingStock == item.openingStock.roundToDouble()
              ? item.openingStock.toInt().toString()
              : item.openingStock.toString())
          : '',
    );
    final inwardCtrl = TextEditingController(
      text: item.receivedStock > 0 ? '' : '0',
    );
    final remarksCtrl = TextEditingController(text: item.remarks ?? '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final double baselineOpening = overrideBaseline
              ? (double.tryParse(openingCtrl.text.trim()) ?? 0.0)
              : item.openingStock;

          final double typedInward = double.tryParse(inwardCtrl.text.trim()) ?? 0.0;
          final double finalInward = inwardMode == 0
              ? (item.receivedStock + typedInward)
              : typedInward;

          final double totalAvailable = baselineOpening + finalInward;
          final double warehouseBalance = totalAvailable - item.allocatedToHeads;

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.warehouse, color: AppTheme.primaryNavy),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Central Warehouse Stock: ${item.itemName}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        'Item Code: ${item.itemCode} • Specification: ${item.specification} (${item.unit})',
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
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
                    // SECTION 1: OPENING STOCK
                    Text(
                      '1. OPENING STOCK (CARRYFORWARD / INITIAL BASELINE)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade900,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (hasPriorData) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.history_toggle_off, color: Colors.blue.shade800, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Carried Forward from Previous Cycle Excess:',
                                    style: TextStyle(fontSize: 11, color: Colors.blue.shade900),
                                  ),
                                  Text(
                                    '${DashboardFormatters.formatNumber(item.openingStock.round())} ${item.unit}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.blue.shade900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'AUTOMATED',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () {
                          setDialogState(() {
                            overrideBaseline = !overrideBaseline;
                          });
                        },
                        child: Row(
                          children: [
                            Checkbox(
                              value: overrideBaseline,
                              onChanged: (v) {
                                setDialogState(() {
                                  overrideBaseline = v ?? false;
                                });
                              },
                            ),
                            const Text(
                              'Manual Physical Audit Adjustment (Override Opening)',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      if (overrideBaseline) ...[
                        const SizedBox(height: 4),
                        TextField(
                          controller: openingCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Adjusted Opening Stock (${item.unit})',
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.edit_note),
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                      ],
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: Colors.amber.shade900, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Initial Central Setup: No previous session closing data recorded. Please input initial Opening Stock.',
                                style: TextStyle(fontSize: 11, color: Colors.amber.shade900),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextField(
                        controller: openingCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Initial Opening Stock on Hand (${item.unit})',
                          hintText: 'e.g. 1000',
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.history),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                    ],

                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),

                    // SECTION 2: INWARD STOCK (FROM VENDORS)
                    Text(
                      '2. INWARD STOCK RECEIVED (FROM VENDOR / MILLS)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal.shade900,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setDialogState(() {
                                inwardMode = 0;
                                inwardCtrl.text = '';
                              });
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: inwardMode == 0 ? AppTheme.primaryNavy : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '+ Add Delivery Arrival',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: inwardMode == 0 ? Colors.white : Colors.grey.shade800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setDialogState(() {
                                inwardMode = 1;
                                inwardCtrl.text = item.receivedStock == item.receivedStock.roundToDouble()
                                    ? item.receivedStock.toInt().toString()
                                    : item.receivedStock.toString();
                              });
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: inwardMode == 1 ? AppTheme.primaryNavy : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Set Cumulative Total',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: inwardMode == 1 ? Colors.white : Colors.grey.shade800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    TextField(
                      controller: inwardCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: inwardMode == 0
                            ? 'New Delivery Arrival Quantity (${item.unit})'
                            : 'Total Cumulative Quantity Received (${item.unit})',
                        hintText: inwardMode == 0 ? 'e.g. 10000' : 'e.g. 50000',
                        helperText: inwardMode == 0
                            ? 'Currently recorded: ${DashboardFormatters.formatNumber(item.receivedStock.round())} ${item.unit}. Will add to this.'
                            : 'Directly overwrite total received quantity to date.',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.input),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 10),

                    TextField(
                      controller: remarksCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Remarks / Invoice / Supplier Reference',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.receipt_long),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // REAL-TIME AUDIT SUMMARY
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CENTRAL WAREHOUSE CALCULATION PREVIEW',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF475569),
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Opening Baseline Stock:', style: TextStyle(fontSize: 12)),
                              Text(
                                '${DashboardFormatters.formatNumber(baselineOpening.round())} ${item.unit}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Inward Received (Vendors):', style: TextStyle(fontSize: 12)),
                              Text(
                                '+${DashboardFormatters.formatNumber(finalInward.round())} ${item.unit}',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.teal.shade800),
                              ),
                            ],
                          ),
                          const Divider(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total Warehouse Available:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              Text(
                                '${DashboardFormatters.formatNumber(totalAvailable.round())} ${item.unit}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Allocated to Zone Heads:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                              Text(
                                '-${DashboardFormatters.formatNumber(item.allocatedToHeads.round())} ${item.unit}',
                                style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                              ),
                            ],
                          ),
                          const Divider(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Central Warehouse Balance:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              Text(
                                '${DashboardFormatters.formatNumber(warehouseBalance.round())} ${item.unit}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: warehouseBalance >= 0 ? Colors.green.shade800 : Colors.red.shade700,
                                ),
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
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.check_circle_outline, size: 16, color: Colors.white),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
                onPressed: () async {
                  Navigator.pop(ctx);

                  await _warehouseRepo.saveStockEntry(
                    academicYearId: ayId,
                    schemeType: _selectedScheme,
                    itemId: item.itemId,
                    openingStock: (overrideBaseline || !hasPriorData) ? baselineOpening : item.openingStock,
                    receivedStock: finalInward,
                    stockUnit: item.unit,
                    remarks: remarksCtrl.text.trim(),
                  );

                  _loadTabData(ayId);
                },
                label: const Text('Save Central Stock', style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      ),
    );
  }

  // ===========================================================================
  // TAB 2: ZONE HEAD STOCK
  // ===========================================================================
  Widget _buildZoneHeadTab(int? ayId) {
    final selectedHead = _zoneHeads.firstWhere(
      (z) => z.zoneId == _selectedZoneId,
      orElse: () => _zoneHeads.isNotEmpty
          ? _zoneHeads.first
          : ZoneHeadInfo(
              zoneId: 0,
              zoneName: 'None',
              zoneCode: '',
              regionId: 0,
              regionName: '',
              headName: '',
              headDesignation: '',
              phone: '',
              schoolCount: 0,
            ),
    );

    double totalHeadOpening = 0.0;
    double totalHeadAllocated = 0.0;
    double totalHeadAvailable = 0.0;
    double totalDistributedSchools = 0.0;
    double totalHeadRemaining = 0.0;

    for (var i in _headStockSummary) {
      totalHeadOpening += i.headOpeningStock;
      totalHeadAllocated += i.headAllocatedStock;
      totalHeadAvailable += i.totalAvailable;
      totalDistributedSchools += i.distributedToSchools;
      totalHeadRemaining += i.remainingBalance;
    }

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Zone Head Selector & Info Card
          // Official Proforma Store Header Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade300),
            ),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNavy.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.account_balance, color: AppTheme.primaryNavy, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'PROFORMA FOR FURNISHING STOCK ON HAND PARTICULARS OF FREE SUPPLY ITEMS',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'STORE / DEPOT: ${selectedHead.headDesignation.isNotEmpty ? selectedHead.headDesignation : selectedHead.zoneName} OFFICE STORE (${selectedHead.regionName})',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.primaryNavy),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: DropdownButtonFormField<int>(
                          key: ValueKey('tab2_zone_sel_$_selectedZoneId'),
                          value: _selectedZoneId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Name of Inspecting Officer / Zone Head:',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          items: _zoneHeads
                              .map(
                                (z) => DropdownMenuItem<int>(
                                  value: z.zoneId,
                                  child: Text(
                                    '${z.headName.isNotEmpty ? z.headName : "Officer"} (${z.zoneName})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _onZoneChanged,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Region: ',
                              style: TextStyle(fontSize: 12, color: Colors.blue.shade800),
                            ),
                            Text(
                              selectedHead.regionName.toUpperCase(),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              'Schools under Store: ',
                              style: TextStyle(fontSize: 12, color: Colors.blue.shade800),
                            ),
                            Text(
                              '${selectedHead.schoolCount}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Head Stat Cards
          Row(
            children: [
              _buildStatCard(
                'Prev Carryforward Stock',
                DashboardFormatters.formatNumber(totalHeadOpening.round()),
                'Prior Session Balance in Hand',
                Colors.blue.shade800,
                Icons.history,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Quantity Received (Inward)',
                '+${DashboardFormatters.formatNumber(totalHeadAllocated.round())}',
                'Received during Session',
                Colors.teal.shade800,
                Icons.input,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Total Stock in Store',
                DashboardFormatters.formatNumber(totalHeadAvailable.round()),
                'Carryforward + Received',
                Colors.indigo.shade900,
                Icons.inventory_2,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Dispatched to Schools',
                DashboardFormatters.formatNumber(totalDistributedSchools.round()),
                'Issued to Area Schools',
                Colors.amber.shade900,
                Icons.school,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Live Stock on Hand',
                DashboardFormatters.formatNumber(totalHeadRemaining.round()),
                'Balance in Store',
                Colors.green.shade800,
                Icons.account_balance_wallet,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Excel Toolbar
          ExcelActionToolbar(
            title: '$_selectedScheme Zone Head Stock Allocations',
            onGenerateTemplate: () => _excelService.generateZoneHeadStockTemplate(
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
              zoneId: _selectedZoneId,
            ),
            onImportExcel: (path) => _excelService.importZoneHeadStockFromExcel(
              filePath: path,
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
            ),
            onExportData: () => _excelService.exportZoneHeadStockToExcel(
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
              zoneId: _selectedZoneId,
            ),
            onRefresh: () => _loadTabData(ayId),
          ),
          const SizedBox(height: 12),

          // Zone Head Table
          AppDataTable<ZoneHeadStockItemModel>(
            shrinkWrap: true,
            minTableHeight: 340,
            columns: [
                AppDataTableColumn(
                  label: 'Items (Free Supply)',
                  width: 220,
                  builder: (i) => Text(
                    i.itemName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Item Code',
                  width: 100,
                  builder: (i) => Text(
                    i.itemCode,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Unit',
                  width: 80,
                  builder: (i) => Text(i.unit),
                ),
                AppDataTableColumn(
                  label: 'Quantity Received (Inward)',
                  width: 150,
                  isNumeric: true,
                  builder: (i) => Text(
                    '+${DashboardFormatters.formatNumber(i.headAllocatedStock.round())}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.teal.shade800,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Prev Carryforward Stock',
                  width: 140,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(i.headOpeningStock.round()),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade900,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Total in Store',
                  width: 120,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(i.totalAvailable.round()),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Dispatched to Schools',
                  width: 130,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(i.distributedToSchools.round()),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Live Stock on Hand',
                  width: 130,
                  isNumeric: true,
                  builder: (i) => Text(
                    DashboardFormatters.formatNumber(i.remainingBalance.round()),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: i.remainingBalance > 0
                          ? Colors.green.shade800
                          : Colors.red.shade700,
                    ),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Actions',
                  width: 220,
                  builder: (i) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.input, size: 14),
                        label: const Text('Record Inward', style: TextStyle(fontSize: 11)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        onPressed: () => _showAllocateStockToHeadDialog(i),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.school, size: 14, color: Colors.white),
                        label: const Text('To Schools', style: TextStyle(fontSize: 11, color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryNavy,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        onPressed: () {
                          setState(() {
                            _selectedItemId = i.itemId;
                          });
                          _onItemChanged(i.itemId);
                          _tabController.animateTo(2); // Jump to Tab 3
                        },
                      ),
                    ],
                  ),
                ),
              ],
              data: _headStockSummary,
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
    }

  void _showAllocateStockToHeadDialog(ZoneHeadStockItemModel item) {
    final ayId = Provider.of<AcademicYearProvider>(context, listen: false).activeYearId;
    if (ayId == null || _selectedZoneId == null) return;

    final bool hasPriorData = item.headOpeningStock > 0;
    bool overrideBaseline = !hasPriorData;
    int inwardMode = item.headAllocatedStock > 0 ? 0 : 1;

    final inHandCtrl = TextEditingController(
      text: item.headOpeningStock > 0
          ? (item.headOpeningStock == item.headOpeningStock.roundToDouble()
              ? item.headOpeningStock.toInt().toString()
              : item.headOpeningStock.toString())
          : '',
    );
    final inwardCtrl = TextEditingController(
      text: item.headAllocatedStock > 0 ? '' : '0',
    );
    final remarksCtrl = TextEditingController(text: item.remarks ?? '');

    // Central warehouse stock info for reference
    final centralItem = _centralOverview.firstWhere(
      (c) => c.itemId == item.itemId,
      orElse: () => CentralWarehouseStockOverviewModel(
        itemId: item.itemId,
        itemCode: item.itemCode,
        itemName: item.itemName,
        specification: item.specification,
        schemeType: item.schemeType,
        unit: item.unit,
        openingStock: 0,
        receivedStock: 0,
        totalAvailable: 0,
        allocatedToHeads: 0,
        remainingWarehouseStock: 0,
        totalGivenToSchoolsStatewide: 0,
        updatedAt: '',
      ),
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final double baselineInHand = overrideBaseline
              ? (double.tryParse(inHandCtrl.text.trim()) ?? 0.0)
              : item.headOpeningStock;

          final double typedInward = double.tryParse(inwardCtrl.text.trim()) ?? 0.0;
          final double finalInward = inwardMode == 0
              ? (item.headAllocatedStock + typedInward)
              : typedInward;

          final double totalInStore = baselineInHand + finalInward;
          final double liveStockOnHand = totalInStore - item.distributedToSchools;

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.inventory, color: AppTheme.primaryNavy),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Record Store Stock: ${item.itemName}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        'Item Code: ${item.itemCode} • Store: ${item.headName.isNotEmpty ? item.headName : item.zoneName} (${item.unit})',
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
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
                    // OPTION 1 / OPTION 2: IN-HAND STOCK SECTION
                    Text(
                      '1. STOCK ON HAND (PREV CARRYFORWARD / IN-HAND BASELINE)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade900,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (hasPriorData) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.history_toggle_off, color: Colors.blue.shade800, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Carried Forward from Previous Academic Session:',
                                    style: TextStyle(fontSize: 11, color: Colors.blue.shade900),
                                  ),
                                  Text(
                                    '${DashboardFormatters.formatNumber(item.headOpeningStock.round())} ${item.unit}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.blue.shade900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'AUTOMATED',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () {
                          setDialogState(() {
                            overrideBaseline = !overrideBaseline;
                          });
                        },
                        child: Row(
                          children: [
                            Checkbox(
                              value: overrideBaseline,
                              onChanged: (v) {
                                setDialogState(() {
                                  overrideBaseline = v ?? false;
                                });
                              },
                            ),
                            const Text(
                              'Manual Physical Audit Adjustment (Override In-Hand Stock)',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      if (overrideBaseline) ...[
                        const SizedBox(height: 4),
                        TextField(
                          controller: inHandCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Adjusted In-Hand Physical Stock (${item.unit})',
                            helperText: 'Enter reconciled physical count on hand.',
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.edit_note),
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                      ],
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: Colors.amber.shade900, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Initial Store Setup: No previous year data found in system. Please input the opening In-Hand Stock.',
                                style: TextStyle(fontSize: 11, color: Colors.amber.shade900),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextField(
                        controller: inHandCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Initial In-Hand Stock on Hand (${item.unit})',
                          hintText: 'e.g. 513',
                          helperText: 'Physical stock available in store before new receipts.',
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.inventory_2_outlined),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                    ],

                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),

                    // SECTION 2: QUANTITY RECEIVED (INWARD)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '2. QUANTITY RECEIVED DURING SESSION (INWARD)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal.shade900,
                            letterSpacing: 0.5,
                          ),
                        ),
                        if (centralItem.remainingWarehouseStock > 0)
                          Text(
                            'Central Wh: ${DashboardFormatters.formatNumber(centralItem.remainingWarehouseStock.round())} ${item.unit}',
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Inward Mode Selector
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setDialogState(() {
                                  inwardMode = 0;
                                  inwardCtrl.text = '';
                                });
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: inwardMode == 0 ? AppTheme.primaryNavy : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '+ Add Delivery Arrival',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: inwardMode == 0 ? Colors.white : Colors.grey.shade800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setDialogState(() {
                                  inwardMode = 1;
                                  inwardCtrl.text = item.headAllocatedStock == item.headAllocatedStock.roundToDouble()
                                      ? item.headAllocatedStock.toInt().toString()
                                      : item.headAllocatedStock.toString();
                                });
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: inwardMode == 1 ? AppTheme.primaryNavy : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Set Cumulative Total',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: inwardMode == 1 ? Colors.white : Colors.grey.shade800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    TextField(
                      controller: inwardCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: inwardMode == 0
                            ? 'New Delivery Arrival Quantity (${item.unit})'
                            : 'Total Cumulative Quantity Received (${item.unit})',
                        hintText: inwardMode == 0 ? 'e.g. 5000' : 'e.g. 51640',
                        helperText: inwardMode == 0
                            ? 'Currently recorded: ${DashboardFormatters.formatNumber(item.headAllocatedStock.round())} ${item.unit}. Will add to this.'
                            : 'Directly overwrite total received quantity to date.',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.input),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 10),

                    TextField(
                      controller: remarksCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Remarks / Voucher / Invoice Reference',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.receipt_long),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // REAL-TIME AUDIT SUMMARY ACCORDING TO OFFICIAL PROFORMA
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PROFORMA CALCULATION PREVIEW',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF475569),
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('In-Hand / Carryforward Stock:', style: TextStyle(fontSize: 12)),
                              Text(
                                '${DashboardFormatters.formatNumber(baselineInHand.round())} ${item.unit}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Quantity Received During Session:', style: TextStyle(fontSize: 12)),
                              Text(
                                '+${DashboardFormatters.formatNumber(finalInward.round())} ${item.unit}',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.teal.shade800),
                              ),
                            ],
                          ),
                          const Divider(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total Stock in Store:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              Text(
                                '${DashboardFormatters.formatNumber(totalInStore.round())} ${item.unit}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Already Dispatched to Schools:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                              Text(
                                '-${DashboardFormatters.formatNumber(item.distributedToSchools.round())} ${item.unit}',
                                style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                              ),
                            ],
                          ),
                          const Divider(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Live Stock on Hand (Store Balance):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              Text(
                                '${DashboardFormatters.formatNumber(liveStockOnHand.round())} ${item.unit}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: liveStockOnHand >= 0 ? Colors.green.shade800 : Colors.red.shade700,
                                ),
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
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.check_circle_outline, size: 16, color: Colors.white),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _repo.saveHeadStockAllocation(
                    academicYearId: ayId,
                    schemeType: _selectedScheme,
                    zoneId: _selectedZoneId!,
                    itemId: item.itemId,
                    allocatedStock: finalInward,
                    openingStock: (overrideBaseline || !hasPriorData) ? baselineInHand : null,
                    remarks: remarksCtrl.text.trim(),
                  );
                  _loadTabData(ayId);
                },
                label: const Text('Save Stock Particulars', style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      ),
    );
  }

  // ===========================================================================
  // TAB 3: SCHOOL-BASED ALLOCATION BY COUNT (MANUAL ENTRY & VALIDATION)
  // ===========================================================================
  Widget _buildSchoolAllocationTab(int? ayId) {
    // Current Head item for stock balance (when single item and single zone selected)
    final currentHeadItem = _headStockSummary.firstWhere(
      (h) => h.itemId == _selectedItemId && (_selectedZoneId == null || h.zoneId == _selectedZoneId),
      orElse: () => ZoneHeadStockItemModel(
        zoneId: _selectedZoneId ?? 0,
        zoneName: '',
        headName: '',
        itemId: 0,
        itemCode: '',
        itemName: '',
        specification: '',
        unit: 'Units',
        schemeType: _selectedScheme,
        headOpeningStock: 0,
        headAllocatedStock: 0,
        totalAvailable: 0,
        distributedToSchools: 0,
        remainingBalance: 0,
        totalSchoolDemand: 0,
        updatedAt: '',
      ),
    );

    // Compute sums and check over-allocations across all selected items & zones
    double sumEntered = 0.0;
    bool isOverAllocated = false;
    String overAllocationWarning = '';

    if (_selectedItemId != null && _selectedZoneId != null) {
      for (var s in _schoolAllocations) {
        final ctrl = _schoolQtyControllers[s.allocationKey];
        if (ctrl != null) {
          sumEntered += double.tryParse(ctrl.text.trim()) ?? 0.0;
        }
      }
      final double headAvailable = currentHeadItem.totalAvailable;
      final double remainingHeadStock = headAvailable - sumEntered;
      if (remainingHeadStock < -0.01) {
        isOverAllocated = true;
        overAllocationWarning = 'Entered quantities exceed Head stock by ${DashboardFormatters.formatNumber((-remainingHeadStock).round())} ${currentHeadItem.unit}.';
      }
    } else {
      // Group allocations by '${s.zoneId}_${s.itemId}' to verify each group independently
      final Map<String, double> groupSums = {};
      for (var s in _schoolAllocations) {
        final ctrl = _schoolQtyControllers[s.allocationKey];
        final val = double.tryParse(ctrl?.text.trim() ?? '') ?? s.enteredQty;
        sumEntered += val;
        final grp = '${s.zoneId}_${s.itemId}';
        groupSums[grp] = (groupSums[grp] ?? 0.0) + val;
      }

      for (var entry in groupSums.entries) {
        final parts = entry.key.split('_');
        final zId = int.parse(parts[0]);
        final itId = int.parse(parts[1]);
        final grpSum = entry.value;

        final headItem = _headStockSummary.firstWhere(
          (h) => h.zoneId == zId && h.itemId == itId,
          orElse: () => ZoneHeadStockItemModel(
            zoneId: zId,
            zoneName: '',
            headName: '',
            itemId: itId,
            itemCode: '',
            itemName: '',
            specification: '',
            unit: 'Units',
            schemeType: _selectedScheme,
            headOpeningStock: 0,
            headAllocatedStock: 0,
            totalAvailable: 0,
            distributedToSchools: 0,
            remainingBalance: 0,
            totalSchoolDemand: 0,
            updatedAt: '',
          ),
        );

        if (grpSum > (headItem.totalAvailable + 0.01)) {
          isOverAllocated = true;
          overAllocationWarning = '${headItem.itemName} (${headItem.zoneName}) entered allocation ($grpSum ${headItem.unit}) exceeds Head available stock (${headItem.totalAvailable} ${headItem.unit}).';
          break;
        }
      }
    }

    final double headAvailable = currentHeadItem.totalAvailable;
    final double remainingHeadStock = headAvailable - sumEntered;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Selectors Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade300),
            ),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  // Zone Selector with "All Zones" option
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey('zone_sel_$_selectedZoneId'),
                      value: _selectedZoneId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Zone Head:',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            'All Zones / Area Stores (${_zoneHeads.length})',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        ..._zoneHeads.map(
                          (z) => DropdownMenuItem<int?>(
                            value: z.zoneId,
                            child: Text(
                              '${z.zoneName} (${z.headName.isNotEmpty ? z.headName : "Officer"})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: _onZoneChanged,
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Item Selector with "All Items" option
                  Expanded(
                    flex: 4,
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey('item_sel_${_selectedScheme}_$_selectedItemId'),
                      value: _selectedItemId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Catalog Product / Book / Item:',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            'All Catalog Items (${_centralOverview.length})',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        ..._centralOverview.map(
                          (c) => DropdownMenuItem<int?>(
                            value: c.itemId,
                            child: Text(
                              '${c.itemName} (${c.itemCode}) • ${c.unit}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: _onItemChanged,
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Manual School Selection Dropdown
                  Expanded(
                    flex: 4,
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey('school_sel_${_selectedZoneId}_$_selectedSchoolId'),
                      value: _selectedSchoolId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'School Selection (Filter / Manual):',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            'All Schools in View (${_schoolAllocations.map((s) => s.schoolId).toSet().length})',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        ..._schoolAllocations.map((s) => s.schoolId).toSet().map(
                          (schId) {
                            final school = _schoolAllocations.firstWhere((s) => s.schoolId == schId);
                            return DropdownMenuItem<int?>(
                              value: schId,
                              child: Text(
                                '${school.schoolName} (${school.udiseCode})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          },
                        ),
                      ],
                      onChanged: _onSchoolChanged,
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Save Batch Button
                  ElevatedButton.icon(
                    icon: const Icon(Icons.check_circle, color: Colors.white),
                    label: const Text('Save Allocations', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isOverAllocated ? Colors.grey : Colors.green.shade800,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                    onPressed: isOverAllocated ? null : () => _commitSchoolAllocations(ayId),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Running Balance & Warning Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isOverAllocated ? Colors.red.shade50 : Colors.indigo.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isOverAllocated ? Colors.red.shade400 : Colors.indigo.shade200,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isOverAllocated ? Icons.error : Icons.verified,
                  color: isOverAllocated ? Colors.red.shade700 : AppTheme.primaryNavy,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_selectedItemId != null && _selectedZoneId != null) ...[
                        Row(
                          children: [
                            Text(
                              'Head Available: ',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                            ),
                            Text(
                              '${DashboardFormatters.formatNumber(headAvailable.round())} ${currentHeadItem.unit}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              'Sum of Entered Quantities: ',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                            ),
                            Text(
                              '${DashboardFormatters.formatNumber(sumEntered.round())} ${currentHeadItem.unit}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isOverAllocated ? Colors.red.shade700 : Colors.indigo.shade900,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              'Remaining Head Stock: ',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                            ),
                            Text(
                              '${DashboardFormatters.formatNumber(remainingHeadStock.round())} ${currentHeadItem.unit}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: remainingHeadStock < -0.01
                                    ? Colors.red.shade700
                                    : (remainingHeadStock.abs() <= 0.01 ? Colors.amber.shade900 : Colors.green.shade800),
                              ),
                            ),
                            if (remainingHeadStock < -0.01) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade100,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.red.shade400),
                                ),
                                child: Text(
                                  'No available stock in Head (Deficit: ${DashboardFormatters.formatNumber((-remainingHeadStock).round())})',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red.shade900),
                                ),
                              ),
                            ] else if (remainingHeadStock.abs() <= 0.01) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade100,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.amber.shade400),
                                ),
                                child: Text(
                                  'No available stock in Head (0 buffer remaining)',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Text(
                              'Scope: ',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                            ),
                            Text(
                              '${_selectedZoneId == null ? "All Zones" : "Selected Zone"} • ${_selectedItemId == null ? "All Catalog Items" : currentHeadItem.itemName}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.indigo),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              'Total Allocations in View: ',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                            ),
                            Text(
                              '${_schoolAllocations.length} records',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              'Total Quantity Sum: ',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                            ),
                            Text(
                              DashboardFormatters.formatNumber(sumEntered.round()),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.indigo),
                            ),
                          ],
                        ),
                      ],
                      if (isOverAllocated) ...[
                        const SizedBox(height: 4),
                        Text(
                          'HARD BLOCK: No available stock in Head! $overAllocationWarning Please lower quantities to enable Save.',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red.shade800),
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        const Text(
                          'Note: Type the exact quantity to issue to each school. Allocation is verified in real-time against Head Available Stock.',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Excel Toolbar
          ExcelActionToolbar(
            title: '${_selectedItemId == null ? "All Items" : currentHeadItem.itemName} (${_selectedZoneId == null ? "All Zones" : "Zone"}) School Distribution Excel Operations',
            onGenerateTemplate: () => _excelService.generateSchoolStockAllocationTemplate(
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
              zoneId: _selectedZoneId,
              itemId: _selectedItemId,
              headAvailableStock: _selectedItemId != null ? headAvailable : 0.0,
              itemCode: _selectedItemId != null ? currentHeadItem.itemCode : null,
              itemName: _selectedItemId != null ? currentHeadItem.itemName : null,
            ),
            onImportExcel: (path) => _excelService.importSchoolStockAllocationFromExcel(
              filePath: path,
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
              zoneId: _selectedZoneId,
              itemId: _selectedItemId,
              headAvailableStock: _selectedItemId != null ? headAvailable : 0.0,
            ),
            onExportData: () => _excelService.exportSchoolStockAllocationToExcel(
              schemeType: _selectedScheme,
              academicYearId: ayId ?? 1,
              zoneId: _selectedZoneId,
              itemId: _selectedItemId,
              itemCode: _selectedItemId != null ? currentHeadItem.itemCode : null,
              itemName: _selectedItemId != null ? currentHeadItem.itemName : null,
            ),
            onRefresh: () => _onItemChanged(_selectedItemId),
          ),
          const SizedBox(height: 12),

          // School Allocation Table / Grouped Accordion View
          if (_selectedItemId == null) ...[
            _buildGroupedSchoolAccordionView(),
          ] else ...[
            AppDataTable<SchoolAllocationItemModel>(
              shrinkWrap: true,
              minTableHeight: 340,
              columns: [
                if (_selectedZoneId == null)
                  AppDataTableColumn(
                    label: 'Zone',
                    width: 140,
                    builder: (s) => Text(
                      s.zoneName,
                      style: const TextStyle(fontSize: 12, color: Colors.indigo, fontWeight: FontWeight.w600),
                    ),
                  ),
                AppDataTableColumn(
                  label: 'School Name',
                  width: 250,
                  builder: (s) => Text(
                    s.schoolName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn(
                  label: 'UDISE Code',
                  width: 130,
                  builder: (s) => Text(
                    s.udiseCode,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Students (Census)',
                  width: 110,
                  isNumeric: true,
                  builder: (s) => Text(
                    s.studentCount.toString(),
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Gross Demand',
                  width: 105,
                  isNumeric: true,
                  builder: (s) => Text(
                    DashboardFormatters.formatNumber(s.grossDemand.round()),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Carryforward (Old)',
                  width: 125,
                  isNumeric: true,
                  builder: (s) {
                    final oldCtrl = _schoolOldStockControllers[s.allocationKey];
                    return SizedBox(
                      height: 36,
                      child: TextField(
                        controller: oldCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.blueGrey),
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                          filled: true,
                          fillColor: Colors.amber.shade50.withValues(alpha: 0.3),
                          hintText: '0',
                        ),
                        onChanged: (val) {
                          setState(() {
                            final parsed = double.tryParse(val.trim()) ?? 0.0;
                            s.carryforwardOldStock = parsed;
                            s.netRequirement = (s.grossDemand - parsed) > 0 ? (s.grossDemand - parsed) : 0.0;
                          });
                        },
                      ),
                    );
                  },
                ),
                AppDataTableColumn(
                  label: 'Net Demand',
                  width: 105,
                  isNumeric: true,
                  builder: (s) => Text(
                    DashboardFormatters.formatNumber(s.netRequirement.round()),
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                  ),
                ),
                AppDataTableColumn(
                  label: 'Previously Given',
                  width: 120,
                  isNumeric: true,
                  builder: (s) => Text(
                    DashboardFormatters.formatNumber(s.previouslyGiven.round()),
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
                AppDataTableColumn(
                  label: 'New Qty to Issue',
                  width: 150,
                  isNumeric: true,
                  builder: (s) {
                    final ctrl = _schoolQtyControllers[s.allocationKey];
                    final groupSum = _getGroupEnteredSum(s.zoneId, s.itemId);
                    final headAvail = _getHeadAvailableStock(s.zoneId, s.itemId);
                    final isOver = groupSum > (headAvail + 0.01);
                    return SizedBox(
                      height: 38,
                      child: TextField(
                        controller: ctrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isOver ? Colors.red.shade900 : Colors.black87,
                        ),
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(color: isOver ? Colors.red.shade600 : Colors.grey.shade400, width: isOver ? 1.5 : 1.0),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(color: isOver ? Colors.red.shade600 : Colors.grey.shade400, width: isOver ? 1.5 : 1.0),
                          ),
                          filled: true,
                          fillColor: isOver ? Colors.red.shade50 : Colors.white,
                        ),
                        onChanged: (val) {
                          setState(() {
                            s.enteredQty = double.tryParse(val.trim()) ?? 0.0;
                          });
                        },
                      ),
                    );
                  },
                ),
                AppDataTableColumn(
                  label: 'Status',
                  width: 130,
                  builder: (s) {
                    final groupSum = _getGroupEnteredSum(s.zoneId, s.itemId);
                    final headAvail = _getHeadAvailableStock(s.zoneId, s.itemId);
                    final isOver = groupSum > (headAvail + 0.01);

                    if (isOver) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.red.shade100,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.red.shade400),
                        ),
                        child: const Text(
                          'No avail stock in Head',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.red,
                          ),
                        ),
                      );
                    }

                    Color badgeColor;
                    if (s.status == 'Fully given') {
                      badgeColor = Colors.green.shade800;
                    } else if (s.status == 'Partly given') {
                      badgeColor = Colors.amber.shade900;
                    } else {
                      badgeColor = Colors.grey.shade600;
                    }

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        s.status,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    );
                  },
                ),
              ],
              data: _selectedSchoolId == null
                  ? _schoolAllocations
                  : _schoolAllocations.where((s) => s.schoolId == _selectedSchoolId).toList(),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// Builds grouped accordion cards where each school appears once with an expandable dropdown for all its products
  Widget _buildGroupedSchoolAccordionView() {
    final filteredAllocations = _selectedSchoolId == null
        ? _schoolAllocations
        : _schoolAllocations.where((s) => s.schoolId == _selectedSchoolId).toList();

    final Map<String, _SchoolAllocationGroup> groupedMap = {};
    for (var s in filteredAllocations) {
      final key = '${s.zoneId}_${s.schoolId}';
      if (!groupedMap.containsKey(key)) {
        groupedMap[key] = _SchoolAllocationGroup(
          schoolId: s.schoolId,
          schoolName: s.schoolName,
          udiseCode: s.udiseCode,
          zoneId: s.zoneId,
          zoneName: s.zoneName,
          studentCount: s.studentCount,
          items: [],
        );
      }
      groupedMap[key]!.items.add(s);
    }
    final groups = groupedMap.values.toList();

    if (groups.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        alignment: Alignment.center,
        child: const Text('No schools found for the current selection.', style: TextStyle(color: Colors.grey)),
      );
    }

    final allExpanded = groups.isNotEmpty &&
        groups.every((g) => _expandedSchoolKeys.contains('${g.zoneId}_${g.schoolId}'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Accordion Control Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Row(
            children: [
              const Icon(Icons.account_balance, size: 18, color: AppTheme.primaryNavy),
              const SizedBox(width: 8),
              Text(
                'Schools in View (${groups.length})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
              ),
              const SizedBox(width: 12),
              Text(
                '• Click any school to expand/collapse its product allocations',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
              ),
              const Spacer(),
              OutlinedButton.icon(
                icon: Icon(allExpanded ? Icons.unfold_less : Icons.unfold_more, size: 16),
                label: Text(
                  allExpanded ? 'Collapse All' : 'Expand All (${groups.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  setState(() {
                    if (allExpanded) {
                      _expandedSchoolKeys.clear();
                    } else {
                      _expandedSchoolKeys.addAll(groups.map((g) => '${g.zoneId}_${g.schoolId}'));
                    }
                  });
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // List of School Cards
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: groups.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final g = groups[index];
            final key = '${g.zoneId}_${g.schoolId}';
            final isExpanded = _expandedSchoolKeys.contains(key);

            Color statusColor;
            if (g.overallStatus == 'Fully given') {
              statusColor = Colors.green.shade800;
            } else if (g.overallStatus == 'Partly given') {
              statusColor = Colors.amber.shade900;
            } else {
              statusColor = Colors.grey.shade600;
            }

            return Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: isExpanded ? AppTheme.primaryNavy.withValues(alpha: 0.5) : Colors.grey.shade300,
                  width: isExpanded ? 1.5 : 1,
                ),
              ),
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // School Master Row (Clickable)
                  InkWell(
                    onTap: () {
                      setState(() {
                        if (isExpanded) {
                          _expandedSchoolKeys.remove(key);
                        } else {
                          _expandedSchoolKeys.add(key);
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Icon(
                            isExpanded ? Icons.keyboard_arrow_down : Icons.chevron_right,
                            color: AppTheme.primaryNavy,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        g.schoolName,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (_selectedZoneId == null) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.indigo.shade50,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          g.zoneName,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.indigo.shade800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Text(
                                      'UDISE: ${g.udiseCode}',
                                      style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                                    ),
                                    const SizedBox(width: 14),
                                    Icon(Icons.people_outline, size: 13, color: Colors.grey.shade600),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${g.studentCount} Students',
                                      style: TextStyle(color: Colors.grey.shade700, fontSize: 11, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Products Count Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${g.items.length} Products',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue.shade900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Overall Status Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${g.fullyGivenCount}/${g.items.length} Fully Given',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Child Products Table (when expanded)
                  if (isExpanded) ...[
                    const Divider(height: 1),
                    Container(
                      padding: const EdgeInsets.all(12),
                      color: const Color(0xFFF8FAFC),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Table Header
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              children: [
                                SizedBox(width: 110, child: Text('Item Code', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                Expanded(child: Text('Product / Item Name', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                SizedBox(width: 60, child: Text('Unit', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                SizedBox(width: 85, child: Text('Gross Demand', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                SizedBox(width: 115, child: Text('Carryforward (Old)', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                SizedBox(width: 85, child: Text('Net Demand', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                SizedBox(width: 95, child: Text('Previously Given', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                SizedBox(width: 130, child: Text('New Qty to Issue', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                SizedBox(width: 120, child: Text('Status', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),

                          // Table Rows for each product
                          ...g.items.map((item) {
                            final ctrl = _schoolQtyControllers[item.allocationKey];
                            final groupSum = _getGroupEnteredSum(item.zoneId, item.itemId);
                            final headAvail = _getHeadAvailableStock(item.zoneId, item.itemId);
                            final isOver = groupSum > (headAvail + 0.01);

                            Color itemStatusColor;
                            if (item.status == 'Fully given') {
                              itemStatusColor = Colors.green.shade800;
                            } else if (item.status == 'Partly given') {
                              itemStatusColor = Colors.amber.shade900;
                            } else {
                              itemStatusColor = Colors.grey.shade600;
                            }

                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 110,
                                    child: Text(
                                      item.itemCode,
                                      style: TextStyle(color: Colors.grey.shade700, fontSize: 12, fontFamily: 'monospace'),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      item.itemName,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 60,
                                    child: Text(
                                      item.unit,
                                      style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 85,
                                    child: Text(
                                      DashboardFormatters.formatNumber(item.grossDemand.round()),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 115,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: SizedBox(
                                        height: 32,
                                        width: 100,
                                        child: TextField(
                                          controller: _schoolOldStockControllers[item.allocationKey],
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.blueGrey),
                                          decoration: InputDecoration(
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                            filled: true,
                                            fillColor: Colors.amber.shade50.withValues(alpha: 0.3),
                                            hintText: '0',
                                          ),
                                          onChanged: (val) {
                                            setState(() {
                                              final parsed = double.tryParse(val.trim()) ?? 0.0;
                                              item.carryforwardOldStock = parsed;
                                              item.netRequirement = (item.grossDemand - parsed) > 0 ? (item.grossDemand - parsed) : 0.0;
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 85,
                                    child: Text(
                                      DashboardFormatters.formatNumber(item.netRequirement.round()),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.primaryNavy),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 95,
                                    child: Text(
                                      DashboardFormatters.formatNumber(item.previouslyGiven.round()),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 130,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: SizedBox(
                                        height: 32,
                                        width: 120,
                                        child: TextField(
                                          controller: ctrl,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: isOver ? Colors.red.shade900 : Colors.black87,
                                          ),
                                          decoration: InputDecoration(
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            border: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(6),
                                              borderSide: BorderSide(
                                                color: isOver ? Colors.red.shade600 : Colors.grey.shade400,
                                                width: isOver ? 1.5 : 1.0,
                                              ),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(6),
                                              borderSide: BorderSide(
                                                color: isOver ? Colors.red.shade600 : Colors.grey.shade400,
                                                width: isOver ? 1.5 : 1.0,
                                              ),
                                            ),
                                            filled: true,
                                            fillColor: isOver ? Colors.red.shade50 : Colors.grey.shade50,
                                          ),
                                          onChanged: (val) {
                                            setState(() {
                                              item.enteredQty = double.tryParse(val.trim()) ?? 0.0;
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 120,
                                    child: Align(
                                      alignment: Alignment.center,
                                      child: isOver
                                          ? Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.red.shade100,
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(color: Colors.red.shade400),
                                              ),
                                              child: const Text(
                                                'No avail stock in Head',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.red,
                                                ),
                                              ),
                                            )
                                          : Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: itemStatusColor.withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                item.status,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: itemStatusColor,
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  void _commitSchoolAllocations(int? ayId) async {
    if (ayId == null) return;

    // Group allocations by: '${s.zoneId}_${s.itemId}' -> Map<schoolId, quantity>
    final Map<String, Map<int, double>> groups = {};
    final Map<String, Map<int, double>> oldStockGroups = {};
    for (var s in _schoolAllocations) {
      final ctrl = _schoolQtyControllers[s.allocationKey];
      final val = double.tryParse(ctrl?.text.trim() ?? '') ?? s.enteredQty;
      final oldCtrl = _schoolOldStockControllers[s.allocationKey];
      final oldVal = double.tryParse(oldCtrl?.text.trim() ?? '') ?? s.carryforwardOldStock;
      final key = '${s.zoneId}_${s.itemId}';
      groups.putIfAbsent(key, () => {})[s.schoolId] = val;
      oldStockGroups.putIfAbsent(key, () => {})[s.schoolId] = oldVal;
    }

    try {
      for (var entry in groups.entries) {
        final parts = entry.key.split('_');
        final zId = int.parse(parts[0]);
        final itId = int.parse(parts[1]);
        final schoolQuantities = entry.value;
        final schoolOldStocks = oldStockGroups[entry.key];

        // Find available stock for this zone & item
        final headItem = _headStockSummary.firstWhere(
          (h) => h.zoneId == zId && h.itemId == itId,
          orElse: () => ZoneHeadStockItemModel(
            zoneId: zId,
            zoneName: '',
            headName: '',
            itemId: itId,
            itemCode: '',
            itemName: '',
            specification: '',
            unit: 'Units',
            schemeType: _selectedScheme,
            headOpeningStock: 0,
            headAllocatedStock: 0,
            totalAvailable: 0,
            distributedToSchools: 0,
            remainingBalance: 0,
            totalSchoolDemand: 0,
            updatedAt: '',
          ),
        );

        await _repo.saveSchoolAllocationsBatch(
          academicYearId: ayId,
          schemeType: _selectedScheme,
          zoneId: zId,
          itemId: itId,
          schoolQuantities: schoolQuantities,
          schoolOldStocks: schoolOldStocks,
          headAvailableStock: headItem.totalAvailable,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('All school allocations saved successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        _loadTabData(ayId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Save error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildStatCard(
    String label,
    String value,
    String subtitle,
    Color color,
    IconData icon,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade300),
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
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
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

class _SchoolAllocationGroup {
  final int schoolId;
  final String schoolName;
  final String udiseCode;
  final int zoneId;
  final String zoneName;
  final int studentCount;
  final List<SchoolAllocationItemModel> items;

  _SchoolAllocationGroup({
    required this.schoolId,
    required this.schoolName,
    required this.udiseCode,
    required this.zoneId,
    required this.zoneName,
    required this.studentCount,
    required this.items,
  });

  int get fullyGivenCount => items.where((it) => it.status == 'Fully given').length;

  String get overallStatus {
    if (items.isEmpty) return 'Pending';
    if (items.every((it) => it.status == 'Fully given')) return 'Fully given';
    if (items.any((it) => it.status == 'Fully given' || it.status == 'Partly given')) return 'Partly given';
    return 'Pending';
  }
}
