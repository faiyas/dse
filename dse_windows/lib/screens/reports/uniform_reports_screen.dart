import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/database/database_helper.dart';

class UniformReportsScreen extends StatefulWidget {
  const UniformReportsScreen({super.key});

  @override
  State<UniformReportsScreen> createState() => _UniformReportsScreenState();
}

class _UniformReportsScreenState extends State<UniformReportsScreen> {
  int _tabIndex = 0;
  bool _isLoading = false;

  // Mock data for the table layout matching the screenshot
  final List<String> _classes = [
    'LKG', 'UKG', 'Class 1', 'Class 2', 'Class 3', 'Class 4', 
    'Class 5', 'Class 6', 'Class 7', 'Class 8', 'Class 9', 
    'Class 10', 'Class 11', 'Class 12'
  ];

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage.scrollable(
      header: const PageHeader(
        title: Text('Uniform Reports'),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(FluentIcons.report_document, size: 24, color: Color(0xFF6366f1)),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Uniform Ledger Reports',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Generate customized tabular distribution logs, print outputs, or export to CSV spreadsheet files.',
                        style: TextStyle(fontSize: 14, color: Color(0xFF6b7280)),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Tabs
              Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.grey[200]!, width: 2)),
                ),
                child: Row(
                  children: [
                    _buildTab(0, 'School-wise', FluentIcons.education),
                    _buildTab(1, 'Zone-wise', FluentIcons.location),
                    _buildTab(2, 'Region-wise', FluentIcons.globe),
                    _buildTab(3, 'Overall Summary', FluentIcons.chart_series),
                    _buildTab(4, 'Requirement Matrix', FluentIcons.table),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Filters Configuration
              Container(
                padding: const EdgeInsets.all(24),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(FluentIcons.settings, size: 14, color: Color(0xFF6b7280)),
                        const SizedBox(width: 8),
                        const Text('Report Configuration', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                        const SizedBox(width: 24),
                        Button(
                          child: const Row(children: [Icon(FluentIcons.print, size: 12), SizedBox(width: 6), Text('Print / PDF')]),
                          onPressed: () {},
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(const Color(0xFF6366f1))),
                          child: const Row(children: [Icon(FluentIcons.download, size: 12), SizedBox(width: 6), Text('Export CSV')]),
                          onPressed: () {},
                        ),
                        const SizedBox(width: 12),
                        Button(
                          child: const Row(children: [Icon(FluentIcons.table, size: 12), SizedBox(width: 6), Text('Columns'), SizedBox(width: 4), Icon(FluentIcons.chevron_down_small, size: 8)]),
                          onPressed: () {},
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildFilterDropdown('Target School', 'Search school...'),
                        const SizedBox(width: 16),
                        _buildFilterDropdown('Class Level', 'All Classes'),
                        const SizedBox(width: 16),
                        _buildFilterDropdown('Caste Category', 'All Castes'),
                        const SizedBox(width: 16),
                        _buildFilterDropdown('Gender', 'All Genders'),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Center(
                      child: Text('Show Advanced Options v', style: TextStyle(color: Color(0xFF6366f1), fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: const [
                          Icon(FluentIcons.shirt, size: 16, color: Color(0xFFef4444)),
                          SizedBox(width: 8),
                          Text('Uniform Cloth & Stitching Allocations', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        ],
                      ),
                    ),
                    Table(
                      border: TableBorder.all(color: Colors.transparent),
                      columnWidths: const {
                        0: FlexColumnWidth(1.5),
                        1: FlexColumnWidth(1),
                        2: FlexColumnWidth(1),
                        3: FlexColumnWidth(1),
                        4: FlexColumnWidth(2.5),
                        5: FlexColumnWidth(1.5),
                        6: FlexColumnWidth(1.5),
                      },
                      children: [
                        // Header
                        TableRow(
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: Colors.grey[200]!), top: BorderSide(color: Colors.grey[200]!)),
                            color: const Color(0xFFF9FAFB),
                          ),
                          children: const [
                            _TH('CLASS'), _TH('BOYS'), _TH('GIRLS'), _TH('TOTAL'),
                            _TH('UNIFORM ITEM'), _TH('CLOTH REQ. (M)'), _TH('STITCHING COST'),
                          ],
                        ),
                        // Rows
                        ..._classes.map((className) {
                          return TableRow(
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: Colors.grey[100]!)),
                            ),
                            children: [
                              _TD(className, bold: true),
                              _TD('0', color: const Color(0xFF3b82f6)),
                              _TD('0', color: const Color(0xFFec4899)),
                              _TD('0', bold: true),
                              _TD('No configurations mapped', color: Colors.grey),
                              _TD('0.00 M'),
                              _TD('₹0', color: const Color(0xFF6366f1)),
                            ],
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTab(int index, String label, IconData icon) {
    final isActive = _tabIndex == index;
    const activeColor = Color(0xFF6366f1);

    return GestureDetector(
      onTap: () => setState(() => _tabIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? activeColor : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: isActive ? activeColor : Colors.grey),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                color: isActive ? activeColor : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterDropdown(String label, String placeholder) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF6b7280))),
        const SizedBox(height: 4),
        SizedBox(
          width: 180,
          child: ComboBox<int>(
            isExpanded: true,
            placeholder: Text(placeholder),
            items: [],
            onChanged: (v) {},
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
    child: Text(text, style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color ?? const Color(0xFF374151))),
  );
}
