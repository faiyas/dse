import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/database/database_helper.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _schoolCount = 0;
  int _regionCount = 0;
  int _zoneCount = 0;
  int _totalBoys = 0;
  int _totalGirls = 0;
  int _textbookCount = 0;
  int _notebookCount = 0;
  int _uniformCount = 0;
  double _uniformBudget = 0;
  double _ncertBudget = 0;
  double _samacheerBudget = 0;
  bool _isLoading = true;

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
      final app = Provider.of<AppProvider>(context, listen: false);

      final schools = await db.rawQuery('SELECT COUNT(*) as cnt FROM School');
      final regions = await db.rawQuery('SELECT COUNT(*) as cnt FROM Region');
      final zones = await db.rawQuery('SELECT COUNT(*) as cnt FROM Zone');
      final textbooks = await db.rawQuery('SELECT COUNT(*) as cnt FROM Textbook');
      final notebooks = await db.rawQuery('SELECT COUNT(*) as cnt FROM NotebookItem');
      final uniforms = await db.rawQuery('SELECT COUNT(*) as cnt FROM UniformItem');

      int boys = 0, girls = 0;
      double uniformBudget = 0, ncertBudget = 0, samacheerBudget = 0;

      if (app.activeAcademicYearId != null) {
        final counts = await db.rawQuery(
          'SELECT SUM(boys_count) as b, SUM(girls_count) as g FROM StudentCount WHERE academic_year_id = ?',
          [app.activeAcademicYearId],
        );
        if (counts.isNotEmpty) {
          boys = (counts.first['b'] as int?) ?? 0;
          girls = (counts.first['g'] as int?) ?? 0;
        }

        final budget = await db.query(
          'GlobalBudget',
          where: 'academic_year_id = ?',
          whereArgs: [app.activeAcademicYearId],
          limit: 1,
        );
        if (budget.isNotEmpty) {
          uniformBudget = (budget.first['uniform_budget'] as double?) ?? 0;
          ncertBudget = (budget.first['ncert_books_budget'] as double?) ?? 0;
          samacheerBudget = (budget.first['samacheer_books_budget'] as double?) ?? 0;
        }
      }

      if (mounted) {
        setState(() {
          _schoolCount = (schools.first['cnt'] as int?) ?? 0;
          _regionCount = (regions.first['cnt'] as int?) ?? 0;
          _zoneCount = (zones.first['cnt'] as int?) ?? 0;
          _textbookCount = (textbooks.first['cnt'] as int?) ?? 0;
          _notebookCount = (notebooks.first['cnt'] as int?) ?? 0;
          _uniformCount = (uniforms.first['cnt'] as int?) ?? 0;
          _totalBoys = boys;
          _totalGirls = girls;
          _uniformBudget = uniformBudget;
          _ncertBudget = ncertBudget;
          _samacheerBudget = samacheerBudget;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);

    return ScaffoldPage(
      header: PageHeader(
        title: const Text('Dashboard'),
        commandBar: Button(
          onPressed: _loadData,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [Icon(FluentIcons.refresh), SizedBox(width: 8), Text('Refresh')],
          ),
        ),
      ),
      content: _isLoading
          ? const Center(child: ProgressRing())
          : Consumer<AppProvider>(
              builder: (context, app, _) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Academic Year Banner
                      if (app.activeAcademicYearName != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [theme.accentColor, theme.accentColor.lighter],
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(FluentIcons.calendar, color: Colors.white, size: 20),
                              const SizedBox(width: 10),
                              Text(
                                'Active Academic Year: ${app.activeAcademicYearName}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.15),
                            border: Border.all(color: Colors.orange),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(FluentIcons.warning, color: Colors.orange),
                              const SizedBox(width: 10),
                              const Text('No active Academic Year set. Go to Configurations to set one.'),
                            ],
                          ),
                        ),

                      // ── Infrastructure Stats ───────────────────────────
                      Text('Infrastructure', style: theme.typography.subtitle),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _StatCard(label: 'Regions', value: '$_regionCount', icon: FluentIcons.globe, color: const Color(0xFF6366f1)),
                          const SizedBox(width: 12),
                          _StatCard(label: 'Zones', value: '$_zoneCount', icon: FluentIcons.group, color: const Color(0xFF8b5cf6)),
                          const SizedBox(width: 12),
                          _StatCard(label: 'Schools', value: '$_schoolCount', icon: FluentIcons.education, color: const Color(0xFF0ea5e9)),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── Student Enrollment ─────────────────────────────
                      Text('Student Enrollment (Current Year)', style: theme.typography.subtitle),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _StatCard(label: 'Boys', value: '$_totalBoys', icon: FluentIcons.people, color: const Color(0xFF1d4ed8)),
                          const SizedBox(width: 12),
                          _StatCard(label: 'Girls', value: '$_totalGirls', icon: FluentIcons.people, color: const Color(0xFFbe185d)),
                          const SizedBox(width: 12),
                          _StatCard(label: 'Total Students', value: '${_totalBoys + _totalGirls}', icon: FluentIcons.people_add, color: const Color(0xFF059669)),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── Supply Items ───────────────────────────────────
                      Text('Supply Item Catalogue', style: theme.typography.subtitle),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _StatCard(label: 'Textbooks', value: '$_textbookCount', icon: FluentIcons.reading_mode, color: const Color(0xFFd97706)),
                          const SizedBox(width: 12),
                          _StatCard(label: 'Notebook Types', value: '$_notebookCount', icon: FluentIcons.all_apps, color: const Color(0xFF7c3aed)),
                          const SizedBox(width: 12),
                          _StatCard(label: 'Uniform Items', value: '$_uniformCount', icon: FluentIcons.shirt, color: const Color(0xFFdc2626)),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── Budget Overview ────────────────────────────────
                      Text('Budget Allocation (Current Year)', style: theme.typography.subtitle),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _BudgetCard(label: 'Uniform Budget', amount: _uniformBudget, color: const Color(0xFF0ea5e9)),
                          const SizedBox(width: 12),
                          _BudgetCard(label: 'NCERT Books', amount: _ncertBudget, color: const Color(0xFF10b981)),
                          const SizedBox(width: 12),
                          _BudgetCard(label: 'Samacheer Books', amount: _samacheerBudget, color: const Color(0xFFf59e0b)),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── Quick Actions ──────────────────────────────────
                      Text('Quick Actions', style: theme.typography.subtitle),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _QuickAction(label: 'Add School', icon: FluentIcons.add, onTap: () {}),
                          _QuickAction(label: 'Enter Student Count', icon: FluentIcons.people_add, onTap: () {}),
                          _QuickAction(label: 'Record Distribution', icon: FluentIcons.book_answers, onTap: () {}),
                          _QuickAction(label: 'View Reports', icon: FluentIcons.report_document, onTap: () {}),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 4),
                  Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;

  const _BudgetCard({required this.label, required this.amount, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 8, height: 8,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(fontSize: 13)),
              ]),
              const SizedBox(height: 10),
              Text(
                '₹${_formatAmount(amount)}',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatAmount(double v) {
    if (v >= 10000000) return '${(v / 10000000).toStringAsFixed(2)} Cr';
    if (v >= 100000) return '${(v / 100000).toStringAsFixed(2)} L';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(2)} K';
    return v.toStringAsFixed(0);
  }
}

class _QuickAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickAction({required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Button(
      onPressed: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [Icon(icon, size: 16), const SizedBox(width: 8), Text(label)],
        ),
      ),
    );
  }
}
