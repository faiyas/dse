import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/database/database_helper.dart';

/// Govt Annexure Report — mirrors the web app's GovtAnnexureReport.jsx
/// Table 1: Region-wise budget summary (OEBC vs SC) for Books, Uniforms, Stitching
/// Table 2: Class-wise student & material matrix per region
class GovtAnnexureReportScreen extends StatefulWidget {
  const GovtAnnexureReportScreen({super.key});

  @override
  State<GovtAnnexureReportScreen> createState() => _GovtAnnexureReportScreenState();
}

class _GovtAnnexureReportScreenState extends State<GovtAnnexureReportScreen> {
  bool _isLoading = false;

  // Filter controls
  double _additionalStudentsPct = 5.0;
  double _textbookDiscountPct = 0.0;
  int _uniformPairsMultiplier = 2;
  String _schoolTypeFilter = 'All';
  String _selectedRegion = '';

  // Raw data from DB
  List<Map<String, dynamic>> _schools = [];
  List<Map<String, dynamic>> _regions = [];
  List<Map<String, dynamic>> _classLevels = [];
  List<Map<String, dynamic>> _studentCounts = [];
  List<Map<String, dynamic>> _textbooks = [];
  List<Map<String, dynamic>> _tailoringCosts = [];
  List<Map<String, dynamic>> _genders = [];

  final List<String> _regionKeys = ['PDY', 'KKL', 'MAHE', 'YANAM'];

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

      _schools = await db.query('School');
      _regions = await db.query('Region');
      _classLevels = await db.query('ClassLevel', orderBy: 'order_idx ASC');
      _textbooks = await db.query('Textbook');
      _genders = await db.query('Gender');

      try { _tailoringCosts = await db.query('TailoringCost', where: ayId != null ? 'academic_year_id = ?' : null, whereArgs: ayId != null ? [ayId] : null); } catch (_) {}

      if (ayId != null) {
        _studentCounts = await db.query('StudentCount', where: 'academic_year_id = ?', whereArgs: [ayId]);
      }

      if (_regions.isNotEmpty) _selectedRegion = _regions.first['name'] as String;
    } catch (e) {
      debugPrint('Error loading annexure data: \$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getRegionKey(String regionName) {
    final rn = regionName.toLowerCase();
    if (rn.contains('karaikal')) return 'KKL';
    if (rn.contains('mahe')) return 'MAHE';
    if (rn.contains('yanam')) return 'YANAM';
    return 'PDY';
  }

  // Calculate total boys/girls for a school+class
  Map<String, int> _getStudentCount(int schoolId, int classLevelId) {
    final sc = _studentCounts.where((s) =>
        s['school_id'] == schoolId && s['class_level_id'] == classLevelId).firstOrNull;
    if (sc == null) return {'boys': 0, 'girls': 0};
    int boys = (sc['boys_count'] as int?) ?? 0;
    int girls = (sc['girls_count'] as int?) ?? 0;
    if (_additionalStudentsPct > 0) {
      boys = (boys * (1 + _additionalStudentsPct / 100)).ceil();
      girls = (girls * (1 + _additionalStudentsPct / 100)).ceil();
    }
    return {'boys': boys, 'girls': girls};
  }

  // ── Table 1: Budget Summary ────────────────────────────────────────────────

  Map<String, Map<String, double>> _computeTable1() {
    // Returns {ncert: {PDY: x, KKL: x...}, samacheer: {...}, uniforms: {...}, stitching: {...}}
    final result = <String, Map<String, double>>{
      'ncert': {for (var k in _regionKeys) k: 0.0},
      'samacheer': {for (var k in _regionKeys) k: 0.0},
      'uniforms': {for (var k in _regionKeys) k: 0.0},
      'stitching': {for (var k in _regionKeys) k: 0.0},
    };

    final filteredSchools = _schoolTypeFilter == 'All'
        ? _schools
        : _schools.where((s) => s['school_type'] == _schoolTypeFilter).toList();

    for (final school in filteredSchools) {
      final schoolId = school['id'] as int;
      // Derive region key from school name/address as web does
      final schoolName = (school['name'] as String? ?? '').toLowerCase();
      String regKey = 'PDY';
      for (final region in _regions) {
        final rName = (region['name'] as String? ?? '').toLowerCase();
        if (schoolName.contains(rName) || rName.contains('karaikal') && schoolName.contains('karaikal')) {
          regKey = _getRegionKey(region['name'] as String);
          break;
        }
      }

      for (final cl in _classLevels) {
        final classId = cl['id'] as int;
        final sc = _getStudentCount(schoolId, classId);
        final total = sc['boys']! + sc['girls']!;
        if (total == 0) continue;

        // Books
        final classBooks = _textbooks.where((b) => b['class_level_id'] == classId).toList();
        for (final book in classBooks) {
          final rate = ((book['rate'] as num?) ?? 0.0).toDouble();
          final discountedRate = rate * (1 - _textbookDiscountPct / 100);
          final curriculum = book['curriculum'] as String? ?? '';
          if (curriculum == 'NCERT') result['ncert']![regKey] = (result['ncert']![regKey] ?? 0) + discountedRate * total;
          if (curriculum == 'Samacheer') result['samacheer']![regKey] = (result['samacheer']![regKey] ?? 0) + discountedRate * total;
        }

        // Uniforms & Stitching by gender
        for (final gender in ['Boys', 'Girls']) {
          final genderCount = gender == 'Boys' ? sc['boys']! : sc['girls']!;
          if (genderCount == 0) continue;

          // TODO: Add fabric cost computation when rate-per-meter is stored in schema

          // Stitching costs — matched by gender name directly
          final stitchRows = _tailoringCosts.where((t) {
            final tGenderId = t['gender_id'] as int?;
            final matchedGender = _genders.firstWhere(
              (g) => g['id'] == tGenderId,
              orElse: () => {'name': ''})['name'] as String;
            return t['class_level_id'] == classId && matchedGender == gender;
          }).toList();
          for (final sr in stitchRows) {
            final cost = ((sr['cost'] as num?) ?? 0.0).toDouble();
            result['stitching']![regKey] = (result['stitching']![regKey] ?? 0) +
                genderCount * _uniformPairsMultiplier * cost;
          }
        }
      }
    }
    return result;
  }

  // ── Regions list for T2 ────────────────────────────────────────────────────

  List<Map<String, dynamic>> _getSchoolsForRegion(String regionName) {
    return _schools.where((s) {
      final name = (s['name'] as String? ?? '').toLowerCase();
      if (regionName.toLowerCase().contains('karaikal') && (name.contains('karaikal') || name.contains('kkl'))) return true;
      if (regionName.toLowerCase().contains('mahe') && name.contains('mahe')) return true;
      if (regionName.toLowerCase().contains('yanam') && name.contains('yanam')) return true;
      if (!regionName.toLowerCase().contains('karaikal') &&
          !regionName.toLowerCase().contains('mahe') &&
          !regionName.toLowerCase().contains('yanam')) {
        return true; // PDY = rest
      }
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);

    return ScaffoldPage(
      header: PageHeader(
        title: const Text('Government Annexure Report'),
        commandBar: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Button(
              onPressed: _loadData,
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(FluentIcons.refresh, size: 14), SizedBox(width: 6), Text('Refresh'),
              ]),
            ),
          ],
        ),
      ),
      content: _isLoading
          ? const Center(child: ProgressRing())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Filter Bar ──────────────────────────────────────────
                Card(
                  margin: const EdgeInsets.all(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Wrap(
                      spacing: 24,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 220,
                          child: InfoLabel(
                            label: 'School Type',
                            child: ComboBox<String>(
                              isExpanded: true,
                              value: _schoolTypeFilter,
                              items: const [
                                ComboBoxItem(value: 'All', child: Text('All Schools')),
                                ComboBoxItem(value: 'GOVT', child: Text('Government')),
                                ComboBoxItem(value: 'AIDED', child: Text('Aided')),
                              ],
                              onChanged: (v) => setState(() => _schoolTypeFilter = v ?? 'All'),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: InfoLabel(
                            label: 'Extra Students %',
                            child: NumberBox<double>(
                              value: _additionalStudentsPct,
                              min: 0,
                              max: 50,
                              onChanged: (v) => setState(() => _additionalStudentsPct = v ?? 5),
                              mode: SpinButtonPlacementMode.inline,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: InfoLabel(
                            label: 'Uniform Pairs',
                            child: NumberBox<int>(
                              value: _uniformPairsMultiplier,
                              min: 1,
                              max: 5,
                              onChanged: (v) => setState(() => _uniformPairsMultiplier = v ?? 2),
                              mode: SpinButtonPlacementMode.inline,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: InfoLabel(
                            label: 'Book Discount %',
                            child: NumberBox<double>(
                              value: _textbookDiscountPct,
                              min: 0,
                              max: 100,
                              onChanged: (v) => setState(() => _textbookDiscountPct = v ?? 0),
                              mode: SpinButtonPlacementMode.inline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Table 1 ────────────────────────────────────────
                        Text('Table 1: Region-wise Cost Summary', style: theme.typography.subtitle),
                        const SizedBox(height: 8),
                        _buildTable1(),

                        const SizedBox(height: 32),

                        // ── Table 2 — Class-wise ───────────────────────────
                        Row(
                          children: [
                            Text('Table 2: Class-wise Detail', style: theme.typography.subtitle),
                            const SizedBox(width: 16),
                            if (_regions.isNotEmpty)
                              SizedBox(
                                width: 200,
                                child: ComboBox<String>(
                                  isExpanded: true,
                                  value: _selectedRegion.isEmpty ? _regions.first['name'] as String : _selectedRegion,
                                  items: _regions.map((r) => ComboBoxItem<String>(
                                    value: r['name'] as String,
                                    child: Text(r['name'] as String),
                                  )).toList(),
                                  onChanged: (v) => setState(() => _selectedRegion = v ?? ''),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _buildTable2(),

                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTable1() {
    final data = _computeTable1();
    const regions = ['PDY', 'KKL', 'MAHE', 'YANAM'];
    final rows = [
      {'key': 'ncert', 'label': 'NCERT Books Cost'},
      {'key': 'samacheer', 'label': 'Samacheer Books Cost'},
      {'key': 'uniforms', 'label': 'Uniform Cloth Cost'},
      {'key': 'stitching', 'label': 'Stitching Cost'},
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Table(
          border: TableBorder.all(color: Colors.grey[30], borderRadius: BorderRadius.circular(4)),
          columnWidths: const {
            0: FlexColumnWidth(2.5),
            1: FlexColumnWidth(1), 2: FlexColumnWidth(1),
            3: FlexColumnWidth(1), 4: FlexColumnWidth(1),
            5: FlexColumnWidth(1.2),
          },
          children: [
            // Header
            TableRow(
              decoration: BoxDecoration(color: FluentTheme.of(context).accentColor.withValues(alpha: 0.12)),
              children: [
                const _TH('Item'), for (final r in regions) _TH(r), const _TH('Total'),
              ],
            ),
            // Data rows
            ...rows.map((row) {
              final key = row['key']!;
              final rowData = data[key] ?? {};
              final total = regions.fold(0.0, (sum, r) => sum + (rowData[r] ?? 0));
              return TableRow(children: [
                _TD(row['label']!, bold: true),
                ...regions.map((r) => _TD(_fmt(rowData[r] ?? 0))),
                _TD(_fmt(total), bold: true),
              ]);
            }),
            // Grand Total row
            TableRow(
              decoration: BoxDecoration(color: FluentTheme.of(context).accentColor.withValues(alpha: 0.08)),
              children: [
                const _TD('Grand Total', bold: true),
                ...regions.map((r) {
                  final col = rows.fold(0.0, (sum, row) => sum + (data[row['key']!]?[r] ?? 0));
                  return _TD(_fmt(col), bold: true);
                }),
                Builder(builder: (_) {
                  final grand = rows.fold(0.0, (sum, row) =>
                    sum + regions.fold(0.0, (s2, r) => s2 + (data[row['key']!]?[r] ?? 0)));
                  return _TD(_fmt(grand), bold: true);
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTable2() {
    final regionSchools = _selectedRegion.isEmpty ? _schools : _getSchoolsForRegion(_selectedRegion);
    
    // Build class-wise totals (boys + girls) for selected region
    final totals = <int, Map<String, int>>{};
    for (final school in regionSchools) {
      for (final cl in _classLevels) {
        final classId = cl['id'] as int;
        final sc = _getStudentCount(school['id'] as int, classId);
        totals[classId] = {
          'boys': (totals[classId]?['boys'] ?? 0) + sc['boys']!,
          'girls': (totals[classId]?['girls'] ?? 0) + sc['girls']!,
        };
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Table(
              border: TableBorder.all(color: Colors.grey[30], borderRadius: BorderRadius.circular(4)),
              columnWidths: {
                0: const FlexColumnWidth(1.5),
                for (int i = 0; i < _classLevels.length; i++) i + 1: const FlexColumnWidth(1),
                _classLevels.length + 1: const FlexColumnWidth(1.2),
              },
              children: [
                // Header row
                TableRow(
                  decoration: BoxDecoration(color: FluentTheme.of(context).accentColor.withValues(alpha: 0.12)),
                  children: [
                    const _TH('Category'),
                    ..._classLevels.map((cl) => _TH(cl['name'] as String)),
                    const _TH('Total'),
                  ],
                ),
                // Boys row
                TableRow(children: [
                  const _TD('Boys', bold: true),
                  ..._classLevels.map((cl) => _TD('${totals[cl['id']]?['boys'] ?? 0}')),
                  _TD('${totals.values.fold(0, (s, v) => s + (v['boys'] ?? 0))}', bold: true),
                ]),
                // Girls row
                TableRow(children: [
                  const _TD('Girls', bold: true),
                  ..._classLevels.map((cl) => _TD('${totals[cl['id']]?['girls'] ?? 0}')),
                  _TD('${totals.values.fold(0, (s, v) => s + (v['girls'] ?? 0))}', bold: true),
                ]),
                // Total row
                TableRow(
                  decoration: BoxDecoration(color: FluentTheme.of(context).accentColor.withValues(alpha: 0.08)),
                  children: [
                    const _TD('Total', bold: true),
                    ..._classLevels.map((cl) => _TD('${(totals[cl['id']]?['boys'] ?? 0) + (totals[cl['id']]?['girls'] ?? 0)}', bold: true)),
                    _TD('${totals.values.fold(0, (s, v) => s + (v['boys'] ?? 0) + (v['girls'] ?? 0))}', bold: true),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(double v) {
    if (v == 0) return '—';
    if (v >= 10000000) return '₹${(v / 10000000).toStringAsFixed(2)}Cr';
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(2)}L';
    return '₹${v.toStringAsFixed(0)}';
  }
}

class _TH extends StatelessWidget {
  final String text;
  const _TH(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
  );
}

class _TD extends StatelessWidget {
  final String text;
  final bool bold;
  const _TD(this.text, {this.bold = false});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(text, style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
  );
}
