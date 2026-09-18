import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/supply_data_provider.dart';

class UniformManagementScreen extends StatefulWidget {
  const UniformManagementScreen({super.key});

  @override
  State<UniformManagementScreen> createState() => _UniformManagementScreenState();
}

class _UniformManagementScreenState extends State<UniformManagementScreen> {
  String _searchQuery = '';
  int? _selectedGenderFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<SupplyDataProvider>(context, listen: false);
      provider.loadClassLevels(); // Ensures lookup data like gender and status is loaded
      provider.loadUniforms();
    });
  }

  void _showUniformDialog([UniformItem? uniform]) {
    final isEditing = uniform != null;
    final nameController = TextEditingController(text: uniform?.name ?? '');
    
    int? selectedGenderId = uniform?.genderTypeId;
    int? selectedStatusId = uniform?.statusId;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return ContentDialog(
              title: Text(isEditing ? 'Edit Uniform Item' : 'Add New Uniform Item'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InfoLabel(
                      label: 'Uniform Name',
                      child: TextBox(
                        controller: nameController,
                        placeholder: 'e.g. Shirt, Pant, Skirt',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Gender Type',
                      child: Consumer<SupplyDataProvider>(
                        builder: (context, provider, child) {
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select Gender'),
                            value: selectedGenderId,
                            items: provider.genders.map((g) {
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
                      label: 'Status',
                      child: Consumer<SupplyDataProvider>(
                        builder: (context, provider, child) {
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select Status'),
                            value: selectedStatusId,
                            items: provider.statuses.map((s) {
                              return ComboBoxItem<int>(
                                value: s['id'] as int,
                                child: Text(s['name']),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedStatusId = val),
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
                        selectedGenderId == null ||
                        selectedStatusId == null) {
                      return; // Validation fails
                    }
                    final newItem = UniformItem(
                      id: uniform?.id,
                      name: nameController.text,
                      genderTypeId: selectedGenderId!,
                      statusId: selectedStatusId!,
                    );
                    
                    Provider.of<SupplyDataProvider>(context, listen: false).saveUniform(newItem);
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
        content: const Text('Are you sure you want to delete this uniform item?'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<SupplyDataProvider>(context, listen: false).deleteUniform(id);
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
        title: const Text('Uniform Item Master'),
        commandBar: FilledButton(
          style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(const Color(0xFF6366f1))),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add, size: 12),
              SizedBox(width: 8),
              Text('+ Add Uniform Item'),
            ],
          ),
          onPressed: () => _showUniformDialog(),
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Uniform Item Master',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Define the complete list of standard items that can be allocated to students.',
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
                          Text('Download Uniform Items Template'),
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
                        Text('Uniform Item Filters', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 250,
                          child: TextBox(
                            placeholder: 'Search uniform items by name',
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
                              placeholder: const Text('All Gender Targets'),
                              value: _selectedGenderFilter,
                              items: [
                                const ComboBoxItem<int>(value: null, child: Text('All Gender Targets')),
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

                    var filteredItems = provider.uniforms.where((u) {
                      final matchesSearch = _searchQuery.isEmpty || u.name.toLowerCase().contains(_searchQuery.toLowerCase());
                      final matchesGender = _selectedGenderFilter == null || u.genderTypeId == _selectedGenderFilter;
                      return matchesSearch && matchesGender;
                    }).toList();

                    if (filteredItems.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(48.0),
                        child: Center(
                          child: Text('No uniform items found.', style: TextStyle(color: Color(0xFF6b7280))),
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
                        4: FlexColumnWidth(1),
                      },
                      children: [
                        // Header
                        TableRow(
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: Colors.grey[200]!)),
                          ),
                          children: const [
                            _TH('ITEM ID'),
                            _TH('ITEM NAME'),
                            _TH('GENDER TARGET'),
                            _TH('STATUS'),
                            _TH('ACTIONS'),
                          ],
                        ),
                        // Rows
                        ...filteredItems.map((u) {
                          final gender = provider.genders.where((g) => g['id'] == u.genderTypeId).firstOrNull;
                          final status = provider.statuses.where((s) => s['id'] == u.statusId).firstOrNull;
                          
                          return TableRow(
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: Colors.grey[100]!)),
                            ),
                            children: [
                              _TD('#\${u.id}'),
                              _TD(u.name, bold: true),
                              _TD(gender?['name'] ?? '—'),
                              _TD(status?['name'] ?? '—'),
                              Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(FluentIcons.edit, color: Color(0xFF6366f1), size: 14),
                                      onPressed: () => _showUniformDialog(u),
                                    ),
                                    IconButton(
                                      icon: Icon(FluentIcons.delete, color: Colors.red, size: 14),
                                      onPressed: () => _confirmDelete(u.id!),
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
