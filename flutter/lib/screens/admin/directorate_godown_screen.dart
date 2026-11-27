import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/directorate_godown_model.dart';
import '../../providers/academic_year_provider.dart';
import '../../services/directorate_godown_service.dart';
import '../../theme/app_theme.dart';

class DirectorateGodownScreen extends StatefulWidget {
  const DirectorateGodownScreen({super.key});

  @override
  State<DirectorateGodownScreen> createState() => _DirectorateGodownScreenState();
}

class _DirectorateGodownScreenState extends State<DirectorateGodownScreen> with SingleTickerProviderStateMixin {
  final DirectorateGodownService _godownService = DirectorateGodownService();

  late TabController _tabController;
  final List<String> _schemes = ['NOTEBOOK', 'NCERT', 'SAMACHEER', 'UNIFORM', 'SHOE_BAG'];
  final List<String> _schemeLabels = [
    'Exercise & Cursive Notebooks',
    'NCERT Textbooks',
    'Samacheer Kalvi',
    'Uniform Materials',
    'Shoes & Bags',
  ];

  String _selectedRegion = 'All Regions';
  final List<String> _regions = ['All Regions', 'Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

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
        _loadData();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int get _activeAyId {
    final ayProv = Provider.of<AcademicYearProvider>(context, listen: false);
    return ayProv.activeYearId ?? 1;
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final currentScheme = _schemes[_tabController.index];
    try {
      final stocks = await _godownService.getGodownStocks(
        _activeAyId,
        schemeType: currentScheme,
        regionName: _selectedRegion == 'All Regions' ? null : _selectedRegion,
        searchQuery: _searchQuery,
      );

      final summary = await _godownService.getSummary(
        _activeAyId,
        schemeType: currentScheme,
        regionName: _selectedRegion == 'All Regions' ? null : _selectedRegion,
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

  Future<void> _syncBufferFromReports() async {
    setState(() => _isLoading = true);
    final currentScheme = _schemes[_tabController.index];
    try {
      await _godownService.syncBufferFromReports(_activeAyId, currentScheme);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Contingency Buffer successfully synchronized from statutory reports!'),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error syncing buffer: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showEnterBufferDialog(DirectorateGodownStock stock) {
    final bufferCtrl = TextEditingController(text: stock.sanctionedBufferQty.toStringAsFixed(0));
    final notesCtrl = TextEditingController(text: stock.notes ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [
            const Icon(Icons.edit_note, color: AppTheme.primaryNavy),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Enter Directorate Buffer: ${stock.itemCode}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Specification: ${stock.itemName}', style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
              Text('Region: ${stock.regionName}', style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
              const Divider(height: 24),
              TextField(
                controller: bufferCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Sanctioned Buffer Quantity *',
                  hintText: 'Enter buffer count',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.inventory_outlined),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Justification / Additional Notes',
                  hintText: 'e.g. Directorate contingency reserve allocation',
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
            label: const Text('Save Buffer'),
            onPressed: () async {
              final val = double.tryParse(bufferCtrl.text.trim());
              if (val == null || val < 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a valid positive buffer quantity')),
                );
                return;
              }
              Navigator.pop(ctx);
              await _godownService.updateManualBuffer(
                stockId: stock.id!,
                manualBufferQty: val,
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
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Stock successfully issued: -$qty units to ${recipientCtrl.text.trim()}'),
                        backgroundColor: Colors.green.shade700,
                      ),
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
            const Icon(Icons.history, color: AppTheme.primaryNavy),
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
                    onRefresh: _loadData,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSummaryKpis(),
                          const SizedBox(height: 16),
                          _buildFilterBar(),
                          const SizedBox(height: 16),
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
                    child: const Icon(Icons.inventory_2_outlined, color: AppTheme.primaryNavy, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Directorate Godown (Buffer Reserve Management)',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                      ),
                      Text(
                        'Dedicated central contingency reserve • Separate from Central Warehouse stock • Mid-year ad-hoc issuance ledger',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    icon: const Icon(Icons.sync, size: 16),
                    label: const Text('Sync Buffer from Reports'),
                    onPressed: _syncBufferFromReports,
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Refresh'),
                    onPressed: _loadData,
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
          totalSanctionedBuffer: 0,
          totalAvailable: 0,
          totalIssued: 0,
          currentBalance: 0,
          totalItemCount: 0,
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - (12 * 4)) / 5;
        return Row(
          children: [
            _buildKpiCard('PREVIOUS GODOWN STOCK', sum.totalPreviousStock, Colors.purple, 'Carried over from past year', cardWidth),
            const SizedBox(width: 12),
            _buildKpiCard('SANCTIONED BUFFER', sum.totalSanctionedBuffer, Colors.blue, 'Report Buffer / Manual Entry', cardWidth),
            const SizedBox(width: 12),
            _buildKpiCard('TOTAL AVAILABLE', sum.totalAvailable, Colors.indigo, 'Previous + Sanctioned Buffer', cardWidth),
            const SizedBox(width: 12),
            _buildKpiCard('ISSUED / CONSUMED', sum.totalIssued, Colors.orange, 'Mid-year ad-hoc fulfillment', cardWidth),
            const SizedBox(width: 12),
            _buildKpiCard('CURRENT BALANCE', sum.currentBalance, Colors.green, 'Available in Directorate Godown', cardWidth),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard(String title, double value, MaterialColor color, String subtitle, double width) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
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
          Text(title, style: TextStyle(color: color.shade800, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Text(
            value.toStringAsFixed(0),
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color.shade900),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(color: Colors.grey.shade500, fontSize: 10), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search by item code or description...',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onChanged: (v) {
                _searchQuery = v;
                _loadData();
              },
            ),
          ),
          const SizedBox(width: 16),
          Row(
            children: _regions.map((reg) {
              final isSel = _selectedRegion == reg;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text(reg, style: TextStyle(fontSize: 12, color: isSel ? Colors.white : Colors.black87)),
                  selected: isSel,
                  selectedColor: AppTheme.primaryNavy,
                  backgroundColor: Colors.grey.shade100,
                  onSelected: (val) {
                    setState(() => _selectedRegion = reg);
                    _loadData();
                  },
                ),
              );
            }).toList(),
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
              'No Godown Buffer Stock Entries Found',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              'Click "Sync Buffer from Reports" above to auto-populate the contingency buffer from active statutory calculations.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade700, foregroundColor: Colors.white),
              icon: const Icon(Icons.sync, size: 16),
              label: const Text('Sync Buffer from Reports Now'),
              onPressed: _syncBufferFromReports,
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
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: MaterialStateProperty.all(Colors.grey.shade50),
            headingTextStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.primaryNavy),
            dataRowHeight: 52,
            columns: const [
              DataColumn(label: Text('Item Code')),
              DataColumn(label: Text('Specification / Name')),
              DataColumn(label: Text('Region')),
              DataColumn(label: Text('Previous Godown Stock'), numeric: true),
              DataColumn(label: Text('Sanctioned Buffer'), numeric: true),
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
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: stock.regionName == 'All Regions' ? Colors.blue.shade50 : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(stock.regionName, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: stock.regionName == 'All Regions' ? Colors.blue.shade900 : Colors.black87)),
                    ),
                  ),
                  DataCell(Text(stock.previousGodownStock.toStringAsFixed(0))),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          stock.sanctionedBufferQty.toStringAsFixed(0),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (stock.isBufferManualOverride)
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade100,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text('Manual', style: TextStyle(fontSize: 9, color: Colors.amber.shade900, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                  ),
                  DataCell(Text(stock.totalAvailableQty.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(stock.issuedQty.toStringAsFixed(0), style: TextStyle(color: stock.issuedQty > 0 ? Colors.orange.shade800 : Colors.grey.shade600))),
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
                          icon: const Icon(Icons.edit, size: 14),
                          label: const Text('Enter Buffer', style: TextStyle(fontSize: 11)),
                          onPressed: () => _showEnterBufferDialog(stock),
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
