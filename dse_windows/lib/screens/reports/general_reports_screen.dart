import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/database/database_helper.dart';

class GeneralReportsScreen extends StatefulWidget {
  const GeneralReportsScreen({super.key});

  @override
  State<GeneralReportsScreen> createState() => _GeneralReportsScreenState();
}

class _GeneralReportsScreenState extends State<GeneralReportsScreen> {
  int _tabIndex = 0;

  bool _isLoading = false;
  List<Map<String, dynamic>> _classLevels = [];
  List<Map<String, dynamic>> _schools = [];
  List<Map<String, dynamic>> _notebookItems = [];
  List<Map<String, dynamic>> _notebookConfigs = [];
  List<Map<String, dynamic>> _studentCounts = [];
  List<Map<String, dynamic>> _notebookDist = [];
  List<Map<String, dynamic>> _textbooks = [];
  List<Map<String, dynamic>> _textbookDist = [];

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
      final ayId = app.activeAcademicYearId;

      _classLevels = await db.query('ClassLevel', orderBy: 'order_idx ASC');
      _schools = await db.query('School', orderBy: 'name ASC');
      _textbooks = await db.query('Textbook');

      try { _notebookItems = await db.query('NotebookItem'); } catch (_) {}
      try { _notebookConfigs = await db.query('NotebookConfiguration'); } catch (_) {}

      if (ayId != null) {
        _studentCounts = await db.query('StudentCount',
            where: 'academic_year_id = ?', whereArgs: [ayId]);
        try {
          _notebookDist = await db.query('NotebookDistribution',
              where: 'academic_year_id = ?', whereArgs: [ayId]);
        } catch (_) {}
        try {
          _textbookDist = await db.query('TextbookDistribution',
              where: 'academic_year_id = ?', whereArgs: [ayId]);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error loading report data: \$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage(
      header: PageHeader(
        title: const Text('General Reports'),
        commandBar: Button(
          onPressed: _loadData,
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(FluentIcons.refresh, size: 14),
            SizedBox(width: 6),
            Text('Refresh'),
          ]),
        ),
      ),
      content: _isLoading
          ? const Center(child: ProgressRing())
          : Column(
              children: [
                // Tab strip
                Container(
                  color: FluentTheme.of(context).micaBackgroundColor,
                  child: Row(
                    children: [
                      _buildTab(0, 'Summary', FluentIcons.chart_series),
                      _buildTab(1, 'Notebook Report', FluentIcons.all_apps),
                      _buildTab(2, 'Textbook Report', FluentIcons.reading_mode),
                    ],
                  ),
                ),
                Expanded(
                  child: IndexedStack(
                    index: _tabIndex,
                    children: [
                      _buildSummaryTab(),
                      _buildNotebookTab(),
                      _buildTextbookTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTab(int index, String label, IconData icon) {
    final isActive = _tabIndex == index;
    const activeColor = Color(0xFF6366f1);

    return GestureDetector(
      onTap: () => setState(() => _tabIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? activeColor : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: isActive ? activeColor : Colors.grey),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                color: isActive ? activeColor : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Summary Tab ─────────────────────────────────────────────────────────────

  Widget _buildSummaryTab() {
    final totalBoys = _studentCounts.fold<int>(
        0, (s, r) => s + ((r['boys_count'] as int?) ?? 0));
    final totalGirls = _studentCounts.fold<int>(
        0, (s, r) => s + ((r['girls_count'] as int?) ?? 0));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Enrollment Summary',
              style: FluentTheme.of(context).typography.subtitle),
          const SizedBox(height: 16),
          Row(
            children: [
              _SummaryCard(label: 'Total Schools', value: '${_schools.length}',
                  icon: FluentIcons.education, color: const Color(0xFF6366f1)),
              const SizedBox(width: 12),
              _SummaryCard(label: 'Total Boys', value: '$totalBoys',
                  icon: FluentIcons.people, color: const Color(0xFF1d4ed8)),
              const SizedBox(width: 12),
              _SummaryCard(label: 'Total Girls', value: '$totalGirls',
                  icon: FluentIcons.people, color: const Color(0xFFbe185d)),
              const SizedBox(width: 12),
              _SummaryCard(label: 'Total Students', value: '${totalBoys + totalGirls}',
                  icon: FluentIcons.people_add, color: const Color(0xFF059669)),
            ],
          ),
          const SizedBox(height: 28),
          Text('School-wise Enrollment',
              style: FluentTheme.of(context).typography.subtitle),
          const SizedBox(height: 12),
          _buildSchoolTable(),
        ],
      ),
    );
  }

  Widget _buildSchoolTable() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Table(
          border: TableBorder.all(
              color: Colors.grey[30], borderRadius: BorderRadius.circular(4)),
          columnWidths: const {
            0: FlexColumnWidth(3),
            1: FlexColumnWidth(1.5),
            2: FlexColumnWidth(1),
            3: FlexColumnWidth(1),
            4: FlexColumnWidth(1),
          },
          children: [
            TableRow(
              decoration: BoxDecoration(
                  color: const Color(0xFF6366f1).withValues(alpha: 0.1)),
              children: const [
                _TH('School'), _TH('UDISE Code'),
                _TH('Boys'), _TH('Girls'), _TH('Total'),
              ],
            ),
            ..._schools.map((school) {
              final schoolId = school['id'] as int;
              final boys = _studentCounts
                  .where((s) => s['school_id'] == schoolId)
                  .fold<int>(0, (s, r) => s + ((r['boys_count'] as int?) ?? 0));
              final girls = _studentCounts
                  .where((s) => s['school_id'] == schoolId)
                  .fold<int>(0, (s, r) => s + ((r['girls_count'] as int?) ?? 0));
              return TableRow(children: [
                _TD(school['name'] as String),
                _TD(school['udise_code'] as String? ?? '—'),
                _TD('$boys'),
                _TD('$girls'),
                _TD('${boys + girls}', bold: true),
              ]);
            }),
          ],
        ),
      ),
    );
  }

  // ── Notebook Tab ─────────────────────────────────────────────────────────────

  Widget _buildNotebookTab() {
    if (_notebookItems.isEmpty) {
      return const Center(child: Text('No notebook items configured.'));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Notebook Distribution Report',
              style: FluentTheme.of(context).typography.subtitle),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Table(
                border: TableBorder.all(
                    color: Colors.grey[30], borderRadius: BorderRadius.circular(4)),
                columnWidths: const {
                  0: FlexColumnWidth(2.5),
                  1: FlexColumnWidth(1.5),
                  2: FlexColumnWidth(1),
                  3: FlexColumnWidth(1),
                  4: FlexColumnWidth(1),
                  5: FlexColumnWidth(1),
                },
                children: [
                  TableRow(
                    decoration: BoxDecoration(
                        color: const Color(0xFF6366f1).withValues(alpha: 0.1)),
                    children: const [
                      _TH('Notebook'), _TH('Class Level'),
                      _TH('Boys'), _TH('Girls'), _TH('Old Stock'), _TH('Total'),
                    ],
                  ),
                  ..._notebookItems.expand((nb) => _classLevels.map((cl) {
                        final dist = _notebookDist.where((d) =>
                            d['notebook_item_id'] == nb['id'] &&
                            d['class_level_id'] == cl['id']).firstOrNull;
                        final boys = (dist?['boys_count'] as int?) ?? 0;
                        final girls = (dist?['girls_count'] as int?) ?? 0;
                        final old = (dist?['old_stock'] as int?) ?? 0;
                        return TableRow(children: [
                          _TD(nb['name'] as String),
                          _TD(cl['name'] as String),
                          _TD('$boys'),
                          _TD('$girls'),
                          _TD('$old'),
                          _TD('${boys + girls}', bold: true),
                        ]);
                      })),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Textbook Tab ─────────────────────────────────────────────────────────────

  Widget _buildTextbookTab() {
    if (_textbooks.isEmpty) {
      return const Center(child: Text('No textbooks configured.'));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Textbook Distribution Report',
              style: FluentTheme.of(context).typography.subtitle),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Table(
                border: TableBorder.all(
                    color: Colors.grey[30], borderRadius: BorderRadius.circular(4)),
                columnWidths: const {
                  0: FlexColumnWidth(2),
                  1: FlexColumnWidth(1.5),
                  2: FlexColumnWidth(1.5),
                  3: FlexColumnWidth(1),
                  4: FlexColumnWidth(1),
                  5: FlexColumnWidth(1),
                  6: FlexColumnWidth(1),
                },
                children: [
                  TableRow(
                    decoration: BoxDecoration(
                        color: const Color(0xFF6366f1).withValues(alpha: 0.1)),
                    children: const [
                      _TH('Textbook'), _TH('Subject'), _TH('Class'),
                      _TH('Curriculum'), _TH('Boys'), _TH('Girls'), _TH('Total'),
                    ],
                  ),
                  ..._textbooks.map((book) {
                    final classId = book['class_level_id'] as int?;
                    final cl = _classLevels
                        .where((c) => c['id'] == classId)
                        .firstOrNull;
                    final dist = _textbookDist.where(
                            (d) => d['textbook_id'] == book['id']).firstOrNull;
                    final boys = (dist?['boys_count'] as int?) ?? 0;
                    final girls = (dist?['girls_count'] as int?) ?? 0;
                    return TableRow(children: [
                      _TD(book['name'] as String),
                      _TD(book['subject'] as String? ?? '—'),
                      _TD(cl?['name'] as String? ?? '—'),
                      _TD(book['curriculum'] as String? ?? '—'),
                      _TD('$boys'),
                      _TD('$girls'),
                      _TD('${boys + girls}', bold: true),
                    ]);
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _SummaryCard(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label,
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 4),
                Text(value,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold)),
              ]),
            ]),
          ),
        ),
      );
}

class _TH extends StatelessWidget {
  final String text;
  const _TH(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(8),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
      );
}

class _TD extends StatelessWidget {
  final String text;
  final bool bold;
  const _TD(this.text, {this.bold = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(8),
        child: Text(text,
            style: TextStyle(
                fontSize: 12,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      );
}
