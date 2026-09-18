import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/navigation_provider.dart';
import 'dashboard/compact_workflow_strip.dart';

class NotebookStepInfo {
  final int stepNumber;
  final AppTab tab;
  final String title;
  final String subtitle;
  final IconData icon;

  const NotebookStepInfo({
    required this.stepNumber,
    required this.tab,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

class NotebookSectionStepperHeader extends StatelessWidget {
  final AppTab activeTab;

  const NotebookSectionStepperHeader({super.key, required this.activeTab});

  static const List<NotebookStepInfo> steps = [
    NotebookStepInfo(
      stepNumber: 1,
      tab: AppTab.notebookMaster,
      title: 'Catalog',
      subtitle: 'Items, Ruling & Unit Rates',
      icon: Icons.menu_book_outlined,
    ),
    NotebookStepInfo(
      stepNumber: 2,
      tab: AppTab.notebookConfigs,
      title: 'Specifications',
      subtitle: 'Quantities per Student',
      icon: Icons.tune_outlined,
    ),
    NotebookStepInfo(
      stepNumber: 3,
      tab: AppTab.notebookStock,
      title: 'Warehouse Stock',
      subtitle: 'Old & Inward Inventory',
      icon: Icons.inventory_2_outlined,
    ),
    NotebookStepInfo(
      stepNumber: 4,
      tab: AppTab.notebookDistribution,
      title: 'Distribution',
      subtitle: 'School Issue & Beneficiaries',
      icon: Icons.local_shipping_outlined,
    ),
    NotebookStepInfo(
      stepNumber: 5,
      tab: AppTab.notebookDashboard,
      title: 'Analytics',
      subtitle: 'Overall Demand & Cost Matrix',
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
        schemeName: 'Notebooks Scheme',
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

class NotebookSectionFooterNav extends StatelessWidget {
  final AppTab currentTab;

  const NotebookSectionFooterNav({super.key, required this.currentTab});

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context, listen: false);
    final currentIndex = NotebookSectionStepperHeader.steps.indexWhere(
      (s) => s.tab == currentTab,
    );

    if (currentIndex == -1) return const SizedBox.shrink();

    final prevStep = currentIndex > 0
        ? NotebookSectionStepperHeader.steps[currentIndex - 1]
        : null;
    final nextStep = currentIndex < NotebookSectionStepperHeader.steps.length - 1
        ? NotebookSectionStepperHeader.steps[currentIndex + 1]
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
            'Notebook Workflow Step ${currentIndex + 1} of ${NotebookSectionStepperHeader.steps.length}',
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
              onPressed: () => nav.setTab(AppTab.notebookMaster),
              icon: const Icon(Icons.replay, size: 16),
              label: const Text('Restart Step 1: Notebook Catalog'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.successGreen,
              ),
            ),
        ],
      ),
    );
  }
}
