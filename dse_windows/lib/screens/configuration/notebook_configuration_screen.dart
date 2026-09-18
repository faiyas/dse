import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/supply_data_provider.dart';

class NotebookConfigurationScreen extends StatefulWidget {
  const NotebookConfigurationScreen({super.key});

  @override
  State<NotebookConfigurationScreen> createState() => _NotebookConfigurationScreenState();
}

class _NotebookConfigurationScreenState extends State<NotebookConfigurationScreen> {
  final List<String> curriculums = ['NCERT', 'Samacheer'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<SupplyDataProvider>(context, listen: false);
      provider.loadClassLevels();
      provider.loadNotebooks();
      provider.loadNotebookConfigs();
    });
  }

  void _showConfigDialog([NotebookConfiguration? config]) {
    final isEditing = config != null;
    final quantityController = TextEditingController(text: config?.quantity.toString() ?? '');
    
    int? selectedClassId = config?.classLevelId;
    int? selectedNotebookId = config?.notebookItemId;
    String? selectedCurriculum = config?.curriculum;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return ContentDialog(
              title: Text(isEditing ? 'Edit Notebook Config' : 'Add Notebook Config'),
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
                      label: 'Curriculum',
                      child: ComboBox<String>(
                        isExpanded: true,
                        placeholder: const Text('Select Curriculum'),
                        value: selectedCurriculum,
                        items: curriculums.map((c) {
                          return ComboBoxItem<String>(
                            value: c,
                            child: Text(c),
                          );
                        }).toList(),
                        onChanged: (val) => setStateDialog(() => selectedCurriculum = val),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Notebook Item',
                      child: Consumer<SupplyDataProvider>(
                        builder: (context, provider, child) {
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select Notebook Item'),
                            value: selectedNotebookId,
                            items: provider.notebooks.map((n) {
                              return ComboBoxItem<int>(
                                value: n.id,
                                child: Text(n.name),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedNotebookId = val),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Quantity per Student',
                      child: TextBox(
                        controller: quantityController,
                        placeholder: 'e.g. 5',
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
                        selectedCurriculum == null ||
                        selectedNotebookId == null ||
                        quantityController.text.isEmpty) {
                      return; // Validation fails
                    }
                    final newConfig = NotebookConfiguration(
                      id: config?.id,
                      classLevelId: selectedClassId!,
                      notebookItemId: selectedNotebookId!,
                      curriculum: selectedCurriculum!,
                      quantity: int.tryParse(quantityController.text) ?? 0,
                    );
                    
                    Provider.of<SupplyDataProvider>(context, listen: false).saveNotebookConfig(newConfig);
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
        content: const Text('Are you sure you want to delete this configuration?'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<SupplyDataProvider>(context, listen: false).deleteNotebookConfig(id);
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
    return ScaffoldPage(
      header: PageHeader(
        title: const Text('Notebook Configuration'),
        commandBar: FilledButton(
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add),
              SizedBox(width: 8),
              Text('Add Configuration'),
            ],
          ),
          onPressed: () => _showConfigDialog(),
        ),
      ),
      content: Consumer<SupplyDataProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: ProgressRing());
          }

          if (provider.notebookConfigs.isEmpty) {
            return const Center(child: Text('No notebook configurations found. Click Add to create one.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.notebookConfigs.length,
            itemBuilder: (context, index) {
              final config = provider.notebookConfigs[index];
              final classLvl = provider.classLevels.where((c) => c.id == config.classLevelId).firstOrNull;
              final notebook = provider.notebooks.where((n) => n.id == config.notebookItemId).firstOrNull;
              
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(FluentIcons.settings, size: 32),
                  title: Text("\${classLvl?.name ?? 'Unknown'} - \${config.curriculum}"),
                  subtitle: Text("Notebook: \${notebook?.name ?? 'Unknown'} | Quantity: \${config.quantity}"),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(FluentIcons.edit),
                        onPressed: () => _showConfigDialog(config),
                      ),
                      IconButton(
                        icon: Icon(FluentIcons.delete, color: Colors.red),
                        onPressed: () => _confirmDelete(config.id!),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
