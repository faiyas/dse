import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/academic_year_provider.dart';
import '../providers/data_mode_provider.dart';
import '../providers/navigation_provider.dart';
import '../providers/security_provider.dart';
import '../widgets/keyboard_shortcuts_dialog.dart';

enum ShortcutCategory {
  mode('Mode & Session', Icons.tune),
  navigation('Navigation & Schemes', Icons.explore_outlined),
  system('System & Security', Icons.security_outlined);

  final String title;
  final IconData icon;
  const ShortcutCategory(this.title, this.icon);
}

class AppShortcutItem {
  final List<String> keys;
  final String title;
  final String description;
  final ShortcutCategory category;
  final IconData icon;
  final void Function(BuildContext context)? onExecute;

  const AppShortcutItem({
    required this.keys,
    required this.title,
    required this.description,
    required this.category,
    required this.icon,
    this.onExecute,
  });
}

class KeyboardShortcutService {
  static final KeyboardShortcutService instance = KeyboardShortcutService._();
  KeyboardShortcutService._();

  static List<AppShortcutItem> getShortcuts(BuildContext context) {
    return [
      // 1. Mode & Session
      AppShortcutItem(
        keys: ['Ctrl', 'M'],
        title: 'Cycle Data Mode',
        description: 'Cycle between ESTIMATION, ACTUAL, and COMPARISON modes',
        category: ShortcutCategory.mode,
        icon: Icons.swap_horiz,
        onExecute: (ctx) => cycleDataMode(ctx),
      ),
      AppShortcutItem(
        keys: ['Ctrl', 'Shift', 'E'],
        title: 'Estimation Mode',
        description: 'Switch directly to Estimation (Planning & Baseline)',
        category: ShortcutCategory.mode,
        icon: Icons.auto_graph_outlined,
        onExecute: (ctx) => setSpecificMode(ctx, DataMode.estimation),
      ),
      AppShortcutItem(
        keys: ['Ctrl', 'Shift', 'A'],
        title: 'Actual Mode',
        description: 'Switch directly to Actual (Verified Ground Ledger)',
        category: ShortcutCategory.mode,
        icon: Icons.verified_outlined,
        onExecute: (ctx) => setSpecificMode(ctx, DataMode.actual),
      ),
      AppShortcutItem(
        keys: ['Ctrl', 'Shift', 'C'],
        title: 'Comparison Mode',
        description: 'Switch directly to Estimation vs Actual Variance Analysis',
        category: ShortcutCategory.mode,
        icon: Icons.compare_arrows_outlined,
        onExecute: (ctx) => setSpecificMode(ctx, DataMode.comparison),
      ),
      AppShortcutItem(
        keys: ['Ctrl', 'Y'],
        title: 'Next Academic Session',
        description: 'Cycle through available academic years / sessions',
        category: ShortcutCategory.mode,
        icon: Icons.calendar_month_outlined,
        onExecute: (ctx) => cycleAcademicYear(ctx),
      ),

      // 2. Navigation
      AppShortcutItem(
        keys: ['Ctrl', '1'],
        title: 'Overview Dashboard',
        description: 'Open System Overview & Analytics Dashboard',
        category: ShortcutCategory.navigation,
        icon: Icons.dashboard_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.dashboard),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '2'],
        title: 'Student Census Matrix',
        description: 'Open Student Headcount Census Collection Matrix',
        category: ShortcutCategory.navigation,
        icon: Icons.groups_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.studentCollection),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '3'],
        title: 'Uniforms Scheme',
        description: 'Open Uniform Scheme Analytics & Distribution',
        category: ShortcutCategory.navigation,
        icon: Icons.checkroom_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.uniformDashboard),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '4'],
        title: 'NCERT Textbooks',
        description: 'Open NCERT Textbooks Catalog & Distribution',
        category: ShortcutCategory.navigation,
        icon: Icons.menu_book_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.ncertDashboard),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '5'],
        title: 'Samacheer Textbooks',
        description: 'Open Samacheer Kalvi Books & Distribution',
        category: ShortcutCategory.navigation,
        icon: Icons.auto_stories_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.samacheerDashboard),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '6'],
        title: 'Notebooks Scheme',
        description: 'Open Notebooks Catalog & Multipliers',
        category: ShortcutCategory.navigation,
        icon: Icons.book_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.notebookDashboard),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '7'],
        title: 'Statutory Reports (I-VI)',
        description: 'Open Annexures I to VI & Statistical Reports',
        category: ShortcutCategory.navigation,
        icon: Icons.summarize_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.reports),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '8'],
        title: 'Settings & Maintenance',
        description: 'Open Database Maintenance, Reset & Backup',
        category: ShortcutCategory.navigation,
        icon: Icons.settings_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.settings),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '9'],
        title: 'School Master Directory',
        description: 'Open Schools, Zones & Scheme Benefit Settings',
        category: ShortcutCategory.navigation,
        icon: Icons.account_balance_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.schools),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '0'],
        title: 'Global Scheme Budgets',
        description: 'Open Global Financial Budget Outlay Allocations',
        category: ShortcutCategory.navigation,
        icon: Icons.account_balance_wallet_outlined,
        onExecute: (ctx) => navigateToTab(ctx, AppTab.budget),
      ),

      // 3. System
      AppShortcutItem(
        keys: ['F1'],
        title: 'Keyboard Shortcuts Guide',
        description: 'Show complete keyboard shortcuts reference cheatsheet',
        category: ShortcutCategory.system,
        icon: Icons.keyboard_outlined,
        onExecute: (ctx) => showKeyboardShortcutsDialog(ctx),
      ),
      AppShortcutItem(
        keys: ['Ctrl', '/'],
        title: 'Keyboard Shortcuts Dialog',
        description: 'Alternative shortcut to open this shortcuts help',
        category: ShortcutCategory.system,
        icon: Icons.help_outline,
        onExecute: (ctx) => showKeyboardShortcutsDialog(ctx),
      ),
      AppShortcutItem(
        keys: ['Ctrl', 'L'],
        title: 'Lock Application',
        description: 'Instantly lock the workspace with security PIN',
        category: ShortcutCategory.system,
        icon: Icons.lock_outline,
        onExecute: (ctx) {
          Provider.of<SecurityProvider>(ctx, listen: false).lockApplication();
        },
      ),
    ];
  }

  static void cycleDataMode(BuildContext context) {
    final modeProv = Provider.of<DataModeProvider>(context, listen: false);
    DataMode nextMode;
    switch (modeProv.currentMode) {
      case DataMode.estimation:
        nextMode = DataMode.actual;
        break;
      case DataMode.actual:
        nextMode = DataMode.comparison;
        break;
      case DataMode.comparison:
        nextMode = DataMode.estimation;
        break;
    }
    modeProv.setDataMode(nextMode);
    _showFeedbackSnackBar(
      context,
      'Switched Mode to: ${nextMode.label}',
      nextMode == DataMode.actual
          ? Colors.teal.shade700
          : (nextMode == DataMode.comparison
              ? Colors.deepPurple.shade700
              : AppTheme.primaryNavy),
      nextMode == DataMode.actual
          ? Icons.verified_outlined
          : (nextMode == DataMode.comparison
              ? Icons.compare_arrows_outlined
              : Icons.auto_graph_outlined),
    );
  }

  static void setSpecificMode(BuildContext context, DataMode mode) {
    final modeProv = Provider.of<DataModeProvider>(context, listen: false);
    modeProv.setDataMode(mode);
    _showFeedbackSnackBar(
      context,
      'Switched to ${mode.label} Mode (${mode.description})',
      mode == DataMode.actual
          ? Colors.teal.shade700
          : (mode == DataMode.comparison
              ? Colors.deepPurple.shade700
              : AppTheme.primaryNavy),
      mode == DataMode.actual
          ? Icons.verified_outlined
          : (mode == DataMode.comparison
              ? Icons.compare_arrows_outlined
              : Icons.auto_graph_outlined),
    );
  }

  static void cycleAcademicYear(BuildContext context) {
    final ayProv = Provider.of<AcademicYearProvider>(context, listen: false);
    final years = ayProv.years;
    if (years.length <= 1) return;

    final currentId = ayProv.activeYearId;
    final currentIndex = years.indexWhere((y) => y.id == currentId);
    final nextIndex = (currentIndex + 1) % years.length;
    final nextYear = years[nextIndex];

    ayProv.selectAcademicYear(nextYear.id);
    _showFeedbackSnackBar(
      context,
      'Active Academic Session: ${nextYear.name}',
      Colors.indigo.shade700,
      Icons.calendar_today_outlined,
    );
  }

  static void navigateToTab(BuildContext context, AppTab tab) {
    final nav = Provider.of<NavigationProvider>(context, listen: false);
    nav.setTab(tab);
    _showFeedbackSnackBar(
      context,
      'Navigated to: ${nav.tabTitle}',
      AppTheme.primaryNavy,
      Icons.arrow_forward_rounded,
    );
  }

  static void _showFeedbackSnackBar(
    BuildContext context,
    String message,
    Color color,
    IconData icon,
  ) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: color,
        duration: const Duration(milliseconds: 1800),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 24, right: 24, left: 280),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  /// Global KeyEvent processor for desktop hardware keyboard
  static KeyEventResult handleKeyEvent({
    required FocusNode node,
    required KeyEvent event,
    required BuildContext context,
  }) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }

    final isCtrl = HardwareKeyboard.instance.isControlPressed;
    final isAlt = HardwareKeyboard.instance.isAltPressed;
    final isShift = HardwareKeyboard.instance.isShiftPressed;
    final key = event.logicalKey;

    // F1 -> Show Shortcuts Help
    if (key == LogicalKeyboardKey.f1) {
      showKeyboardShortcutsDialog(context);
      return KeyEventResult.handled;
    }

    // Ctrl + / or Ctrl + ? -> Show Shortcuts Help
    if ((isCtrl || isAlt) && (key == LogicalKeyboardKey.slash || key == LogicalKeyboardKey.question)) {
      showKeyboardShortcutsDialog(context);
      return KeyEventResult.handled;
    }

    // Mode Switching: Ctrl + M or Alt + M
    if ((isCtrl || isAlt) && !isShift && key == LogicalKeyboardKey.keyM) {
      cycleDataMode(context);
      return KeyEventResult.handled;
    }

    // Ctrl + Shift + E -> Estimation Mode
    if (isCtrl && isShift && key == LogicalKeyboardKey.keyE) {
      setSpecificMode(context, DataMode.estimation);
      return KeyEventResult.handled;
    }

    // Ctrl + Shift + A -> Actual Mode
    if (isCtrl && isShift && key == LogicalKeyboardKey.keyA) {
      setSpecificMode(context, DataMode.actual);
      return KeyEventResult.handled;
    }

    // Ctrl + Shift + C -> Comparison Mode
    if (isCtrl && isShift && key == LogicalKeyboardKey.keyC) {
      setSpecificMode(context, DataMode.comparison);
      return KeyEventResult.handled;
    }

    // Academic Year: Ctrl + Y or Alt + Y
    if ((isCtrl || isAlt) && key == LogicalKeyboardKey.keyY) {
      cycleAcademicYear(context);
      return KeyEventResult.handled;
    }

    // Lock Application: Ctrl + L
    if (isCtrl && key == LogicalKeyboardKey.keyL) {
      Provider.of<SecurityProvider>(context, listen: false).lockApplication();
      return KeyEventResult.handled;
    }

    // Module Navigation: Ctrl + 1..9, 0
    if ((isCtrl || isAlt) && !isShift) {
      if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
        navigateToTab(context, AppTab.dashboard);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
        navigateToTab(context, AppTab.studentCollection);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
        navigateToTab(context, AppTab.uniformDashboard);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
        navigateToTab(context, AppTab.ncertDashboard);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
        navigateToTab(context, AppTab.samacheerDashboard);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
        navigateToTab(context, AppTab.notebookDashboard);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7 || key == LogicalKeyboardKey.keyR) {
        navigateToTab(context, AppTab.reports);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8 || key == LogicalKeyboardKey.comma) {
        navigateToTab(context, AppTab.settings);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
        navigateToTab(context, AppTab.schools);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
        navigateToTab(context, AppTab.budget);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyH) {
        navigateToTab(context, AppTab.dashboard);
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }
}
