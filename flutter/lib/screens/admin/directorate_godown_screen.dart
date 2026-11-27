import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_snackbar.dart';
import '../../core/app_theme.dart';
import '../../models/directorate_godown_model.dart';
import '../../providers/academic_year_provider.dart';
import '../../services/directorate_godown_service.dart';

class DirectorateGodownScreen extends StatefulWidget {
  const DirectorateGodownScreen({super.key});

  @override
  State<DirectorateGodownScreen> createState() => _DirectorateGodownScreenState();
}

class _DirectorateGodownScreenState extends State<DirectorateGodownScreen> with SingleTickerProviderStateMixin {
  final DirectorateGodownService _godownService = DirectorateGodownService();

  late TabController _tabController;
  final ScrollController _verticalScrollController = ScrollController();
  final ScrollController _horizontalScrollController = ScrollController();

  final List<String> _schemes = [
    'EXERCISE_NOTEBOOK',
    'CURSIVE_NOTEBOOK',
    'NCERT',
    'SAMACHEER',
    'UNIFORM',
    'SHOE_BAG',
  ];
  final List<String> _schemeLabels = [
    'Exercise Notebooks',
    'Cursive Notebooks',
    'NCERT Textbooks',
    'Samacheer Kalvi',
    'Uniform Materials',
    'Shoes & Bags',
  ];

  // Filters
  String _selectedRegion = 'All Regions';
  final List<String> _regions = ['All Regions', 'Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

  String _selectedZone = 'All Zones';
  List<String> _availableZones = ['All Zones'];

  String _selectedClass = 'All Classes';
  List<String> _availableClasses = ['All Classes'];

  String _selectedSubject = 'All Subjects';
  List<String> _availableSubjects = ['All Subjects'];

  String _searchQuery = '';
  bool _isLoading = false;
  List<DirectorateGodownStock> _stocks = [];
  DirectorateGodownSummary? _summary;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _schemes.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        _resetFiltersAndLoad();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resetFiltersAndLoad();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _verticalScrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  int get _activeAyId {
    final ayProv = Provider.of<AcademicYearProvider>(context, listen: false);
    return ayProv.activeYearId ?? 1;
  }

  String get _activeAyName {
    final ayProv = Provider.of<AcademicYearProvider>(context, listen: false);
    return ayProv.activeYear?.name ?? '2027-2028';
  }

  Future<void> _resetFiltersAndLoad() async {
    _selectedZone = 'All Zones';
    _selectedClass = 'All Classes';
    _selectedSubject = 'All Subjects';
    await _loadFilterOptions();
    await _loadData(syncReports: true);
  }

  Future<void> _loadFilterOptions() async {
    final currentScheme = _schemes[_tabController.index];
    try {
      final classes = await _godownService.getDistinctClasses(_activeAyId, schemeType: currentScheme);
      final subjects = await _godownService.getDistinctSubjects(_activeAyId, schemeType: currentScheme);
      final zones = await _godownService.getDistinctZones(
        _activeAyId,
        regionName: _selectedRegion == 'All Regions' ? null : _selectedRegion,
      );

      if (mounted) {
        setState(() {
          _availableClasses = ['All Classes', ...classes];
          _availableSubjects = ['All Subjects', ...subjects];
          _availableZones = ['All Zones', ...zones];
          if (!_availableClasses.contains(_selectedClass)) _selectedClass = 'All Classes';
          if (!_availableSubjects.contains(_selectedSubject)) _selectedSubject = 'All Subjects';
          if (!_availableZones.contains(_selectedZone)) _selectedZone = 'All Zones';
        });
      }
    } catch (_) {}
  }

  Future<void> _loadData({bool syncReports = false}) async {
    setState(() => _isLoading = true);
    final currentScheme = _schemes[_tabController.index];
    try {
      // By default automatically sync report buffer from that year's statutory reports
      if (syncReports) {
        try {
          await _godownService.syncBufferFromReports(_activeAyId, currentScheme);
        } catch (syncErr) {
          debugPrint('Auto-sync report buffer notice: $syncErr');
        }
      }

      final stocks = await _godownService.getGodownStocks(
        _activeAyId,
        schemeType: currentScheme,
        regionName: _selectedRegion == 'All Regions' ? null : _selectedRegion,
        zoneName: _selectedZone == 'All Zones' ? null : _selectedZone,
        className: _selectedClass == 'All Classes' ? null : _selectedClass,
        subject: _selectedSubject == 'All Subjects' ? null : _selectedSubject,
        searchQuery: _searchQuery,
      );

      final summary = await _godownService.getSummary(
        _activeAyId,
        schemeType: currentScheme,
        regionName: _selectedRegion == 'All Regions' ? null : _selectedRegion,
        zoneName: _selectedZone == 'All Zones' ? null : _selectedZone,
        className: _selectedClass == 'All Classes' ? null : _selectedClass,
        subject: _selectedSubject == 'All Subjects' ? null : _selectedSubject,
        searchQuery: _searchQuery,
      );

      setState(() {
        _stocks = stocks;
        _summary = summary;
      });
    } catch (e) {
      debugPrint('Error loading godown data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 4-Way Navigation Actions
  void _scrollToTop() {
    if (_verticalScrollController.hasClients) {
      _verticalScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _scrollToBottom() {
    if (_verticalScrollController.hasClients) {
      _verticalScrollController.animateTo(
        _verticalScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _scrollToStart() {
    if (_horizontalScrollController.hasClients) {
      _horizontalScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _scrollLeft() {
    if (_horizontalScrollController.hasClients) {
      final target = (_horizontalScrollController.offset - 350).clamp(
        0.0,
        _horizontalScrollController.position.maxScrollExtent,
      );
      _horizontalScrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _scrollRight() {
    if (_horizontalScrollController.hasClients) {
      final target = (_horizontalScrollController.offset + 350).clamp(
        0.0,
        _horizontalScrollController.position.maxScrollExtent,
      );
      _horizontalScrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _scrollToEnd() {
    if (_horizontalScrollController.hasClients) {
      _horizontalScrollController.animateTo(
        _horizontalScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _exportToExcel() async {
    final currentScheme = _schemes[_tabController.index];
    try {
      final filePath = await _godownService.exportGodownStockToExcel(
        academicYearId: _activeAyId,
        academicYearName: _activeAyName,
        schemeType: currentScheme,
        regionName: _selectedRegion == 'All Regions' ? null : _selectedRegion,
        zoneName: _selectedZone == 'All Zones' ? null : _selectedZone,
        className: _selectedClass == 'All Classes' ? null : _selectedClass,
        subject: _selectedSubject == 'All Subjects' ? null : _selectedSubject,
        searchQuery: _searchQuery,
      );

      if (mounted) {
        if (filePath != null && filePath.isNotEmpty) {
          AppSnackBar.showFileSaved(
            context,
            title: 'Directorate Godown stock exported to Excel:',
            filePath: filePath,
          );
        } else {
          AppSnackBar.showCancelled(context);
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Export failed: $e');
      }
    }
  }

  Future<void> _importFromExcel() async {
    try {
      final result = await _godownService.importGodownStockFromExcel(
        academicYearId: _activeAyId,
      );

      if (mounted) {
        if (result.rowsUpdated > 0) {
          AppSnackBar.showSuccess(
            context,
            'Successfully updated ${result.rowsUpdated} items from Excel!',
          );
          await _loadData();
        } else if (result.errorMessages.isNotEmpty) {
          AppSnackBar.showInfo(
            context,
            'Import notice: ${result.errorMessages.first}',
          );
        } else {
          AppSnackBar.showCancelled(
            context,
            message: 'Import cancelled: No file selected.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Import failed: $e');
      }
    }
  }

  void _showAddManualStockDialog(DirectorateGodownStock stock) {
    final manualCtrl = TextEditingController(
      text: stock.manualAdditionQty > 0 ? stock.manualAdditionQty.toStringAsFixed(0) : '',
    );
    final notesCtrl = TextEditingController(text: stock.notes ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [
            const Icon(Icons.add_circle_outline, color: Colors.blue),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Manual Directorate Excess Stock: ${stock.itemCode}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Specification: ${stock.itemName}', style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
              Text('Standard: ${stock.className ?? "-"} • Subject: ${stock.subject ?? "-"} • Region: ${stock.regionName}', style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
              const Divider(height: 20),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Report Buffer (From Statutory Report):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    Text('${stock.reportBufferQty.toStringAsFixed(0)} units', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: manualCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Manual Excess Addition Qty *',
                  hintText: 'Enter additional surplus/excess received in Godown',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.add_box_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Remarks / Memo Reference',
                  hintText: 'e.g. Surplus print run received from Government Press',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.note_alt_outlined),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.save, size: 16),
            label: const Text('Save Manual Excess'),
            onPressed: () async {
              final val = double.tryParse(manualCtrl.text.trim());
              if (val == null || val < 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a valid positive quantity')),
                );
                return;
              }
              Navigator.pop(ctx);
              await _godownService.updateManualAddition(
                stockId: stock.id!,
                manualAdditionQty: val,
                notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
              );
              _loadData();
            },
          ),
        ],
      ),
    );
  }

  void _showIssueStockDialog(DirectorateGodownStock stock) {
    final qtyCtrl = TextEditingController();
    final recipientCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String recipientType = 'School';
    DateTime selectedDate = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Row(
            children: [
              const Icon(Icons.remove_circle_outline, color: Colors.orange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Issue Stock from Godown: ${stock.itemCode}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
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
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Current Godown Balance:', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blue.shade900)),
                      Text('${stock.currentBalanceQty.toStringAsFixed(0)} units', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.blue.shade900)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: recipientType,
                        decoration: InputDecoration(
                          labelText: 'Recipient Category',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'School', child: Text('School')),
                          DropdownMenuItem(value: 'Individual / Person', child: Text('Individual / Person')),
                          DropdownMenuItem(value: 'Zonal Office', child: Text('Zonal Office')),
                          DropdownMenuItem(value: 'Other', child: Text('Other Requisition')),
                        ],
                        onChanged: (v) {
                          if (v != null) setDialogState(() => recipientType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Quantity to Issue *',
                          hintText: 'Max: ${stock.currentBalanceQty.toInt()}',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: recipientCtrl,
                  decoration: InputDecoration(
                    labelText: 'Recipient Name / School Name *',
                    hintText: 'e.g. Govt Girls High School, Ariyankuppam',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Additional Notes / Approval Order *',
                    hintText: 'Reason for issuance, reference memo / director approval order',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    prefixIcon: const Icon(Icons.notes),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange.shade800,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Deduct & Issue'),
              onPressed: () async {
                final qty = double.tryParse(qtyCtrl.text.trim());
                if (qty == null || qty <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please enter a valid issue quantity')),
                  );
                  return;
                }
                if (qty > stock.currentBalanceQty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Quantity ($qty) cannot exceed available balance (${stock.currentBalanceQty})')),
                  );
                  return;
                }
                if (recipientCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Recipient name / school is required')),
                  );
                  return;
                }

                Navigator.pop(ctx);
                final success = await _godownService.issueGodownStock(
                  stockId: stock.id!,
                  quantity: qty,
                  recipientType: recipientType,
                  recipientName: recipientCtrl.text.trim(),
                  issueDate: selectedDate.toIso8601String().substring(0, 10),
                  notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
                );

                if (success) {
                  if (mounted) {
                    AppSnackBar.showSuccess(
                      context,
                      'Stock successfully issued: -${qty.toInt()} units to ${recipientCtrl.text.trim()}',
                    );
                  }
                  _loadData();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showTransactionHistoryDialog(DirectorateGodownStock stock) async {
    final txns = await _godownService.getTransactionsForStock(stock.id!);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [
            Icon(Icons.history, color: AppTheme.primaryNavy),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Godown Audit Ledger: ${stock.itemCode}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 580,
          height: 380,
          child: txns.isEmpty
              ? const Center(
                  child: Text('No mid-year issuance records logged for this godown item yet.'),
                )
              : ListView.separated(
                  itemCount: txns.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, idx) {
                    final t = txns[idx];
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      leading: CircleAvatar(
                        backgroundColor: Colors.orange.shade100,
                        child: Text('-${t.quantity.toInt()}', style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                      title: Text(
                        '${t.recipientName} (${t.recipientType})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (t.notes != null && t.notes!.isNotEmpty)
                            Text('Note: ${t.notes}', style: TextStyle(color: Colors.grey.shade800, fontSize: 12)),
                          Text('Date: ${t.issueDate}', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _resetFiltersAndLoad,
                    child: SingleChildScrollView(
                      controller: _verticalScrollController,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSummaryKpis(),
                          const SizedBox(height: 16),
                          _buildFilterBar(),
                          const SizedBox(height: 16),
                          _buildTableActionBar(),
                          const SizedBox(height: 10),
                          _buildStockTable(),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryNavy.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.inventory_2_outlined, color: AppTheme.primaryNavy, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Directorate Godown (Directorate Excess Stock)',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                      ),
                      Text(
                        'Central Directorate Contingency Reserve • Separate from Central Warehouse stock • Mid-year ad-hoc issuance ledger',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    ),
                    icon: const Icon(Icons.download, size: 15, color: Colors.green),
                    label: const Text('Export Excel', style: TextStyle(fontSize: 12, color: Colors.green)),
                    onPressed: _exportToExcel,
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    ),
                    icon: const Icon(Icons.upload, size: 15, color: Colors.blue),
                    label: const Text('Import Excel', style: TextStyle(fontSize: 12, color: Colors.blue)),
                    onPressed: _importFromExcel,
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    ),
                    icon: const Icon(Icons.refresh, size: 15),
                    label: const Text('Refresh', style: TextStyle(fontSize: 12)),
                    onPressed: _resetFiltersAndLoad,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            labelColor: AppTheme.primaryNavy,
            unselectedLabelColor: Colors.grey.shade600,
            indicatorColor: AppTheme.primaryNavy,
            indicatorWeight: 3,
            tabs: _schemeLabels.map((label) => Tab(text: label)).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryKpis() {
    final sum = _summary ??
        DirectorateGodownSummary(
          totalPreviousStock: 0,
          totalReportBuffer: 0,
          totalManualAddition: 0,
          totalAvailable: 0,
          totalIssued: 0,
          currentBalance: 0,
          totalItemCount: 0,
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - (10 * 5)) / 6;
        return Row(
          children: [
            _buildKpiCard('PREVIOUS STOCK', sum.totalPreviousStock, Colors.purple, 'Carried over from past year', cardWidth),
            const SizedBox(width: 10),
            _buildKpiCard('REPORT BUFFER', sum.totalReportBuffer, Colors.blue, '$_activeAyName Statutory Report', cardWidth),
            const SizedBox(width: 10),
            _buildKpiCard('MANUAL ADDITION', sum.totalManualAddition, Colors.teal, 'Directorate Extra Surplus', cardWidth),
            const SizedBox(width: 10),
            _buildKpiCard('TOTAL AVAILABLE', sum.totalAvailable, Colors.indigo, 'Previous + Report + Manual', cardWidth),
            const SizedBox(width: 10),
            _buildKpiCard('ISSUED / CONSUMED', sum.totalIssued, Colors.orange, 'Mid-year ad-hoc fulfillment', cardWidth),
            const SizedBox(width: 10),
            _buildKpiCard('CURRENT BALANCE', sum.currentBalance, Colors.green, 'Net stock in Godown', cardWidth),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard(String title, double value, MaterialColor color, String subtitle, double width) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: color.shade800, fontSize: 10.5, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Text(
            value.toStringAsFixed(0),
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: color.shade900),
          ),
          const SizedBox(height: 3),
          Text(subtitle, style: TextStyle(color: Colors.grey.shade500, fontSize: 9.5), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Search Bar
          SizedBox(
            width: 260,
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search code, name, subject...',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onChanged: (v) {
                _searchQuery = v;
                _loadData();
              },
            ),
          ),

          // Region Dropdown
          SizedBox(
            width: 140,
            child: DropdownButtonFormField<String>(
              value: _selectedRegion,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Region',
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: _regions.map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12)))).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedRegion = val);
                  _loadFilterOptions();
                  _loadData();
                }
              },
            ),
          ),

          // Zone Dropdown
          SizedBox(
            width: 140,
            child: DropdownButtonFormField<String>(
              value: _selectedZone,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Zone',
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: _availableZones.map((z) => DropdownMenuItem(value: z, child: Text(z, style: const TextStyle(fontSize: 12)))).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedZone = val);
                  _loadData();
                }
              },
            ),
          ),

          // Class / Standard Dropdown
          SizedBox(
            width: 140,
            child: DropdownButtonFormField<String>(
              value: _selectedClass,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Class',
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: _availableClasses.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedClass = val);
                  _loadData();
                }
              },
            ),
          ),

          // Subject Dropdown
          SizedBox(
            width: 160,
            child: DropdownButtonFormField<String>(
              value: _selectedSubject,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Subject',
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: _availableSubjects.map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 12)))).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedSubject = val);
                  _loadData();
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableActionBar() {
    final currentSchemeLabel = _schemeLabels[_tabController.index];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.table_chart_outlined, size: 16, color: AppTheme.primaryNavy),
              const SizedBox(width: 8),
              Text(
                '$currentSchemeLabel Stock Matrix (${_stocks.length} items)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
              ),
            ],
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              // Vertical Navigation
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Vertical: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _scrollToTop,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.arrow_upward, size: 13, color: AppTheme.primaryNavy),
                            SizedBox(width: 3),
                            Text('Top', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                          ],
                        ),
                      ),
                    ),
                    Container(width: 1, height: 14, color: Colors.grey.shade300),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _scrollToBottom,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.arrow_downward, size: 13, color: AppTheme.primaryNavy),
                            SizedBox(width: 3),
                            Text('Bottom', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Horizontal Navigation
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Horizontal: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _scrollToStart,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Text('|<', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                      ),
                    ),
                    Container(width: 1, height: 14, color: Colors.grey.shade300),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _scrollLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.chevron_left, size: 15, color: AppTheme.primaryNavy),
                            Text('Left', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                          ],
                        ),
                      ),
                    ),
                    Container(width: 1, height: 14, color: Colors.grey.shade300),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _scrollRight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Text('Right', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                            Icon(Icons.chevron_right, size: 15, color: AppTheme.primaryNavy),
                          ],
                        ),
                      ),
                    ),
                    Container(width: 1, height: 14, color: Colors.grey.shade300),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _scrollToEnd,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Text('>|', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStockTable() {
    if (_stocks.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            Icon(Icons.inventory_2_outlined, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            const Text(
              'No Directorate Godown Stock Entries Found',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              'No stock entries found for ${_schemeLabels[_tabController.index]} in $_activeAyName.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SingleChildScrollView(
          controller: _horizontalScrollController,
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(Colors.grey.shade50),
            headingTextStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.primaryNavy),
            dataRowHeight: 52,
            columns: const [
              DataColumn(label: Text('Item Code')),
              DataColumn(label: Text('Specification / Name')),
              DataColumn(label: Text('Standard')),
              DataColumn(label: Text('Subject')),
              DataColumn(label: Text('Region')),
              DataColumn(label: Text('Previous Stock'), numeric: true),
              DataColumn(label: Text('Report Buffer'), numeric: true),
              DataColumn(label: Text('Manual Addition'), numeric: true),
              DataColumn(label: Text('Total Available'), numeric: true),
              DataColumn(label: Text('Issued to Date'), numeric: true),
              DataColumn(label: Text('Current Balance'), numeric: true),
              DataColumn(label: Text('Actions')),
            ],
            rows: _stocks.map((stock) {
              final isPositiveBal = stock.currentBalanceQty > 0;
              return DataRow(
                cells: [
                  DataCell(Text(stock.itemCode, style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(stock.itemName)),
                  DataCell(Text(stock.className ?? '-')),
                  DataCell(Text(stock.subject ?? '-')),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: stock.regionName == 'All Regions' ? Colors.blue.shade50 : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        stock.regionName,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: stock.regionName == 'All Regions' ? Colors.blue.shade900 : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  DataCell(Text(stock.previousGodownStock.toStringAsFixed(0))),
                  DataCell(
                    Text(
                      stock.reportBufferQty.toStringAsFixed(0),
                      style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.primaryNavy),
                    ),
                  ),
                  DataCell(
                    Text(
                      stock.manualAdditionQty > 0 ? '+${stock.manualAdditionQty.toStringAsFixed(0)}' : '0',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: stock.manualAdditionQty > 0 ? Colors.teal.shade800 : Colors.grey.shade600,
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      stock.totalAvailableQty.toStringAsFixed(0),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  DataCell(
                    Text(
                      stock.issuedQty.toStringAsFixed(0),
                      style: TextStyle(color: stock.issuedQty > 0 ? Colors.orange.shade800 : Colors.grey.shade600),
                    ),
                  ),
                  DataCell(
                    Text(
                      stock.currentBalanceQty.toStringAsFixed(0),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isPositiveBal ? Colors.green.shade800 : Colors.red.shade800,
                      ),
                    ),
                  ),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isPositiveBal ? Colors.orange.shade800 : Colors.grey,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: const Size(0, 30),
                          ),
                          icon: const Icon(Icons.remove, size: 14),
                          label: const Text('Issue', style: TextStyle(fontSize: 11)),
                          onPressed: isPositiveBal ? () => _showIssueStockDialog(stock) : null,
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: const Size(0, 30),
                          ),
                          icon: const Icon(Icons.add, size: 14),
                          label: const Text('+ Manual Add', style: TextStyle(fontSize: 11)),
                          onPressed: () => _showAddManualStockDialog(stock),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Transaction Audit Ledger & Notes',
                          icon: const Icon(Icons.history, size: 18),
                          onPressed: () => _showTransactionHistoryDialog(stock),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
