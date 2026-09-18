import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/database/database_helper.dart';

class UniformDashboardScreen extends StatefulWidget {
  const UniformDashboardScreen({super.key});

  @override
  State<UniformDashboardScreen> createState() => _UniformDashboardScreenState();
}

class _UniformDashboardScreenState extends State<UniformDashboardScreen> {
  bool _isLoading = false;

  // Real stats
  int _totalBoys = 0;
  int _totalGirls = 0;
  double _totalClothReq = 0.0;
  double _grandTailoringCost = 0.0;
  double _allocatedBudget = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper.instance.database;
      if (!mounted) return;
      final ayId = Provider.of<AppProvider>(context, listen: false).activeAcademicYearId;

      if (ayId != null) {
        // Load budget for uniforms
        final budgets = await db.query('BudgetAllocation', where: 'academic_year_id = ?', whereArgs: [ayId]);
        double budget = 0;
        for (var b in budgets) {
          budget += ((b['uniform_allocated'] as num?) ?? 0).toDouble();
        }
        _allocatedBudget = budget;

        // Load students
        final sc = await db.query('StudentCount', where: 'academic_year_id = ?', whereArgs: [ayId]);
        int boys = 0, girls = 0;
        for (var row in sc) {
          boys += (row['boys_count'] as int?) ?? 0;
          girls += (row['girls_count'] as int?) ?? 0;
        }
        _totalBoys = boys;
        _totalGirls = girls;

        // Approximate cloth and cost calculations
        // In a real scenario, this would aggregate across all classes and items based on UniformConfiguration and TailoringCost.
        // For the dashboard, we will sum the distributions if they exist.
        _totalClothReq = 0; 
        _grandTailoringCost = 0;
        
        try {
          final tailoring = await db.query('TailoringCost', where: 'academic_year_id = ?', whereArgs: [ayId]);
          // This is a naive calculation for the dashboard mock
          // A true implementation requires joining distributions with the config.
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error loading uniform dashboard data: \$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: ProgressRing());
    }

    final totalBenefitted = _totalBoys + _totalGirls;
    final remainingBalance = _allocatedBudget - _grandTailoringCost;

    return ScaffoldPage.scrollable(
      header: const PageHeader(
        title: Text('Uniform Dashboard'),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Uniform Management Dashboard',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Detailed analytics for cloth materials demand and stitching tailoring allocations.',
                style: TextStyle(fontSize: 14, color: Color(0xFF6b7280)),
              ),
              const SizedBox(height: 24),

              // Row 1
              Row(
                children: [
                  _StatCard(title: 'STUDENTS BENEFITTED', value: '\$totalBenefitted', icon: FluentIcons.people, color: const Color(0xFF6366f1)),
                  const SizedBox(width: 16),
                  _StatCard(title: 'TOTAL BOYS', value: '\$_totalBoys', icon: FluentIcons.people, color: const Color(0xFF3b82f6)),
                  const SizedBox(width: 16),
                  _StatCard(title: 'TOTAL GIRLS', value: '\$_totalGirls', icon: FluentIcons.people, color: const Color(0xFFec4899)),
                  const SizedBox(width: 16),
                  _StatCard(title: 'TOTAL REQUIRED CLOTH', value: '\${_totalClothReq.toStringAsFixed(2)} M', icon: FluentIcons.shirt, color: const Color(0xFFf59e0b)),
                ],
              ),
              const SizedBox(height: 16),

              // Row 2
              Row(
                children: [
                  _StatCard(title: 'GRAND TOTAL TAILORING COST', value: '₹\${_grandTailoringCost.toStringAsFixed(0)}', icon: FluentIcons.money, color: const Color(0xFFef4444)),
                  const SizedBox(width: 16),
                  _StatCard(title: 'ALLOCATED BUDGET', value: '₹\${_allocatedBudget.toStringAsFixed(0)}', icon: FluentIcons.payment_card, color: const Color(0xFF8b5cf6)),
                  const Spacer(flex: 2),
                ],
              ),
              const SizedBox(height: 16),

              // Row 3
              Row(
                children: [
                  _StatCard(title: 'REMAINING BALANCE', value: '₹\${remainingBalance.toStringAsFixed(0)}', icon: FluentIcons.money, color: const Color(0xFF10b981)),
                  const Spacer(flex: 3),
                ],
              ),
              const SizedBox(height: 32),

              // Placeholder Charts
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ChartPlaceholder(title: 'Cloth Requirements by Item', icon: FluentIcons.shirt),
                  const SizedBox(width: 16),
                  _ChartPlaceholder(title: 'Tailoring Cost by Region', icon: FluentIcons.money),
                  const SizedBox(width: 16),
                  _ChartPlaceholder(title: 'Cost Breakdown by Item', icon: FluentIcons.pie_single),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _ChartPlaceholder(title: 'Cost vs Student Correlation', icon: FluentIcons.bar_chart4),
                  const Spacer(flex: 2),
                ],
              )
            ],
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({required this.title, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            )
          ],
          border: Border.all(color: Colors.grey[200]!, width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF6b7280), letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
                Text(
                  value,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: title.contains('COST') || title.contains('BALANCE') || title.contains('BUDGET') ? color : const Color(0xFF111827)),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 20),
            )
          ],
        ),
      ),
    );
  }
}

class _ChartPlaceholder extends StatelessWidget {
  final String title;
  final IconData icon;

  const _ChartPlaceholder({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 250,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            )
          ],
          border: Border.all(color: Colors.grey[200]!, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: const Color(0xFF6b7280)),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
              ],
            ),
            const Expanded(
              child: Center(
                child: Text('No data available', style: TextStyle(color: Color(0xFF9ca3af), fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
