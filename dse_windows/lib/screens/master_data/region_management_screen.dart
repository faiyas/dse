import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/master_data_provider.dart';

class RegionManagementScreen extends StatefulWidget {
  const RegionManagementScreen({super.key});

  @override
  State<RegionManagementScreen> createState() => _RegionManagementScreenState();
}

class _RegionManagementScreenState extends State<RegionManagementScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<MasterDataProvider>(context, listen: false).loadRegions();
    });
  }

  void _showRegionDialog([Region? region]) {
    final isEditing = region != null;
    final nameController = TextEditingController(text: region?.name ?? '');
    final codeController = TextEditingController(text: region?.code ?? '');
    final descController = TextEditingController(text: region?.description ?? '');

    showDialog(
      context: context,
      builder: (context) {
        return ContentDialog(
          title: Text(isEditing ? 'Edit Region' : 'Add New Region'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InfoLabel(
                label: 'Region Name',
                child: TextBox(
                  controller: nameController,
                  placeholder: 'e.g. Karaikal',
                ),
              ),
              const SizedBox(height: 12),
              InfoLabel(
                label: 'Region Code',
                child: TextBox(
                  controller: codeController,
                  placeholder: 'e.g. KKL',
                ),
              ),
              const SizedBox(height: 12),
              InfoLabel(
                label: 'Description (Optional)',
                child: TextBox(
                  controller: descController,
                  placeholder: 'Enter description',
                  maxLines: 3,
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
                if (nameController.text.isEmpty || codeController.text.isEmpty) {
                  return;
                }
                final newRegion = Region(
                  id: region?.id,
                  name: nameController.text,
                  code: codeController.text,
                  description: descController.text,
                );
                
                final provider = Provider.of<MasterDataProvider>(context, listen: false);
                if (isEditing) {
                  provider.updateRegion(newRegion);
                } else {
                  provider.addRegion(newRegion);
                }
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
        content: const Text('Are you sure you want to delete this region? Zones associated with it might be affected.'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<MasterDataProvider>(context, listen: false).deleteRegion(id);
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
        title: const Text('Region Management'),
        commandBar: FilledButton(
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add),
              SizedBox(width: 8),
              Text('Add Region'),
            ],
          ),
          onPressed: () => _showRegionDialog(),
        ),
      ),
      content: Consumer<MasterDataProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: ProgressRing());
          }

          if (provider.regions.isEmpty) {
            return const Center(child: Text('No regions found. Click Add Region to create one.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.regions.length,
            itemBuilder: (context, index) {
              final region = provider.regions[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(FluentIcons.globe, size: 32),
                  title: Text('\${region.name} (\${region.code})'),
                  subtitle: Text(region.description ?? 'No description'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(FluentIcons.edit),
                        onPressed: () => _showRegionDialog(region),
                      ),
                      IconButton(
                        icon: Icon(FluentIcons.delete, color: Colors.red),
                        onPressed: () => _confirmDelete(region.id!),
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
