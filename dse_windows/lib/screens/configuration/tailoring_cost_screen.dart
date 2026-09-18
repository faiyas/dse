import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/supply_data_provider.dart';
import '../../providers/app_provider.dart';

class TailoringCostScreen extends StatefulWidget {
  const TailoringCostScreen({super.key});

  @override
  State<TailoringCostScreen> createState() => _TailoringCostScreenState();
}

class _TailoringCostScreenState extends State<TailoringCostScreen> {
  String _searchQuery = '';
  int? _selectedClassFilter;
  int? _selectedGenderFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<SupplyDataProvider>(context, listen: false);
      provider.loadClassLevels();
      provider.loadUniforms();
      provider.loadTailoringCosts();
    });
  }

  void _showConfigDialog([TailoringCost? cost]) {
    final isEditing = cost != null;
    final costController = TextEditingController(text: cost?.cost.toString() ?? '');
    
    int? selectedClassId = cost?.classLevelId;
    int? selectedGenderId = cost?.genderId;
    int? selectedItemId = cost?.itemId;
    
    final appProvider = Provider.of<AppProvider>(context, listen: false);
    final academicYearId = appProvider.activeAcademicYearId;

    if (academicYearId == null) {
      showDialog(
        context: context,
        builder: (context) => ContentDialog(
          title: const Text('Error'),
          content: const Text('No active Academic Year found. Please set an academic year first.'),
          actions: [
            Button(onPressed: () => Navigator.pop(context), child: const Text('OK'))
          ],
        )
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return ContentDialog(
              title: Text(isEditing ? 'Edit Tailoring Cost' : 'Add Tailoring Cost'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InfoLabel(
                      label: 'Class Level',
                      child: Consumer<SupplyDataProvider>(
                        builder: (context, provider, child) {
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select Class Level'),
                            value: selectedClassId,
                            items: provider.classLevels.map((c) {
                              return ComboBoxItem<int>(
                                value: c.id,
                                child: Text(c.name),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedClassId = val),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Gender Target',
                      child: Consumer<SupplyDataProvider>(
                        builder: (context, provider, child) {
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select Gender'),
                            value: selectedGenderId,
                            items: provider.genders.where((g) => g['name'] != 'Both').map((g) {
                              return ComboBoxItem<int>(
                                value: g['id'] as int,
                                child: Text(g['name']),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedGenderId = val),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Uniform Item',
                      child: Consumer<SupplyDataProvider>(
                        builder: (context, provider, child) {
                          final items = provider.uniforms.where((u) {
                            if (selectedGenderId == null) return true;
                            final itemGender = provider.genders.firstWhere((g) => g['id'] == u.genderTypeId, orElse: () => {'name': ''})['name'];
                            final targetGender = provider.genders.firstWhere((g) => g['id'] == selectedGenderId, orElse: () => {'name': ''})['name'];
                            return itemGender == 'Both' || itemGender == targetGender;
                          }).toList();
                          
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select Uniform Item'),
                            value: selectedItemId,
                            items: items.map((u) {
                              return ComboBoxItem<int>(
                                value: u.id,
                                child: Text(u.name),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedItemId = val),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Stitching Cost (₹)',
                      child: TextBox(
                        controller: costController,
                        placeholder: 'e.g. 150.00',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                Button(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (selectedClassId == null || 
                        selectedGenderId == null ||
                        selectedItemId == null ||
                        costController.text.isEmpty) {
                      return; // Validation fails
                    }
                    final newCost = TailoringCost(
                      id: cost?.id,
                      classLevelId: selectedClassId!,
                      genderId: selectedGenderId!,
                      itemId: selectedItemId!,
                      academicYearId: academicYearId,
                      cost: double.tryParse(costController.text) ?? 0.0,
                    );
                    
                    Provider.of<SupplyDataProvider>(context, listen: false).saveTailoringCost(newCost);
                    Navigator.pop(context);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          }
        );
      },
    );
  }

  void _confirmDelete(int id) {
    showDialog(
      context: context,
      builder: (context) => ContentDialog(
        title: const Text('Confirm Delete'),
        content: const Text('Are you sure you want to delete this cost configuration?'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<SupplyDataProvider>(context, listen: false).deleteTailoringCost(id);
              Navigator.pop(context);
            },
            child: const Text('Delete'),
          ),
        ],
      )
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage.scrollable(
      header: PageHeader(
        title: const Text('Tailoring Cost Configuration'),
        commandBar: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF10b981).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Row(
                children: [
                  Icon(FluentIcons.shield, color: Color(0xFF10b981), size: 12),
                  SizedBox(width: 6),
                  Text('Admin Mode Active', style: TextStyle(color: Color(0xFF10b981), fontWeight: FontWeight.bold, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton(
              style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(const Color(0xFF6366f1))),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(FluentIcons.add, size: 12),
                  SizedBox(width: 8),
                  Text('+ Add Cost Config'),
                ],
              ),
              onPressed: () => _showConfigDialog(),
            ),
          ],
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tailoring Cost Configuration',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Predefine and manage standard tailoring stitching costs class-wise and gender-wise.',
                style: TextStyle(fontSize: 14, color: Color(0xFF6b7280)),
              ),
              const SizedBox(height: 16),

              // Mock File Import Bar
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey[300]!, style: BorderStyle.solid),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Button(
                      child: const Row(
                        children: [
                          Icon(FluentIcons.download, size: 12),
                          SizedBox(width: 8),
                          Text('Download Tailoring Costs Template'),
                        ],
                      ),
                      onPressed: () {},
                    ),
                    const SizedBox(width: 12),
                    Button(
                      child: const Row(
                        children: [
                          Icon(FluentIcons.document, size: 12),
                          SizedBox(width: 8),
                          Text('Choose Excel file...'),
                        ],
                      ),
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Filter Section
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[200]!),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8, offset: const Offset(0, 2))
                  ],
                ),
                child: Column(
                  children: [
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(FluentIcons.settings, size: 14, color: Color(0xFF6b7280)),
                        SizedBox(width: 8),
                        Text('Tailoring Cost Filters', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 250,
                          child: TextBox(
                            placeholder: 'Search uniform item (e.g. Shirt)',
                            prefix: const Padding(
                              padding: EdgeInsets.only(left: 8.0),
                              child: Icon(FluentIcons.search, color: Colors.grey),
                            ),
                            onChanged: (v) => setState(() => _searchQuery = v),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Consumer<SupplyDataProvider>(
                          builder: (context, provider, _) {
                            return ComboBox<int>(
                              placeholder: const Text('All Classes'),
                              value: _selectedClassFilter,
                              items: [
                                const ComboBoxItem<int>(value: null, child: Text('All Classes')),
                                ...provider.classLevels.map((c) => ComboBoxItem<int>(value: c.id, child: Text(c.name))),
                              ],
                              onChanged: (v) => setState(() => _selectedClassFilter = v),
                            );
                          },
                        ),
                        const SizedBox(width: 16),
                        Consumer<SupplyDataProvider>(
                          builder: (context, provider, _) {
                            return ComboBox<int>(
                              placeholder: const Text('All Genders'),
                              value: _selectedGenderFilter,
                              items: [
                                const ComboBoxItem<int>(value: null, child: Text('All Genders')),
                                ...provider.genders.map((g) => ComboBoxItem<int>(value: g['id'] as int, child: Text(g['name']))),
                              ],
                              onChanged: (v) => setState(() => _selectedGenderFilter = v),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Data Table
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[200]!),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8, offset: const Offset(0, 2))
                  ],
                ),
                child: Consumer<SupplyDataProvider>(
                  builder: (context, provider, child) {
                    if (provider.isLoading) {
                      return const Padding(padding: EdgeInsets.all(32), child: Center(child: ProgressRing()));
                    }

                    var filteredItems = provider.tailoringCosts.where((c) {
                      final item = provider.uniforms.where((u) => u.id == c.itemId).firstOrNull;
                      final matchesSearch = _searchQuery.isEmpty || (item?.name.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false);
                      final matchesClass = _selectedClassFilter == null || c.classLevelId == _selectedClassFilter;
                      final matchesGender = _selectedGenderFilter == null || c.genderId == _selectedGenderFilter;
                      return matchesSearch && matchesClass && matchesGender;
                    }).toList();

                    if (filteredItems.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(48.0),
                        child: Center(
                          child: Text('No configuration items matching current filters.', style: TextStyle(color: Color(0xFF6b7280))),
                        ),
                      );
                    }

                    return Table(
                      border: TableBorder.all(color: Colors.transparent),
                      columnWidths: const {
                        0: FlexColumnWidth(2),
                        1: FlexColumnWidth(2),
                        2: FlexColumnWidth(3),
                        3: FlexColumnWidth(2),
                        4: FlexColumnWidth(1),
                      },
                      children: [
                        // Header
                        TableRow(
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: Colors.grey[200]!)),
                          ),
                          children: const [
                            _TH('CLASS'),
                            _TH('GENDER TARGET'),
                            _TH('UNIFORM ITEM'),
                            _TH('STITCHING COST (₹)'),
                            _TH('ACTIONS'),
                          ],
                        ),
                        // Rows
                        ...filteredItems.map((c) {
                          final classLvl = provider.classLevels.where((cl) => cl.id == c.classLevelId).firstOrNull;
                          final gender = provider.genders.where((g) => g['id'] == c.genderId).firstOrNull;
                          final item = provider.uniforms.where((u) => u.id == c.itemId).firstOrNull;
                          
                          return TableRow(
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: Colors.grey[100]!)),
                            ),
                            children: [
                              _TD(classLvl?.name ?? '—', bold: true),
                              _TD(gender?['name'] ?? '—'),
                              _TD(item?.name ?? '—'),
                              _TD('₹\${c.cost}', color: const Color(0xFF6366f1)),
                              Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(FluentIcons.edit, color: Color(0xFF6366f1), size: 14),
                                      onPressed: () => _showConfigDialog(c),
                                    ),
                                    IconButton(
                                      icon: Icon(FluentIcons.delete, color: Colors.red, size: 14),
                                      onPressed: () => _confirmDelete(c.id!),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ],
    );
  }
}

class _TH extends StatelessWidget {
  final String text;
  const _TH(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF6b7280), letterSpacing: 0.5)),
  );
}

class _TD extends StatelessWidget {
  final String text;
  final bool bold;
  final Color? color;
  const _TD(this.text, {this.bold = false, this.color});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    child: Text(text, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w600 : FontWeight.normal, color: color ?? const Color(0xFF374151))),
  );
}
