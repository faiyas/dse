import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/distribution_data_provider.dart';
import '../../providers/supply_data_provider.dart';
import '../../providers/app_provider.dart';
import 'widgets/context_selector_bar.dart';

class UniformDistributionScreen extends StatefulWidget {
  const UniformDistributionScreen({super.key});

  @override
  State<UniformDistributionScreen> createState() => _UniformDistributionScreenState();
}

class _UniformDistributionScreenState extends State<UniformDistributionScreen> {
  // key: "itemId-classLevelId"
  final Map<String, UniformDistributionEntry> _entriesMap = {};
  bool _isLoaded = false;
  String _distributionDate = '';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _distributionDate = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final dist = Provider.of<DistributionDataProvider>(context, listen: false);
      if (dist.schools.isEmpty) dist.loadSchools();
      final supply = Provider.of<SupplyDataProvider>(context, listen: false);
      if (supply.classLevels.isEmpty) supply.loadClassLevels();
      if (supply.uniforms.isEmpty) supply.loadUniforms();
      if (supply.uniformConfigs.isEmpty) supply.loadUniformConfigs();
    });
  }

  Future<void> _loadData() async {
    final dist = Provider.of<DistributionDataProvider>(context, listen: false);
    final app = Provider.of<AppProvider>(context, listen: false);
    if (dist.selectedSchool == null || app.activeAcademicYearId == null) return;

    final existing = await dist.loadUniformDistributions(
      dist.selectedSchool!.id,
      app.activeAcademicYearId!,
    );

    final map = <String, UniformDistributionEntry>{};
    for (final e in existing) {
      map['${e.itemId}-${e.classLevelId}'] = e;
    }
    if (mounted) setState(() { _entriesMap.addAll(map); _isLoaded = true; });
  }

  UniformDistributionEntry _getOrCreate(int itemId, int classLevelId) {
    final key = '$itemId-$classLevelId';
    final dist = Provider.of<DistributionDataProvider>(context, listen: false);
    final app = Provider.of<AppProvider>(context, listen: false);
    return _entriesMap.putIfAbsent(key, () => UniformDistributionEntry(
      schoolId: dist.selectedSchool!.id,
      classLevelId: classLevelId,
      itemId: itemId,
      academicYearId: app.activeAcademicYearId!,
      distributionDate: _distributionDate,
    ));
  }

  void _handleSave() async {
    // Ensure date is set on all entries
    for (final e in _entriesMap.values) {
      e.distributionDate = _distributionDate;
    }
    await Provider.of<DistributionDataProvider>(context, listen: false)
        .saveUniformDistributions(_entriesMap.values.toList());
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
        title: const Text('Uniform Distribution'),
        commandBar: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 160,
              child: InfoLabel(
                label: 'Distribution Date',
                child: TextBox(
                  controller: TextEditingController(text: _distributionDate),
                  onChanged: (v) => setState(() => _distributionDate = v),
                  placeholder: 'YYYY-MM-DD',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Consumer<DistributionDataProvider>(
              builder: (_, dist, __) => FilledButton(
                onPressed: _isLoaded && !dist.isSaving ? _handleSave : null,
                child: dist.isSaving
                    ? const SizedBox(width: 16, height: 16, child: ProgressRing(strokeWidth: 2))
                    : const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(FluentIcons.save), SizedBox(width: 8), Text('Save All'),
                      ]),
              ),
            ),
          ],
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
                    if (supply.uniforms.isEmpty) {
                      return const Center(child: Text('No uniform items found. Add items in Uniform Item Master.'));
                    }

                    // Only show items that have been configured
                    final configuredItemIds = supply.uniformConfigs.map((c) => c.itemId).toSet();
                    final configuredItems = supply.uniforms.where((u) => configuredItemIds.contains(u.id)).toList();

                    // Split by gender category
                    final boysItems = configuredItems.where((u) {
                      final g = supply.genders.firstWhere((g) => g['id'] == u.genderTypeId, orElse: () => {'name': ''});
                      return g['name'] == 'Boys' || g['name'] == 'Both';
                    }).toList();

                    final girlsItems = configuredItems.where((u) {
                      final g = supply.genders.firstWhere((g) => g['id'] == u.genderTypeId, orElse: () => {'name': ''});
                      return g['name'] == 'Girls' || g['name'] == 'Both';
                    }).toList();

                    return ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        if (boysItems.isNotEmpty) ...[
                          _buildSection('Boys Uniform Items', boysItems, supply.classLevels, 'Boys'),
                          const SizedBox(height: 16),
                        ],
                        if (girlsItems.isNotEmpty) ...[
                          _buildSection('Girls Uniform Items', girlsItems, supply.classLevels, 'Girls'),
                        ],
                        if (configuredItems.isEmpty)
                          const Center(child: Padding(
                            padding: EdgeInsets.all(48),
                            child: Text('No configured uniform items found. Configure items in Uniform Configuration.'),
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

  Widget _buildSection(String title, List items, List classLevels, String gender) {
    final genderColor = gender == 'Boys'
        ? const Color(0xFF1d4ed8).withOpacity(0.08)
        : const Color(0xFFbe185d).withOpacity(0.08);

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
                4: FlexColumnWidth(1.5),
              },
              children: [
                TableRow(
                  decoration: BoxDecoration(color: genderColor),
                  children: const [
                    _TableHeader('Uniform Item'),
                    _TableHeader('Class Level'),
                    _TableHeader('Boys'),
                    _TableHeader('Girls'),
                    _TableHeader('Total Distributed'),
                  ],
                ),
                ...items.expand((item) => classLevels.map((cl) {
                  final entry = _getOrCreate(item.id, cl.id);
                  return TableRow(children: [
                    Padding(padding: const EdgeInsets.all(8), child: Text(item.name, style: const TextStyle(fontSize: 12))),
                    Padding(padding: const EdgeInsets.all(8), child: Text(cl.name)),
                    Padding(padding: const EdgeInsets.all(4), child: _InlineCountBox(
                      value: entry.boysCount,
                      onChanged: (v) => setState(() {
                        entry.boysCount = v;
                        entry.distributedQuantity = entry.boysCount + entry.girlsCount;
                      }),
                    )),
                    Padding(padding: const EdgeInsets.all(4), child: _InlineCountBox(
                      value: entry.girlsCount,
                      onChanged: (v) => setState(() {
                        entry.girlsCount = v;
                        entry.distributedQuantity = entry.boysCount + entry.girlsCount;
                      }),
                    )),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: FluentTheme.of(context).accentColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${entry.boysCount + entry.girlsCount}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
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
