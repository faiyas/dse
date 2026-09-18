import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../services/actual_report_service.dart';
import '../../services/actual_stock_service.dart';
import '../../widgets/dashboard/dashboard_header.dart';

class ActualStockScreen extends StatefulWidget {
  const ActualStockScreen({super.key});

  @override
  State<ActualStockScreen> createState() => _ActualStockScreenState();
}

class _ActualStockScreenState extends State<ActualStockScreen> {
  final ActualStockService _stockService = ActualStockService();
  final ActualReportService _reportService = ActualReportService();

  List<ActualStockSummaryItem> _stockItems = [];
  String _selectedMaterialType = 'ALL';
  bool _isLoading = true;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _loadStockSummary();
  }

  Future<void> _loadStockSummary() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;

    if (ayId != null) {
      final items = await _stockService.calculateActualStockSummary(ayId);
      if (mounted) {
        setState(() {
          _stockItems = items;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _exportToExcel() async {
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    setState(() => _isExporting = true);
    try {
      final path = await _reportService.exportActualStockLedgerExcel(
        academicYearId: ayId,
        academicYearName: ayProvider.activeYearName,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Stock Ledger exported successfully to: $path'),
            backgroundColor: Colors.teal,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ayProvider = Provider.of<AcademicYearProvider>(context);

    final filteredItems = _stockItems.where((i) {
      if (_selectedMaterialType == 'ALL') return true;
      return i.materialType == _selectedMaterialType;
    }).toList();

    int totalOpening = 0;
    int totalRecv = 0;
    int totalDist = 0;
    int totalClosing = 0;

    for (var i in filteredItems) {
      totalOpening += i.openingStock;
      totalRecv += i.receivedQuantity;
      totalDist += i.distributedQuantity;
      totalClosing += i.closingStock;
    }

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DashboardHeader(
                    title: 'Actual Material Inventory Stock Ledger',
                    subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • PHYSICAL CLOSING INVENTORY & CARRYOVER AUDIT',
                    contextText: 'Session: ${ayProvider.activeYearName} • Physical Reconciliation of Received vs Issued Quantities',
                    statusBadgeText: 'PHYSICAL INVENTORY AUDIT',
                    statusBadgeColor: Colors.teal,
                    accentBarColor: Colors.teal,
                    leadingIcon: const Icon(Icons.inventory_2_outlined, color: Colors.white, size: 24),
                    actions: [
                      ElevatedButton.icon(
                        onPressed: _isExporting ? null : _exportToExcel,
                        icon: _isExporting
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.file_download_outlined, size: 16),
                        label: const Text('Export Stock Ledger (.xlsx)'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // KPI Summary Bar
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
                        _buildStatColumn('Total Opening Stock', '$totalOpening', Colors.indigo.shade700),
                        _buildStatColumn('Total Received Stock', '$totalRecv', Colors.teal.shade700),
                        _buildStatColumn('Total Distributed Out', '$totalDist', Colors.orange.shade800),
                        _buildStatColumn('Total Physical Closing Stock', '$totalClosing', Colors.deepPurple.shade700),
                        DropdownButton<String>(
                          value: _selectedMaterialType,
                          items: const [
                            DropdownMenuItem(value: 'ALL', child: Text('All Materials')),
                            DropdownMenuItem(value: 'NCERT_BOOK', child: Text('NCERT Books')),
                            DropdownMenuItem(value: 'SAMACHEER_BOOK', child: Text('Samacheer Books')),
                            DropdownMenuItem(value: 'NOTEBOOK', child: Text('Notebooks')),
                            DropdownMenuItem(value: 'UNIFORM_ITEM', child: Text('Uniform Apparel')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedMaterialType = val);
                            }
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Stock Table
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
                        0: FlexColumnWidth(2.5),
                        1: FlexColumnWidth(1.2),
                        2: FlexColumnWidth(1.5),
                        3: FlexColumnWidth(1.2),
                        4: FlexColumnWidth(1.2),
                        5: FlexColumnWidth(1.2),
                        6: FlexColumnWidth(1.2),
                        7: FlexColumnWidth(1.2),
                      },
                      children: [
                        TableRow(
                          decoration: BoxDecoration(color: Colors.teal.shade50),
                          children: const [
                            Padding(padding: EdgeInsets.all(8), child: Text('Material Name & Code', style: TextStyle(fontWeight: FontWeight.bold))),
                            Padding(padding: EdgeInsets.all(8), child: Text('Category', style: TextStyle(fontWeight: FontWeight.bold))),
                            Padding(padding: EdgeInsets.all(8), child: Text('Stock Source', style: TextStyle(fontWeight: FontWeight.bold))),
                            Padding(padding: EdgeInsets.all(8), child: Text('Opening Stock', style: TextStyle(fontWeight: FontWeight.bold))),
                            Padding(padding: EdgeInsets.all(8), child: Text('Received In', style: TextStyle(fontWeight: FontWeight.bold))),
                            Padding(padding: EdgeInsets.all(8), child: Text('Distributed Out', style: TextStyle(fontWeight: FontWeight.bold))),
                            Padding(padding: EdgeInsets.all(8), child: Text('Closing Stock', style: TextStyle(fontWeight: FontWeight.bold))),
                            Padding(padding: EdgeInsets.all(8), child: Text('Shortage', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                        ),
                        ...filteredItems.map((item) {
                          final isCarriedForward = item.stockSource == 'CARRIED_FORWARD';

                          return TableRow(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                    Text(item.code, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                  ],
                                ),
                              ),
                              Padding(padding: const EdgeInsets.all(8), child: Text(item.materialType, style: const TextStyle(fontSize: 12))),
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isCarriedForward ? Colors.teal.shade50 : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: isCarriedForward ? Colors.teal.shade200 : Colors.grey.shade300),
                                  ),
                                  child: Text(
                                    item.stockSource,
                                    style: TextStyle(
                                      color: isCarriedForward ? Colors.teal.shade900 : Colors.black87,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              Padding(padding: const EdgeInsets.all(8), child: Text('${item.openingStock}', style: const TextStyle(fontWeight: FontWeight.bold))),
                              Padding(padding: const EdgeInsets.all(8), child: Text('${item.receivedQuantity}', style: const TextStyle(color: Colors.teal))),
                              Padding(padding: const EdgeInsets.all(8), child: Text('${item.distributedQuantity}', style: const TextStyle(color: Colors.orange))),
                              Padding(padding: const EdgeInsets.all(8), child: Text('${item.closingStock}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurple))),
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  item.shortage > 0 ? '${item.shortage}' : '0',
                                  style: TextStyle(
                                    color: item.shortage > 0 ? Colors.red.shade700 : Colors.grey,
                                    fontWeight: item.shortage > 0 ? FontWeight.bold : FontWeight.normal,
                                  ),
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

  Widget _buildStatColumn(String title, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}
