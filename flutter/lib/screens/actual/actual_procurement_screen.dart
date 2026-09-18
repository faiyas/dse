import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/actual_procurement_repository.dart';
import '../../widgets/two_step_delete_dialog.dart';

class ActualProcurementScreen extends StatefulWidget {
  const ActualProcurementScreen({super.key});

  @override
  State<ActualProcurementScreen> createState() => _ActualProcurementScreenState();
}

class _ActualProcurementScreenState extends State<ActualProcurementScreen> {
  final ActualProcurementRepository _procRepo = ActualProcurementRepository();
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  List<ActualProcurementModel> _procurements = [];
  final Set<int> _selectedIds = {};
  double _totalSpend = 0.0;
  String _filterMaterial = 'ALL';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProcurements();
  }

  Future<void> _loadProcurements() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;

    if (ayId != null) {
      final list = await _procRepo.getProcurementsForYear(
        academicYearId: ayId,
        materialType: _filterMaterial == 'ALL' ? null : _filterMaterial,
      );
      final total = await _procRepo.getTotalProcurementSpend(ayId);

      if (mounted) {
        setState(() {
          _procurements = list;
          _totalSpend = total;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showAddProcurementDialog() async {
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    final db = await _dbHelper.database;
    final textbooks = await db.query('textbooks');
    final notebooks = await db.query('notebook_items');
    final uniforms = await db.query('uniform_items');

    String selectedType = 'NCERT_BOOK';
    int? selectedItemId;
    String selectedItemName = '';
    String selectedItemCode = '';

    final sanctionedCtrl = TextEditingController(text: '1000');
    final procuredCtrl = TextEditingController(text: '1000');
    final receivedCtrl = TextEditingController(text: '1000');
    final rateCtrl = TextEditingController(text: '50.0');
    final vendorCtrl = TextEditingController(text: 'Government Press / Authorized Vendor');
    final invoiceCtrl = TextEditingController(text: 'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          List<Map<String, dynamic>> itemsList = [];
          if (selectedType == 'NCERT_BOOK' || selectedType == 'SAMACHEER_BOOK') {
            itemsList = textbooks.where((t) {
              final syl = (t['syllabus'] as String?) ?? 'NCERT';
              return selectedType == 'NCERT_BOOK'
                  ? syl.toUpperCase().contains('NCERT')
                  : syl.toUpperCase().contains('SAMACHEER');
            }).toList();
          } else if (selectedType == 'NOTEBOOK') {
            itemsList = notebooks;
          } else if (selectedType == 'UNIFORM_CLOTH') {
            itemsList = uniforms;
          }

          if (selectedItemId == null && itemsList.isNotEmpty) {
            selectedItemId = itemsList.first['id'] as int;
            selectedItemName = (itemsList.first['name'] as String?) ?? '';
            selectedItemCode = (itemsList.first['code'] as String?) ?? '';
            rateCtrl.text = (itemsList.first['rate'] as num? ?? 50.0).toStringAsFixed(2);
          }

          return AlertDialog(
            title: const Text('Record Actual Purchase Order / Shipment Receipt'),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      value: selectedType,
                      decoration: const InputDecoration(labelText: 'Material Category'),
                      items: const [
                        DropdownMenuItem(value: 'NCERT_BOOK', child: Text('NCERT Textbook')),
                        DropdownMenuItem(value: 'SAMACHEER_BOOK', child: Text('Samacheer Textbook')),
                        DropdownMenuItem(value: 'NOTEBOOK', child: Text('Notebook')),
                        DropdownMenuItem(value: 'UNIFORM_CLOTH', child: Text('Uniform Apparel / Cloth')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            selectedType = val;
                            selectedItemId = null;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: selectedItemId,
                      decoration: const InputDecoration(labelText: 'Select Specific Item / Book'),
                      items: itemsList.map((i) {
                        return DropdownMenuItem<int>(
                          value: i['id'] as int,
                          child: Text('${i["name"]} (${i["code"]})'),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          final match = itemsList.where((i) => i['id'] == val).firstOrNull;
                          if (match != null) {
                            setDialogState(() {
                              selectedItemId = val;
                              selectedItemName = (match['name'] as String?) ?? '';
                              selectedItemCode = (match['code'] as String?) ?? '';
                              rateCtrl.text = (match['rate'] as num? ?? 50.0).toStringAsFixed(2);
                            });
                          }
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: sanctionedCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Sanctioned Qty'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: procuredCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Procured Qty'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: receivedCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Received Qty'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: rateCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Actual Unit Price (₹)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: vendorCtrl,
                      decoration: const InputDecoration(labelText: 'Vendor / Supplier Name'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: invoiceCtrl,
                      decoration: const InputDecoration(labelText: 'Invoice / Challan Reference'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () async {
                  if (selectedItemId != null) {
                    final sq = int.tryParse(sanctionedCtrl.text.trim()) ?? 0;
                    final pq = int.tryParse(procuredCtrl.text.trim()) ?? 0;
                    final rq = int.tryParse(receivedCtrl.text.trim()) ?? 0;
                    final ur = double.tryParse(rateCtrl.text.trim()) ?? 0.0;

                    await _procRepo.addProcurement(
                      academicYearId: ayId,
                      materialType: selectedType,
                      itemId: selectedItemId!,
                      itemName: selectedItemName,
                      itemCode: selectedItemCode,
                      sanctionedQuantity: sq,
                      procuredQuantity: pq,
                      receivedQuantity: rq,
                      unitRate: ur,
                      vendorName: vendorCtrl.text.trim(),
                      invoiceNumber: invoiceCtrl.text.trim(),
                    );

                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadProcurements();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade800,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Save Procurement Entry'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ayProvider = Provider.of<AcademicYearProvider>(context);

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(
        title: Text('Actual Procurement & Receipts (${ayProvider.activeYearName})'),
        backgroundColor: Colors.teal.shade800,
        foregroundColor: Colors.white,
        actions: [
          ElevatedButton.icon(
            onPressed: _showAddProcurementDialog,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('New Procurement Order'),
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
                  // KPI Bar
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Total Procurement Invoices Value', style: TextStyle(color: Colors.grey, fontSize: 13)),
                            const SizedBox(height: 4),
                            Text('₹${_totalSpend.toStringAsFixed(0)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.teal)),
                          ],
                        ),
                        Row(
                          children: [
                            if (_selectedIds.isNotEmpty) ...[
                              Chip(
                                avatar: const Icon(Icons.check_circle, size: 16, color: Colors.white),
                                label: Text(
                                  '${_selectedIds.length} Selected',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                                backgroundColor: Colors.teal.shade700,
                                deleteIcon: const Icon(Icons.close, size: 14, color: Colors.white),
                                onDeleted: () => setState(() => _selectedIds.clear()),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                onPressed: () async {
                                  final confirmed = await TwoStepDeleteDialog.show(
                                    context: context,
                                    count: _selectedIds.length,
                                    itemType: 'Procurement Order',
                                    onDelete: () async {
                                      await _procRepo.bulkDeleteProcurements(_selectedIds.toList());
                                      setState(() => _selectedIds.clear());
                                      await _loadProcurements();
                                    },
                                  );
                                  if (confirmed && mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Successfully deleted ${_selectedIds.length} procurement order(s).'),
                                        backgroundColor: Colors.red.shade700,
                                      ),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.delete_sweep, size: 16),
                                label: Text('Delete Selected (${_selectedIds.length})'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red.shade700,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 16),
                            ],
                            const Text('Filter Material: ', style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(width: 8),
                            DropdownButton<String>(
                              value: _filterMaterial,
                              items: const [
                                DropdownMenuItem(value: 'ALL', child: Text('All Materials')),
                                DropdownMenuItem(value: 'NCERT_BOOK', child: Text('NCERT Books')),
                                DropdownMenuItem(value: 'SAMACHEER_BOOK', child: Text('Samacheer Books')),
                                DropdownMenuItem(value: 'NOTEBOOK', child: Text('Notebooks')),
                                DropdownMenuItem(value: 'UNIFORM_CLOTH', child: Text('Uniform Apparel')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _filterMaterial = val);
                                  _loadProcurements();
                                }
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Procurements List
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: _procurements.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(40),
                              child: Text('No actual procurement records entered yet. Click "New Procurement Order" above.'),
                            ),
                          )
                        : Table(
                            border: TableBorder.all(color: Colors.grey.shade200),
                            children: [
                              TableRow(
                                decoration: BoxDecoration(color: Colors.teal.shade50),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Checkbox(
                                      value: _procurements.isNotEmpty && _selectedIds.length == _procurements.length,
                                      activeColor: Colors.teal,
                                      onChanged: (val) {
                                        setState(() {
                                          if (val == true) {
                                            _selectedIds.addAll(_procurements.map((p) => p.id));
                                          } else {
                                            _selectedIds.clear();
                                          }
                                        });
                                      },
                                    ),
                                  ),
                                  const Padding(padding: EdgeInsets.all(8), child: Text('Item / Book Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                  const Padding(padding: EdgeInsets.all(8), child: Text('Category', style: TextStyle(fontWeight: FontWeight.bold))),
                                  const Padding(padding: EdgeInsets.all(8), child: Text('Procured Qty', style: TextStyle(fontWeight: FontWeight.bold))),
                                  const Padding(padding: EdgeInsets.all(8), child: Text('Received Qty', style: TextStyle(fontWeight: FontWeight.bold))),
                                  const Padding(padding: EdgeInsets.all(8), child: Text('Unit Rate (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                                  const Padding(padding: EdgeInsets.all(8), child: Text('Total Cost (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                                  const Padding(padding: EdgeInsets.all(8), child: Text('Invoice & Vendor', style: TextStyle(fontWeight: FontWeight.bold))),
                                ],
                              ),
                              ..._procurements.map((p) {
                                final isSel = _selectedIds.contains(p.id);
                                return TableRow(
                                  decoration: isSel ? BoxDecoration(color: Colors.teal.shade50.withValues(alpha: 0.5)) : null,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Checkbox(
                                        value: isSel,
                                        activeColor: Colors.teal,
                                        onChanged: (val) {
                                          setState(() {
                                            if (val == true) {
                                              _selectedIds.add(p.id);
                                            } else {
                                              _selectedIds.remove(p.id);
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
                                          Text(p.itemName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                          Text(p.itemCode, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                        ],
                                      ),
                                    ),
                                    Padding(padding: const EdgeInsets.all(8), child: Text(p.materialType, style: const TextStyle(fontSize: 12))),
                                    Padding(padding: const EdgeInsets.all(8), child: Text('${p.procuredQuantity}')),
                                    Padding(padding: const EdgeInsets.all(8), child: Text('${p.receivedQuantity}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal))),
                                    Padding(padding: const EdgeInsets.all(8), child: Text('₹${p.unitRate.toStringAsFixed(2)}')),
                                    Padding(padding: const EdgeInsets.all(8), child: Text('₹${p.totalCost.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p.invoiceNumber ?? 'N/A', style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12)),
                                          Text(p.vendorName ?? 'N/A', style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                        ],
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
}
