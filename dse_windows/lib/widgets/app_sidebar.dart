import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';

// ─── Workspace definitions ─────────────────────────────────────────────────

enum Workspace { admin, students, uniform, books }

class NavItem {
  final String label;
  final IconData icon;
  final int screenIndex;
  NavItem({required this.label, required this.icon, required this.screenIndex});
}

class WorkspaceConfig {
  final String name;
  final IconData icon;
  final Color color;
  final String sectionLabel;
  final List<NavItem> items;
  WorkspaceConfig({
    required this.name,
    required this.icon,
    required this.color,
    required this.sectionLabel,
    required this.items,
  });
}

// Screen index registry (must match main.dart screen list order)
const int kDashboard = 0;
const int kRegions = 1;
const int kZones = 2;
const int kSchools = 3;
const int kBudget = 4;
const int kAcademicYear = 5;
const int kTextbooks = 6;
const int kNotebooks = 7;
const int kUniforms = 8;
const int kUniformConfig = 9;
const int kTailoringCosts = 10;
const int kNotebookConfig = 11;
const int kStudentCounts = 12;
const int kTextbookDist = 13;
const int kNotebookDist = 14;
const int kUniformDist = 15;
const int kGovtAnnexure = 16;
const int kGeneralReports = 17;
const int kUniformDashboard = 18;
const int kUniformReports = 19;
const int kTextbookHome = 20;

final List<WorkspaceConfig> workspaces = [
  WorkspaceConfig(
    name: 'Admin',
    icon: FluentIcons.settings,
    color: const Color(0xFF6366f1),
    sectionLabel: 'ADMIN CONTROL',
    items: [
      NavItem(label: 'Dashboard', icon: FluentIcons.view_dashboard, screenIndex: kDashboard),
      NavItem(label: 'Region Management', icon: FluentIcons.globe, screenIndex: kRegions),
      NavItem(label: 'Zone Management', icon: FluentIcons.location, screenIndex: kZones),
      NavItem(label: 'School Management', icon: FluentIcons.education, screenIndex: kSchools),
      NavItem(label: 'Budget Allocation', icon: FluentIcons.money, screenIndex: kBudget),
      NavItem(label: 'Academic Year', icon: FluentIcons.calendar, screenIndex: kAcademicYear),
      NavItem(label: 'Govt Annexures', icon: FluentIcons.report_document, screenIndex: kGovtAnnexure),
    ],
  ),
  WorkspaceConfig(
    name: 'Students',
    icon: FluentIcons.people,
    color: const Color(0xFF3b82f6),
    sectionLabel: 'STUDENT ENROLLMENT',
    items: [
      NavItem(label: 'Student Dashboard', icon: FluentIcons.view_dashboard, screenIndex: kDashboard),
      NavItem(label: 'Counts Collection', icon: FluentIcons.people_add, screenIndex: kStudentCounts),
    ],
  ),
  WorkspaceConfig(
    name: 'Uniform',
    icon: FluentIcons.shirt,
    color: const Color(0xFF10b981),
    sectionLabel: 'UNIFORM MANAGEMENT',
    items: [
      NavItem(label: 'Uniform Dashboard', icon: FluentIcons.view_dashboard, screenIndex: kUniformDashboard),
      NavItem(label: 'Item Master', icon: FluentIcons.shirt, screenIndex: kUniforms),
      NavItem(label: 'Configuration', icon: FluentIcons.settings, screenIndex: kUniformConfig),
      NavItem(label: 'Tailoring Costs', icon: FluentIcons.money, screenIndex: kTailoringCosts),
      NavItem(label: 'Distribution', icon: FluentIcons.send, screenIndex: kUniformDist),
      NavItem(label: 'Reports', icon: FluentIcons.report_document, screenIndex: kUniformReports),
    ],
  ),
  WorkspaceConfig(
    name: 'Books',
    icon: FluentIcons.reading_mode,
    color: const Color(0xFFf59e0b),
    sectionLabel: 'TEXTBOOK LEDGER',
    items: [
      NavItem(label: 'Database', icon: FluentIcons.database, screenIndex: kTextbookHome),
      NavItem(label: 'NCERT & Samacheer', icon: FluentIcons.book_answers, screenIndex: kTextbooks),
      NavItem(label: 'Notebook Master', icon: FluentIcons.dictionary, screenIndex: kNotebooks),
      NavItem(label: 'Notebook Config', icon: FluentIcons.settings, screenIndex: kNotebookConfig),
      NavItem(label: 'Textbook Distribution', icon: FluentIcons.book_answers, screenIndex: kTextbookDist),
      NavItem(label: 'Notebook Distribution', icon: FluentIcons.send, screenIndex: kNotebookDist),
      NavItem(label: 'Reports', icon: FluentIcons.report_document, screenIndex: kGeneralReports),
    ],
  ),
];

// ─── Sidebar Widget ────────────────────────────────────────────────────────

class AppSidebar extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onIndexChanged;

  const AppSidebar({
    super.key,
    required this.selectedIndex,
    required this.onIndexChanged,
  });

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  int _workspaceIndex = 0;
  bool _collapsed = false;

  WorkspaceConfig get _workspace => workspaces[_workspaceIndex];

  @override
  Widget build(BuildContext context) {
    const sidebarWidth = 240.0;
    const collapsedWidth = 64.0;
    final w = _collapsed ? collapsedWidth : sidebarWidth;
    final theme = FluentTheme.of(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      width: w,
      child: Container(
        decoration: BoxDecoration(
          color: theme.micaBackgroundColor,
          border: Border(
            right: BorderSide(color: theme.resources.dividerStrokeColorDefault),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Logo & collapse button ─────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366f1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(FluentIcons.shirt, color: Colors.white, size: 22),
                  ),
                  if (!_collapsed) ...[
                    const SizedBox(width: 10),
                    RichText(
                      text: const TextSpan(children: [
                        TextSpan(text: 'DSE', style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold,
                          color: Color(0xFF1e1b4b),
                        )),
                        TextSpan(text: 'Portal', style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold,
                          color: Color(0xFF6366f1),
                        )),
                      ]),
                    ),
                    const Spacer(),
                  ],
                  IconButton(
                    icon: Icon(
                      _collapsed ? FluentIcons.chevron_right_small : FluentIcons.chevron_left_small,
                      size: 14,
                    ),
                    onPressed: () => setState(() => _collapsed = !_collapsed),
                  ),
                ],
              ),
            ),

            const Divider(style: DividerThemeData(horizontalMargin: EdgeInsets.zero)),

            // ── Workspace selector ─────────────────────────────────────────
            if (!_collapsed) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Text('WORKSPACE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[100],
                      letterSpacing: 1.2,
                    )),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ComboBox<int>(
                  isExpanded: true,
                  value: _workspaceIndex,
                  items: List.generate(workspaces.length, (i) {
                    final ws = workspaces[i];
                    return ComboBoxItem<int>(
                      value: i,
                      child: Row(children: [
                        Icon(ws.icon, size: 16, color: ws.color),
                        const SizedBox(width: 8),
                        Text(ws.name),
                      ]),
                    );
                  }),
                  onChanged: (v) => setState(() => _workspaceIndex = v ?? 0),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Text(_workspace.sectionLabel,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey[100],
                      letterSpacing: 1.2,
                    )),
              ),
            ] else ...[
              // Collapsed: show workspace icon
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: GestureDetector(
                    onTap: () => setState(() => _collapsed = false),
                    child: Icon(_workspace.icon, color: _workspace.color, size: 22),
                  ),
                ),
              ),
            ],

            // ── Navigation items ───────────────────────────────────────────
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(horizontal: _collapsed ? 4 : 8),
                children: _workspace.items.map((item) {
                  final isActive = widget.selectedIndex == item.screenIndex;
                  return _NavItemTile(
                    item: item,
                    isActive: isActive,
                    collapsed: _collapsed,
                    onTap: () => widget.onIndexChanged(item.screenIndex),
                  );
                }).toList(),
              ),
            ),

            // ── Footer ─────────────────────────────────────────────────────
            const Divider(style: DividerThemeData(horizontalMargin: EdgeInsets.zero)),
            Consumer<AppProvider>(
              builder: (_, app, __) => Padding(
                padding: const EdgeInsets.all(12),
                child: _collapsed
                    ? Tooltip(
                        message: app.activeAcademicYearName ?? 'No Year',
                        child: const Icon(FluentIcons.calendar, size: 16))
                    : Row(children: [
                        const Icon(FluentIcons.calendar, size: 14, color: Colors.grey),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            app.activeAcademicYearName != null
                                ? 'AY: ${app.activeAcademicYearName}'
                                : 'No Academic Year',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItemTile extends StatelessWidget {
  final NavItem item;
  final bool isActive;
  final bool collapsed;
  final VoidCallback onTap;

  const _NavItemTile({
    required this.item,
    required this.isActive,
    required this.collapsed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const activeColor = Color(0xFF6366f1);
    const activeBg = Color(0xFFEEF2FF);

    if (collapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Tooltip(
          message: item.label,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 48,
              height: 40,
              decoration: BoxDecoration(
                color: isActive ? activeBg : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(item.icon,
                  size: 18,
                  color: isActive ? activeColor : Colors.grey[100]),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: isActive ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: isActive
                ? const Border(
                    left: BorderSide(color: activeColor, width: 3),
                  )
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.only(left: isActive ? 9 : 12, right: 12),
            child: Row(children: [
              Icon(item.icon,
                  size: 18,
                  color: isActive ? activeColor : const Color(0xFF6b7280)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        isActive ? FontWeight.w600 : FontWeight.normal,
                    color: isActive ? activeColor : const Color(0xFF374151),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
