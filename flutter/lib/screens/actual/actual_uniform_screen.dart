import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/actual_uniform_repository.dart';

class ActualUniformScreen extends StatefulWidget {
  const ActualUniformScreen({super.key});

  @override
  State<ActualUniformScreen> createState() => _ActualUniformScreenState();
}

class _ActualUniformScreenState extends State<ActualUniformScreen> {
  final ActualUniformRepository _uniformRepo = ActualUniformRepository();
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  List<Map<String, dynamic>> _schools = [];
  List<Map<String, dynamic>> _uniformItems = [];
  List<ActualUniformDistributionModel> _distributions = [];

  final Set<int> _selectedUniformIds = {};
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
    final items = await db.query('uniform_items', orderBy: 'name ASC');

    _schools = schools;
    _uniformItems = items;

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

    final dists = await _uniformRepo.getActualDistributions(
      academicYearId: ayId,
      schoolId: _selectedSchoolId,
    );
    _distributions = dists;

    for (var item in _uniformItems) {
      final uId = item['id'] as int;
      final existing = _distributions.where((d) => d.uniformItemId == uId).firstOrNull;

      _controllers.putIfAbsent(uId, () => {
        'target': TextEditingController(text: (existing?.targetQty ?? 0).toString()),
        'old_stock': TextEditingController(text: (existing?.oldStock ?? 0).toString()),
        'received': TextEditingController(text: (existing?.receivedQty ?? 0).toString()),
        'distributed': TextEditingController(text: (existing?.distributedQty ?? 0).toString()),
        'cloth_cost': TextEditingController(text: (existing?.actualClothCost ?? 0.0).toStringAsFixed(0)),
        'stitching_cost': TextEditingController(text: (existing?.actualStitchingCost ?? 0.0).toStringAsFixed(0)),
      });

      if (existing != null) {
        _controllers[uId]!['target']!.text = existing.targetQty.toString();
        _controllers[uId]!['old_stock']!.text = existing.oldStock.toString();
        _controllers[uId]!['received']!.text = existing.receivedQty.toString();
        _controllers[uId]!['distributed']!.text = existing.distributedQty.toString();
        _controllers[uId]!['cloth_cost']!.text = existing.actualClothCost.toStringAsFixed(0);
        _controllers[uId]!['stitching_cost']!.text = existing.actualStitchingCost.toStringAsFixed(0);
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

    for (var item in _uniformItems) {
      final uId = item['id'] as int;
      final m = _controllers[uId];
      if (m == null) continue;

      final target = int.tryParse(m['target']!.text.trim()) ?? 0;
      final oldS = int.tryParse(m['old_stock']!.text.trim()) ?? 0;
      final recv = int.tryParse(m['received']!.text.trim()) ?? 0;
      final dist = int.tryParse(m['distributed']!.text.trim()) ?? 0;
      final clothCost = double.tryParse(m['cloth_cost']!.text.trim()) ?? 0.0;
      final stitchCost = double.tryParse(m['stitching_cost']!.text.trim()) ?? 0.0;

      await _uniformRepo.saveActualDistribution(
        academicYearId: ayId,
        schoolId: _selectedSchoolId!,
        uniformItemId: uId,
        targetQty: target,
        oldStock: oldS,
        receivedQty: recv,
        distributedQty: dist,
        actualClothCost: clothCost,
        actualStitchingCost: stitchCost,
      );
    }

    await _loadDistributions();
    setState(() => _isSaving = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Actual Uniform Distributions & Costs Saved!'),
          backgroundColor: Colors.teal,
        ),
      );
    }
  }

  // --- BULK CHANGE COSTS MODAL ---
  void _showBulkCostDialog() {
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    final Map<int, TextEditingController> clothControllers = {};
    final Map<int, TextEditingController> stitchControllers = {};

    for (var item in _uniformItems) {
      final uId = item['id'] as int;
      final currentCloth = _controllers[uId]?['cloth_cost']?.text ?? '0';
      final currentStitch = _controllers[uId]?['stitching_cost']?.text ?? '0';
      clothControllers[uId] = TextEditingController(text: currentCloth);
      stitchControllers[uId] = TextEditingController(text: currentStitch);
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
                    Text('Bulk Change Uniform Material & Stitching Costs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    Text('Adjust actual fabric cost & tailoring contractor rates for this year', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 720,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Quick Adjust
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
                      const Spacer(),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), textStyle: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setDialogState(() {
                            for (var c in clothControllers.values) {
                              final v = double.tryParse(c.text) ?? 0.0;
                              c.text = (v * 1.05).toStringAsFixed(0);
                            }
                            for (var s in stitchControllers.values) {
                              final v = double.tryParse(s.text) ?? 0.0;
                              s.text = (v * 1.05).toStringAsFixed(0);
                            }
                          });
                        },
                        child: const Text('+5% All'),
                      ),
                      const SizedBox(width: 4),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), textStyle: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setDialogState(() {
                            for (var c in clothControllers.values) {
                              final v = double.tryParse(c.text) ?? 0.0;
                              c.text = (v * 1.10).toStringAsFixed(0);
                            }
                            for (var s in stitchControllers.values) {
                              final v = double.tryParse(s.text) ?? 0.0;
                              s.text = (v * 1.10).toStringAsFixed(0);
                            }
                          });
                        },
                        child: const Text('+10% All'),
                      ),
                      const SizedBox(width: 4),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), textStyle: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setDialogState(() {
                            for (var c in clothControllers.values) {
                              final v = double.tryParse(c.text) ?? 0.0;
                              c.text = (v * 0.95).toStringAsFixed(0);
                            }
                            for (var s in stitchControllers.values) {
                              final v = double.tryParse(s.text) ?? 0.0;
                              s.text = (v * 0.95).toStringAsFixed(0);
                            }
                          });
                        },
                        child: const Text('-5% All'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Table of uniform items with cloth and stitching cost columns
                Flexible(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 320),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade200),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _uniformItems.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, idx) {
                        final item = _uniformItems[idx];
                        final uId = item['id'] as int;
                        final clothCtrl = clothControllers[uId]!;
                        final stitchCtrl = stitchControllers[uId]!;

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
                                    Text('Code: ${item["code"]}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 120,
                                child: TextField(
                                  controller: clothCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  decoration: InputDecoration(
                                    labelText: 'Cloth (₹)',
                                    labelStyle: const TextStyle(fontSize: 11),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 120,
                                child: TextField(
                                  controller: stitchCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  decoration: InputDecoration(
                                    labelText: 'Stitching (₹)',
                                    labelStyle: const TextStyle(fontSize: 11),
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

                // Apply to all schools
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Apply these costs to ALL schools in the active academic year',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: const Text('Unchecking will only update the currently selected school.',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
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
              label: const Text('Apply & Save Costs'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
              onPressed: () async {
                final Map<int, ({double clothCost, double stitchingCost})> itemCosts = {};
                for (var item in _uniformItems) {
                  final id = item['id'] as int;
                  final c = double.tryParse(clothControllers[id]?.text.trim() ?? '') ?? 0.0;
                  final s = double.tryParse(stitchControllers[id]?.text.trim() ?? '') ?? 0.0;
                  itemCosts[id] = (clothCost: c, stitchingCost: s);
                }

                Navigator.pop(ctx);
                setState(() => _isLoading = true);

                await _uniformRepo.bulkUpdateActualUniformCosts(
                  academicYearId: ayId,
                  itemCosts: itemCosts,
                  applyToAllSchools: applyToAllSchools,
                  schoolId: _selectedSchoolId,
                );

                await _loadDistributions();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(applyToAllSchools
                          ? 'Actual uniform material & stitching costs updated across ALL schools!'
                          : 'Actual uniform material & stitching costs updated for selected school!'),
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
    if (_selectedUniformIds.isEmpty) return;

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
                'You have selected ${_selectedUniformIds.length} uniform item(s) for deletion.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              const Text(
                'This will remove actual distribution records, received uniform sets, and cloth/stitching cost entries for the selected items.',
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
              '⚠️ Are you ABSOLUTELY sure you want to permanently delete these ${_selectedUniformIds.length} uniform record(s)${allSchoolsDelete ? " across ALL SCHOOLS" : ""}?',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.redAccent),
            ),
            const SizedBox(height: 12),
            const Text(
              'This action CANNOT be undone. All distribution quantities, received sets, and actual cloth & stitching costs entered for these selected items will be deleted permanently.',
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
      final count = await _uniformRepo.bulkDeleteActualUniformDistributions(
        academicYearId: ayId,
        uniformItemIds: _selectedUniformIds.toList(),
        schoolId: _selectedSchoolId,
        allSchools: allSchoolsDelete,
      );

      _selectedUniformIds.clear();
      await _loadDistributions();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Successfully deleted $count actual uniform record(s).'),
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
        title: Text('Actual Uniforms & Tailoring (${ayProvider.activeYearName})'),
        backgroundColor: Colors.teal.shade800,
        foregroundColor: Colors.white,
        actions: [
          // Bulk Cost Change Button
          ElevatedButton.icon(
            onPressed: _showBulkCostDialog,
            icon: const Icon(Icons.flash_on, size: 16, color: Colors.amber),
            label: const Text('Bulk Change Costs'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade900,
              foregroundColor: Colors.white,
            ),
          ),
          const SizedBox(width: 8),

          // Bulk Delete Button
          if (_selectedUniformIds.isNotEmpty) ...[
            ElevatedButton.icon(
              onPressed: _handleBulkDelete,
              icon: const Icon(Icons.delete_sweep, size: 16),
              label: Text('Delete Selected (${_selectedUniformIds.length})'),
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
            label: const Text('Save Actual Uniforms'),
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
                  // School Selector & Selection Summary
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
                                  _selectedUniformIds.clear();
                                });
                                _loadDistributions();
                              }
                            },
                          ),
                        ),
                        if (_selectedUniformIds.isNotEmpty) ...[
                          const SizedBox(width: 16),
                          Chip(
                            avatar: const Icon(Icons.check_circle, size: 16, color: Colors.white),
                            label: Text('${_selectedUniformIds.length} Selected',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                            backgroundColor: Colors.teal.shade700,
                            deleteIcon: const Icon(Icons.close, size: 14, color: Colors.white),
                            onDeleted: () => setState(() => _selectedUniformIds.clear()),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Uniform Grid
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
                        8: FlexColumnWidth(1.2),
                      },
                      children: [
                        TableRow(
                          decoration: BoxDecoration(color: Colors.teal.shade50),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(4),
                              child: Checkbox(
                                value: _uniformItems.isNotEmpty && _selectedUniformIds.length == _uniformItems.length,
                                activeColor: Colors.teal,
                                onChanged: (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedUniformIds.addAll(_uniformItems.map((u) => u['id'] as int));
                                    } else {
                                      _selectedUniformIds.clear();
                                    }
                                  });
                                },
                              ),
                            ),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Uniform Item', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Old Stock', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Received Sets', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Distributed Sets', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Cloth Cost (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Stitching Cost (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Closing Stock', style: TextStyle(fontWeight: FontWeight.bold))),
                            const Padding(padding: EdgeInsets.all(8), child: Text('Total Spend (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                        ),
                        ..._uniformItems.map((item) {
                          final uId = item['id'] as int;
                          final m = _controllers[uId];
                          if (m == null) return const TableRow(children: []);

                          final isSelected = _selectedUniformIds.contains(uId);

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
                                        _selectedUniformIds.add(uId);
                                      } else {
                                        _selectedUniformIds.remove(uId);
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
                                    Text('Code: ${item["code"]}', style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                  ],
                                ),
                              ),
                              _buildCell(m['old_stock']!),
                              _buildCell(m['received']!),
                              _buildCell(m['distributed']!),
                              _buildCell(m['cloth_cost']!, isDecimal: true),
                              _buildCell(m['stitching_cost']!, isDecimal: true),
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
                                  listenable: Listenable.merge([m['cloth_cost']!, m['stitching_cost']!]),
                                  builder: (context, _) {
                                    final c = double.tryParse(m['cloth_cost']!.text.trim()) ?? 0.0;
                                    final s = double.tryParse(m['stitching_cost']!.text.trim()) ?? 0.0;
                                    return Text('₹${(c + s).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal));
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
