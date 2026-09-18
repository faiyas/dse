import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import 'two_step_delete_dialog.dart';
import 'horizontal_table_nav_wrapper.dart';

class AppDataTableColumn<T> {
  final String label;
  final Widget Function(T item) builder;
  final double? width;
  final bool isNumeric;

  AppDataTableColumn({
    required this.label,
    required this.builder,
    this.width,
    this.isNumeric = false,
  });
}

class AppDataTable<T> extends StatefulWidget {
  final List<AppDataTableColumn<T>> columns;
  final List<T> data;
  final bool isLoading;
  final String searchHint;
  final Function(String search)? onSearchChanged;
  final List<Widget>? filterWidgets;
  final Widget? headerAction;
  final String emptyMessage;
  final int itemsPerPage;

  final double? dataRowMinHeight;
  final double? dataRowMaxHeight;
  final double? headingRowHeight;
  final bool shrinkWrap;
  final double? minTableHeight;
  final bool showHorizontalScrollArrows;

  // Selection & Bulk Deletion Properties
  final bool enableSelection;
  final Set<T>? selectedItems;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final Future<void> Function(List<T> selectedItems)? onBulkDelete;
  final String itemType;

  const AppDataTable({
    super.key,
    required this.columns,
    required this.data,
    this.isLoading = false,
    this.searchHint = 'Search records...',
    this.onSearchChanged,
    this.filterWidgets,
    this.headerAction,
    this.emptyMessage = 'No records found.',
    this.itemsPerPage = 10,
    this.dataRowMinHeight,
    this.dataRowMaxHeight,
    this.headingRowHeight,
    this.shrinkWrap = false,
    this.minTableHeight,
    this.showHorizontalScrollArrows = true,
    this.enableSelection = false,
    this.selectedItems,
    this.onSelectionChanged,
    this.onBulkDelete,
    this.itemType = 'Record',
  });

  @override
  State<AppDataTable<T>> createState() => _AppDataTableState<T>();
}

class _AppDataTableState<T> extends State<AppDataTable<T>> {
  int _currentPage = 0;
  final _searchController = TextEditingController();
  final ScrollController _horizontalScrollController = ScrollController();
  final Set<T> _internalSelected = {};
  bool _isDeleting = false;

  bool get _selectionActive =>
      widget.enableSelection ||
      widget.onBulkDelete != null ||
      widget.selectedItems != null ||
      widget.onSelectionChanged != null;

  Set<T> get _currentSelection => widget.selectedItems ?? _internalSelected;

  @override
  void didUpdateWidget(AppDataTable<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data || oldWidget.data.length != widget.data.length) {
      _currentPage = 0;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  void _toggleSelectAll(bool? selectAll) {
    setState(() {
      if (selectAll == true) {
        _currentSelection.addAll(widget.data);
      } else {
        _currentSelection.clear();
      }
    });
    widget.onSelectionChanged?.call(_currentSelection);
  }

  void _toggleSelectItem(T item, bool? select) {
    setState(() {
      if (select == true) {
        _currentSelection.add(item);
      } else {
        _currentSelection.remove(item);
      }
    });
    widget.onSelectionChanged?.call(_currentSelection);
  }

  Future<void> _handleBulkDeleteAction() async {
    if (_currentSelection.isEmpty || widget.onBulkDelete == null) return;
    final itemsToDelete = _currentSelection.toList();

    final success = await TwoStepDeleteDialog.show(
      context: context,
      count: itemsToDelete.length,
      itemType: widget.itemType,
      onDelete: () async {
        setState(() => _isDeleting = true);
        await widget.onBulkDelete!(itemsToDelete);
        setState(() {
          _currentSelection.clear();
          _isDeleting = false;
        });
        widget.onSelectionChanged?.call(_currentSelection);
      },
    );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Successfully deleted ${itemsToDelete.length} ${widget.itemType}(s).'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalItems = widget.data.length;
    final totalPages = (totalItems / widget.itemsPerPage).ceil();

    int safePage = _currentPage;
    if (safePage >= totalPages && totalPages > 0) {
      safePage = totalPages - 1;
    }
    if (safePage < 0) safePage = 0;

    final startIdx = totalItems > 0 ? safePage * widget.itemsPerPage : 0;
    final endIdx = (startIdx + widget.itemsPerPage < totalItems)
        ? startIdx + widget.itemsPerPage
        : totalItems;

    final pagedData = (totalItems > 0 && startIdx < totalItems)
        ? widget.data.sublist(startIdx, endIdx)
        : <T>[];

    final isAllSelected = widget.data.isNotEmpty && _currentSelection.length == widget.data.length;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Toolbar with Search, Dynamic Filter Dropdowns, Scroll Arrows & Bulk Delete Button
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                // Left Side: Search & Dynamic Filter Dropdowns (Responsive Wrap)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.onSearchChanged != null)
                      SizedBox(
                        width: 260,
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) {
                            setState(() => _currentPage = 0);
                            widget.onSearchChanged?.call(val);
                          },
                          decoration: InputDecoration(
                            hintText: widget.searchHint,
                            prefixIcon: const Icon(Icons.search, size: 18),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 16),
                                    onPressed: () {
                                      _searchController.clear();
                                      widget.onSearchChanged?.call('');
                                    },
                                  )
                                : null,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                    if (widget.filterWidgets != null) ...widget.filterWidgets!,
                  ],
                ),

                // Right Side: Bulk Selection, Header Action & Table Pan Controls
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (_selectionActive && _currentSelection.isNotEmpty) ...[
                      Chip(
                        avatar: const Icon(Icons.check_circle, size: 16, color: Colors.white),
                        label: Text(
                          '${_currentSelection.length} Selected',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        backgroundColor: Colors.teal.shade700,
                        deleteIcon: const Icon(Icons.close, size: 14, color: Colors.white),
                        onDeleted: () {
                          setState(() => _currentSelection.clear());
                          widget.onSelectionChanged?.call(_currentSelection);
                        },
                      ),
                      if (widget.onBulkDelete != null)
                        ElevatedButton.icon(
                          onPressed: _isDeleting ? null : _handleBulkDeleteAction,
                          icon: _isDeleting
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.delete_sweep, size: 16),
                          label: Text('Delete Selected (${_currentSelection.length})'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade700,
                            foregroundColor: Colors.white,
                          ),
                        ),
                    ],
                    if (widget.headerAction != null) widget.headerAction!,
                    if (widget.showHorizontalScrollArrows) ...[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.swap_horiz, size: 16, color: Colors.grey),
                          const SizedBox(width: 4),
                          const Text(
                            'Pan Table:',
                            style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 8),
                          HorizontalScrollArrowControls(controller: _horizontalScrollController),
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Table Body
          () {
            final double minH = widget.minTableHeight ?? 420;
            final tableContent = widget.isLoading
                ? SizedBox(
                    height: minH,
                    child: const Center(child: CircularProgressIndicator()),
                  )
                : pagedData.isEmpty
                ? SizedBox(
                    height: minH,
                    child: Center(
                      child: Text(
                        widget.emptyMessage,
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  )
                : ScrollConfiguration(
                    behavior: const MaterialScrollBehavior().copyWith(
                      dragDevices: {
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.touch,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: RawScrollbar(
                      controller: _horizontalScrollController,
                      thumbVisibility: true,
                      trackVisibility: true,
                      interactive: true,
                      thickness: 10,
                      radius: const Radius.circular(5),
                      thumbColor: AppTheme.primaryNavy.withValues(alpha: 0.5),
                      trackColor: Colors.grey.shade200,
                      trackBorderColor: Colors.grey.shade300,
                      child: SingleChildScrollView(
                        controller: _horizontalScrollController,
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: MediaQuery.of(context).size.width - 320,
                            minHeight: minH,
                          ),
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              AppTheme.bgSlate,
                            ),
                            headingTextStyle: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryDarkNavy,
                              fontSize: 13.5,
                            ),
                            headingRowHeight: widget.headingRowHeight ?? 50,
                            dataRowMinHeight: widget.dataRowMinHeight ?? 58,
                            dataRowMaxHeight: widget.dataRowMaxHeight ?? 76,
                            columns: [
                              if (_selectionActive)
                                DataColumn(
                                  label: Checkbox(
                                    value: isAllSelected,
                                    activeColor: Colors.teal,
                                    onChanged: _toggleSelectAll,
                                  ),
                                ),
                              ...widget.columns.map((col) {
                                return DataColumn(
                                  label: Text(col.label),
                                  numeric: col.isNumeric,
                                );
                              }),
                            ],
                            rows: pagedData.map((item) {
                              final isSelected = _currentSelection.contains(item);
                              return DataRow(
                                selected: isSelected,
                                cells: [
                                  if (_selectionActive)
                                    DataCell(
                                      Checkbox(
                                        value: isSelected,
                                        activeColor: Colors.teal,
                                        onChanged: (val) => _toggleSelectItem(item, val),
                                      ),
                                    ),
                                  ...widget.columns.map((col) {
                                    return DataCell(col.builder(item));
                                  }),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  );

            if (widget.shrinkWrap) {
              return ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: minH,
                ),
                child: tableContent,
              );
            }

            return Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: minH,
                  ),
                  child: tableContent,
                ),
              ),
            );
          }(),

          // Footer Pagination & Horizontal Pan Controls
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      totalItems > 0
                          ? 'Showing ${startIdx + 1} to $endIdx of $totalItems entries'
                          : '0 entries',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    if (widget.showHorizontalScrollArrows) ...[
                      const SizedBox(width: 16),
                      HorizontalScrollArrowControls(controller: _horizontalScrollController),
                    ],
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: safePage > 0
                          ? () => setState(() => _currentPage = safePage - 1)
                          : null,
                    ),
                    Text(
                      'Page ${safePage + 1} of ${totalPages == 0 ? 1 : totalPages}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: (safePage + 1) < totalPages
                          ? () => setState(() => _currentPage = safePage + 1)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
