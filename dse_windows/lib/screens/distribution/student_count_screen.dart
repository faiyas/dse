import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/distribution_data_provider.dart';
import '../../providers/supply_data_provider.dart';
import '../../providers/app_provider.dart';
import 'widgets/context_selector_bar.dart';

class StudentCountScreen extends StatefulWidget {
  const StudentCountScreen({super.key});

  @override
  State<StudentCountScreen> createState() => _StudentCountScreenState();
}

class _StudentCountScreenState extends State<StudentCountScreen> {
  List<StudentCountEntry> _entries = [];
  bool _isLoaded = false;
  bool _showCasteBreakdown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final distProvider = Provider.of<DistributionDataProvider>(context, listen: false);
      if (distProvider.schools.isEmpty) {
        distProvider.loadSchools();
      }
      final supplyProvider = Provider.of<SupplyDataProvider>(context, listen: false);
      if (supplyProvider.classLevels.isEmpty) {
        supplyProvider.loadClassLevels();
      }
    });
  }

  Future<void> _loadData() async {
    final distProvider = Provider.of<DistributionDataProvider>(context, listen: false);
    final supplyProvider = Provider.of<SupplyDataProvider>(context, listen: false);
    final appProvider = Provider.of<AppProvider>(context, listen: false);

    if (distProvider.selectedSchool == null || appProvider.activeAcademicYearId == null) return;

    final classIds = supplyProvider.classLevels.map((c) => c.id!).toList();
    final entries = await distProvider.loadStudentCounts(
      distProvider.selectedSchool!.id,
      appProvider.activeAcademicYearId!,
      classIds,
    );

    if (mounted) {
      setState(() {
        _entries = entries;
        _isLoaded = true;
      });
    }
  }

  void _handleSave() async {
    await Provider.of<DistributionDataProvider>(context, listen: false).saveStudentCounts(_entries);
    if (mounted) {
      final msg = Provider.of<DistributionDataProvider>(context, listen: false).saveMessage;
      displayInfoBar(context, builder: (ctx, close) {
        return InfoBar(
          title: Text(msg ?? 'Saved'),
          severity: InfoBarSeverity.success,
          onClose: close,
        );
      });
      Provider.of<DistributionDataProvider>(context, listen: false).clearSaveMessage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage(
      header: PageHeader(
        title: const Text('Student Count Entry'),
        commandBar: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ToggleButton(
              checked: _showCasteBreakdown,
              onChanged: (v) => setState(() => _showCasteBreakdown = v),
              child: const Row(
                children: [Icon(FluentIcons.group, size: 16), SizedBox(width: 6), Text('Caste Breakdown')],
              ),
            ),
            const SizedBox(width: 12),
            Consumer<DistributionDataProvider>(
              builder: (_, dist, __) => FilledButton(
                onPressed: _isLoaded && !dist.isSaving ? _handleSave : null,
                child: dist.isSaving
                    ? const SizedBox(width: 16, height: 16, child: ProgressRing(strokeWidth: 2))
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [Icon(FluentIcons.save), SizedBox(width: 8), Text('Save All')],
                      ),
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
                return const Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(FluentIcons.education, size: 48, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('Select a School above to begin entering student counts.'),
                      ],
                    ),
                  ),
                );
              }

              if (!_isLoaded) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
                return const Expanded(child: Center(child: ProgressRing()));
              }

              return Expanded(
                child: Consumer<SupplyDataProvider>(
                  builder: (context, supply, _) {
                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _entries.length,
                      itemBuilder: (context, i) {
                        final entry = _entries[i];
                        final classLevel = supply.classLevels.firstWhere(
                          (c) => c.id == entry.classLevelId,
                          orElse: () => supply.classLevels.first,
                        );

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Class header
                                Text(
                                  classLevel.name,
                                  style: FluentTheme.of(context).typography.subtitle,
                                ),
                                const SizedBox(height: 12),

                                // Boys / Girls row
                                Row(
                                  children: [
                                    Expanded(
                                      child: InfoLabel(
                                        label: 'Boys Count',
                                        child: _CountTextBox(
                                          value: entry.boysCount,
                                          onChanged: (v) => setState(() => entry.boysCount = v),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: InfoLabel(
                                        label: 'Girls Count',
                                        child: _CountTextBox(
                                          value: entry.girlsCount,
                                          onChanged: (v) => setState(() => entry.girlsCount = v),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: InfoLabel(
                                        label: 'Total',
                                        child: Container(
                                          height: 30,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: FluentTheme.of(context).accentColor.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            '${entry.boysCount + entry.girlsCount}',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                // Caste breakdown (toggle)
                                if (_showCasteBreakdown) ...[
                                  const SizedBox(height: 16),
                                  const Divider(),
                                  const SizedBox(height: 8),
                                  Text('Caste Breakdown', style: FluentTheme.of(context).typography.body),
                                  const SizedBox(height: 8),
                                  ...Provider.of<DistributionDataProvider>(context, listen: false)
                                      .casteCategories
                                      .map((caste) {
                                    final breakdown = entry.casteBreakdown[caste.id] ?? {'boys': 0, 'girls': 0};
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 80,
                                            child: Text(caste.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: InfoLabel(
                                              label: 'Boys',
                                              child: _CountTextBox(
                                                value: breakdown['boys']!,
                                                onChanged: (v) {
                                                  setState(() {
                                                    entry.casteBreakdown[caste.id] = {
                                                      'boys': v,
                                                      'girls': breakdown['girls']!,
                                                    };
                                                  });
                                                },
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: InfoLabel(
                                              label: 'Girls',
                                              child: _CountTextBox(
                                                value: breakdown['girls']!,
                                                onChanged: (v) {
                                                  setState(() {
                                                    entry.casteBreakdown[caste.id] = {
                                                      'boys': breakdown['boys']!,
                                                      'girls': v,
                                                    };
                                                  });
                                                },
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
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
}

/// A small TextBox pre-filled with an integer value.
class _CountTextBox extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _CountTextBox({required this.value, required this.onChanged});

  @override
  State<_CountTextBox> createState() => _CountTextBoxState();
}

class _CountTextBoxState extends State<_CountTextBox> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(_CountTextBox old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && _controller.text != widget.value.toString()) {
      _controller.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextBox(
      controller: _controller,
      keyboardType: TextInputType.number,
      onChanged: (v) => widget.onChanged(int.tryParse(v) ?? 0),
    );
  }
}
