import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../services/keyboard_shortcut_service.dart';

void showKeyboardShortcutsDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => const KeyboardShortcutsDialog(),
  );
}

class KeyboardShortcutsDialog extends StatefulWidget {
  const KeyboardShortcutsDialog({super.key});

  @override
  State<KeyboardShortcutsDialog> createState() => _KeyboardShortcutsDialogState();
}

class _KeyboardShortcutsDialogState extends State<KeyboardShortcutsDialog> {
  String _searchQuery = '';
  ShortcutCategory? _selectedCategory;

  @override
  Widget build(BuildContext context) {
    final allShortcuts = KeyboardShortcutService.getShortcuts(context);

    final filtered = allShortcuts.where((s) {
      if (_selectedCategory != null && s.category != _selectedCategory) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchTitle = s.title.toLowerCase().contains(query);
        final matchDesc = s.description.toLowerCase().contains(query);
        final matchKeys = s.keys.any((k) => k.toLowerCase().contains(query));
        return matchTitle || matchDesc || matchKeys;
      }
      return true;
    }).toList();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 780,
        height: 680,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.18),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          children: [
            // 1. Header Banner
            Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 20, 20),
              decoration: const BoxDecoration(
                color: AppTheme.primaryNavy,
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.keyboard_outlined,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Keyboard Shortcuts & Hotkeys Guide',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Boost productivity with fast system-wide key bindings for modes, navigation, & tools',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white70),
                    tooltip: 'Close (Esc)',
                  ),
                ],
              ),
            ),

            // 2. Search Bar and Category Filter
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              child: Column(
                children: [
                  TextField(
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search shortcuts by key or function (e.g., Mode, Actual, Census, Ctrl+M)...',
                      prefixIcon: const Icon(Icons.search, size: 20, color: AppTheme.primaryNavy),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () => setState(() => _searchQuery = ''),
                            )
                          : null,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _buildCategoryChip(null, 'All Shortcuts (${allShortcuts.length})', Icons.apps_outlined),
                      const SizedBox(width: 8),
                      ...ShortcutCategory.values.map((cat) {
                        final count = allShortcuts.where((s) => s.category == cat).length;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _buildCategoryChip(cat, '${cat.title} ($count)', cat.icon),
                        );
                      }),
                    ],
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // 3. Shortcuts List
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_off_outlined, size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          Text(
                            'No shortcuts found for "$_searchQuery"',
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppTheme.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: AppTheme.borderLight),
                      itemBuilder: (ctx, idx) {
                        final item = filtered[idx];
                        return _buildShortcutRow(context, item);
                      },
                    ),
            ),

            // 4. Footer Hint
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.bgSlate,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                border: const Border(top: BorderSide(color: AppTheme.borderLight)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.tips_and_updates_outlined, size: 16, color: AppTheme.primaryGold),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Tip: Press Ctrl + M anytime to rapidly cycle between ESTIMATION and ACTUAL modes!',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMain,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Got It'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(ShortcutCategory? category, String label, IconData icon) {
    final isSelected = _selectedCategory == category;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _selectedCategory = category),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryNavy : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppTheme.primaryNavy : AppTheme.borderLight,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : AppTheme.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : AppTheme.textMain,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShortcutRow(BuildContext context, AppShortcutItem item) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryNavy.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(item.icon, size: 20, color: AppTheme.primaryNavy),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textMain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.description,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Key Badges
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < item.keys.length; i++) ...[
                if (i > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '+',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                _buildKeyBadge(item.keys[i]),
              ],
            ],
          ),
          if (item.onExecute != null) ...[
            const SizedBox(width: 12),
            IconButton(
              icon: const Icon(Icons.play_circle_outline, size: 20, color: AppTheme.primaryNavy),
              tooltip: 'Trigger "${item.title}" now',
              onPressed: () {
                Navigator.pop(context);
                item.onExecute!(context);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKeyBadge(String keyText) {
    return Container(
      constraints: const BoxConstraints(minWidth: 32),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade400, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 1,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          keyText,
          style: const TextStyle(
            fontFamily: 'Consolas',
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1E293B),
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}
