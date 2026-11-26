import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../services/excel_service.dart';

class ExcelActionToolbar extends StatefulWidget {
  final String title;
  final Future<String> Function() onGenerateTemplate;
  final Future<ExcelImportResult> Function(String filePath) onImportExcel;
  final Future<String> Function() onExportData;
  final VoidCallback? onRefresh;
  final Future<String> Function()? onGenerateVocationalTemplate;
  final Future<ExcelImportResult> Function(String filePath)? onImportVocationalExcel;

  const ExcelActionToolbar({
    super.key,
    required this.title,
    required this.onGenerateTemplate,
    required this.onImportExcel,
    required this.onExportData,
    this.onRefresh,
    this.onGenerateVocationalTemplate,
    this.onImportVocationalExcel,
  });

  @override
  State<ExcelActionToolbar> createState() => _ExcelActionToolbarState();
}

class _ExcelActionToolbarState extends State<ExcelActionToolbar> {
  bool _isProcessing = false;

  void _handleDownloadTemplate() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _isProcessing = true);
    try {
      final path = await widget.onGenerateTemplate();
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        if (path.isNotEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Demo Excel Template saved to: $path',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      messenger.hideCurrentSnackBar();
                      ExcelService.openFileWithSystemDefault(path);
                    },
                    child: const Text(
                      'Open File',
                      style: TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => messenger.hideCurrentSnackBar(),
                  ),
                ],
              ),
              backgroundColor: AppTheme.successGreen,
              duration: const Duration(seconds: 5),
              behavior: SnackBarBehavior.floating,
              dismissDirection: DismissDirection.horizontal,
            ),
          );
          Timer(const Duration(seconds: 5), () {
            try { messenger.hideCurrentSnackBar(); } catch (_) {}
          });
        } else {
          messenger.showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.white70, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Download cancelled by user (file not saved).'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => messenger.hideCurrentSnackBar(),
                  ),
                ],
              ),
              backgroundColor: Colors.blueGrey.shade800,
              duration: const Duration(seconds: 3),
              behavior: SnackBarBehavior.floating,
              dismissDirection: DismissDirection.horizontal,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Expanded(child: Text('Error generating template: $e')),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => messenger.hideCurrentSnackBar(),
                ),
              ],
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _handleImportExcel() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );

    if (result == null || result.files.single.path == null) return;

    final filePath = result.files.single.path!;
    setState(() => _isProcessing = true);

    try {
      final res = await widget.onImportExcel(filePath);
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) {
            final stockWarnings = res.errorMessages.where((e) => e.contains('OUT OF STOCK') || e.contains('INSUFFICIENT STOCK')).toList();
            final otherErrors = res.errorMessages.where((e) => !e.contains('OUT OF STOCK') && !e.contains('INSUFFICIENT STOCK')).toList();

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              title: Row(
                children: [
                  Icon(
                    stockWarnings.isNotEmpty
                        ? Icons.warning_amber_rounded
                        : (res.isSuccess ? Icons.check_circle : Icons.error_outline),
                    color: stockWarnings.isNotEmpty
                        ? Colors.amber.shade800
                        : (res.isSuccess ? AppTheme.successGreen : Colors.red),
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      stockWarnings.isNotEmpty
                          ? 'Imported with Stock Warnings'
                          : (res.isSuccess ? 'Excel Import Complete' : 'Excel Import Completed with Errors'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 540,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildStatItem('Processed', '${res.totalRowsProcessed}', Colors.blueGrey),
                          _buildStatItem('Success', '${res.rowsInsertedOrUpdated}', AppTheme.successGreen),
                          _buildStatItem('Warnings', '${stockWarnings.length}', stockWarnings.isNotEmpty ? Colors.amber.shade900 : Colors.grey),
                          _buildStatItem('Failed', '${res.rowsFailed}', res.rowsFailed > 0 ? Colors.red : Colors.grey),
                        ],
                      ),
                    ),
                    if (stockWarnings.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Icon(Icons.inventory_2_outlined, size: 18, color: Colors.amber.shade900),
                          const SizedBox(width: 6),
                          Text(
                            'Stock Availability Warnings (${stockWarnings.length}):',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.amber.shade900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 160),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: stockWarnings.length,
                          separatorBuilder: (_, __) => const Divider(height: 12),
                          itemBuilder: (context, idx) {
                            final w = stockWarnings[idx];
                            final isOutOfStock = w.contains('OUT OF STOCK');
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  isOutOfStock ? Icons.cancel : Icons.error_outline,
                                  size: 16,
                                  color: isOutOfStock ? Colors.red.shade700 : Colors.amber.shade900,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    w,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: isOutOfStock ? FontWeight.bold : FontWeight.w500,
                                      color: isOutOfStock ? Colors.red.shade900 : Colors.brown.shade900,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                    if (otherErrors.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Icon(Icons.error_outline, size: 18, color: Colors.red.shade800),
                          const SizedBox(width: 6),
                          Text(
                            'General Errors (${otherErrors.length}):',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.red.shade800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 120),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: otherErrors.length,
                          separatorBuilder: (_, __) => const Divider(height: 8),
                          itemBuilder: (context, idx) => Text(
                            otherErrors[idx],
                            style: TextStyle(fontSize: 11.5, color: Colors.red.shade900),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onRefresh?.call();
                  },
                  child: const Text('Acknowledge & Refresh'),
                ),
              ],
            );
          },
        );
      }
    } catch (e) {
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Import Error: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _handleDownloadVocationalTemplate() async {
    if (widget.onGenerateVocationalTemplate == null) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _isProcessing = true);
    try {
      final path = await widget.onGenerateVocationalTemplate!();
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        if (path.isNotEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Vocational Template saved to: $path',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      messenger.hideCurrentSnackBar();
                      ExcelService.openFileWithSystemDefault(path);
                    },
                    child: const Text(
                      'Open File',
                      style: TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => messenger.hideCurrentSnackBar(),
                  ),
                ],
              ),
              backgroundColor: AppTheme.successGreen,
              duration: const Duration(seconds: 5),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating vocational template: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _handleImportVocationalExcel() async {
    if (widget.onImportVocationalExcel == null) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (result == null || result.files.single.path == null) return;
    final filePath = result.files.single.path!;
    setState(() => _isProcessing = true);

    try {
      final res = await widget.onImportVocationalExcel!(filePath);
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) {
            final stockWarnings = res.errorMessages.where((e) => e.contains('OUT OF STOCK') || e.contains('INSUFFICIENT STOCK')).toList();
            final otherErrors = res.errorMessages.where((e) => !e.contains('OUT OF STOCK') && !e.contains('INSUFFICIENT STOCK')).toList();

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              title: Row(
                children: [
                  Icon(
                    res.isSuccess ? Icons.check_circle : Icons.error_outline,
                    color: res.isSuccess ? AppTheme.successGreen : Colors.red,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      res.isSuccess
                          ? 'Vocational Requirements Import Complete'
                          : 'Vocational Import Completed with Errors',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 540,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildStatItem('Processed', '${res.totalRowsProcessed}', Colors.blueGrey),
                          _buildStatItem('Success', '${res.rowsInsertedOrUpdated}', AppTheme.successGreen),
                          _buildStatItem('Failed', '${res.rowsFailed}', res.rowsFailed > 0 ? Colors.red : Colors.grey),
                        ],
                      ),
                    ),
                    if (otherErrors.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Errors (${otherErrors.length}):',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.red),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 180),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: otherErrors.length,
                          itemBuilder: (c, i) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '• ${otherErrors[i]}',
                              style: TextStyle(fontSize: 12, color: Colors.red.shade900),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onRefresh?.call();
                  },
                  child: const Text('OK'),
                ),
              ],
            );
          },
        );
        widget.onRefresh?.call();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Vocational Import Error: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _handleExportData() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _isProcessing = true);
    try {
      final path = await widget.onExportData();
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        if (path.isNotEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Data exported to Excel at: $path',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      messenger.hideCurrentSnackBar();
                      ExcelService.openFileWithSystemDefault(path);
                    },
                    child: const Text(
                      'Open File',
                      style: TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => messenger.hideCurrentSnackBar(),
                  ),
                ],
              ),
              backgroundColor: AppTheme.successGreen,
              duration: const Duration(seconds: 5),
              behavior: SnackBarBehavior.floating,
              dismissDirection: DismissDirection.horizontal,
            ),
          );
          Timer(const Duration(seconds: 5), () {
            try { messenger.hideCurrentSnackBar(); } catch (_) {}
          });
        } else {
          messenger.showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.white70, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Export cancelled by user (file not saved).'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => messenger.hideCurrentSnackBar(),
                  ),
                ],
              ),
              backgroundColor: Colors.blueGrey.shade800,
              duration: const Duration(seconds: 3),
              behavior: SnackBarBehavior.floating,
              dismissDirection: DismissDirection.horizontal,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Expanded(child: Text('Export Error: $e')),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => messenger.hideCurrentSnackBar(),
                ),
              ],
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.table_chart_outlined,
                  color: AppTheme.primaryNavy,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppTheme.primaryNavy,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isProcessing ? null : _handleDownloadTemplate,
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Demo Excel Template'),
                ),
                ElevatedButton.icon(
                  onPressed: _isProcessing ? null : _handleImportExcel,
                  icon: const Icon(Icons.upload_file, size: 16),
                  label: const Text('Bulk Import Excel'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _isProcessing ? null : _handleExportData,
                  icon: const Icon(Icons.file_present, size: 16),
                  label: const Text('Export Data to Excel'),
                ),
                if (widget.onImportVocationalExcel != null ||
                    widget.onGenerateVocationalTemplate != null)
                  PopupMenuButton<String>(
                    tooltip: 'Vocational / Elective Operations',
                    onSelected: (val) {
                      if (val == 'template') {
                        _handleDownloadVocationalTemplate();
                      } else if (val == 'import') {
                        _handleImportVocationalExcel();
                      }
                    },
                    itemBuilder: (ctx) => [
                      if (widget.onGenerateVocationalTemplate != null)
                        const PopupMenuItem(
                          value: 'template',
                          child: Row(
                            children: [
                              Icon(Icons.download, size: 16, color: Colors.purple),
                              SizedBox(width: 8),
                              Text('Download Vocational Template'),
                            ],
                          ),
                        ),
                      if (widget.onImportVocationalExcel != null)
                        const PopupMenuItem(
                          value: 'import',
                          child: Row(
                            children: [
                              Icon(Icons.upload_file, size: 16, color: Colors.purple),
                              SizedBox(width: 8),
                              Text('Import Vocational Requirements'),
                            ],
                          ),
                        ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.purple.shade300),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.school,
                            size: 16,
                            color: Colors.purple.shade800,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Vocational Annexure',
                            style: TextStyle(
                              color: Colors.purple.shade800,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_drop_down,
                            size: 18,
                            color: Colors.purple.shade800,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey.shade700,
          ),
        ),
      ],
    );
  }
}
