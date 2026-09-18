import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/actual_budget_repository.dart';
import '../../services/actual_budget_service.dart';
import '../../services/actual_import_service.dart';
import '../../services/actual_report_service.dart';
import '../../services/excel_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/dynamic_charts.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/stat_card.dart';

class ActualBudgetScreen extends StatefulWidget {
  const ActualBudgetScreen({super.key});

  @override
  State<ActualBudgetScreen> createState() => _ActualBudgetScreenState();
}

class _ActualBudgetScreenState extends State<ActualBudgetScreen> {
  final ActualBudgetRepository _budgetRepo = ActualBudgetRepository();
  final ActualBudgetService _budgetService = ActualBudgetService();
  final ActualImportService _importService = ActualImportService();
  final ActualReportService _reportService = ActualReportService();

  final _clothController = TextEditingController();
  final _stitchingController = TextEditingController();
  final _shoeController = TextEditingController();
  final _bagController = TextEditingController();
  final _ncertBooksController = TextEditingController();
  final _samacheerBooksController = TextEditingController();
  final _ncertNotesController = TextEditingController();
  final _samacheerNotesController = TextEditingController();

  ActualBudgetSummaryReport? _report;
  bool _isLoading = true;
  bool _isSaving = false;
  String _activeAyName = '';
  int? _activeAyId;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    if (_activeAyId != ayProvider.activeYearId) {
      _loadBudgetData();
    }
  }

  @override
  void dispose() {
    _clothController.dispose();
    _stitchingController.dispose();
    _shoeController.dispose();
    _bagController.dispose();
    _ncertBooksController.dispose();
    _samacheerBooksController.dispose();
    _ncertNotesController.dispose();
    _samacheerNotesController.dispose();
    super.dispose();
  }

  Future<void> _loadBudgetData() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    _activeAyId = ayId;
    _activeAyName = ayProvider.activeYearName;

    if (ayId != null) {
      final b = await _budgetRepo.getBudgetForAcademicYear(ayId);
      final r = await _budgetService.getBudgetSummary(ayId);

      if (b != null) {
        _clothController.text = b.clothBudget.toStringAsFixed(0);
        _stitchingController.text = b.stitchingBudget.toStringAsFixed(0);
        _shoeController.text = b.shoeBudget.toStringAsFixed(0);
        _bagController.text = b.bagBudget.toStringAsFixed(0);
        _ncertBooksController.text = b.ncertBooks.toStringAsFixed(0);
        _samacheerBooksController.text = b.samacheerBooks.toStringAsFixed(0);
        _ncertNotesController.text = b.ncertNotes.toStringAsFixed(0);
        _samacheerNotesController.text = b.samacheerNotes.toStringAsFixed(0);
      } else {
        _clothController.text = '0';
        _stitchingController.text = '0';
        _shoeController.text = '0';
        _bagController.text = '0';
        _ncertBooksController.text = '0';
        _samacheerBooksController.text = '0';
        _ncertNotesController.text = '0';
        _samacheerNotesController.text = '0';
      }

      if (mounted) {
        setState(() {
          _report = r;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _saveBudget() async {
    if (_activeAyId == null) return;

    setState(() => _isSaving = true);

    final cloth = double.tryParse(_clothController.text.trim()) ?? 0.0;
    final stitching = double.tryParse(_stitchingController.text.trim()) ?? 0.0;
    final shoe = double.tryParse(_shoeController.text.trim()) ?? 0.0;
    final bag = double.tryParse(_bagController.text.trim()) ?? 0.0;
    final ncertB = double.tryParse(_ncertBooksController.text.trim()) ?? 0.0;
    final samB = double.tryParse(_samacheerBooksController.text.trim()) ?? 0.0;
    final ncertN = double.tryParse(_ncertNotesController.text.trim()) ?? 0.0;
    final samN = double.tryParse(_samacheerNotesController.text.trim()) ?? 0.0;

    await _budgetRepo.saveBudgetAllocations(
      academicYearId: _activeAyId!,
      clothBudget: cloth,
      stitchingBudget: stitching,
      shoeBudget: shoe,
      bagBudget: bag,
      ncertBooks: ncertB,
      samacheerBooks: samB,
      ncertNotes: ncertN,
      samacheerNotes: samN,
    );

    await _loadBudgetData();
    setState(() => _isSaving = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Actual Budget successfully updated and verified!'),
          backgroundColor: Colors.teal,
        ),
      );
    }
  }

  String _formatCurrency(double val) {
    if (val.abs() >= 10000000) {
      return '₹ ${(val / 10000000).toStringAsFixed(2)} Cr';
    } else if (val.abs() >= 100000) {
      return '₹ ${(val / 100000).toStringAsFixed(2)} Lakh';
    }
    return '₹ ${val.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = double.tryParse(_clothController.text) ?? 0.0;
    final s = double.tryParse(_stitchingController.text) ?? 0.0;
    final sh = double.tryParse(_shoeController.text) ?? 0.0;
    final bg = double.tryParse(_bagController.text) ?? 0.0;
    final nb = double.tryParse(_ncertBooksController.text) ?? 0.0;
    final sb = double.tryParse(_samacheerBooksController.text) ?? 0.0;
    final nn = double.tryParse(_ncertNotesController.text) ?? 0.0;
    final sn = double.tryParse(_samacheerNotesController.text) ?? 0.0;
    final totalAllocated = c + s + sh + bg + nb + sb + nn + sn;

    final rep = _report;
    final totalSpend = rep?.totalActualExpenditure ?? 0.0;
    final remainingBudget = totalAllocated - totalSpend;
    final double utilizationPct = totalAllocated > 0 ? ((totalSpend / totalAllocated) * 100).clamp(0.0, 999.0) : 0.0;
    final isExceeded = totalSpend > totalAllocated;

    final barGroups = (rep?.moduleBreakdowns ?? []).map((mb) {
      final label = mb.moduleName.length > 10 ? '${mb.moduleName.substring(0, 8)}..' : mb.moduleName;
      return BarGroup(
        label: label,
        values: [mb.allocatedBudget, mb.actualExpenditure],
      );
    }).toList();

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DashboardHeader(
                    title: 'Global Scheme Budget & Financial Sanctions Management',
                    subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • STATE SCHEME FINANCIAL APPROPRIATIONS',
                    contextText: 'Session: $_activeAyName • State Government Sanctioned Outlays vs Verified Physical Invoices',
                    statusBadgeText: 'ACTUAL SANCTIONS',
                    statusBadgeColor: Colors.teal,
                    accentBarColor: Colors.teal,
                    leadingIcon: const Icon(Icons.verified_user_outlined, color: Colors.white, size: 24),
                    actions: [
                      PrintShareStatisticsButton(
                        onGetPayload: () {
                          final modBudgets = _report?.moduleBreakdowns ?? [];
                          final totAlloc = _report?.totalAllocatedBudget ?? 0.0;
                          final totExp = _report?.totalActualExpenditure ?? 0.0;
                          final totRem = _report?.remainingBudget ?? 0.0;
                          final totExc = _report?.excessBudget ?? 0.0;

                          return StatisticsPrintPayload(
                            title: 'Actual Scheme Financial Outlays, Expenditure & Variance Statistics',
                            subtitle: 'Directorate of School Education, Puducherry',
                            academicYearName: _activeAyName,
                            modeName: 'Actual Sanction vs Expenditure',
                            kpis: [
                              StatisticMetricItem(
                                label: 'Total Sanctioned Budget',
                                value: StatisticsPrintService.formatCurrency(totAlloc),
                                subtitle: 'Verified Financial Ceiling',
                              ),
                              StatisticMetricItem(
                                label: 'Actual State Expenditure',
                                value: StatisticsPrintService.formatCurrency(totExp),
                                subtitle: 'Disbursed Invoices',
                              ),
                              StatisticMetricItem(
                                label: 'Net Fund Savings / Remaining',
                                value: StatisticsPrintService.formatCurrency(totRem),
                                subtitle: totExc > 0 ? 'Excess: ₹${totExc.toStringAsFixed(0)}' : 'Fiscal Savings',
                              ),
                              StatisticMetricItem(
                                label: 'Budget Utilization Rate',
                                value: totAlloc > 0 ? '${(totExp / totAlloc * 100).toStringAsFixed(1)}%' : '0.0%',
                                subtitle: 'State Fund Absorption',
                              ),
                            ],
                            tableHeaders: const [
                              'Scheme Component Head',
                              'Sanctioned Budget (₹)',
                              'Actual Expenditure (₹)',
                              'Fiscal Variance (₹)',
                              'Utilization %',
                              'Audit State',
                            ],
                            tableRows: modBudgets.map((mb) {
                              final variance = mb.actualExpenditure - mb.allocatedBudget;
                              final util = mb.allocatedBudget > 0 ? (mb.actualExpenditure / mb.allocatedBudget * 100).toStringAsFixed(1) : '0.0';
                              return [
                                mb.moduleName,
                                StatisticsPrintService.formatCurrency(mb.allocatedBudget),
                                StatisticsPrintService.formatCurrency(mb.actualExpenditure),
                                StatisticsPrintService.formatCurrency(variance),
                                '$util%',
                                mb.actualExpenditure <= mb.allocatedBudget ? 'Within Budget' : 'Budget Overrun',
                              ];
                            }).toList(),
                            grandTotalRow: [
                              'CONSOLIDATED TOTAL',
                              StatisticsPrintService.formatCurrency(totAlloc),
                              StatisticsPrintService.formatCurrency(totExp),
                              StatisticsPrintService.formatCurrency(totExp - totAlloc),
                              totAlloc > 0 ? '${(totExp / totAlloc * 100).toStringAsFixed(1)}%' : '0.0%',
                              totExp <= totAlloc ? 'FISCAL SAVINGS' : 'OVERRUN',
                            ],
                            notes: 'Official financial reconciliation between sanctioned outlays and verified contractor/vendor disbursements.',
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: _isSaving ? null : _saveBudget,
                        icon: _isSaving
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.save_outlined, size: 16),
                        label: const Text('Save Actual Budget'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ExcelActionToolbar(
                    title: 'Actual Scheme Budgets & Sanctions Operations',
                    onGenerateTemplate: () => _reportService.generateActualBudgetTemplate(),
                    onImportExcel: (path) async {
                      if (_activeAyId == null) {
                        return ExcelImportResult(
                          totalRowsProcessed: 0,
                          rowsFailed: 1,
                          errorMessages: ['No active session selected.'],
                        );
                      }
                      final res = await _importService.importActualBudgetAllocations(
                        filePath: path,
                        academicYearId: _activeAyId!,
                      );
                      await _loadBudgetData();
                      return ExcelImportResult(
                        totalRowsProcessed: res.totalRowsProcessed,
                        rowsInsertedOrUpdated: res.rowsInsertedOrUpdated,
                        rowsFailed: res.rowsFailed,
                        errorMessages: res.errorMessages,
                      );
                    },
                    onExportData: () => _reportService.exportActualBudgetExcel(
                      academicYearId: _activeAyId ?? 1,
                      academicYearName: _activeAyName,
                    ),
                    onRefresh: _loadBudgetData,
                  ),
                  const SizedBox(height: 20),

                  // 4 Stat Cards
                  Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          title: 'TOTAL SANCTIONED BUDGET',
                          value: _formatCurrency(totalAllocated),
                          subtitle: 'Verified Financial Ceiling',
                          icon: Icons.account_balance_outlined,
                          iconColor: Colors.teal,
                          accentColor: Colors.teal.shade50,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: StatCard(
                          title: 'ACTUAL EXPENDITURE',
                          value: _formatCurrency(totalSpend),
                          subtitle: 'Verified Disbursed Invoices',
                          icon: Icons.payments_outlined,
                          iconColor: Colors.indigo,
                          accentColor: Colors.indigo.shade50,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: StatCard(
                          title: isExceeded ? 'BUDGET OVERRUN' : 'REMAINING SANCTION',
                          value: _formatCurrency(remainingBudget.abs()),
                          subtitle: isExceeded ? '⚠️ Overrun Detected' : 'Available Unspent Balance',
                          icon: isExceeded ? Icons.warning_amber_outlined : Icons.savings_outlined,
                          iconColor: isExceeded ? Colors.red : Colors.green,
                          accentColor: isExceeded ? Colors.red.shade50 : Colors.green.shade50,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: StatCard(
                          title: 'UTILIZATION RATIO',
                          value: '${utilizationPct.toStringAsFixed(1)}%',
                          subtitle: 'Target: 100.0% Allocation',
                          icon: Icons.pie_chart_outline,
                          iconColor: Colors.deepPurple,
                          accentColor: Colors.deepPurple.shade50,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Dynamic Charts: Scheme Spend Bar Chart + Scheme Breakdown Donut Chart
                  if (barGroups.isNotEmpty) ...[
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Actual Financial Outlays & Module Spend Analytics',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                          ),
                        ),
                        MultiGraphPageExportButton(
                          pageTitle: 'Actual Budget Expenditure Analytics',
                          academicYearName: _activeAyName,
                          getAvailableGraphs: () {
                            return [
                              StatisticsPrintPayload(
                                title: '📊 Module-Wise Sanctioned Budget vs Actual Spend',
                                subtitle: 'Directorate of School Education, Puducherry',
                                academicYearName: _activeAyName,
                                modeName: 'Actual Expenditure Verification',
                                tableHeaders: const ['Module / Scheme', 'Sanctioned Allocation (₹)', 'Actual Spend (₹)'],
                                tableRows: (rep?.moduleBreakdowns ?? []).map((mb) {
                                  return [
                                    mb.moduleName,
                                    StatisticsPrintService.formatCurrency(mb.allocatedBudget),
                                    StatisticsPrintService.formatCurrency(mb.actualExpenditure),
                                  ];
                                }).toList(),
                                grandTotalRow: [
                                  'GRAND TOTAL EXPENDITURE',
                                  StatisticsPrintService.formatCurrency(totalAllocated),
                                  StatisticsPrintService.formatCurrency(totalSpend),
                                ],
                              ),
                              StatisticsPrintPayload(
                                title: '🍩 Verified Outlay Distribution Across Schemes',
                                subtitle: 'Directorate of School Education, Puducherry',
                                academicYearName: _activeAyName,
                                modeName: 'Scheme Spend Distribution',
                                kpis: [
                                  StatisticMetricItem(
                                    label: 'Total Actual Expenditure',
                                    value: StatisticsPrintService.formatCurrency(totalSpend),
                                  ),
                                ],
                                tableHeaders: const ['Scheme Component', 'Actual Outlay (₹)', 'Spend Percentage'],
                                tableRows: (rep?.moduleBreakdowns ?? []).map((mb) {
                                  return [
                                    mb.moduleName,
                                    StatisticsPrintService.formatCurrency(mb.actualExpenditure),
                                    '${totalSpend > 0 ? (mb.actualExpenditure / totalSpend * 100).toStringAsFixed(1) : "0"}%',
                                  ];
                                }).toList(),
                                grandTotalRow: [
                                  'CONSOLIDATED TOTAL',
                                  StatisticsPrintService.formatCurrency(totalSpend),
                                  '100.0%',
                                ],
                              ),
                            ];
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: DynamicBarChart(
                            title: '📊 Module-Wise Sanctioned Budget vs Actual Spend',
                            unit: '₹',
                            seriesNames: const ['Sanctioned Allocation', 'Actual Spend'],
                            seriesColors: [Colors.indigo.shade400, Colors.teal.shade700],
                            groups: barGroups,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 5,
                          child: DynamicDonutChart(
                            title: '🍩 Verified Outlay Distribution Across Schemes',
                            centerText: _formatCurrency(totalSpend),
                            centerSubtext: 'Total Actual Spend',
                            segments: (rep?.moduleBreakdowns ?? []).map((mb) {
                              Color c = Colors.teal;
                              if (mb.moduleName.contains('NCERT')) c = Colors.indigo.shade600;
                              if (mb.moduleName.contains('Samacheer')) c = Colors.teal.shade600;
                              if (mb.moduleName.contains('Cloth')) c = Colors.deepPurple.shade600;
                              if (mb.moduleName.contains('Tailor') || mb.moduleName.contains('Stitch')) c = Colors.orange.shade700;
                              if (mb.moduleName.contains('Note')) c = Colors.pink.shade600;

                              return ChartSegment(
                                label: mb.moduleName,
                                value: mb.actualExpenditure,
                                color: c,
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Scheme Budget Sanction Input Cards Grid
                  Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.edit_note_outlined, color: Colors.teal),
                              SizedBox(width: 10),
                              Text(
                                'State Government Scheme Budget Sanction Allocation Entry',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textMain),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          GridView.count(
                            crossAxisCount: 4,
                            shrinkWrap: true,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 14,
                            childAspectRatio: 2.0,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              _buildBudgetField('Uniform Cloth Procurement Fund', _clothController, Icons.texture_outlined),
                              _buildBudgetField('Tailoring & Stitching Charges Fund', _stitchingController, Icons.content_cut_outlined),
                              _buildBudgetField('Shoe Procurement Fund', _shoeController, Icons.snowshoeing_outlined),
                              _buildBudgetField('School Bag Procurement Fund', _bagController, Icons.backpack_outlined),
                              _buildBudgetField('NCERT Textbooks Printing & Purchase', _ncertBooksController, Icons.menu_book_outlined),
                              _buildBudgetField('Samacheer Kalvi Textbooks Scheme', _samacheerBooksController, Icons.auto_stories_outlined),
                              _buildBudgetField('NCERT Pattern Notebooks Scheme', _ncertNotesController, Icons.book_outlined),
                              _buildBudgetField('Samacheer Pattern Notebooks Scheme', _samacheerNotesController, Icons.menu_book),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Variance & Audit Breakdown Table
                  Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.account_balance_wallet_outlined, color: Colors.teal),
                              SizedBox(width: 10),
                              Text(
                                'Actual Module-Wise Expenditure vs Sanctioned Budget Audit',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textMain),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Table(
                            border: TableBorder.all(color: Colors.grey.shade200),
                            children: [
                              TableRow(
                                decoration: BoxDecoration(color: Colors.teal.shade50),
                                children: const [
                                  Padding(padding: EdgeInsets.all(10), child: Text('Scheme Head', style: TextStyle(fontWeight: FontWeight.bold))),
                                  Padding(padding: EdgeInsets.all(10), child: Text('Allocated Budget (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                                  Padding(padding: EdgeInsets.all(10), child: Text('Actual Spend (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                                  Padding(padding: EdgeInsets.all(10), child: Text('Remaining / (Overrun) (₹)', style: TextStyle(fontWeight: FontWeight.bold))),
                                  Padding(padding: EdgeInsets.all(10), child: Text('Utilization %', style: TextStyle(fontWeight: FontWeight.bold))),
                                  Padding(padding: EdgeInsets.all(10), child: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                                ],
                              ),
                              ...(rep?.moduleBreakdowns ?? []).map((mb) {
                                final isOver = mb.isExceeded;
                                return TableRow(
                                  children: [
                                    Padding(padding: const EdgeInsets.all(10), child: Text(mb.moduleName, style: const TextStyle(fontWeight: FontWeight.w600))),
                                    Padding(padding: const EdgeInsets.all(10), child: Text(_formatCurrency(mb.allocatedBudget))),
                                    Padding(padding: const EdgeInsets.all(10), child: Text(_formatCurrency(mb.actualExpenditure), style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold))),
                                    Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Text(
                                        '${isOver ? "-" : ""}${_formatCurrency(isOver ? mb.excess : mb.remaining)}',
                                        style: TextStyle(color: isOver ? Colors.red.shade700 : Colors.green.shade700, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    Padding(padding: const EdgeInsets.all(10), child: Text('${mb.percentageUtilized.toStringAsFixed(1)}%')),
                                    Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: isOver ? Colors.red.shade50 : Colors.green.shade50,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          isOver ? '⚠️ OVERRUN' : '✓ SAFE',
                                          style: TextStyle(color: isOver ? Colors.red.shade800 : Colors.green.shade800, fontSize: 11, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildBudgetField(String title, TextEditingController ctrl, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: Colors.teal),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textMain),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            onChanged: (val) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              prefixText: '₹ ',
              prefixStyle: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
              contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
