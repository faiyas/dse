import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/navigation_provider.dart';
import 'dashboard/compact_workflow_strip.dart';

class NcertStepInfo {
  final int stepNumber;
  final AppTab tab;
  final String title;
  final String subtitle;
  final IconData icon;

  const NcertStepInfo({
    required this.stepNumber,
    required this.tab,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

class NcertSectionStepperHeader extends StatelessWidget {
  final AppTab activeTab;

  const NcertSectionStepperHeader({super.key, required this.activeTab});

  static const List<NcertStepInfo> steps = [
    NcertStepInfo(
      stepNumber: 1,
      tab: AppTab.ncertCatalog,
      title: 'Catalog',
      subtitle: 'Book Master & Price Rates',
      icon: Icons.menu_book_outlined,
    ),
    NcertStepInfo(
      stepNumber: 2,
      tab: AppTab.ncertConfigs,
      title: 'Specifications',
      subtitle: 'Subject Copies per Class',
      icon: Icons.rule_outlined,
    ),
    NcertStepInfo(
      stepNumber: 3,
      tab: AppTab.ncertStock,
      title: 'Warehouse Stock',
      subtitle: 'Old & Inward Inventory',
      icon: Icons.warehouse_outlined,
    ),
    NcertStepInfo(
      stepNumber: 4,
      tab: AppTab.ncertDistribution,
      title: 'Distribution',
      subtitle: 'School Issues & Balance',
      icon: Icons.local_shipping_outlined,
    ),
    NcertStepInfo(
      stepNumber: 5,
      tab: AppTab.ncertDashboard,
      title: 'Analytics',
      subtitle: 'Summary & Total Cost',
      icon: Icons.analytics_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context, listen: false);
    final activeIndex = steps.indexWhere((s) => s.tab == activeTab);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: CompactWorkflowStrip(
        schemeName: 'NCERT Textbooks',
        activeIndex: activeIndex >= 0 ? activeIndex : 0,
        steps: steps.map((s) {
          return WorkflowStepItem(
            label: s.title,
            icon: s.icon,
            onTap: () => nav.setTab(s.tab),
          );
        }).toList(),
      ),
    );
  }
}

class NcertSectionFooterNav extends StatelessWidget {
  final AppTab currentTab;

  const NcertSectionFooterNav({super.key, required this.currentTab});

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context, listen: false);
    final currentIndex = NcertSectionStepperHeader.steps.indexWhere(
      (s) => s.tab == currentTab,
    );

    if (currentIndex == -1) return const SizedBox.shrink();

    final prevStep = currentIndex > 0
        ? NcertSectionStepperHeader.steps[currentIndex - 1]
        : null;
    final nextStep = currentIndex < NcertSectionStepperHeader.steps.length - 1
        ? NcertSectionStepperHeader.steps[currentIndex + 1]
        : null;

    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (prevStep != null)
            OutlinedButton.icon(
              onPressed: () => nav.setTab(prevStep.tab),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: Text('Step ${prevStep.stepNumber}: ${prevStep.title}'),
            )
          else
            const SizedBox.shrink(),

          Text(
            'NCERT Workflow Step ${currentIndex + 1} of ${NcertSectionStepperHeader.steps.length}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppTheme.textMuted,
            ),
          ),

          if (nextStep != null)
            ElevatedButton.icon(
              onPressed: () => nav.setTab(nextStep.tab),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: Text('Step ${nextStep.stepNumber}: ${nextStep.title}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: () => nav.setTab(AppTab.ncertCatalog),
              icon: const Icon(Icons.replay, size: 16),
              label: const Text('Restart Step 1: NCERT Catalog'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.successGreen,
              ),
            ),
        ],
      ),
    );
  }
}
