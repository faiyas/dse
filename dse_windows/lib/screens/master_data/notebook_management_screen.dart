import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/supply_data_provider.dart';

class NotebookManagementScreen extends StatefulWidget {
  const NotebookManagementScreen({super.key});

  @override
  State<NotebookManagementScreen> createState() => _NotebookManagementScreenState();
}

class _NotebookManagementScreenState extends State<NotebookManagementScreen> {
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<SupplyDataProvider>(context, listen: false);
      provider.loadNotebooks();
    });
  }

  void _showNotebookDialog([NotebookItem? notebook]) {
    final isEditing = notebook != null;
    final nameController = TextEditingController(text: notebook?.name ?? '');
    final pagesController = TextEditingController(text: notebook?.pages?.toString() ?? '');

    showDialog(
      context: context,
      builder: (context) {
        return ContentDialog(
          title: Text(isEditing ? 'Edit Notebook Item' : 'Add New Notebook Item'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InfoLabel(
                label: 'Notebook Name',
                child: TextBox(
                  controller: nameController,
                  placeholder: 'e.g. 192 Pages Unruled',
                ),
              ),
              const SizedBox(height: 12),
              InfoLabel(
                label: 'Pages',
                child: TextBox(
                  controller: pagesController,
                  placeholder: 'e.g. 192',
                ),
              ),
            ],
          ),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameController.text.isEmpty) return; // Validation fails
                
                final newItem = NotebookItem(
                  id: notebook?.id,
                  name: nameController.text,
                  notebookType: notebook?.notebookType ?? 'Unruled',
                  pages: int.tryParse(pagesController.text) ?? 0,
                  cost: notebook?.cost ?? 0.0,
                  oldStock: notebook?.oldStock ?? 0,
                );
                
                Provider.of<SupplyDataProvider>(context, listen: false).saveNotebook(newItem);
                Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  void _confirmDelete(int id) {
    showDialog(
      context: context,
      builder: (context) => ContentDialog(
        title: const Text('Confirm Delete'),
        content: const Text('Are you sure you want to delete this notebook?'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<SupplyDataProvider>(context, listen: false).deleteNotebook(id);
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
        title: const Text('Notebook Master'),
        commandBar: FilledButton(
          style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(const Color(0xFF6366f1))),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add, size: 12),
              SizedBox(width: 8),
              Text('+ Add Notebook'),
            ],
          ),
          onPressed: () => _showNotebookDialog(),
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Notebook Master Catalog',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Manage the standard list of notebook types distributed to students.',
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
                          Text('Download Notebooks Template'),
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
                        Text('Notebook Filters', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 400,
                          child: TextBox(
                            placeholder: 'Search notebook by name',
                            prefix: const Padding(
                              padding: EdgeInsets.only(left: 8.0),
                              child: Icon(FluentIcons.search, color: Colors.grey),
                            ),
                            onChanged: (v) => setState(() => _searchQuery = v),
                          ),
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

                    var filteredItems = provider.notebooks.where((n) {
                      return _searchQuery.isEmpty || n.name.toLowerCase().contains(_searchQuery.toLowerCase());
                    }).toList();

                    if (filteredItems.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(48.0),
                        child: Center(
                          child: Text('No notebooks found.', style: TextStyle(color: Color(0xFF6b7280))),
                        ),
                      );
                    }

                    return Table(
                      border: TableBorder.all(color: Colors.transparent),
                      columnWidths: const {
                        0: FlexColumnWidth(1),
                        1: FlexColumnWidth(4),
                        2: FlexColumnWidth(1),
                      },
                      children: [
                        // Header
                        TableRow(
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: Colors.grey[200]!)),
                          ),
                          children: const [
                            _TH('ID'),
                            _TH('NOTEBOOK NAME'),
                            _TH('ACTIONS'),
                          ],
                        ),
                        // Rows
                        ...filteredItems.map((n) {
                          return TableRow(
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: Colors.grey[100]!)),
                            ),
                            children: [
                              _TD('#\${n.id}'),
                              _TD(n.name, bold: true),
                              Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(FluentIcons.edit, color: Color(0xFF6366f1), size: 14),
                                      onPressed: () => _showNotebookDialog(n),
                                    ),
                                    IconButton(
                                      icon: Icon(FluentIcons.delete, color: Colors.red, size: 14),
                                      onPressed: () => _confirmDelete(n.id!),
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
