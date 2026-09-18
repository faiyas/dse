import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/distribution_data_provider.dart';
import '../../providers/supply_data_provider.dart';
import '../../providers/app_provider.dart';
import 'widgets/context_selector_bar.dart';

class NotebookDistributionScreen extends StatefulWidget {
  const NotebookDistributionScreen({super.key});

  @override
  State<NotebookDistributionScreen> createState() => _NotebookDistributionScreenState();
}

class _NotebookDistributionScreenState extends State<NotebookDistributionScreen> {
  // key: "notebookItemId-classLevelId"
  final Map<String, NotebookDistributionEntry> _entriesMap = {};
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final dist = Provider.of<DistributionDataProvider>(context, listen: false);
      if (dist.schools.isEmpty) dist.loadSchools();
      final supply = Provider.of<SupplyDataProvider>(context, listen: false);
      if (supply.classLevels.isEmpty) supply.loadClassLevels();
      if (supply.notebooks.isEmpty) supply.loadNotebooks();
      if (supply.notebookConfigs.isEmpty) supply.loadNotebookConfigs();
    });
  }

  Future<void> _loadData() async {
    final dist = Provider.of<DistributionDataProvider>(context, listen: false);
    final app = Provider.of<AppProvider>(context, listen: false);
    if (dist.selectedSchool == null || app.activeAcademicYearId == null) return;

    final existing = await dist.loadNotebookDistributions(
      dist.selectedSchool!.id,
      app.activeAcademicYearId!,
    );

    final map = <String, NotebookDistributionEntry>{};
    for (final e in existing) {
      map['${e.notebookItemId}-${e.classLevelId}'] = e;
    }
    if (mounted) setState(() { _entriesMap.addAll(map); _isLoaded = true; });
  }

  NotebookDistributionEntry _getOrCreate(int notebookItemId, int classLevelId) {
    final key = '$notebookItemId-$classLevelId';
    final dist = Provider.of<DistributionDataProvider>(context, listen: false);
    final app = Provider.of<AppProvider>(context, listen: false);
    return _entriesMap.putIfAbsent(key, () => NotebookDistributionEntry(
      schoolId: dist.selectedSchool!.id,
      classLevelId: classLevelId,
      notebookItemId: notebookItemId,
      academicYearId: app.activeAcademicYearId!,
    ));
  }

  void _handleSave() async {
    await Provider.of<DistributionDataProvider>(context, listen: false)
        .saveNotebookDistributions(_entriesMap.values.toList());
    if (mounted) {
      final msg = Provider.of<DistributionDataProvider>(context, listen: false).saveMessage;
      displayInfoBar(context, builder: (ctx, close) => InfoBar(
        title: Text(msg ?? 'Saved'),
        severity: InfoBarSeverity.success,
        onClose: close,
      ));
      Provider.of<DistributionDataProvider>(context, listen: false).clearSaveMessage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage(
      header: PageHeader(
        title: const Text('Notebook Distribution'),
        commandBar: Consumer<DistributionDataProvider>(
          builder: (_, dist, __) => FilledButton(
            onPressed: _isLoaded && !dist.isSaving ? _handleSave : null,
            child: dist.isSaving
                ? const SizedBox(width: 16, height: 16, child: ProgressRing(strokeWidth: 2))
                : const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(FluentIcons.save), SizedBox(width: 8), Text('Save All'),
                  ]),
          ),
        ),
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ContextSelectorBar(),
          Consumer2<DistributionDataProvider, AppProvider>(
            builder: (context, dist, app, _) {
              if (dist.selectedSchool == null || app.activeAcademicYearId == null) {
                return const Expanded(child: Center(child: Text('Select a School above to begin.')));
              }
              if (!_isLoaded) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
                return const Expanded(child: Center(child: ProgressRing()));
              }
              return Expanded(
                child: Consumer<SupplyDataProvider>(
                  builder: (context, supply, _) {
                    if (supply.notebooks.isEmpty) {
                      return const Center(child: Text('No notebook items configured. Add notebooks in Notebook Master.'));
                    }

                    // Group configured notebooks by curriculum
                    final configuredNotebookIds = supply.notebookConfigs.map((c) => c.notebookItemId).toSet();
                    final configuredNotebooks = supply.notebooks.where((n) => configuredNotebookIds.contains(n.id)).toList();

                    final ncertNotebooks = configuredNotebooks.where((n) {
                      final configs = supply.notebookConfigs.where((c) => c.notebookItemId == n.id);
                      return configs.any((c) => c.curriculum == 'NCERT');
                    }).toList();

                    final samacheerNotebooks = configuredNotebooks.where((n) {
                      final configs = supply.notebookConfigs.where((c) => c.notebookItemId == n.id);
                      return configs.any((c) => c.curriculum == 'Samacheer');
                    }).toList();

                    return ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        if (ncertNotebooks.isNotEmpty) ...[
                          _buildSection('NCERT Notebooks', ncertNotebooks, supply.classLevels),
                          const SizedBox(height: 16),
                        ],
                        if (samacheerNotebooks.isNotEmpty) ...[
                          _buildSection('Samacheer Notebooks', samacheerNotebooks, supply.classLevels),
                        ],
                        if (ncertNotebooks.isEmpty && samacheerNotebooks.isEmpty)
                          const Center(child: Padding(
                            padding: EdgeInsets.all(48),
                            child: Text('No configured notebooks found. Please configure notebooks first.'),
                          )),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List notebooks, List classLevels) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: FluentTheme.of(context).typography.subtitle),
            const SizedBox(height: 12),
            Table(
              border: TableBorder.all(color: Colors.grey[30], borderRadius: BorderRadius.circular(4)),
              columnWidths: const {
                0: FlexColumnWidth(2),
                1: FlexColumnWidth(1.5),
                2: FlexColumnWidth(1),
                3: FlexColumnWidth(1),
                4: FlexColumnWidth(1),
              },
              children: [
                TableRow(
                  decoration: BoxDecoration(color: FluentTheme.of(context).accentColor.withOpacity(0.1)),
                  children: const [
                    _TableHeader('Notebook'),
                    _TableHeader('Class Level'),
                    _TableHeader('Boys'),
                    _TableHeader('Girls'),
                    _TableHeader('Old Stock'),
                  ],
                ),
                ...notebooks.expand((nb) => classLevels.map((cl) {
                  final entry = _getOrCreate(nb.id, cl.id);
                  return TableRow(children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text('${nb.name}\n${nb.pages} pages', style: const TextStyle(fontSize: 12)),
                    ),
                    Padding(padding: const EdgeInsets.all(8), child: Text(cl.name)),
                    Padding(padding: const EdgeInsets.all(4), child: _InlineCountBox(
                      value: entry.boysCount, onChanged: (v) => setState(() => entry.boysCount = v))),
                    Padding(padding: const EdgeInsets.all(4), child: _InlineCountBox(
                      value: entry.girlsCount, onChanged: (v) => setState(() => entry.girlsCount = v))),
                    Padding(padding: const EdgeInsets.all(4), child: _InlineCountBox(
                      value: entry.oldStock, onChanged: (v) => setState(() => entry.oldStock = v))),
                  ]);
                })),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  final String text;
  const _TableHeader(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
  );
}

class _InlineCountBox extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _InlineCountBox({required this.value, required this.onChanged});
  @override
  State<_InlineCountBox> createState() => _InlineCountBoxState();
}

class _InlineCountBoxState extends State<_InlineCountBox> {
  late TextEditingController _ctrl;
  @override void initState() { super.initState(); _ctrl = TextEditingController(text: widget.value.toString()); }
  @override void didUpdateWidget(_InlineCountBox old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && _ctrl.text != widget.value.toString()) _ctrl.text = widget.value.toString();
  }
  @override void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => TextBox(
    controller: _ctrl,
    keyboardType: TextInputType.number,
    onChanged: (v) => widget.onChanged(int.tryParse(v) ?? 0),
  );
}
