import 'package:flutter/material.dart';

class TwoStepDeleteDialog {
  /// Shows a standard 2-step confirmation dialog sequence before executing [onDelete].
  /// Returns true if both steps were confirmed and deletion succeeded, false otherwise.
  static Future<bool> show({
    required BuildContext context,
    required int count,
    required String itemType,
    required Future<void> Function() onDelete,
    String? extraScopeDescription,
  }) async {
    // --- STEP 1: Summary Confirmation ---
    final step1Confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700, size: 28),
            const SizedBox(width: 10),
            Text('Confirm Delete $count $itemType(s)', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You have selected $count $itemType(s) for deletion.',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const SizedBox(height: 10),
            Text(
              extraScopeDescription ??
                  'This will permanently delete the selected entries and any associated configuration mappings.',
              style: const TextStyle(fontSize: 13, color: Colors.black87),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue to Final Confirmation >'),
          ),
        ],
      ),
    );

    if (step1Confirmed != true) return false;

    // --- STEP 2: Final Irreversible Security Prompt ---
    if (!context.mounted) return false;
    final step2Confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: Colors.white,
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.red, size: 28),
            SizedBox(width: 10),
            Text('FINAL CONFIRMATION (Step 2 of 2)', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '⚠️ Are you ABSOLUTELY sure you want to permanently delete these $count $itemType(s)?',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.redAccent),
            ),
            const SizedBox(height: 12),
            const Text(
              'This action CANNOT be undone. The selected data will be deleted permanently from the database.',
              style: TextStyle(fontSize: 13, color: Colors.black87),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel & Keep Data', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.delete_forever, size: 16),
            label: const Text('YES, PERMANENTLY DELETE'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (step2Confirmed == true) {
      await onDelete();
      return true;
    }
    return false;
  }
}
