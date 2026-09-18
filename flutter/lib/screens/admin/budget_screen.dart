import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/budget_repository.dart';
import '../../services/excel_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/dynamic_charts.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/stat_card.dart';
import '../reports/procurement_budget_screen.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  final BudgetRepository _budgetRepo = BudgetRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final ExcelService _excelService = ExcelService();

  int? _activeAyId;
  String _activeAyName = '';
  List<AcademicYear> _academicYears = [];
  bool _isLoading = true;
  bool _isSaved = false;

  final _clothController = TextEditingController();
  final _stitchingController = TextEditingController();
  final _shoeController = TextEditingController();
  final _bagController = TextEditingController();
  final _ncertBooksController = TextEditingController();
  final _samacheerBooksController = TextEditingController();
  final _ncertNotesController = TextEditingController();
  final _samacheerNotesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadBudgets();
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

  Future<void> _loadBudgets([int? selectedAyId]) async {
    setState(() => _isLoading = true);
    final years = await _ayRepo.getAllAcademicYears();
    _academicYears = years;

    AcademicYear? ay;
    if (selectedAyId != null) {
      ay = years.where((y) => y.id == selectedAyId).firstOrNull;
    }
    ay ??= await _ayRepo.getActiveAcademicYear() ?? years.firstOrNull;

    if (ay != null) {
      _activeAyId = ay.id;
      _activeAyName = ay.name;
      final b = await _budgetRepo.getBudgetForAcademicYear(ay.id);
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
    }
    setState(() => _isLoading = false);
  }

  void _saveBudgets() async {
    if (_activeAyId == null) return;
    final cloth = double.tryParse(_clothController.text.trim()) ?? 0.0;
    final stitching = double.tryParse(_stitchingController.text.trim()) ?? 0.0;
    final shoe = double.tryParse(_shoeController.text.trim()) ?? 0.0;
    final bag = double.tryParse(_bagController.text.trim()) ?? 0.0;
    final ncertB = double.tryParse(_ncertBooksController.text.trim()) ?? 0.0;
    final samacheerB =
        double.tryParse(_samacheerBooksController.text.trim()) ?? 0.0;
    final ncertN = double.tryParse(_ncertNotesController.text.trim()) ?? 0.0;
    final samacheerN =
        double.tryParse(_samacheerNotesController.text.trim()) ?? 0.0;

    await _budgetRepo.saveBudgetAllocations(
      academicYearId: _activeAyId!,
      clothBudget: cloth,
      stitchingBudget: stitching,
      shoeBudget: shoe,
      bagBudget: bag,
      ncertBooks: ncertB,
      samacheerBooks: samacheerB,
      ncertNotes: ncertN,
      samacheerNotes: samacheerN,
    );

    setState(() => _isSaved = true);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isSaved = false);
    });
  }

  double _calculateTotal() {
    final c = double.tryParse(_clothController.text) ?? 0.0;
    final s = double.tryParse(_stitchingController.text) ?? 0.0;
    final sh = double.tryParse(_shoeController.text) ?? 0.0;
    final bg = double.tryParse(_bagController.text) ?? 0.0;
    final nb = double.tryParse(_ncertBooksController.text) ?? 0.0;
    final sb = double.tryParse(_samacheerBooksController.text) ?? 0.0;
    final nn = double.tryParse(_ncertNotesController.text) ?? 0.0;
    final sn = double.tryParse(_samacheerNotesController.text) ?? 0.0;
    return c + s + sh + bg + nb + sb + nn + sn;
  }

  String _formatCurrency(double val) {
    if (val >= 10000000) {
      return '₹ ${(val / 10000000).toStringAsFixed(2)} Cr';
    } else if (val >= 100000) {
      return '₹ ${(val / 100000).toStringAsFixed(2)} Lakh';
    }
    return '₹ ${val.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final c = double.tryParse(_clothController.text) ?? 0.0;
    final s = double.tryParse(_stitchingController.text) ?? 0.0;
    final sh = double.tryParse(_shoeController.text) ?? 0.0;
    final bg = double.tryParse(_bagController.text) ?? 0.0;
    final nb = double.tryParse(_ncertBooksController.text) ?? 0.0;
    final sb = double.tryParse(_samacheerBooksController.text) ?? 0.0;
    final nn = double.tryParse(_ncertNotesController.text) ?? 0.0;
    final sn = double.tryParse(_samacheerNotesController.text) ?? 0.0;
    final total = c + s + sh + bg + nb + sb + nn + sn;

    final uniformFund = c + s;
    final accessoriesFund = sh + bg;
    final textbookFund = nb + sb;
    final notebookFund = nn + sn;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DashboardHeader(
              title: 'Scheme Financial Allocation & Budget Management',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • STATE SCHEME FINANCIAL APPROPRIATIONS',
              contextText: 'Session: $_activeAyName • State Fund Allocations for Uniforms, Shoes, Bags, Textbooks & Notebooks',
              statusBadgeText: 'ESTIMATION BUDGET',
              statusBadgeColor: AppTheme.successGreen,
              leadingIcon: const Icon(Icons.account_balance_wallet_outlined, color: Colors.white, size: 24),
              actions: [
                // Session Selector
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.white30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_outlined, color: Colors.white70, size: 14),
                      const SizedBox(width: 6),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          dropdownColor: AppTheme.primaryDarkNavy,
                          value: _activeAyId,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                          items: _academicYears.map((y) {
                            return DropdownMenuItem<int>(
                              value: y.id,
                              child: Text('Session ${y.name}'),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) _loadBudgets(val);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentCyan,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  icon: const Icon(Icons.table_chart_outlined, size: 16),
                  label: const Text('Procurement Budget Matrix', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  onPressed: () {
                    Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.procurementBudget);
                  },
                ),
                const SizedBox(width: 8),
                PrintShareStatisticsButton(
                  onGetPayload: () {
                    final c = double.tryParse(_clothController.text) ?? 0.0;
                    final s = double.tryParse(_stitchingController.text) ?? 0.0;
                    final shoe = double.tryParse(_shoeController.text) ?? 0.0;
                    final bag = double.tryParse(_bagController.text) ?? 0.0;
                    final nBook = double.tryParse(_ncertBooksController.text) ?? 0.0;
                    final sBook = double.tryParse(_samacheerBooksController.text) ?? 0.0;
                    final nNote = double.tryParse(_ncertNotesController.text) ?? 0.0;
                    final sNote = double.tryParse(_samacheerNotesController.text) ?? 0.0;
                    final totalBudget = c + s + shoe + bag + nBook + sBook + nNote + sNote;

                    return StatisticsPrintPayload(
                      title: 'State Scheme Financial Budget & Fund Allocations',
                      subtitle: 'Directorate of School Education, Puducherry',
                      academicYearName: _activeAyName,
                      modeName: 'State Budget Allocations',
                      kpis: [
                        StatisticMetricItem(
                          label: 'Total State Allocation',
                          value: StatisticsPrintService.formatCurrency(totalBudget),
                          subtitle: 'Combined Budget',
                        ),
                        StatisticMetricItem(
                          label: 'Uniforms & Footwear Fund',
                          value: StatisticsPrintService.formatCurrency(c + s + shoe + bag),
                          subtitle: 'Garments, Shoes & Bags',
                        ),
                        StatisticMetricItem(
                          label: 'Textbooks Allocation',
                          value: StatisticsPrintService.formatCurrency(nBook + sBook),
                          subtitle: 'NCERT & Samacheer',
                        ),
                        StatisticMetricItem(
                          label: 'Notebooks Allocation',
                          value: StatisticsPrintService.formatCurrency(nNote + sNote),
                          subtitle: 'Cursive & Exercise',
                        ),
                      ],
                      tableHeaders: [
                        'Budget Head',
                        'Component Description',
                        'Allocated Amount (₹)',
                        'Share of Total %',
                      ],
                      tableRows: [
                        [
                          'Uniform Cloth Material',
                          'Fabric procurement for Standard I-XII students',
                          StatisticsPrintService.formatCurrency(c),
                          totalBudget > 0 ? '${(c / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                        [
                          'Stitching & Tailoring Charges',
                          'Tailoring labor charges for 2 uniform sets',
                          StatisticsPrintService.formatCurrency(s),
                          totalBudget > 0 ? '${(s / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                        [
                          'School Footwear (Shoes & Socks)',
                          'Annual footwear distribution for enrolled students',
                          StatisticsPrintService.formatCurrency(shoe),
                          totalBudget > 0 ? '${(shoe / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                        [
                          'School Bags Scheme',
                          'Free supply of bags for eligible standards',
                          StatisticsPrintService.formatCurrency(bag),
                          totalBudget > 0 ? '${(bag / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                        [
                          'NCERT Textbooks',
                          'NCERT textbook printing and procurement',
                          StatisticsPrintService.formatCurrency(nBook),
                          totalBudget > 0 ? '${(nBook / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                        [
                          'Samacheer Textbooks',
                          'Samacheer Kalvi textbook printing and procurement',
                          StatisticsPrintService.formatCurrency(sBook),
                          totalBudget > 0 ? '${(sBook / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                        [
                          'NCERT Notebooks',
                          'Cursive and exercise notebooks for NCERT schools',
                          StatisticsPrintService.formatCurrency(nNote),
                          totalBudget > 0 ? '${(nNote / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                        [
                          'Samacheer Notebooks',
                          'Cursive and exercise notebooks for Samacheer schools',
                          StatisticsPrintService.formatCurrency(sNote),
                          totalBudget > 0 ? '${(sNote / totalBudget * 100).toStringAsFixed(1)}%' : '0.0%',
                        ],
                      ],
                      grandTotalRow: [
                        'GRAND TOTAL ALLOCATION',
                        'All 8 State Scheme Components',
                        StatisticsPrintService.formatCurrency(totalBudget),
                        '100.0%',
                      ],
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            ExcelActionToolbar(
              title: 'Global Scheme Budgets Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateBudgetsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importBudgetsFromExcel(path),
              onExportData: () => _excelService.exportBudgetsToExcel(),
              onRefresh: _loadBudgets,
            ),
            const SizedBox(height: 20),

            // Top Stat Cards (5 Executive Summary Cards)
            GridView.count(
              crossAxisCount: 5,
              shrinkWrap: true,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: 1.4,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                StatCard(
                  title: 'TOTAL SCHEME BUDGET',
                  value: _formatCurrency(total),
                  icon: Icons.account_balance_wallet_outlined,
                  iconColor: AppTheme.primaryNavy,
                  accentColor: Colors.blue.shade50,
                  subtitle: 'Combined State Financial Fund',
                ),
                StatCard(
                  title: 'UNIFORM SCHEME FUND',
                  value: _formatCurrency(uniformFund),
                  icon: Icons.checkroom_outlined,
                  iconColor: Colors.indigo,
                  accentColor: Colors.indigo.shade50,
                  subtitle: 'Fabric (${_formatCurrency(c)}) + Stitching (${_formatCurrency(s)})',
                ),
                StatCard(
                  title: 'SHOE & BAG ACCESSORIES',
                  value: _formatCurrency(accessoriesFund),
                  icon: Icons.backpack_outlined,
                  iconColor: Colors.brown,
                  accentColor: Colors.brown.shade50,
                  subtitle: 'Shoes (${_formatCurrency(sh)}) + Bags (${_formatCurrency(bg)})',
                ),
                StatCard(
                  title: 'TEXTBOOK SCHEME FUND',
                  value: _formatCurrency(textbookFund),
                  icon: Icons.auto_stories_outlined,
                  iconColor: Colors.teal,
                  accentColor: Colors.teal.shade50,
                  subtitle: 'NCERT (${_formatCurrency(nb)}) + Samacheer (${_formatCurrency(sb)})',
                ),
                StatCard(
                  title: 'NOTEBOOK SCHEME FUND',
                  value: _formatCurrency(notebookFund),
                  icon: Icons.edit_note_outlined,
                  iconColor: Colors.purple,
                  accentColor: Colors.purple.shade50,
                  subtitle: 'Cursive (${_formatCurrency(nn)}) + Exercise (${_formatCurrency(sn)})',
                ),
              ],
            ),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Budget Allocations & Scheme Ceiling Analytics',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                  ),
                ),
                MultiGraphPageExportButton(
                  pageTitle: 'Statutory Budget Allocations',
                  academicYearName: _activeAyName,
                  getAvailableGraphs: () {
                    return [
                      StatisticsPrintPayload(
                        title: '📊 Scheme-Wise Financial Allocation Bar Graph (₹)',
                        subtitle: 'Directorate of School Education, Puducherry',
                        academicYearName: _activeAyName,
                        modeName: 'Statutory Budget Ceiling Allocations',
                        tableHeaders: const ['Scheme Category', 'Allocated Budget Ceiling (₹)'],
                        tableRows: [
                          ['Cloth Fabric Material', StatisticsPrintService.formatCurrency(c)],
                          ['Stitching Charges', StatisticsPrintService.formatCurrency(s)],
                          ['Shoes Scheme', StatisticsPrintService.formatCurrency(sh)],
                          ['School Bags', StatisticsPrintService.formatCurrency(bg)],
                          ['NCERT Textbooks', StatisticsPrintService.formatCurrency(nb)],
                          ['Samacheer Textbooks', StatisticsPrintService.formatCurrency(sb)],
                          ['Cursive Writing Notebooks', StatisticsPrintService.formatCurrency(nn)],
                          ['Exercise Notebooks', StatisticsPrintService.formatCurrency(sn)],
                        ],
                        grandTotalRow: ['TOTAL BUDGET OUTLAY', StatisticsPrintService.formatCurrency(total)],
                      ),
                      StatisticsPrintPayload(
                        title: '🍩 Budget Distribution Proportions',
                        subtitle: 'Directorate of School Education, Puducherry',
                        academicYearName: _activeAyName,
                        modeName: 'Budget Share Allocation',
                        kpis: [
                          StatisticMetricItem(
                            label: 'Total Budget Outlay',
                            value: StatisticsPrintService.formatCurrency(total),
                          ),
                        ],
                        tableHeaders: const ['Scheme Component', 'Allocated Outlay (₹)', 'Share Percentage'],
                        tableRows: [
                          ['Cloth Fabric', StatisticsPrintService.formatCurrency(c), '${total > 0 ? (c / total * 100).toStringAsFixed(1) : "0"}%'],
                          ['Stitching Labor', StatisticsPrintService.formatCurrency(s), '${total > 0 ? (s / total * 100).toStringAsFixed(1) : "0"}%'],
                          ['Shoes', StatisticsPrintService.formatCurrency(sh), '${total > 0 ? (sh / total * 100).toStringAsFixed(1) : "0"}%'],
                          ['School Bags', StatisticsPrintService.formatCurrency(bg), '${total > 0 ? (bg / total * 100).toStringAsFixed(1) : "0"}%'],
                          ['NCERT Books', StatisticsPrintService.formatCurrency(nb), '${total > 0 ? (nb / total * 100).toStringAsFixed(1) : "0"}%'],
                          ['Samacheer Books', StatisticsPrintService.formatCurrency(sb), '${total > 0 ? (sb / total * 100).toStringAsFixed(1) : "0"}%'],
                          ['Cursive Notes', StatisticsPrintService.formatCurrency(nn), '${total > 0 ? (nn / total * 100).toStringAsFixed(1) : "0"}%'],
                          ['Exercise Notes', StatisticsPrintService.formatCurrency(sn), '${total > 0 ? (sn / total * 100).toStringAsFixed(1) : "0"}%'],
                        ],
                        grandTotalRow: ['CONSOLIDATED TOTAL', StatisticsPrintService.formatCurrency(total), '100.0%'],
                      ),
                    ];
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Visual Scheme Allocation Charts
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Dynamic Bar Chart Breakdown
                Expanded(
                  flex: 6,
                  child: DynamicBarChart(
                    title: '📊 Scheme-Wise Financial Allocation Bar Graph (₹)',
                    unit: '₹',
                    seriesNames: const ['Allocated Budget'],
                    seriesColors: const [AppTheme.primaryNavy],
                    groups: [
                      BarGroup(label: 'Cloth Fabric', values: [c]),
                      BarGroup(label: 'Stitching', values: [s]),
                      BarGroup(label: 'Shoes', values: [sh]),
                      BarGroup(label: 'School Bags', values: [bg]),
                      BarGroup(label: 'NCERT Books', values: [nb]),
                      BarGroup(label: 'Samacheer', values: [sb]),
                      BarGroup(label: 'Cursive Notes', values: [nn]),
                      BarGroup(label: 'Exercise Notes', values: [sn]),
                    ],
                  ),
                ),
                const SizedBox(width: 16),

                // 2. Dynamic Donut Chart Breakdown
                Expanded(
                  flex: 5,
                  child: DynamicDonutChart(
                    title: '🍩 Budget Distribution Donut Chart',
                    centerText: _formatCurrency(total),
                    centerSubtext: 'Total Allocation',
                    segments: [
                      ChartSegment(label: 'Cloth Fabric', value: c, color: Colors.indigo),
                      ChartSegment(label: 'Stitching Labor', value: s, color: Colors.blue),
                      ChartSegment(label: 'Shoes', value: sh, color: Colors.brown),
                      ChartSegment(label: 'School Bags', value: bg, color: Colors.cyan.shade800),
                      ChartSegment(label: 'NCERT Books', value: nb, color: Colors.teal),
                      ChartSegment(label: 'Samacheer Books', value: sb, color: Colors.amber.shade900),
                      ChartSegment(label: 'Cursive Notes', value: nn, color: Colors.purple),
                      ChartSegment(label: 'Exercise Notes', value: sn, color: Colors.deepOrange),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Scheme Grouped Budget Cards
            const Text(
              'Detailed Scheme Financial Allocation Input Cards',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
            ),
            const SizedBox(height: 12),

            // Group 1: Uniforms
            _buildSchemeCategoryGroup(
              title: '👔 Uniform Procurement & Tailoring Funds',
              subtitle: 'Fabric Purchasing & Tailoring Labor Charges Allocation',
              color: Colors.indigo,
              children: [
                _buildBudgetInputField('Cloth Fabric Fund (₹)', _clothController, Icons.dry_cleaning, Colors.indigo),
                _buildBudgetInputField('Stitching & Tailoring Labor Fund (₹)', _stitchingController, Icons.content_cut, Colors.blue),
              ],
            ),
            const SizedBox(height: 16),

            // Group 2: Shoes & School Bags
            _buildSchemeCategoryGroup(
              title: '👟 Shoes & 🎒 School Bags Procurement Funds',
              subtitle: 'Footwear & School Backpack Distribution Allocation for Uniform Beneficiaries',
              color: Colors.brown,
              children: [
                _buildBudgetInputField('Shoe Procurement Fund (₹)', _shoeController, Icons.snowshoeing_outlined, Colors.brown),
                _buildBudgetInputField('School Bag Procurement Fund (₹)', _bagController, Icons.backpack_outlined, Colors.cyan.shade800),
              ],
            ),
            const SizedBox(height: 16),

            // Group 3: Textbooks
            _buildSchemeCategoryGroup(
              title: '📚 Textbook Procurement Funds',
              subtitle: 'NCERT Curriculum & Samacheer Kalvi Textbook Procurement Budget',
              color: Colors.teal,
              children: [
                _buildBudgetInputField('NCERT Textbooks Procurement Fund (₹)', _ncertBooksController, Icons.menu_book, Colors.teal),
                _buildBudgetInputField('Samacheer Kalvi Books Fund (₹)', _samacheerBooksController, Icons.import_contacts, Colors.amber.shade900),
              ],
            ),
            const SizedBox(height: 16),

            // Group 4: Notebooks
            _buildSchemeCategoryGroup(
              title: '📓 Notebook Procurement Funds',
              subtitle: 'Cursive Writing & Exercise Notebooks Supply Allocation',
              color: Colors.purple,
              children: [
                _buildBudgetInputField('Cursive Writing Notebooks Fund (₹)', _ncertNotesController, Icons.book, Colors.purple),
                _buildBudgetInputField('Exercise & Practice Notebooks Fund (₹)', _samacheerNotesController, Icons.assignment, Colors.deepOrange),
              ],
            ),
            const SizedBox(height: 24),

            // Action Toolbar Footer
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.info_outline, color: AppTheme.primaryNavy, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Session: $_activeAyName • All allocations update live across all scheme dashboards.',
                          style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        if (_isSaved)
                          Container(
                            margin: const EdgeInsets.only(right: 16),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.check_circle, color: AppTheme.successGreen, size: 18),
                                SizedBox(width: 6),
                                Text(
                                  'Saved Successfully to SQLite',
                                  style: TextStyle(
                                    color: AppTheme.successGreen,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ElevatedButton.icon(
                          onPressed: _saveBudgets,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Save Allocations'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryNavy,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                          ),
                        ),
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

  Widget _buildSchemeCategoryGroup({
    required String title,
    required String subtitle,
    required Color color,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: color.withOpacity(0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 24,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: children.map((c) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: c))).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBudgetInputField(
    String title,
    TextEditingController controller,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.bgSlate,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            decoration: InputDecoration(
              prefixText: '₹ ',
              prefixStyle: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy, fontSize: 15),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
        ],
      ),
    );
  }
}
