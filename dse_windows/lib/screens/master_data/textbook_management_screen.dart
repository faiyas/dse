import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/supply_data_provider.dart';

class TextbookManagementScreen extends StatefulWidget {
  const TextbookManagementScreen({super.key});

  @override
  State<TextbookManagementScreen> createState() => _TextbookManagementScreenState();
}

class _TextbookManagementScreenState extends State<TextbookManagementScreen> {
  String _searchQuery = '';
  int? _selectedClassFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<SupplyDataProvider>(context, listen: false);
      provider.loadClassLevels();
      provider.loadTextbooks();
    });
  }

  void _showTextbookDialog([Textbook? textbook]) {
    final isEditing = textbook != null;
    final nameController = TextEditingController(text: textbook?.name ?? '');
    final subjectController = TextEditingController(text: textbook?.subject ?? '');
    final rateController = TextEditingController(text: textbook?.rate?.toString() ?? '');
    
    int? selectedClassId = textbook?.classLevelId;
    String? selectedCurriculum = textbook?.curriculum;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return ContentDialog(
              title: Text(isEditing ? 'Edit Textbook' : 'Add New Textbook'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InfoLabel(
                      label: 'Textbook Name',
                      child: TextBox(
                        controller: nameController,
                        placeholder: 'e.g. Science Textbook Vol 1',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Subject (Optional)',
                      child: TextBox(
                        controller: subjectController,
                        placeholder: 'e.g. Science',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Rate (Optional)',
                      child: TextBox(
                        controller: rateController,
                        placeholder: 'e.g. 150.00',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Curriculum',
                      child: ComboBox<String>(
                        isExpanded: true,
                        placeholder: const Text('Select Curriculum'),
                        value: selectedCurriculum,
                        items: const [
                          ComboBoxItem(value: 'NCERT', child: Text('NCERT')),
                          ComboBoxItem(value: 'Samacheer', child: Text('Samacheer')),
                        ],
                        onChanged: (val) => setStateDialog(() => selectedCurriculum = val),
                      ),
                    ),
                    const SizedBox(height: 12),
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
                    if (nameController.text.isEmpty || 
                        selectedClassId == null ||
                        selectedCurriculum == null) {
                      return; // Validation fails
                    }
                    final newItem = Textbook(
                      id: textbook?.id,
                      name: nameController.text,
                      code: textbook?.code ?? '',
                      subject: subjectController.text.isEmpty ? '' : subjectController.text,
                      classLevelId: selectedClassId!,
                      curriculum: selectedCurriculum!,
                      rate: double.tryParse(rateController.text) ?? 0.0,
                      oldStock: textbook?.oldStock ?? 0,
                    );
                    
                    Provider.of<SupplyDataProvider>(context, listen: false).saveTextbook(newItem);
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
        content: const Text('Are you sure you want to delete this textbook?'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<SupplyDataProvider>(context, listen: false).deleteTextbook(id);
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
        title: const Text('Master Catalog'),
        commandBar: FilledButton(
          style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(const Color(0xFF6366f1))),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add, size: 12),
              SizedBox(width: 8),
              Text('+ Add Textbook'),
            ],
          ),
          onPressed: () => _showTextbookDialog(),
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Textbook Master Catalog',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Manage the central repository of all textbooks across both curriculums.',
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
                          Text('Download Textbooks Template'),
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
                        Icon(FluentIcons.filter, size: 14, color: Color(0xFF6b7280)),
                        SizedBox(width: 8),
                        Text('Textbook Filters', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 250,
                          child: TextBox(
                            placeholder: 'Search textbook by name',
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

                    var filteredItems = provider.textbooks.where((b) {
                      final matchesSearch = _searchQuery.isEmpty || b.name.toLowerCase().contains(_searchQuery.toLowerCase());
                      final matchesClass = _selectedClassFilter == null || b.classLevelId == _selectedClassFilter;
                      return matchesSearch && matchesClass;
                    }).toList();

                    if (filteredItems.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(48.0),
                        child: Center(
                          child: Text('No textbooks found.', style: TextStyle(color: Color(0xFF6b7280))),
                        ),
                      );
                    }

                    return Table(
                      border: TableBorder.all(color: Colors.transparent),
                      columnWidths: const {
                        0: FlexColumnWidth(1),
                        1: FlexColumnWidth(3),
                        2: FlexColumnWidth(2),
                        3: FlexColumnWidth(2),
                        4: FlexColumnWidth(1.5),
                        5: FlexColumnWidth(1.5),
                        6: FlexColumnWidth(1),
                      },
                      children: [
                        // Header
                        TableRow(
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: Colors.grey[200]!)),
                          ),
                          children: const [
                            _TH('ID'),
                            _TH('TEXTBOOK NAME'),
                            _TH('CLASS LEVEL'),
                            _TH('SUBJECT'),
                            _TH('CURRICULUM'),
                            _TH('RATE'),
                            _TH('ACTIONS'),
                          ],
                        ),
                        // Rows
                        ...filteredItems.map((b) {
                          final classLvl = provider.classLevels.where((cl) => cl.id == b.classLevelId).firstOrNull;
                          
                          return TableRow(
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: Colors.grey[100]!)),
                            ),
                            children: [
                              _TD('#\${b.id}'),
                              _TD(b.name, bold: true),
                              _TD(classLvl?.name ?? '—'),
                              _TD(b.subject ?? '—'),
                              _TD(b.curriculum ?? '—'),
                              _TD(b.rate != null ? '₹\${b.rate}' : '—'),
                              Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(FluentIcons.edit, color: Color(0xFF6366f1), size: 14),
                                      onPressed: () => _showTextbookDialog(b),
                                    ),
                                    IconButton(
                                      icon: Icon(FluentIcons.delete, color: Colors.red, size: 14),
                                      onPressed: () => _confirmDelete(b.id!),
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
  const _TD(this.text, {this.bold = false});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    child: Text(text, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w600 : FontWeight.normal, color: const Color(0xFF374151))),
  );
}
