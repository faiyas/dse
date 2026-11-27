import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/item_wise_indent_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../core/app_theme.dart';
import '../../core/app_snackbar.dart';

class ItemWiseIndentScreen extends StatefulWidget {
  final bool isModal;
  final bool embedded;
  final ItemWiseCategory initialCategory;

  const ItemWiseIndentScreen({
    super.key,
    this.isModal = false,
    this.embedded = false,
    this.initialCategory = ItemWiseCategory.exerciseNotebooks,
  });

  @override
  State<ItemWiseIndentScreen> createState() => _ItemWiseIndentScreenState();
}

class _ItemWiseIndentScreenState extends State<ItemWiseIndentScreen> {
  final ReportService _reportService = ReportService();
  final ExcelService _excelService = ExcelService();
  final AcademicYearRepository _academicYearRepo = AcademicYearRepository();

  late ItemWiseCategory _selectedCategory;
  bool _isMatrixView = true; // true = Option 1 Matrix View, false = Option 2 Ledger View

  List<AcademicYear> _academicYears = [];
  int? _selectedAyId;
  String _selectedAyName = '';

  String _selectedRegion = 'All Regions';
  String _selectedSchoolType = 'All School Types';
  double _bufferPct = 3.0;

  bool _isLoading = false;
  ItemWiseIndentReportData? _reportData;
  String _ledgerSearchQuery = '';

  final ScrollController _horizontalScrollController = ScrollController();
  final ScrollController _verticalScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  final List<String> _regions = [
    'All Regions',
    'Puducherry',
    'Karaikal',
    'Mahe',
    'Yanam',
  ];

  final List<String> _schoolTypes = [
    'All School Types',
    'Government',
    'Aided',
  ];

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _loadAcademicYears();
  }

  @override
  void dispose() {
    _horizontalScrollController.dispose();
    _verticalScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAcademicYears() async {
    setState(() => _isLoading = true);
    try {
      final ays = await _academicYearRepo.getAllAcademicYears();
      if (ays.isNotEmpty) {
        final activeAy = ays.firstWhere(
          (ay) => ay.isActive,
          orElse: () => ays.first,
        );
        setState(() {
          _academicYears = ays;
          _selectedAyId = activeAy.id;
          _selectedAyName = activeAy.name.trim();
        });
        await _fetchReportData();
      }
    } catch (e) {
      debugPrint('Error loading academic years: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchReportData() async {
    if (_selectedAyId == null) return;
    setState(() => _isLoading = true);

    try {
      final isActual = context.read<DataModeProvider>().isActual;
      final data = await _reportService.generateItemWiseIndentReportData(
        academicYearId: _selectedAyId!,
        category: _selectedCategory,
        bufferPct: _bufferPct,
        regionFilter: _selectedRegion,
        schoolTypeFilter: _selectedSchoolType,
        isActual: isActual,
      );

      if (mounted) {
        setState(() {
          _reportData = data;
          _isLoading = false;
        });
      }
    } catch (e, stack) {
      debugPrint('Error loading item wise indent: $e\n$stack');
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackBar.showError(context, 'Failed to generate report: $e');
      }
    }
  }

  Future<void> _exportActiveToExcel() async {
    if (_reportData == null) return;
    try {
      final path = await _excelService.exportItemWiseIndentToExcel(
        data: _reportData!,
        isMatrixView: _isMatrixView,
      );
      if (path.isNotEmpty && mounted) {
        AppSnackBar.showFileSaved(
          context,
          title: 'Excel file successfully exported:',
          filePath: path,
        );
      } else if (mounted) {
        AppSnackBar.showCancelled(context);
      }
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, 'Excel export failed: $e');
    }
  }

  Future<void> _exportMasterWorkbook() async {
    if (_selectedAyId == null) return;
    setState(() => _isLoading = true);
    try {
      final isActual = context.read<DataModeProvider>().isActual;
      final List<ItemWiseIndentReportData> allSheets = [];

      for (var cat in ItemWiseCategory.values) {
        final d = await _reportService.generateItemWiseIndentReportData(
          academicYearId: _selectedAyId!,
          category: cat,
          bufferPct: _bufferPct,
          regionFilter: _selectedRegion,
          schoolTypeFilter: _selectedSchoolType,
          isActual: isActual,
        );
        allSheets.add(d);
      }

      final path = await _excelService.exportMasterItemWiseIndentWorkbook(allSheets);
      if (path.isNotEmpty && mounted) {
        AppSnackBar.showFileSaved(
          context,
          title: 'Master 4-Scheme Workbook exported:',
          filePath: path,
        );
      } else if (mounted) {
        AppSnackBar.showCancelled(context);
      }
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, 'Master export failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _scrollTable(double offset) {
    if (_horizontalScrollController.hasClients) {
      final target = (_horizontalScrollController.offset + offset).clamp(
        0.0,
        _horizontalScrollController.position.maxScrollExtent,
      );
      _horizontalScrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        _buildTopFilterBar(),
        _buildCategoryTabs(),
        _buildKpiSummaryRow(),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : (_reportData == null || _reportData!.columns.isEmpty)
                  ? _buildEmptyState()
                  : (_isMatrixView ? _buildMatrixView() : _buildLedgerView()),
        ),
      ],
    );

    if (widget.embedded) {
      return Container(color: const Color(0xFFF8FAFC), child: body);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.assignment, size: 22, color: Colors.white),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Master Item-Wise Indent Statement',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Item-wise procurement breakdown with demographic matrix, stock reconciliation & ledger',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withOpacity(0.85),
                  ),
                ),
              ],
            ),
          ],
        ),
        backgroundColor: AppTheme.primaryNavy,
        actions: [
          IconButton(
            tooltip: 'Refresh Data',
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _fetchReportData,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
    );
  }

  Widget _buildTopFilterBar() {
    final modeProvider = context.watch<DataModeProvider>();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          // Left filters group
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Academic Session
              _buildDropdown(
                label: 'Session',
                value: _selectedAyId,
                items: _academicYears.map((ay) {
                  return DropdownMenuItem<int>(
                    value: ay.id,
                    child: Text(
                      ay.name.trim(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    final sel = _academicYears.firstWhere((e) => e.id == val);
                    setState(() {
                      _selectedAyId = val;
                      _selectedAyName = sel.name.trim();
                    });
                    _fetchReportData();
                  }
                },
              ),

              // Mode Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: modeProvider.isActual ? Colors.teal.shade50 : Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: modeProvider.isActual ? Colors.teal.shade300 : Colors.indigo.shade300,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      modeProvider.isActual ? Icons.fact_check : Icons.analytics,
                      size: 14,
                      color: modeProvider.isActual ? Colors.teal.shade800 : Colors.indigo.shade800,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Mode: ${modeProvider.isActual ? "ACTUAL" : "ESTIMATION"}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: modeProvider.isActual ? Colors.teal.shade900 : Colors.indigo.shade900,
                      ),
                    ),
                  ],
                ),
              ),

              // Region Dropdown
              _buildDropdown(
                label: 'Region',
                value: _selectedRegion,
                items: _regions.map((r) {
                  return DropdownMenuItem<String>(
                    value: r,
                    child: Text(r, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedRegion = val);
                    _fetchReportData();
                  }
                },
              ),

              // School Type Dropdown
              _buildDropdown(
                label: 'School Type',
                value: _selectedSchoolType,
                items: _schoolTypes.map((t) {
                  return DropdownMenuItem<String>(
                    value: t,
                    child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedSchoolType = val);
                    _fetchReportData();
                  }
                },
              ),

              // Buffer % Selector
              _buildBufferSelector(),
            ],
          ),

          // Right controls: View Switcher & Export buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Dual View Switcher Toggle
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                padding: const EdgeInsets.all(2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () => setState(() => _isMatrixView = true),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _isMatrixView ? AppTheme.primaryNavy : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.grid_on,
                              size: 14,
                              color: _isMatrixView ? Colors.white : Colors.blueGrey.shade700,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Matrix View',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _isMatrixView ? Colors.white : Colors.blueGrey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _isMatrixView = false),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: !_isMatrixView ? AppTheme.primaryNavy : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.table_rows,
                              size: 14,
                              color: !_isMatrixView ? Colors.white : Colors.blueGrey.shade700,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Procurement Ledger',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: !_isMatrixView ? Colors.white : Colors.blueGrey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Export Active Button
              ElevatedButton.icon(
                onPressed: _exportActiveToExcel,
                icon: const Icon(Icons.file_download, size: 15, color: Colors.white),
                label: Text(
                  _isMatrixView ? 'Export Matrix (.xlsx)' : 'Export Ledger (.xlsx)',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488), // Teal
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),

              // Export Master 4-Sheet Workbook Button
              ElevatedButton.icon(
                onPressed: _exportMasterWorkbook,
                icon: const Icon(Icons.menu_book, size: 15, color: Colors.white),
                label: const Text(
                  'Master Scheme Workbook',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A8A), // Royal navy
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown<T>({
    required String label,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.blueGrey.shade600,
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              items: items,
              onChanged: onChanged,
              isDense: true,
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBufferSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Buffer: ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.blueGrey.shade600,
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<double>(
              value: _bufferPct,
              items: const [
                DropdownMenuItem(value: 0.0, child: Text('0.0% (Net)', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 3.0, child: Text('3.0% (Statutory)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                DropdownMenuItem(value: 5.0, child: Text('5.0%', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 10.0, child: Text('10.0%', style: TextStyle(fontSize: 12))),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _bufferPct = val);
                  _fetchReportData();
                }
              },
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTabs() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: ItemWiseCategory.values.map((cat) {
          final isSelected = _selectedCategory == cat;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: InkWell(
                onTap: () {
                  if (_selectedCategory != cat) {
                    setState(() => _selectedCategory = cat);
                    _fetchReportData();
                  }
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF1E3A8A) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? const Color(0xFF1E3A8A) : Colors.grey.shade300,
                      width: isSelected ? 1.5 : 1.0,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: const Color(0xFF1E3A8A).withOpacity(0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        cat.icon,
                        size: 16,
                        color: isSelected ? Colors.white : Colors.blueGrey.shade700,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          cat.title,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            color: isSelected ? Colors.white : Colors.blueGrey.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildKpiSummaryRow() {
    if (_reportData == null) return const SizedBox.shrink();
    final d = _reportData!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFFF8FAFC),
      child: Row(
        children: [
          _buildKpiCard(
            title: 'Catalog Items',
            value: '${d.totalItems}',
            icon: Icons.inventory_2,
            color: const Color(0xFF0284C7),
          ),
          const SizedBox(width: 10),
          _buildKpiCard(
            title: 'Beneficiaries',
            value: '${d.totalBeneficiaries}',
            icon: Icons.groups,
            color: const Color(0xFF6366F1),
          ),
          const SizedBox(width: 10),
          _buildKpiCard(
            title: 'Net Demand (${d.category.unitLabel})',
            value: d.totalNetDemand.toStringAsFixed(0),
            icon: Icons.checklist,
            color: const Color(0xFF0D9488),
          ),
          const SizedBox(width: 10),
          _buildKpiCard(
            title: d.bufferPct > 0 ? 'Gross Demand (+${d.bufferPct}%)' : 'Gross Demand',
            value: d.totalGrossDemand.toStringAsFixed(0),
            icon: Icons.add_shopping_cart,
            color: const Color(0xFFD97706),
          ),
          const SizedBox(width: 10),
          _buildKpiCard(
            title: 'Financial Demand',
            value: '₹ ${_formatCurrency(d.totalGrossCost)}',
            icon: Icons.account_balance_wallet,
            color: const Color(0xFF059669),
            isFinancial: true,
          ),
        ],
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    bool isFinancial = false,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.015),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.blueGrey.shade600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isFinancial ? 13 : 14,
                      fontWeight: FontWeight.bold,
                      color: isFinancial ? color : Colors.blueGrey.shade900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            'No items found for ${_selectedCategory.title}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.blueGrey.shade700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Ensure catalog items and student count census are populated.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // OPTION 1: 32-ROW CATEGORY MATRIX VIEW
  // ---------------------------------------------------------------------------
  Widget _buildMatrixView() {
    final d = _reportData!;

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Table Action Banner with Panning controls
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(8),
                topRight: Radius.circular(8),
              ),
              border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.view_column, size: 16, color: Color(0xFF1E3A8A)),
                    const SizedBox(width: 8),
                    Text(
                      'Demographic Indent Matrix & Stock Reconciliation: ${d.columns.length} Items across columns',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                  ],
                ),
                // Panning controls
                Row(
                  children: [
                    Text(
                      'Pan Table: ',
                      style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                    ),
                    IconButton(
                      icon: const Icon(Icons.first_page, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: 'Jump to First Item',
                      onPressed: () {
                        if (_horizontalScrollController.hasClients) {
                          _horizontalScrollController.animateTo(
                            0,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_left, size: 20),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: 'Pan Left',
                      onPressed: () => _scrollTable(-300),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right, size: 20),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: 'Pan Right',
                      onPressed: () => _scrollTable(300),
                    ),
                    IconButton(
                      icon: const Icon(Icons.last_page, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: 'Jump to Total',
                      onPressed: () {
                        if (_horizontalScrollController.hasClients) {
                          _horizontalScrollController.animateTo(
                            _horizontalScrollController.position.maxScrollExtent,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Scrollable Matrix Table
          Expanded(
            child: Scrollbar(
              controller: _verticalScrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _verticalScrollController,
                child: Scrollbar(
                  controller: _horizontalScrollController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalScrollController,
                    scrollDirection: Axis.horizontal,
                    child: _buildMatrixDataTable(d),
                  ),
                ),
              ),
            ),
          ),

          // Signatory footer
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              border: Border(top: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Direcorate of School Education, Puducherry — Indent Procurement Module',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
                const Text(
                  'Prepared by: Data Processing Officer',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatrixDataTable(ItemWiseIndentReportData d) {
    const double col0Width = 270.0;
    const double itemColWidth = 140.0;
    const double totalColWidth = 150.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Table Header
        Container(
          color: const Color(0xFF0F172A),
          child: Row(
            children: [
              // Col 0 Header
              Container(
                width: col0Width,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: const Text(
                  'STANDARD / CATEGORY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              // Item Columns Headers
              ...d.columns.map((col) {
                return Container(
                  width: itemColWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: Colors.white.withOpacity(0.15))),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        col.fullDisplayName,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '₹ ${col.rate.toStringAsFixed(1)}',
                        style: const TextStyle(
                          fontSize: 9,
                          color: Color(0xFFFDE047),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              // Total Col Header
              Container(
                width: totalColWidth,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF1E3A8A),
                  border: Border(left: BorderSide(color: Colors.white24)),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'CONSOLIDATED TOTAL',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Table Rows
        ...d.matrixRows.map((mRow) {
          if (mRow.isCategoryHeader) {
            // Category Header Banner Row
            final totalWidth = col0Width + (d.columns.length * itemColWidth) + totalColWidth;
            return Container(
              width: totalWidth,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: const BoxDecoration(
                color: Color(0xFF0284C7),
                border: Border(bottom: BorderSide(color: Colors.black12)),
              ),
              child: Text(
                mRow.rowLabel,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            );
          }

          final isSub = mRow.isSubtotal;
          final isGrd = mRow.isGrandTotal;
          final isCostRow = mRow.rowLabel.contains('₹') || mRow.metricType.contains('FINANCIAL');

          Color rowBg = Colors.white;
          if (isGrd) {
            rowBg = const Color(0xFFDCFCE7); // Light green
          } else if (isSub) {
            rowBg = const Color(0xFFFEF3C7); // Soft amber
          } else if (mRow.metricType.contains('DEMAND')) {
            rowBg = const Color(0xFFF8FAFC);
          }

          return Container(
            decoration: BoxDecoration(
              color: rowBg,
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                // Col 0
                Container(
                  width: col0Width,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    mRow.rowLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: (isSub || isGrd) ? FontWeight.bold : FontWeight.w500,
                      color: isGrd
                          ? const Color(0xFF14532D)
                          : (isSub ? const Color(0xFF78350F) : const Color(0xFF1E293B)),
                    ),
                  ),
                ),

                // Item Columns
                ...d.columns.map((col) {
                  final val = mRow.values[col.key] ?? 0;
                  String displayStr = '-';
                  if (val != 0) {
                    if (isCostRow) {
                      displayStr = '₹ ${_formatCurrency(val.toDouble())}';
                    } else {
                      displayStr = val is int ? '$val' : val.toStringAsFixed(1);
                    }
                  }

                  return Container(
                    width: itemColWidth,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    alignment: Alignment.centerRight,
                    decoration: BoxDecoration(
                      border: Border(left: BorderSide(color: Colors.grey.shade200)),
                    ),
                    child: Text(
                      displayStr,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: (isSub || isGrd) ? FontWeight.bold : FontWeight.normal,
                        color: (val == 0)
                            ? Colors.grey.shade400
                            : (isCostRow
                                ? (isGrd ? const Color(0xFF15803D) : const Color(0xFF0F766E))
                                : Colors.black87),
                      ),
                    ),
                  );
                }),

                // Total Column
                Container(
                  width: totalColWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  alignment: Alignment.centerRight,
                  decoration: BoxDecoration(
                    color: isGrd ? const Color(0xFFBBF7D0) : const Color(0xFFF1F5F9),
                    border: Border(left: BorderSide(color: Colors.grey.shade300)),
                  ),
                  child: Text(
                    isCostRow
                        ? '₹ ${_formatCurrency(mRow.totalValue.toDouble())}'
                        : (mRow.totalValue is int
                            ? '${mRow.totalValue}'
                            : mRow.totalValue.toStringAsFixed(1)),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isGrd ? const Color(0xFF14532D) : const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // OPTION 2: ITEMIZED PROCUREMENT LEDGER VIEW
  // ---------------------------------------------------------------------------
  Widget _buildLedgerView() {
    final d = _reportData!;
    final filteredRows = d.ledgerRows.where((r) {
      if (_ledgerSearchQuery.isEmpty) return true;
      final q = _ledgerSearchQuery.toLowerCase();
      return r.itemName.toLowerCase().contains(q) ||
          r.standard.toLowerCase().contains(q) ||
          r.specification.toLowerCase().contains(q);
    }).toList();

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Filter & Search bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(8),
                topRight: Radius.circular(8),
              ),
              border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.receipt_long, size: 16, color: Color(0xFF1E3A8A)),
                    const SizedBox(width: 8),
                    Text(
                      'Itemized Procurement Ledger: ${filteredRows.length} of ${d.ledgerRows.length} Items Listed',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                  ],
                ),
                // Search box
                SizedBox(
                  width: 260,
                  height: 32,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _ledgerSearchQuery = val),
                    style: const TextStyle(fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Search name, class, spec...',
                      hintStyle: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                      prefixIcon: const Icon(Icons.search, size: 16),
                      suffixIcon: _ledgerSearchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 14),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _ledgerSearchQuery = '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Ledger Table
          Expanded(
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: 1640,
                  child: ListView.separated(
                    itemCount: filteredRows.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          children: [
                            _buildLedgerHeader(),
                            _buildLedgerItemRow(filteredRows[index]),
                          ],
                        );
                      }
                      return _buildLedgerItemRow(filteredRows[index]);
                    },
                  ),
                ),
              ),
            ),
          ),

          // Ledger Footer Totals
          _buildLedgerTotalsFooter(filteredRows),
        ],
      ),
    );
  }

  Widget _buildLedgerHeader() {
    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: const Row(
        children: [
          SizedBox(width: 45, child: Center(child: Text('S.No', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 170, child: Text('Item Name', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))),
          SizedBox(width: 70, child: Center(child: Text('Std', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 170, child: Text('Specification', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))),
          SizedBox(width: 65, child: Center(child: Text('Unit', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 75, child: Align(alignment: Alignment.centerRight, child: Text('Rate (₹)', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 90, child: Align(alignment: Alignment.centerRight, child: Text('OEBC Dem.', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 90, child: Align(alignment: Alignment.centerRight, child: Text('SC Dem.', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 95, child: Align(alignment: Alignment.centerRight, child: Text('Govt Ben.', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 95, child: Align(alignment: Alignment.centerRight, child: Text('Aided Ben.', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 100, child: Align(alignment: Alignment.centerRight, child: Text('Total Ben.', style: TextStyle(color: Color(0xFFFDE047), fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 105, child: Align(alignment: Alignment.centerRight, child: Text('Net Demand', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 110, child: Align(alignment: Alignment.centerRight, child: Text('Net Cost (₹)', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 85, child: Align(alignment: Alignment.centerRight, child: Text('Buffer Qty', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 110, child: Align(alignment: Alignment.centerRight, child: Text('Gross Demand', style: TextStyle(color: Color(0xFFFDBA74), fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 115, child: Align(alignment: Alignment.centerRight, child: Text('Gross Cost (₹)', style: TextStyle(color: Color(0xFF86EFAC), fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 90, child: Align(alignment: Alignment.centerRight, child: Text('Stock Avail.', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)))),
          SizedBox(width: 120, child: Align(alignment: Alignment.centerRight, child: Padding(padding: EdgeInsets.only(right: 12), child: Text('Net Procurement', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))))),
        ],
      ),
    );
  }

  Widget _buildLedgerItemRow(ItemWiseLedgerRow r) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      color: r.sNo % 2 == 0 ? const Color(0xFFF8FAFC) : Colors.white,
      child: Row(
        children: [
          SizedBox(width: 45, child: Center(child: Text('${r.sNo}', style: const TextStyle(fontSize: 10, color: Colors.blueGrey)))),
          SizedBox(width: 170, child: Text(r.itemName, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.black87))),
          SizedBox(width: 70, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1), decoration: BoxDecoration(color: Colors.blueGrey.shade100, borderRadius: BorderRadius.circular(4)), child: Text(r.standard, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)))))),
          SizedBox(width: 170, child: Text(r.specification, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: Colors.grey.shade700))),
          SizedBox(width: 65, child: Center(child: Text(r.unit, style: const TextStyle(fontSize: 10, color: Colors.blueGrey)))),
          SizedBox(width: 75, child: Align(alignment: Alignment.centerRight, child: Text('₹ ${r.rate.toStringAsFixed(1)}', style: const TextStyle(fontSize: 10, color: Colors.black87)))),
          SizedBox(width: 90, child: Align(alignment: Alignment.centerRight, child: Text('${r.oebcTotal}', style: const TextStyle(fontSize: 10, color: Color(0xFF0284C7))))),
          SizedBox(width: 90, child: Align(alignment: Alignment.centerRight, child: Text('${r.scTotal}', style: const TextStyle(fontSize: 10, color: Color(0xFF0284C7))))),
          SizedBox(width: 95, child: Align(alignment: Alignment.centerRight, child: Text('${r.govtBeneficiaries}', style: const TextStyle(fontSize: 10, color: Colors.black87)))),
          SizedBox(width: 95, child: Align(alignment: Alignment.centerRight, child: Text('${r.aidedBeneficiaries}', style: const TextStyle(fontSize: 10, color: Colors.black87)))),
          SizedBox(width: 100, child: Align(alignment: Alignment.centerRight, child: Text('${r.totalBeneficiaries}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309))))),
          SizedBox(width: 105, child: Align(alignment: Alignment.centerRight, child: Text(r.netDemand.toStringAsFixed(0), style: const TextStyle(fontSize: 10, color: Colors.black87)))),
          SizedBox(width: 110, child: Align(alignment: Alignment.centerRight, child: Text('₹ ${_formatCurrency(r.netCost)}', style: const TextStyle(fontSize: 10, color: Colors.black87)))),
          SizedBox(width: 85, child: Align(alignment: Alignment.centerRight, child: Text(r.bufferQty.toStringAsFixed(0), style: TextStyle(fontSize: 10, color: Colors.grey.shade600)))),
          SizedBox(width: 110, child: Align(alignment: Alignment.centerRight, child: Text(r.grossDemand.toStringAsFixed(0), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFC2410C))))),
          SizedBox(width: 115, child: Align(alignment: Alignment.centerRight, child: Text('₹ ${_formatCurrency(r.grossCost)}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF15803D))))),
          SizedBox(width: 90, child: Align(alignment: Alignment.centerRight, child: Text(r.stockAvailable.toStringAsFixed(0), style: TextStyle(fontSize: 10, color: Colors.blueGrey.shade600)))),
          SizedBox(width: 120, child: Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(right: 12), child: Text(r.netProcurement.toStringAsFixed(0), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A)))))),
        ],
      ),
    );
  }

  Widget _buildLedgerTotalsFooter(List<ItemWiseLedgerRow> rows) {
    final sumNetDem = rows.fold<double>(0, (a, b) => a + b.netDemand);
    final sumNetCost = rows.fold<double>(0, (a, b) => a + b.netCost);
    final sumBuff = rows.fold<double>(0, (a, b) => a + b.bufferQty);
    final sumGrossDem = rows.fold<double>(0, (a, b) => a + b.grossDemand);
    final sumGrossCost = rows.fold<double>(0, (a, b) => a + b.grossCost);
    final sumStock = rows.fold<double>(0, (a, b) => a + b.stockAvailable);
    final sumProc = rows.fold<double>(0, (a, b) => a + b.netProcurement);

    return Container(
      color: const Color(0xFFDCFCE7),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: 1640,
          child: Row(
            children: [
              const SizedBox(width: 45),
              SizedBox(width: 170, child: Text('TOTAL (${rows.length} Items)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF14532D)))),
              const SizedBox(width: 70),
              const SizedBox(width: 170),
              const SizedBox(width: 65),
              const SizedBox(width: 75),
              const SizedBox(width: 90),
              const SizedBox(width: 90),
              const SizedBox(width: 95),
              const SizedBox(width: 95),
              const SizedBox(width: 100),
              SizedBox(width: 105, child: Align(alignment: Alignment.centerRight, child: Text(sumNetDem.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF14532D))))),
              SizedBox(width: 110, child: Align(alignment: Alignment.centerRight, child: Text('₹ ${_formatCurrency(sumNetCost)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF14532D))))),
              SizedBox(width: 85, child: Align(alignment: Alignment.centerRight, child: Text(sumBuff.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF14532D))))),
              SizedBox(width: 110, child: Align(alignment: Alignment.centerRight, child: Text(sumGrossDem.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFFC2410C))))),
              SizedBox(width: 115, child: Align(alignment: Alignment.centerRight, child: Text('₹ ${_formatCurrency(sumGrossCost)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF15803D))))),
              SizedBox(width: 90, child: Align(alignment: Alignment.centerRight, child: Text(sumStock.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF14532D))))),
              SizedBox(width: 120, child: Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(right: 12), child: Text(sumProc.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E3A8A)))))),
            ],
          ),
        ),
      ),
    );
  }

  String _formatCurrency(double amount) {
    final parts = amount.toStringAsFixed(2).split('.');
    final integerPart = parts[0];
    final decimalPart = parts[1];

    if (integerPart.length <= 3) {
      return '$integerPart.$decimalPart';
    }

    final lastThree = integerPart.substring(integerPart.length - 3);
    final remaining = integerPart.substring(0, integerPart.length - 3);

    final reg = RegExp(r'\B(?=(\d{2})+(?!\d))');
    final formattedRemaining = remaining.replaceAll(reg, ',');

    return '$formattedRemaining,$lastThree.$decimalPart';
  }
}
