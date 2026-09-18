import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/master_data_provider.dart';

class ZoneManagementScreen extends StatefulWidget {
  const ZoneManagementScreen({super.key});

  @override
  State<ZoneManagementScreen> createState() => _ZoneManagementScreenState();
}

class _ZoneManagementScreenState extends State<ZoneManagementScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<MasterDataProvider>(context, listen: false);
      provider.loadRegions();
      provider.loadZones();
    });
  }

  void _showZoneDialog([Zone? zone]) {
    final isEditing = zone != null;
    final nameController = TextEditingController(text: zone?.name ?? '');
    final codeController = TextEditingController(text: zone?.code ?? '');
    final headController = TextEditingController(text: zone?.headName ?? '');
    final mobileController = TextEditingController(text: zone?.mobileNumber ?? '');
    
    int? selectedRegionId = zone?.regionId;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return ContentDialog(
              title: Text(isEditing ? 'Edit Zone' : 'Add New Zone'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InfoLabel(
                      label: 'Region',
                      child: Consumer<MasterDataProvider>(
                        builder: (context, provider, child) {
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select a Region'),
                            value: selectedRegionId,
                            items: provider.regions.map((r) {
                              return ComboBoxItem<int>(
                                value: r.id,
                                child: Text(r.name),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedRegionId = val),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Zone Name',
                      child: TextBox(
                        controller: nameController,
                        placeholder: 'e.g. Zone 1',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Zone Code',
                      child: TextBox(
                        controller: codeController,
                        placeholder: 'e.g. Z1',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Head Name (Optional)',
                      child: TextBox(
                        controller: headController,
                        placeholder: 'e.g. John Doe',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Mobile Number (Optional)',
                      child: TextBox(
                        controller: mobileController,
                        placeholder: 'Enter 10-digit number',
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
                    if (nameController.text.isEmpty || codeController.text.isEmpty || selectedRegionId == null) {
                      return; // Validation fails
                    }
                    final newZone = Zone(
                      id: zone?.id,
                      name: nameController.text,
                      code: codeController.text,
                      regionId: selectedRegionId!,
                      headName: headController.text.isNotEmpty ? headController.text : null,
                      mobileNumber: mobileController.text.isNotEmpty ? mobileController.text : null,
                    );
                    
                    final provider = Provider.of<MasterDataProvider>(context, listen: false);
                    if (isEditing) {
                      provider.updateZone(newZone);
                    } else {
                      provider.addZone(newZone);
                    }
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
        content: const Text('Are you sure you want to delete this zone? Schools associated with it might be affected.'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<MasterDataProvider>(context, listen: false).deleteZone(id);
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
        title: const Text('Zone Management'),
        commandBar: FilledButton(
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add),
              SizedBox(width: 8),
              Text('Add Zone'),
            ],
          ),
          onPressed: () => _showZoneDialog(),
        ),
      ),
      content: Consumer<MasterDataProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: ProgressRing());
          }

          if (provider.zones.isEmpty) {
            return const Center(child: Text('No zones found. Click Add Zone to create one.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.zones.length,
            itemBuilder: (context, index) {
              final zone = provider.zones[index];
              final region = provider.regions.where((r) => r.id == zone.regionId).firstOrNull;
              
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(FluentIcons.group, size: 32),
                  title: Text('\${zone.name} (\${zone.code})'),
                  subtitle: Text("Region: \${region?.name ?? 'Unknown'} | Head: \${zone.headName ?? 'N/A'}"),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(FluentIcons.edit),
                        onPressed: () => _showZoneDialog(zone),
                      ),
                      IconButton(
                        icon: Icon(FluentIcons.delete, color: Colors.red),
                        onPressed: () => _confirmDelete(zone.id!),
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
