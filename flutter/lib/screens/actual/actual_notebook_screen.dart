import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/actual_notebook_repository.dart';

class ActualNotebookScreen extends StatefulWidget {
  const ActualNotebookScreen({super.key});

  @override
  State<ActualNotebookScreen> createState() => _ActualNotebookScreenState();
}

class _ActualNotebookScreenState extends State<ActualNotebookScreen> {
  final ActualNotebookRepository _notebookRepo = ActualNotebookRepository();
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  List<Map<String, dynamic>> _schools = [];
  List<Map<String, dynamic>> _notebookItems = [];
  List<ActualNotebookDistributionModel> _distributions = [];

  final Set<int> _selectedNotebookIds = {};
  int? _selectedSchoolId;
  bool _isLoading = true;
  bool _isSaving = false;

  final Map<int, Map<String, TextEditingController>> _controllers = {};

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    for (var m in _controllers.values) {
      for (var ctrl in m.values) {
        ctrl.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    final db = await _dbHelper.database;
    final schools = await db.query('schools', orderBy: 'name ASC');
    final items = await db.query('notebook_items', orderBy: 'class_level_id ASC, name ASC');

    _schools = schools;
    _notebookItems = items;

    if (_schools.isNotEmpty) {
      _selectedSchoolId = _schools.first['id'] as int;
      await _loadDistributions();
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadDistributions() async {
    if (_selectedSchoolId == null) return;
    setState(() => _isLoading = true);

    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) {
      setState(() => _isLoading = false);
      return;
    }

    final dists = await _notebookRepo.getActualDistributions(
      academicYearId: ayId,
      schoolId: _selectedSchoolId,
    );
    _distributions = dists;

    for (var item in _notebookItems) {
      final nbId = item['id'] as int;
      final stdRate = (item['rate'] as num? ?? 0.0).toDouble();
      final existing = _distributions.where((d) => d.notebookItemId == nbId).firstOrNull;

      _controllers.putIfAbsent(nbId, () => {
        'rate': TextEditingController(text: (existing?.actualRate ?? stdRate).toStringAsFixed(2)),
        'old_stock': TextEditingController(text: (existing?.oldStock ?? 0).toString()),
        'received': TextEditingController(text: (existing?.receivedQuantity ?? 0).toString()),
        'distributed': TextEditingController(text: (existing?.distributedQuantity ?? 0).toString()),
        'sc': TextEditingController(text: (existing?.scBeneficiaries ?? 0).toString()),
        'oebc': TextEditingController(text: (existing?.oebcBeneficiaries ?? 0).toString()),
      });

      if (existing != null) {
        _controllers[nbId]!['rate']!.text = existing.actualRate.toStringAsFixed(2);
        _controllers[nbId]!['old_stock']!.text = existing.oldStock.toString();
        _controllers[nbId]!['received']!.text = existing.receivedQuantity.toString();
        _controllers[nbId]!['distributed']!.text = existing.distributedQuantity.toString();
        _controllers[nbId]!['sc']!.text = existing.scBeneficiaries.toString();
        _controllers[nbId]!['oebc']!.text = existing.oebcBeneficiaries.toString();
      }
    }

    setState(() => _isLoading = false);
  }

  void _saveDistributions() async {
    if (_selectedSchoolId == null) return;
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    setState(() => _isSaving = true);

    for (var item in _notebookItems) {
      final nbId = item['id'] as int;
      final m = _controllers[nbId];
      if (m == null) continue;

      final rate = double.tryParse(m['rate']!.text.trim()) ?? 0.0;
      final oldS = int.tryParse(m['old_stock']!.text.trim()) ?? 0;
      final recv = int.tryParse(m['received']!.text.trim()) ?? 0;
      final dist = int.tryParse(m['distributed']!.text.trim()) ?? 0;
      final sc = int.tryParse(m['sc']!.text.trim()) ?? 0;
      final oebc = int.tryParse(m['oebc']!.text.trim()) ?? 0;

      await _notebookRepo.saveActualDistribution(
        academicYearId: ayId,
        schoolId: _selectedSchoolId!,
        notebookItemId: nbId,
        scBeneficiaries: sc,
        oebcBeneficiaries: oebc,
        oldStock: oldS,
        receivedQuantity: recv,
        distributedQuantity: dist,
        actualRate: rate,
      );
    }

    await _loadDistributions();
    setState(() => _isSaving = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Actual Notebook Distributions Saved!'),
          backgroundColor: Colors.teal,
        ),
      );
    }
  }

  // --- BULK CHANGE RATES MODAL ---
  void _showBulkRateDialog() {
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    final Map<int, TextEditingController> rateControllers = {};
    for (var item in _notebookItems) {
      final nbId = item['id'] as int;
      final currentRate = _controllers[nbId]?['rate']?.text ?? item['rate'].toString();
      rateControllers[nbId] = TextEditingController(text: currentRate);
    }

    bool applyToAllSchools = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.flash_on, color: Colors.amber, size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bulk Change Actual Notebook Rates', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text('Adjust actual supplier/contract rates for this academic year', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 650,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Quick adjustment toolbar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.teal.shade100),
                  ),
                  child: Row(
                    children: [
                      const Text('Quick Adjust:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal)),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        icon: const Icon(Icons.copy, size: 14),
                        label: const Text('Copy Expected', style: TextStyle(fontSize: 11)),
                        onPressed: () {
                          setDialogState(() {
                            for (var item in _notebookItems) {
                              final id = item['id'] as int;
                              final stdRate = (item['rate'] as num? ?? 0.0).toDouble();
                              rateControllers[id]?.text = stdRate.toStringAsFixed(2);
                            }
                          });
                        },
                      ),
                      const SizedBox(width: 4),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), textStyle: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setDialogState(() {
                            for (var c in rateControllers.values) {
                              final v = double.tryParse(c.text) ?? 0.0;
                              c.text = (v * 1.05).toStringAsFixed(2);
                            }
                          });
                        },
                        child: const Text('+5%'),
                      ),
                      const SizedBox(width: 4),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), textStyle: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setDialogState(() {
                            for (var c in rateControllers.values) {
                              final v = double.tryParse(c.text) ?? 0.0;
                              c.text = (v * 1.10).toStringAsFixed(2);
                            }
                          });
                        },
                        child: const Text('+10%'),
                      ),
                      const SizedBox(width: 4),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), textStyle: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setDialogState(() {
                            for (var c in rateControllers.values) {
                              final v = double.tryParse(c.text) ?? 0.0;
                              c.text = (v * 0.95).toStringAsFixed(2);
                            }
                          });
                        },
                        child: const Text('-5%'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Table of notebook items
                Flexible(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 320),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade200),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _notebookItems.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, idx) {
                        final item = _notebookItems[idx];
                        final nbId = item['id'] as int;
                        final ctrl = rateControllers[nbId]!;
                        final stdRate = (item['rate'] as num? ?? 0.0).toDouble();

                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                    Text('Expected: ₹${stdRate.toStringAsFixed(2)} | ${item["ruling_type"]}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: 110,
                                child: TextField(
                                  controller: ctrl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  decoration: InputDecoration(
                                    prefixText: '₹ ',
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Apply across all schools checkbox
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Apply these rates to ALL schools in the active academic year', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: const Text('Unchecking will only update the currently selected school.', style: TextStyle(fontSize: 11, color: Colors.grey)),
                  value: applyToAllSchools,
                  activeColor: Colors.teal,
                  onChanged: (val) => setDialogState(() => applyToAllSchools = val ?? true),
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
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Apply & Save Rates'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
              onPressed: () async {
                final Map<int, double> itemRates = {};
                for (var e in rateControllers.entries) {
                  itemRates[e.key] = double.tryParse(e.value.text.trim()) ?? 0.0;
                }

                Navigator.pop(ctx);
                setState(() => _isLoading = true);

                await _notebookRepo.bulkUpdateActualNotebookRates(
                  academicYearId: ayId,
                  itemRates: itemRates,
                  applyToAllSchools: applyToAllSchools,
                  schoolId: _selectedSchoolId,
                );

                await _loadDistributions();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(applyToAllSchools
                          ? 'Actual notebook rates updated across ALL schools!'
                          : 'Actual notebook rates updated for selected school!'),
                      backgroundColor: Colors.teal,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // --- 2-STEP BULK DELETE FLOW ---
  Future<void> _handleBulkDelete() async {
    if (_selectedNotebookIds.isEmpty) return;

    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    bool allSchoolsDelete = false;

    // STEP 1: First Confirmation
    final step1Confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700, size: 28),
              const SizedBox(width: 10),
              const Text('Confirm Bulk Deletion (Step 1 of 2)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You have selected ${_selectedNotebookIds.length} notebook item(s) for deletion.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              const Text(
                'This will remove actual distribution and stock tracking records for the selected notebook items.',
                style: TextStyle(fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Scope of Deletion:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    RadioListTile<bool>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Current School only', style: TextStyle(fontSize: 13)),
                      value: false,
                      groupValue: allSchoolsDelete,
                      onChanged: (v) => setDlgState(() => allSchoolsDelete = v ?? false),
                    ),
                    RadioListTile<bool>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('ALL Schools in this Academic Year', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.red)),
                      value: true,
                      groupValue: allSchoolsDelete,
                      onChanged: (v) => setDlgState(() => allSchoolsDelete = v ?? true),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade700, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue to Final Confirmation >'),
            ),
          ],
        ),
      ),
    );

    if (step1Confirmed != true) return;

    // STEP 2: Final High-Caution Security Prompt
    if (!mounted) return;
    final step2Confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: Colors.white,
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.red, size: 28),
            SizedBox(width: 10),
            Text('FINAL CONFIRMATION (Step 2 of 2)', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '⚠️ Are you ABSOLUTELY sure you want to permanently delete these ${_selectedNotebookIds.length} notebook record(s)${allSchoolsDelete ? " across ALL SCHOOLS" : ""}?',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.redAccent),
            ),
            const SizedBox(height: 12),
            const Text(
              'This action CANNOT be undone. All distribution quantities, received stock, and actual rates entered for these selected items will be deleted permanently.',
              style: TextStyle(fontSize: 13, color: Colors.black87),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel & Keep Data', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.delete_forever, size: 16),
            label: const Text('YES, PERMANENTLY DELETE'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (step2Confirmed == true) {
      setState(() => _isLoading = true);
      final count = await _notebookRepo.bulkDeleteActualNotebookDistributions(
        academicYearId: ayId,
        notebookItemIds: _selectedNotebookIds.toList(),
        schoolId: _selectedSchoolId,
        allSchools: allSchoolsDelete,
      );

      _selectedNotebookIds.clear();
      await _loadDistributions();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Successfully deleted $count actual notebook record(s).'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ayProvider = Provider.of<AcademicYearProvider>(context);

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(
        title: Text('Actual Notebook Registry (${ayProvider.activeYearName})'),
        backgroundColor: Colors.teal.shade800,
        foregroundColor: Colors.white,
        actions: [
          // Bulk Rate Change Button
          ElevatedButton.icon(
            onPressed: _showBulkRateDialog,
            icon: const Icon(Icons.flash_on, size: 16, color: Colors.amber),
            label: const Text('Bulk Change Rates'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade900,
              foregroundColor: Colors.white,
            ),
          ),
          const SizedBox(width: 8),

          // Bulk Delete Button
          if (_selectedNotebookIds.isNotEmpty) ...[
            ElevatedButton.icon(
              onPressed: _handleBulkDelete,
              icon: const Icon(Icons.delete_sweep, size: 16),
              label: Text('Delete Selected (${_selectedNotebookIds.length})'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
          ],

          // Save Button
          ElevatedButton.icon(
            onPressed: _isSaving ? null : _saveDistributions,
            icon: _isSaving
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.save_outlined, size: 16),
            label: const Text('Save Actual Notebooks'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade700,
              foregroundColor: Colors.white,
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // School Selector & Selection Summary Bar
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.school, color: Colors.teal),
                        const SizedBox(width: 12),
                        const Text('Select School: ', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButton<int>(
                            value: _selectedSchoolId,
                            isExpanded: true,
                            items: _schools.map((s) {
                              return DropdownMenuItem<int>(
                                value: s['id'] as int,
                                child: Text('${s["name"]} (UDISE: ${s["udise_code"]})'),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedSchoolId = val;
                                  _selectedNotebookIds.clear();
                                });
                                _loadDistributions();
                              }
                            },
                          ),
                        ),
                        if (_selectedNotebookIds.isNotEmpty) ...[
                          const SizedBox(width: 16),
                          Chip(
                            avatar: const Icon(Icons.check_circle, size: 16, color: Colors.white),
                            label: Text('${_selectedNotebookIds.length} Selected', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                            backgroundColor: Colors.teal.shade700,
                            deleteIcon: const Icon(Icons.close, size: 14, color: Colors.white),
                            onDeleted: () => setState(() => _selectedNotebookIds.clear()),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Notebook Table
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Table(
                      border: TableBorder.all(color: Colors.grey.shade200),
                      columnWidths: const {
                        0: FixedColumnWidth(48), // Checkbox column
                        1: FlexColumnWidth(2.5),
                        2: FlexColumnWidth(1.2),
                        3: FlexColumnWidth(1.2),
                        4: FlexColumnWidth(1.2),
                        5: FlexColumnWidth(1.2),
                        6: FlexColumnWidth(1.2),
                        7: FlexColumnWidth(1.2),
                      },
                      children: [
                        TableRow(
                          decoration: BoxDecoration(color: Colors.teal.shade50),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(4),
                              child: Checkbox(
                                value: _notebookItems.isNotEmpty && _selectedNotebookIds.length == _notebookItems.length,
                                activeColor: Colors.teal,
                                onChanged: (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedNotebookIds.addAll(_notebookItems.map((i) => i['id'] as int));
                                    } else {
                                      _selectedNotebookIds.clear();
                                    }
                                  });
                                },
                              ),
                            ),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Notebook Title & Spec', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Actual Rate (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Old Stock', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Received Qty', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Distributed Qty', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Closing Stock', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Actual Spend (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                        ),
                        ..._notebookItems.map((item) {
                          final nbId = item['id'] as int;
                          final m = _controllers[nbId];
                          if (m == null) return const TableRow(children: []);

                          final isSelected = _selectedNotebookIds.contains(nbId);

                          return TableRow(
                            decoration: isSelected ? BoxDecoration(color: Colors.teal.shade50.withOpacity(0.5)) : null,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(4),
                                child: Checkbox(
                                  value: isSelected,
                                  activeColor: Colors.teal,
                                  onChanged: (val) {
                                    setState(() {
                                      if (val == true) {
                                        _selectedNotebookIds.add(nbId);
                                      } else {
                                        _selectedNotebookIds.remove(nbId);
                                      }
                                    });
                                  },
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                    Text('${item["code"]} | ${item["ruling_type"]} (${item["page_count"]} pages)', style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                  ],
                                ),
                              ),
                              _buildCell(m['rate']!, isDecimal: true),
                              _buildCell(m['old_stock']!),
                              _buildCell(m['received']!),
                              _buildCell(m['distributed']!),
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: ListenableBuilder(
                                  listenable: Listenable.merge([m['old_stock']!, m['received']!, m['distributed']!]),
                                  builder: (context, _) {
                                    final o = int.tryParse(m['old_stock']!.text.trim()) ?? 0;
                                    final r = int.tryParse(m['received']!.text.trim()) ?? 0;
                                    final d = int.tryParse(m['distributed']!.text.trim()) ?? 0;
                                    final closing = (o + r - d) > 0 ? (o + r - d) : 0;
                                    return Text('$closing', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurple));
                                  },
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: ListenableBuilder(
                                  listenable: Listenable.merge([m['distributed']!, m['rate']!]),
                                  builder: (context, _) {
                                    final d = int.tryParse(m['distributed']!.text.trim()) ?? 0;
                                    final r = double.tryParse(m['rate']!.text.trim()) ?? 0.0;
                                    return Text('₹${(d * r).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal));
                                  },
                                ),
                              ),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildCell(TextEditingController ctrl, {bool isDecimal = false}) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: TextField(
        controller: ctrl,
        keyboardType: isDecimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.number,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
    );
  }
}
