import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../models/procurement_budget_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/procurement_budget_repository.dart';
import '../../services/procurement_budget_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/print_share_statistics_button.dart';

class ProcurementBudgetScreen extends StatefulWidget {
  final bool isModal;
  final int? initialAcademicYearId;

  const ProcurementBudgetScreen({
    super.key,
    this.isModal = false,
    this.initialAcademicYearId,
  });

  @override
  State<ProcurementBudgetScreen> createState() => _ProcurementBudgetScreenState();
}

class _ProcurementBudgetScreenState extends State<ProcurementBudgetScreen> {
  final ProcurementBudgetService _service = ProcurementBudgetService();
  final ProcurementBudgetRepository _repo = ProcurementBudgetRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();

  final NumberFormat _currencyFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹ ',
    decimalDigits: 2,
  );

  bool _isLoading = true;
  bool _showCharts = false;
  int? _selectedAyId;
  String _selectedAyName = '';
  List<AcademicYear> _academicYears = [];
  ProcurementBudgetMatrixResult? _matrixResult;
  String _selectedSchemeFilter = 'all';

  static const List<Map<String, dynamic>> _schemeFilterOptions = [
    {'key': 'all', 'label': 'All Schemes (Complete Ledger)', 'shortLabel': 'All Schemes', 'icon': Icons.all_inclusive},
    {'key': 'ncert_textbooks', 'label': 'NCERT Textbooks', 'shortLabel': 'NCERT Books', 'icon': Icons.menu_book},
    {'key': 'samacheer_kalvi', 'label': 'Samacheer Kalvi Textbooks', 'shortLabel': 'Samacheer Books', 'icon': Icons.auto_stories},
    {'key': 'shoes', 'label': 'Shoes Scheme', 'shortLabel': 'Shoes Scheme', 'icon': Icons.roller_skating},
    {'key': 'uniforms_stitching', 'label': 'Uniforms & Stitching (Combined)', 'shortLabel': 'Uniform & Stitching', 'icon': Icons.checkroom},
    {'key': 'uniforms', 'label': 'Uniform Cloth Material Only', 'shortLabel': 'Cloth Material', 'icon': Icons.texture},
    {'key': 'stitching_charges', 'label': 'Stitching Charges Only', 'shortLabel': 'Stitching Only', 'icon': Icons.content_cut},
    {'key': 'exercise_notebook', 'label': 'Exercise Notebooks', 'shortLabel': 'Exercise Notebooks', 'icon': Icons.note_alt_outlined},
    {'key': 'bags', 'label': 'School Bags Scheme', 'shortLabel': 'School Bags', 'icon': Icons.backpack_outlined},
    {'key': 'cursive_notebook', 'label': 'Cursive Writing Notebooks', 'shortLabel': 'Cursive Notebooks', 'icon': Icons.draw_outlined},
  ];

  bool _isRowVisible(ProcurementMatrixRow row) {
    if (_selectedSchemeFilter == 'all') return true;

    // Anchor fund provided ceiling row at the top
    if (row.key == 'fund_provided') return true;

    switch (_selectedSchemeFilter) {
      case 'ncert_textbooks':
        return row.key == 'ncert_textbooks' || row.key == 'balance_ncert';
      case 'samacheer_kalvi':
        return row.key == 'samacheer_kalvi' || row.key == 'balance_samacheer';
      case 'shoes':
        return row.key == 'shoes' || row.key == 'balance_shoes';
      case 'uniforms_stitching':
        return row.key == 'uniforms' || row.key == 'stitching_charges' || row.key == 'balance_stitching';
      case 'uniforms':
        return row.key == 'uniforms' || row.key == 'balance_stitching';
      case 'stitching_charges':
        return row.key == 'stitching_charges' || row.key == 'balance_stitching';
      case 'exercise_notebook':
        return row.key == 'exercise_notebook' || row.key == 'balance_exercise_nb';
      case 'bags':
        return row.key == 'bags' || row.key == 'balance_bags';
      case 'cursive_notebook':
        return row.key == 'cursive_notebook' || row.key == 'balance_cursive_nb';
      default:
        return true;
    }
  }

  Map<String, double> _calculateFilteredKpis(ProcurementBudgetMatrixResult res) {
    if (_selectedSchemeFilter == 'all') {
      return {
        'totalFund': res.totalFundProvided,
        'totalExp': res.totalExpenditureSoFar,
        'netBalance': res.finalNetBalance,
        'burnRate': res.burnRatePercentage,
      };
    }

    double fund = 0.0;
    double balance = 0.0;

    switch (_selectedSchemeFilter) {
      case 'ncert_textbooks':
        fund = res.getRow('ncert_textbooks')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_ncert')?.grandTotal ?? 0.0;
        break;
      case 'samacheer_kalvi':
        fund = res.getRow('samacheer_kalvi')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_samacheer')?.grandTotal ?? 0.0;
        break;
      case 'shoes':
        fund = res.getRow('shoes')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_shoes')?.grandTotal ?? 0.0;
        break;
      case 'uniforms_stitching':
        fund = (res.getRow('uniforms')?.grandTotal ?? 0.0) + (res.getRow('stitching_charges')?.grandTotal ?? 0.0);
        balance = res.getRow('balance_stitching')?.grandTotal ?? 0.0;
        break;
      case 'uniforms':
        fund = res.getRow('uniforms')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_stitching')?.grandTotal ?? 0.0;
        break;
      case 'stitching_charges':
        fund = res.getRow('stitching_charges')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_stitching')?.grandTotal ?? 0.0;
        break;
      case 'exercise_notebook':
        fund = res.getRow('exercise_notebook')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_exercise_nb')?.grandTotal ?? 0.0;
        break;
      case 'bags':
        fund = res.getRow('bags')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_bags')?.grandTotal ?? 0.0;
        break;
      case 'cursive_notebook':
        fund = res.getRow('cursive_notebook')?.grandTotal ?? 0.0;
        balance = res.getRow('balance_cursive_nb')?.grandTotal ?? 0.0;
        break;
      default:
        fund = res.totalFundProvided;
        balance = res.finalNetBalance;
    }

    final exp = fund - balance;
    final burnRate = fund > 0 ? (exp / fund * 100.0) : 0.0;

    return {
      'totalFund': fund,
      'totalExp': exp,
      'netBalance': balance,
      'burnRate': burnRate,
    };
  }

  Widget _buildSchemeFilterBar() {
    final activeOption = _schemeFilterOptions.firstWhere(
      (opt) => opt['key'] == _selectedSchemeFilter,
      orElse: () => _schemeFilterOptions.first,
    );
    final isFiltered = _selectedSchemeFilter != 'all';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isFiltered ? const Color(0xFF38BDF8) : AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: isFiltered ? const Color(0xFF0284C7).withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Filter Controls Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: isFiltered ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.filter_alt_rounded,
                  size: 16,
                  color: isFiltered ? const Color(0xFF0284C7) : const Color(0xFF475569),
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Scheme Filter:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(width: 12),

              // Dropdown
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isFiltered ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedSchemeFilter,
                    isDense: true,
                    icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF475569)),
                    dropdownColor: Colors.white,
                    style: TextStyle(
                      color: isFiltered ? const Color(0xFF0369A1) : const Color(0xFF1E293B),
                      fontWeight: isFiltered ? FontWeight.bold : FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    items: _schemeFilterOptions.map((opt) {
                      final isSelected = opt['key'] == _selectedSchemeFilter;
                      return DropdownMenuItem<String>(
                        value: opt['key'] as String,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              opt['icon'] as IconData,
                              size: 14,
                              color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 8),
                            Text(opt['label'] as String),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedSchemeFilter = val);
                      }
                    },
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Active Filter Indicator Pill
              if (isFiltered) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 13, color: Color(0xFF0284C7)),
                      const SizedBox(width: 5),
                      Text(
                        'Filtered: ${activeOption['shortLabel']}',
                        style: const TextStyle(
                          color: Color(0xFF0369A1),
                          fontWeight: FontWeight.bold,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Clear Filter Button
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.clear_rounded, size: 14),
                  label: const Text('Clear Filter', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                  onPressed: () => setState(() => _selectedSchemeFilter = 'all'),
                ),
              ],
            ],
          ),

          const SizedBox(height: 10),

          // Quick Filter Choice Chips for 1-Click Filtering
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _schemeFilterOptions.map((opt) {
                final isSelected = opt['key'] == _selectedSchemeFilter;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    avatar: Icon(
                      opt['icon'] as IconData,
                      size: 13,
                      color: isSelected ? Colors.white : const Color(0xFF64748B),
                    ),
                    label: Text(
                      opt['shortLabel'] as String,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected ? Colors.white : const Color(0xFF334155),
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: AppTheme.primaryNavy,
                    backgroundColor: const Color(0xFFF8FAFC),
                    side: BorderSide(
                      color: isSelected ? AppTheme.primaryNavy : const Color(0xFFE2E8F0),
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _selectedSchemeFilter = opt['key'] as String);
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData([int? ayId]) async {
    setState(() => _isLoading = true);
    final years = await _ayRepo.getAllAcademicYears();
    _academicYears = years;

    AcademicYear? ay;
    if (ayId != null) {
      ay = years.where((y) => y.id == ayId).firstOrNull;
    } else if (widget.initialAcademicYearId != null) {
      ay = years.where((y) => y.id == widget.initialAcademicYearId).firstOrNull;
    }
    ay ??= await _ayRepo.getActiveAcademicYear() ?? years.firstOrNull;

    if (ay != null) {
      _selectedAyId = ay.id;
      _selectedAyName = ay.name;
      final isActual = mounted ? Provider.of<DataModeProvider>(context, listen: false).isActual : false;
      final result = await _service.computeProcurementBudgetMatrix(ay.id, isActual: isActual);
      _matrixResult = result;
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  String _formatAmt(double val) {
    if (val == 0.0) return '₹ 0.00';
    if (val < 0) {
      final absFormatted = _currencyFmt.format(val.abs()).replaceAll('₹ ', '').trim();
      return '-₹ $absFormatted';
    }
    return _currencyFmt.format(val);
  }

  String _formatKpi(double val) {
    if (val < 0) {
      final absFormatted = _formatKpi(val.abs()).replaceAll('₹ ', '').trim();
      return '-₹ $absFormatted';
    }
    if (val >= 10000000) {
      return '₹ ${(val / 10000000).toStringAsFixed(2)} Cr';
    } else if (val >= 100000) {
      return '₹ ${(val / 100000).toStringAsFixed(2)} Lakh';
    }
    return _currencyFmt.format(val);
  }

  Future<void> _exportToExcel() async {
    if (_matrixResult == null) return;
    try {
      final bytes = await _service.generateExcelReport(_matrixResult!);
      final defaultName = 'Procurement_Budget_Booked_Details_${_selectedAyName.replaceAll('/', '_')}.xlsx';

      final outputPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Procurement Budget Excel',
        fileName: defaultName,
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );

      if (outputPath != null) {
        final file = File(outputPath);
        await file.writeAsBytes(bytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Excel report successfully saved to $outputPath'),
              backgroundColor: AppTheme.successGreen,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export Excel: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _downloadTemplateExcel() async {
    if (_selectedAyId == null) return;
    try {
      final bytes = await _service.generateBudgetTemplateExcel(_selectedAyId!, academicYearName: _selectedAyName);
      final filename = 'Budget_Input_Template_${_selectedAyName.replaceAll('-', '_')}.xlsx';

      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Budget Feed Input Template',
        fileName: filename,
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );

      if (path != null) {
        final file = File(path);
        await file.writeAsBytes(bytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Feed Input Template exported to: $path (Enter regional values only; the system calculates all totals and balances dynamically).'),
              backgroundColor: AppTheme.successGreen,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export template error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<void> _importFromExcel() async {
    if (_selectedAyId == null) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
      );

      if (result != null && result.files.single.path != null) {
        final file = File(result.files.single.path!);
        final bytes = await file.readAsBytes();
        final res = await _service.importBudgetAllocationsFromExcel(bytes, _selectedAyId!);
        if (res['success'] == true) {
          await _loadData(_selectedAyId);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(res['message'] as String? ?? 'Budget allocations imported successfully!'),
                backgroundColor: AppTheme.successGreen,
              ),
            );
          }
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Import error: ${res['error']}'),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  StatisticsPrintPayload _buildPrintPayload() {
    if (_matrixResult == null) {
      return const StatisticsPrintPayload(
        title: 'Procurement Budget Booked Details',
        subtitle: 'Directorate of School Education, Puducherry',
        academicYearName: '',
        tableHeaders: [],
        tableRows: [],
      );
    }

    final headers = [
      'ITEM',
      'OEBC PDY',
      'OEBC KKL',
      'OEBC MAHE',
      'OEBC YANAM',
      'OEBC TOTAL',
      'SC PDY',
      'SC KKL',
      'SC MAHE',
      'SC YANAM',
      'SC TOTAL',
      'GRAND TOTAL',
    ];

    final rows = _matrixResult!.rows.map((r) {
      return [
        r.label,
        _formatAmt(r.getOebc('PDY')),
        _formatAmt(r.getOebc('KKL')),
        _formatAmt(r.getOebc('MAHE')),
        _formatAmt(r.getOebc('YANAM')),
        _formatAmt(r.oebcTotal),
        _formatAmt(r.getSc('PDY')),
        _formatAmt(r.getSc('KKL')),
        _formatAmt(r.getSc('MAHE')),
        _formatAmt(r.getSc('YANAM')),
        _formatAmt(r.scTotal),
        _formatAmt(r.grandTotal),
      ];
    }).toList();

    return StatisticsPrintPayload(
      title: 'PROCUREMENT BUDGET BOOKED DETAILS $_selectedAyName',
      subtitle: 'Directorate of School Education, Puducherry • Scheme Financial Appropriations',
      academicYearName: _selectedAyName,
      modeName: 'Procurement Budget Statement',
      kpis: [
        StatisticMetricItem(
          label: 'Total Fund Sanctioned',
          value: _formatKpi(_matrixResult!.totalFundProvided),
          subtitle: 'Combined OEBC & SC Budget',
        ),
        StatisticMetricItem(
          label: 'Total Expenditure Booked',
          value: _formatKpi(_matrixResult!.totalExpenditureSoFar),
          subtitle: 'Incurred So Far',
        ),
        StatisticMetricItem(
          label: 'Net Balance Remaining',
          value: _formatKpi(_matrixResult!.finalNetBalance),
          subtitle: 'Unutilized Budget Ceiling',
        ),
        StatisticMetricItem(
          label: 'Budget Utilization',
          value: '${_matrixResult!.burnRatePercentage.toStringAsFixed(1)}%',
          subtitle: 'Absorption Rate',
        ),
      ],
      tableHeaders: headers,
      tableRows: rows,
    );
  }

  void _openEditBudgetsDialog({String? initialSchemeKey}) async {
    if (_selectedAyId == null) return;
    final existing = await _repo.getAllocationsForAcademicYear(_selectedAyId!);

    final List<Map<String, dynamic>> schemeList = [
      {
        'key': 'fund_provided',
        'title': 'Fund Provided in Budget',
        'subtitle': 'Initial Budget Ceiling Sanctioned',
        'icon': Icons.account_balance_wallet,
        'color': Colors.green.shade700,
        'isOverrideSupported': true,
      },
      {
        'key': 'uniforms',
        'title': 'Uniform Cloth Material',
        'subtitle': 'Cloth Material Procurement from Sanction Statement',
        'icon': Icons.checkroom,
        'color': Colors.teal.shade700,
        'isOverrideSupported': true,
      },
      {
        'key': 'stitching_charges',
        'title': 'Stitching Charges',
        'subtitle': 'Tailoring Labor Costs (2 sets per student)',
        'icon': Icons.content_cut,
        'color': Colors.purple.shade700,
        'isOverrideSupported': true,
      },
      {
        'key': 'shoes',
        'title': 'Shoes Scheme',
        'subtitle': 'Student Shoes Scheme (Classes 1 to 8)',
        'icon': Icons.roller_skating,
        'color': Colors.orange.shade800,
        'isOverrideSupported': true,
      },
      {
        'key': 'bags',
        'title': 'School Bags Scheme',
        'subtitle': 'Student School Bags Allocation & Procurement',
        'icon': Icons.backpack_outlined,
        'color': Colors.amber.shade800,
        'isOverrideSupported': true,
      },
      {
        'key': 'samacheer_kalvi',
        'title': 'Samacheer Kalvi',
        'subtitle': 'Samacheer Kalvi Textbook Procurement Expenditures',
        'icon': Icons.auto_stories,
        'color': Colors.indigo.shade700,
        'isOverrideSupported': true,
      },
      {
        'key': 'ncert_textbooks',
        'title': 'NCERT Textbooks',
        'subtitle': 'NCERT Textbook Procurement Expenditures',
        'icon': Icons.menu_book,
        'color': Colors.blue.shade700,
        'isOverrideSupported': true,
      },
      {
        'key': 'exercise_notebook',
        'title': 'Exercise Notebooks',
        'subtitle': 'Student Exercise Notebook Allocation & Distribution Costs',
        'icon': Icons.note_alt_outlined,
        'color': Colors.cyan.shade800,
        'isOverrideSupported': true,
      },
      {
        'key': 'cursive_notebook',
        'title': 'Cursive Writing Notebooks',
        'subtitle': 'Primary Stage Cursive Copybooks Allocation (Classes 1 to 5)',
        'icon': Icons.draw_outlined,
        'color': AppTheme.primaryNavy,
        'isOverrideSupported': true,
      },
    ];

    final Map<String, Map<String, Map<String, TextEditingController>>> allCtrls = {};
    final Map<String, bool> overrideStates = {};

    for (var s in schemeList) {
      final k = s['key'] as String;
      allCtrls[k] = {
        'OEBC': {'PDY': TextEditingController(), 'KKL': TextEditingController(), 'MAHE': TextEditingController(), 'YANAM': TextEditingController()},
        'SC': {'PDY': TextEditingController(), 'KKL': TextEditingController(), 'MAHE': TextEditingController(), 'YANAM': TextEditingController()},
      };
      overrideStates[k] = false;
    }

    // Populate ONLY saved existing allocations & overrides from DB (leave empty if none)
    for (var a in existing) {
      final comm = a.community.toUpperCase() == 'SC' ? 'SC' : 'OEBC';
      final reg = _service.normalizeRegion(a.region);

      if (a.fundProvided > 0.0) {
        allCtrls['fund_provided']![comm]![reg]!.text = a.fundProvided.toStringAsFixed(2);
        overrideStates['fund_provided'] = true;
      }
      if (a.cursiveNotebookOverride != null && a.cursiveNotebookOverride! > 0.0) {
        allCtrls['cursive_notebook']![comm]![reg]!.text = a.cursiveNotebookOverride!.toStringAsFixed(2);
        overrideStates['cursive_notebook'] = true;
      }
      if (a.ncertBooksOverride != null && a.ncertBooksOverride! > 0.0) {
        allCtrls['ncert_textbooks']![comm]![reg]!.text = a.ncertBooksOverride!.toStringAsFixed(2);
        overrideStates['ncert_textbooks'] = true;
      }
      if (a.samacheerBooksOverride != null && a.samacheerBooksOverride! > 0.0) {
        allCtrls['samacheer_kalvi']![comm]![reg]!.text = a.samacheerBooksOverride!.toStringAsFixed(2);
        overrideStates['samacheer_kalvi'] = true;
      }
      if (a.shoeOverride != null && a.shoeOverride! > 0.0) {
        allCtrls['shoes']![comm]![reg]!.text = a.shoeOverride!.toStringAsFixed(2);
        overrideStates['shoes'] = true;
      }
      if (a.bagOverride != null && a.bagOverride! > 0.0) {
        allCtrls['bags']![comm]![reg]!.text = a.bagOverride!.toStringAsFixed(2);
        overrideStates['bags'] = true;
      }
      if (a.uniformClothOverride != null && a.uniformClothOverride! > 0.0) {
        allCtrls['uniforms']![comm]![reg]!.text = a.uniformClothOverride!.toStringAsFixed(2);
        overrideStates['uniforms'] = true;
      }
      if (a.stitchingOverride != null && a.stitchingOverride! > 0.0) {
        allCtrls['stitching_charges']![comm]![reg]!.text = a.stitchingOverride!.toStringAsFixed(2);
        overrideStates['stitching_charges'] = true;
      }
      if (a.notebookOverride != null && a.notebookOverride! > 0.0) {
        allCtrls['exercise_notebook']![comm]![reg]!.text = a.notebookOverride!.toStringAsFixed(2);
        overrideStates['exercise_notebook'] = true;
      }
    }

    String activeSchemeKey = initialSchemeKey ?? 'uniforms';
    if (!schemeList.any((s) => s['key'] == activeSchemeKey)) {
      activeSchemeKey = 'uniforms';
    }

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            double getSchemeSum(String k) {
              double sum = 0.0;
              for (var comm in ['OEBC', 'SC']) {
                for (var reg in ['PDY', 'KKL', 'MAHE', 'YANAM']) {
                  final t = allCtrls[k]?[comm]?[reg]?.text ?? '0';
                  sum += double.tryParse(t.replaceAll(',', '').trim()) ?? 0.0;
                }
              }
              return sum;
            }

            final activeScheme = schemeList.firstWhere((s) => s['key'] == activeSchemeKey);
            final isOverrideSupported = activeScheme['isOverrideSupported'] as bool;
            final isCurrentOverridden = overrideStates[activeSchemeKey] ?? false;

            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppTheme.borderLight),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryNavy.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.account_balance_wallet_outlined, color: AppTheme.primaryNavy, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Procurement Budget & Scheme Financial Ledger',
                          style: TextStyle(color: Color(0xFF0F172A), fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Session: $_selectedAyName • Scheme Financial Appropriations',
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Total Scheme Budget: ', style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w500)),
                        Text(
                          _formatAmt(schemeList.fold<double>(0.0, (acc, s) => acc + getSchemeSum(s['key'] as String))),
                          style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold, fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 1000,
                height: 580,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left Navigation: Scheme List (Light Slate Card)
                    SizedBox(
                      width: 290,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(8),
                          itemCount: schemeList.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 4),
                          itemBuilder: (context, idx) {
                            final s = schemeList[idx];
                            final k = s['key'] as String;
                            final isSelected = k == activeSchemeKey;
                            final isOverridden = overrideStates[k] ?? false;
                            final sum = getSchemeSum(k);
                            final schemeColor = s['color'] as Color;

                            return InkWell(
                              onTap: () {
                                setDialogState(() {
                                  activeSchemeKey = k;
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                decoration: BoxDecoration(
                                  color: isSelected ? schemeColor.withValues(alpha: 0.12) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSelected ? schemeColor : Colors.transparent,
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(s['icon'] as IconData, size: 18, color: schemeColor),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            s['title'] as String,
                                            style: TextStyle(
                                              color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF334155),
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _formatAmt(sum),
                                            style: TextStyle(
                                              color: isSelected ? schemeColor : const Color(0xFF64748B),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (s['isOverrideSupported'] == true && isOverridden)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.shade100,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          'MANUAL',
                                          style: TextStyle(
                                            color: Colors.amber.shade900,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),

                    // Right Editor Pane: Active Scheme Details & Matrix Grid
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Active Scheme Banner
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: (activeScheme['color'] as Color).withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: (activeScheme['color'] as Color).withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                children: [
                                  Icon(activeScheme['icon'] as IconData, color: activeScheme['color'] as Color, size: 24),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          activeScheme['title'] as String,
                                          style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 14.5),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          activeScheme['subtitle'] as String,
                                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isOverrideSupported && isCurrentOverridden)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.shade50,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Colors.amber.shade300,
                                        ),
                                      ),
                                      child: Text(
                                        '● MANUAL OVERRIDE ACTIVE',
                                        style: TextStyle(
                                          color: Colors.amber.shade900,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Action Toolbar for Active Scheme
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'REGIONAL & CASTE BREAKDOWN',
                                  style: TextStyle(color: Color(0xFF475569), fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.8),
                                ),
                                Row(
                                  children: [
                                    if (activeSchemeKey == 'fund_provided') ...[
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF047857),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                        ),
                                        icon: const Icon(Icons.auto_awesome, size: 14),
                                        label: const Text('Auto-Calculate from Scheme Items', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                        onPressed: () {
                                          final schemeKeys = [
                                            'uniforms',
                                            'stitching_charges',
                                            'shoes',
                                            'bags',
                                            'samacheer_kalvi',
                                            'ncert_textbooks',
                                            'exercise_notebook',
                                            'cursive_notebook',
                                          ];
                                          for (var comm in ['OEBC', 'SC']) {
                                            for (var reg in ['PDY', 'KKL', 'MAHE', 'YANAM']) {
                                              double sum = 0.0;
                                              for (var sk in schemeKeys) {
                                                final t = allCtrls[sk]?[comm]?[reg]?.text ?? '0';
                                                sum += double.tryParse(t.replaceAll(',', '').trim()) ?? 0.0;
                                              }
                                              allCtrls['fund_provided']![comm]![reg]!.text = sum.toStringAsFixed(2);
                                            }
                                          }
                                          setDialogState(() {
                                            overrideStates['fund_provided'] = true;
                                          });
                                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                                            const SnackBar(
                                              content: Text('Fund Provided in Budget auto-calculated from all 8 scheme allocations!'),
                                              backgroundColor: AppTheme.successGreen,
                                              duration: Duration(seconds: 2),
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    if (isOverrideSupported) ...[
                                      // Clear / Delete Stored Values
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.red.shade700,
                                          side: BorderSide(color: Colors.red.shade300),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                        ),
                                        icon: const Icon(Icons.delete_outline, size: 14),
                                        label: const Text('Clear / Delete Values', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                        onPressed: () {
                                          for (var reg in ['PDY', 'KKL', 'MAHE', 'YANAM']) {
                                            allCtrls[activeSchemeKey]!['OEBC']![reg]!.text = '';
                                            allCtrls[activeSchemeKey]!['SC']![reg]!.text = '';
                                          }
                                          setDialogState(() {
                                            overrideStates[activeSchemeKey] = true;
                                          });
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Formatted 8-cell Matrix Table with Live Sub-Totals (Light UI Theme)
                            _buildActiveSchemeMatrixTable(
                              allCtrls[activeSchemeKey]!,
                              onChanged: () {
                                setDialogState(() {
                                  if (isOverrideSupported) overrideStates[activeSchemeKey] = true;
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actionsPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryNavy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.save, size: 18),
                  label: const Text('Save All Allocations & Overrides', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () async {
                    final List<ProcurementBudgetAllocation> allocations = [];
                    final nowStr = DateTime.now().toIso8601String();

                    double? parseOverride(String schemeKey, String comm, String reg) {
                      if (overrideStates[schemeKey] != true) return null;
                      final val = double.tryParse(allCtrls[schemeKey]![comm]![reg]!.text.replaceAll(',', '').trim());
                      if (val == null || val <= 0.0) return null;
                      return val;
                    }

                    for (var comm in ['OEBC', 'SC']) {
                      for (var reg in ['PDY', 'KKL', 'MAHE', 'YANAM']) {
                        final fundProvidedVal = parseOverride('fund_provided', comm, reg);
                        final cursive = parseOverride('cursive_notebook', comm, reg);
                        final ncert = parseOverride('ncert_textbooks', comm, reg);
                        final samacheer = parseOverride('samacheer_kalvi', comm, reg);
                        final shoe = parseOverride('shoes', comm, reg);
                        final bag = parseOverride('bags', comm, reg);
                        final uniform = parseOverride('uniforms', comm, reg);
                        final stitch = parseOverride('stitching_charges', comm, reg);
                        final notebook = parseOverride('exercise_notebook', comm, reg);

                        allocations.add(ProcurementBudgetAllocation(
                          academicYearId: _selectedAyId!,
                          community: comm,
                          region: reg,
                          fundProvided: fundProvidedVal ?? 0.0,
                          cursiveNotebookOverride: cursive,
                          ncertBooksOverride: ncert,
                          samacheerBooksOverride: samacheer,
                          shoeOverride: shoe,
                          bagOverride: bag,
                          uniformClothOverride: uniform,
                          stitchingOverride: stitch,
                          notebookOverride: notebook,
                          updatedAt: nowStr,
                        ));
                      }
                    }

                    await _repo.saveAllAllocations(allocations);
                    if (!dialogContext.mounted) return;
                    Navigator.of(dialogContext).pop();
                    if (mounted) {
                      _loadData(_selectedAyId);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('All budget allocations & scheme entries saved successfully!'),
                          backgroundColor: AppTheme.successGreen,
                        ),
                      );
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildActiveSchemeMatrixTable(
    Map<String, Map<String, TextEditingController>> ctrls, {
    required VoidCallback onChanged,
  }) {
    double getRowTotal(String comm) {
      double sum = 0.0;
      for (var reg in ['PDY', 'KKL', 'MAHE', 'YANAM']) {
        final val = double.tryParse(ctrls[comm]![reg]!.text.replaceAll(',', '').trim()) ?? 0.0;
        sum += val;
      }
      return sum;
    }

    final oebcTotal = getRowTotal('OEBC');
    final scTotal = getRowTotal('SC');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Table(
        border: TableBorder.all(color: const Color(0xFFE2E8F0), width: 1),
        columnWidths: const {
          0: FlexColumnWidth(1.2),
          1: FlexColumnWidth(1.0),
          2: FlexColumnWidth(1.0),
          3: FlexColumnWidth(1.0),
          4: FlexColumnWidth(1.0),
          5: FlexColumnWidth(1.2),
        },
        children: [
          TableRow(
            decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
            children: [
              const Padding(padding: EdgeInsets.all(10), child: Text('Community', style: TextStyle(color: Color(0xFF334155), fontWeight: FontWeight.bold, fontSize: 12))),
              const Padding(padding: EdgeInsets.all(10), child: Text('PDY (₹)', style: TextStyle(color: Color(0xFF334155), fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center)),
              const Padding(padding: EdgeInsets.all(10), child: Text('KKL (₹)', style: TextStyle(color: Color(0xFF334155), fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center)),
              const Padding(padding: EdgeInsets.all(10), child: Text('MAHE (₹)', style: TextStyle(color: Color(0xFF334155), fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center)),
              const Padding(padding: EdgeInsets.all(10), child: Text('YANAM (₹)', style: TextStyle(color: Color(0xFF334155), fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const Text('TOTAL (₹)', style: TextStyle(color: Color(0xFF334155), fontWeight: FontWeight.bold, fontSize: 12)),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('AUTO', style: TextStyle(color: Color(0xFF475569), fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ...['OEBC', 'SC'].map((comm) {
            final isSc = comm == 'SC';
            final total = isSc ? scTotal : oebcTotal;

            return TableRow(
              decoration: BoxDecoration(
                color: isSc ? const Color(0xFFFAF5FF) : const Color(0xFFF8FAFC),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSc ? Colors.purple.shade700 : Colors.blue.shade700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        comm,
                        style: TextStyle(
                          color: isSc ? Colors.purple.shade700 : Colors.blue.shade700,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                ...['PDY', 'KKL', 'MAHE', 'YANAM'].map((reg) {
                  return Padding(
                    padding: const EdgeInsets.all(6),
                    child: TextField(
                      controller: ctrls[comm]![reg],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.w600),
                      onChanged: (_) => onChanged(),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        hintText: '0.00',
                        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.normal),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppTheme.primaryNavy, width: 1.5)),
                      ),
                    ),
                  );
                }),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    decoration: BoxDecoration(
                      color: isSc ? Colors.purple.shade50 : Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: isSc ? Colors.purple.shade200 : Colors.blue.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          _formatAmt(total),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: isSc ? Colors.purple.shade800 : Colors.blue.shade800,
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
          // Grand Total Row (Light Emerald Theme)
          TableRow(
            decoration: const BoxDecoration(color: Color(0xFFECFDF5)),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    const Text('COMBINED', style: TextStyle(color: Color(0xFF065F46), fontWeight: FontWeight.bold, fontSize: 11)),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.green.shade200,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('AUTO', style: TextStyle(color: Colors.green.shade900, fontSize: 8.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  _formatAmt(
                    (double.tryParse(ctrls['OEBC']!['PDY']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                    (double.tryParse(ctrls['SC']!['PDY']!.text.replaceAll(',', '').trim()) ?? 0.0),
                  ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Color(0xFF065F46), fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  _formatAmt(
                    (double.tryParse(ctrls['OEBC']!['KKL']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                    (double.tryParse(ctrls['SC']!['KKL']!.text.replaceAll(',', '').trim()) ?? 0.0),
                  ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Color(0xFF065F46), fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  _formatAmt(
                    (double.tryParse(ctrls['OEBC']!['MAHE']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                    (double.tryParse(ctrls['SC']!['MAHE']!.text.replaceAll(',', '').trim()) ?? 0.0),
                  ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Color(0xFF065F46), fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  _formatAmt(
                    (double.tryParse(ctrls['OEBC']!['YANAM']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                    (double.tryParse(ctrls['SC']!['YANAM']!.text.replaceAll(',', '').trim()) ?? 0.0),
                  ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Color(0xFF065F46), fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1FAE5),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Text(
                    _formatAmt(
                      (double.tryParse(ctrls['OEBC']!['PDY']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                      (double.tryParse(ctrls['SC']!['PDY']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                      (double.tryParse(ctrls['OEBC']!['KKL']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                      (double.tryParse(ctrls['SC']!['KKL']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                      (double.tryParse(ctrls['OEBC']!['MAHE']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                      (double.tryParse(ctrls['SC']!['MAHE']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                      (double.tryParse(ctrls['OEBC']!['YANAM']!.text.replaceAll(',', '').trim()) ?? 0.0) +
                      (double.tryParse(ctrls['SC']!['YANAM']!.text.replaceAll(',', '').trim()) ?? 0.0),
                    ),
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Color(0xFF065F46), fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _startResetAmountDoubleVerification() async {
    if (_selectedAyId == null) return;

    // Step 1 of 2: First Verification
    final step1 = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.restart_alt_rounded, color: Colors.amber.shade800, size: 24),
            const SizedBox(width: 10),
            const Text(
              'Reset Allocated Budgets? (Step 1/2)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to restart and reset all entered budget allocations for Session $_selectedAyName to zero?\n\nThis will clear all manual scheme appropriations across all regions.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade800,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Proceed to Step 2 ➔'),
          ),
        ],
      ),
    );

    if (step1 != true || !mounted) return;

    // Step 2 of 2: Double Verification / Final Confirmation
    final step2 = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.errorRed, size: 24),
            SizedBox(width: 10),
            Text(
              'Double Verification: Confirm Reset (Step 2/2)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.errorRed),
            ),
          ],
        ),
        content: Text(
          'FINAL CONFIRMATION:\n\nAll allocated budget amounts for Session $_selectedAyName will be reset to zero immediately.\n\nDo you want to permanently clear these amounts now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel (Keep Amounts)'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorRed,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'CONFIRM & RESET AMOUNTS',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (step2 != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    await _service.resetAllOverrides(_selectedAyId!);
    if (!mounted) return;
    _loadData(_selectedAyId);
    messenger.showSnackBar(
      SnackBar(
        content: Text('All allocated budget amounts for Session $_selectedAyName have been reset to zero.'),
        backgroundColor: AppTheme.successGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppTheme.bgSlate,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final res = _matrixResult;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Header
            DashboardHeader(
              title: 'Budget Allocation & Procurement Ledger',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • PUDUCHERRY',
              contextText: 'Session: $_selectedAyName • Unified Sanctioned Ceilings, Multi-Region Ledger & Scheme Appropriations',
              statusBadgeText: 'LIVE RECONCILED',
              statusBadgeColor: AppTheme.successGreen,
              leadingIcon: const Icon(Icons.account_balance_wallet_outlined, color: Colors.white, size: 24),
              actions: [
                // Academic Year Selector
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.white30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_outlined, color: Colors.white70, size: 14),
                      const SizedBox(width: 6),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          dropdownColor: AppTheme.primaryDarkNavy,
                          value: _selectedAyId,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                          items: _academicYears.map((y) {
                            return DropdownMenuItem<int>(
                              value: y.id,
                              child: Text('Session ${y.name}'),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) _loadData(val);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),

                // Refresh Button
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  tooltip: 'Recalculate & Sync',
                  onPressed: () => _loadData(_selectedAyId),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Dedicated Action Command Toolbar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderLight),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  // Excel File Actions
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7), // Sky blue
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          elevation: 1,
                        ),
                        icon: const Icon(Icons.file_upload_outlined, size: 16),
                        label: const Text('Import Excel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: _importFromExcel,
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF107C41), // Excel green
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          elevation: 1,
                        ),
                        icon: const Icon(Icons.file_download_outlined, size: 16),
                        label: const Text('Export Excel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: _exportToExcel,
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF334155),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        icon: const Icon(Icons.description_outlined, size: 16, color: Color(0xFF0284C7)),
                        label: const Text('Excel Feed Template (Input Only)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        onPressed: _downloadTemplateExcel,
                      ),
                    ],
                  ),

                  // Management & Viewing Tools
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryNavy,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          elevation: 1,
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 16, color: AppTheme.accentCyan),
                        label: const Text('Edit Budget & Scheme Allocations', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () => _openEditBudgetsDialog(),
                      ),
                      const SizedBox(width: 8),

                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade800,
                          backgroundColor: Colors.white,
                          side: BorderSide(color: Colors.red.shade200),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        icon: Icon(Icons.restart_alt_rounded, size: 15, color: Colors.red.shade700),
                        label: const Text('Reset Amount', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        onPressed: _startResetAmountDoubleVerification,
                      ),
                  const SizedBox(width: 8),

                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _showCharts ? const Color(0xFF0284C7) : const Color(0xFF475569),
                      backgroundColor: _showCharts ? const Color(0xFFF0F9FF) : Colors.white,
                      side: BorderSide(color: _showCharts ? const Color(0xFF38BDF8) : const Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: Icon(_showCharts ? Icons.pie_chart : Icons.pie_chart_outline, size: 16),
                    label: Text(_showCharts ? 'Hide Charts' : 'Financial Charts', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    onPressed: () => setState(() => _showCharts = !_showCharts),
                  ),

                  PrintShareStatisticsButton(
                    onGetPayload: _buildPrintPayload,
                  ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Scheme-Wise Filter Bar
            _buildSchemeFilterBar(),
            const SizedBox(height: 18),

            // Financial Summary KPI Cards
            if (res != null) ...[
              () {
                final kpis = _calculateFilteredKpis(res);
                final isFiltered = _selectedSchemeFilter != 'all';
                final activeOpt = _schemeFilterOptions.firstWhere((o) => o['key'] == _selectedSchemeFilter);

                return Row(
                  children: [
                    Expanded(
                      child: _buildKpiCard(
                        title: isFiltered ? '${activeOpt['shortLabel']} Budget' : 'Total Sanctioned Fund',
                        value: _formatKpi(kpis['totalFund']!),
                        subtitle: isFiltered ? 'Sanctioned Scheme Allocation' : 'Initial Budget Ceiling',
                        icon: Icons.account_balance,
                        color: Colors.blueAccent,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildKpiCard(
                        title: isFiltered ? '${activeOpt['shortLabel']} Need' : 'Booked Expenditure',
                        value: _formatKpi(kpis['totalExp']!),
                        subtitle: isFiltered ? 'Live Dynamic Requirement' : 'Incurred Across All Schemes',
                        icon: Icons.shopping_cart_checkout,
                        color: Colors.orangeAccent,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildKpiCard(
                        title: 'Net Unutilized Balance',
                        value: _formatKpi(kpis['netBalance']!),
                        subtitle: kpis['netBalance']! >= 0 ? 'Surplus Available' : 'Budget Deficit Exceeded',
                        icon: kpis['netBalance']! >= 0 ? Icons.savings_outlined : Icons.warning_amber_rounded,
                        color: kpis['netBalance']! >= 0 ? AppTheme.successGreen : Colors.redAccent,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildKpiCard(
                        title: 'Budget Burn Rate',
                        value: '${kpis['burnRate']!.toStringAsFixed(1)}%',
                        subtitle: 'Absorption Ratio',
                        icon: Icons.pie_chart_outline,
                        color: AppTheme.accentCyan,
                      ),
                    ),
                  ],
                );
              }(),
              const SizedBox(height: 24),

              // Visual Analytics & Financial Charts
              if (_showCharts) _buildAnalyticsSection(res),
            ],

            // Main Matrix Table
            if (res != null) _buildMatrixTable(res),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalyticsSection(ProcurementBudgetMatrixResult res) {
    final schemes = [
      {'name': 'Uniform Cloth', 'key': 'uniforms', 'color': const Color(0xFF0D9488)},
      {'name': 'Stitching Charges', 'key': 'stitching_charges', 'color': const Color(0xFF7C3AED)},
      {'name': 'Shoes Scheme', 'key': 'shoes', 'color': const Color(0xFFD97706)},
      {'name': 'School Bags', 'key': 'bags', 'color': const Color(0xFF0284C7)},
      {'name': 'Samacheer Kalvi', 'key': 'samacheer_kalvi', 'color': const Color(0xFF4F46E5)},
      {'name': 'NCERT Textbooks', 'key': 'ncert_textbooks', 'color': const Color(0xFF2563EB)},
      {'name': 'Exercise Notebooks', 'key': 'exercise_notebook', 'color': const Color(0xFF0891B2)},
      {'name': 'Cursive Writing', 'key': 'cursive_notebook', 'color': const Color(0xFF1E3A8A)},
    ];

    final totalExp = res.totalExpenditureSoFar > 0 ? res.totalExpenditureSoFar : 1.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.analytics_outlined, color: AppTheme.primaryNavy, size: 20),
              const SizedBox(width: 10),
              const Text(
                'Financial Allocation & Expenditure Analytics Breakdown',
                style: TextStyle(color: AppTheme.textMain, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                'Total Spend: ${_formatAmt(res.totalExpenditureSoFar)}',
                style: const TextStyle(color: AppTheme.primaryNavy, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Scheme Breakdown Card
              Expanded(
                flex: 5,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.bgSlate,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Scheme-wise Expenditure Share',
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 12),
                      ...schemes.map((s) {
                        final row = res.rows.where((r) => r.key == s['key']).firstOrNull;
                        final amt = row?.grandTotal ?? 0.0;
                        final pct = (amt / totalExp * 100.0).clamp(0.0, 100.0);
                        final col = s['color'] as Color;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(s['name'] as String, style: const TextStyle(color: AppTheme.textMain, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                  Text(
                                    '${_formatAmt(amt)} (${pct.toStringAsFixed(1)}%)',
                                    style: TextStyle(color: col, fontWeight: FontWeight.bold, fontSize: 11.5),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: res.totalExpenditureSoFar > 0 ? pct / 100.0 : 0.0,
                                  backgroundColor: const Color(0xFFE2E8F0),
                                  valueColor: AlwaysStoppedAnimation<Color>(col),
                                  minHeight: 6,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // Regional & Community Breakdown Card
              Expanded(
                flex: 4,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.bgSlate,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Regional Spend Distribution',
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 12),
                      ...['PDY', 'KKL', 'MAHE', 'YANAM'].map((reg) {
                        final amt = res.totalExpendituresByRegion[reg] ?? 0.0;
                        final pct = (amt / totalExp * 100.0).clamp(0.0, 100.0);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    reg == 'PDY'
                                        ? 'Puducherry'
                                        : (reg == 'KKL' ? 'Karaikal' : (reg == 'MAHE' ? 'Mahe' : 'Yanam')),
                                    style: const TextStyle(color: AppTheme.textMain, fontSize: 11.5, fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    '${_formatAmt(amt)} (${pct.toStringAsFixed(1)}%)',
                                    style: const TextStyle(color: AppTheme.textMuted, fontWeight: FontWeight.bold, fontSize: 11.5),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: res.totalExpenditureSoFar > 0 ? pct / 100.0 : 0.0,
                                  backgroundColor: const Color(0xFFE2E8F0),
                                  valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primaryNavy),
                                  minHeight: 6,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const Divider(color: AppTheme.borderLight, height: 16),
                      const Text(
                        'Community Breakdown (OEBC vs SC)',
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFBFDBFE)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('OEBC Spend', style: TextStyle(color: Color(0xFF1E40AF), fontSize: 11, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatAmt(res.oebcExpenditures.values.fold(0.0, (a, b) => a + b)),
                                    style: const TextStyle(color: AppTheme.textMain, fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAF5FF),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFE9D5FF)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('SC Spend', style: TextStyle(color: Color(0xFF7E22CE), fontSize: 11, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatAmt(res.scExpenditures.values.fold(0.0, (a, b) => a + b)),
                                    style: const TextStyle(color: AppTheme.textMain, fontSize: 13, fontWeight: FontWeight.bold),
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
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(color: AppTheme.textMain, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatrixTable(ProcurementBudgetMatrixResult res) {
    const double colItemWidth = 330.0;
    const double colRegionWidth = 140.0;
    const double colSubTotalWidth = 155.0;
    const double colGrandTotalWidth = 170.0;
    const double oebcBlockWidth = (colRegionWidth * 4) + colSubTotalWidth; // 140*4 + 155 = 715.0
    const double scBlockWidth = (colRegionWidth * 4) + colSubTotalWidth;   // 140*4 + 155 = 715.0

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Table Title Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              color: AppTheme.primaryNavy,
              borderRadius: BorderRadius.only(topLeft: Radius.circular(12), topRight: Radius.circular(12)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.table_view_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      _selectedSchemeFilter == 'all'
                          ? 'PROCUREMENT BUDGET BOOKED DETAILS $_selectedAyName'
                          : 'PROCUREMENT BUDGET BOOKED DETAILS $_selectedAyName • ${_schemeFilterOptions.firstWhere((o) => o['key'] == _selectedSchemeFilter)['label'].toString().toUpperCase()}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                Text(
                  'Values in Indian Rupees (₹) • 100% Dynamic Financial Matrix',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),

          // Horizontal scrollable table container
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Super Header: OEBC vs SC vs TOTAL
                Row(
                  children: [
                    _buildSuperHeaderBlock(
                      'HEAD OF ACCOUNT / SCHEMES',
                      width: colItemWidth,
                      bgColor: const Color(0xFFF1F5F9),
                      textColor: const Color(0xFF334155),
                      isLeft: true,
                      hasRightBorder: true,
                    ),
                    _buildSuperHeaderBlock(
                      'OEBC / GENERAL CATEGORY',
                      width: oebcBlockWidth,
                      bgColor: const Color(0xFFDBEAFE),
                      textColor: const Color(0xFF1E40AF),
                      hasRightBorder: true,
                    ),
                    _buildSuperHeaderBlock(
                      'SC CATEGORY',
                      width: scBlockWidth,
                      bgColor: const Color(0xFFF3E8FF),
                      textColor: const Color(0xFF6B21A8),
                      hasRightBorder: true,
                    ),
                    _buildSuperHeaderBlock(
                      'COMBINED TOTAL',
                      width: colGrandTotalWidth,
                      bgColor: const Color(0xFFDCFCE7),
                      textColor: const Color(0xFF15803D),
                    ),
                  ],
                ),

                // Table for Sub Headers and Data Rows
                Table(
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  columnWidths: const {
                    0: FixedColumnWidth(colItemWidth),        // ITEM (330)
                    1: FixedColumnWidth(colRegionWidth),      // OEBC PDY (140)
                    2: FixedColumnWidth(colRegionWidth),      // OEBC KKL (140)
                    3: FixedColumnWidth(colRegionWidth),      // OEBC MAHE (140)
                    4: FixedColumnWidth(colRegionWidth),      // OEBC YANAM (140)
                    5: FixedColumnWidth(colSubTotalWidth),    // OEBC TOTAL (155)
                    6: FixedColumnWidth(colRegionWidth),      // SC PDY (140)
                    7: FixedColumnWidth(colRegionWidth),      // SC KKL (140)
                    8: FixedColumnWidth(colRegionWidth),      // SC MAHE (140)
                    9: FixedColumnWidth(colRegionWidth),      // SC YANAM (140)
                    10: FixedColumnWidth(colSubTotalWidth),   // SC TOTAL (155)
                    11: FixedColumnWidth(colGrandTotalWidth), // GRAND TOTAL (170)
                  },
                  children: [
                    // Sub Header: ITEM | PDY | KKL | MAHE | YANAM | TOTAL | PDY | KKL | MAHE | YANAM | TOTAL | TOTAL
                    TableRow(
                      decoration: const BoxDecoration(
                        color: Color(0xFFF8FAFC),
                        border: Border(bottom: BorderSide(color: AppTheme.borderLight, width: 1.5)),
                      ),
                      children: [
                        _buildSubHeader('ITEM', isLeft: true, hasRightBorder: true),
                        _buildSubHeader('PDY'),
                        _buildSubHeader('KKL'),
                        _buildSubHeader('MAHE'),
                        _buildSubHeader('YANAM'),
                        _buildSubHeader('TOTAL', isEmphasized: true, color: const Color(0xFF1E40AF), hasRightBorder: true),
                        _buildSubHeader('PDY'),
                        _buildSubHeader('KKL'),
                        _buildSubHeader('MAHE'),
                        _buildSubHeader('YANAM'),
                        _buildSubHeader('TOTAL', isEmphasized: true, color: const Color(0xFF6B21A8), hasRightBorder: true),
                        _buildSubHeader('TOTAL', isEmphasized: true, color: const Color(0xFF15803D)),
                      ],
                    ),

                    // Data Rows (filtered dynamically by selected scheme)
                    ...res.rows.where(_isRowVisible).map((row) => _buildDataTableRow(row)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuperHeaderBlock(
    String title, {
    required double width,
    required Color bgColor,
    required Color textColor,
    bool isLeft = false,
    bool hasRightBorder = false,
  }) {
    return Container(
      width: width,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          right: BorderSide(
            color: hasRightBorder ? const Color(0xFF94A3B8) : AppTheme.borderLight,
            width: hasRightBorder ? 1.5 : 1,
          ),
          bottom: const BorderSide(color: AppTheme.borderLight, width: 1),
        ),
      ),
      alignment: isLeft ? Alignment.centerLeft : Alignment.center,
      child: Text(
        title,
        textAlign: isLeft ? TextAlign.left : TextAlign.center,
        style: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w800,
          fontSize: 11.5,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildSubHeader(
    String text, {
    bool isLeft = false,
    bool isEmphasized = false,
    Color? color,
    bool hasRightBorder = false,
  }) {
    return TableCell(
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isEmphasized ? (color?.withValues(alpha: 0.08) ?? const Color(0xFFF1F5F9)) : Colors.transparent,
          border: hasRightBorder
              ? const Border(right: BorderSide(color: Color(0xFFCBD5E1), width: 1.5))
              : null,
        ),
        alignment: isLeft ? Alignment.centerLeft : Alignment.centerRight,
        child: Text(
          text,
          textAlign: isLeft ? TextAlign.left : TextAlign.right,
          style: TextStyle(
            color: color ?? AppTheme.textMuted,
            fontWeight: FontWeight.bold,
            fontSize: 11,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  TableRow _buildDataTableRow(ProcurementMatrixRow row) {
    final isBalance = row.isBalanceRow;
    final isSummary = row.isSummaryRow;
    final isHeader = row.isHeaderOrFundRow;

    Color rowBgColor;
    if (isHeader) {
      rowBgColor = const Color(0xFFECFDF5); // Soft emerald for fund ceiling
    } else if (isSummary) {
      rowBgColor = const Color(0xFFF1F5F9); // Slate for summary totals
    } else if (isBalance) {
      rowBgColor = const Color(0xFFFFFBEB); // Warm amber for balance
    } else {
      rowBgColor = AppTheme.cardWhite;
    }

    return TableRow(
      decoration: BoxDecoration(
        color: rowBgColor,
        border: Border(
          bottom: BorderSide(
            color: isSummary || isHeader ? const Color(0xFFCBD5E1) : (isBalance ? const Color(0xFFFDE68A) : AppTheme.borderLight),
            width: isSummary || isHeader ? 1.5 : 0.8,
          ),
        ),
      ),
      children: [
        // Label with Icon & badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(right: BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
          ),
          child: Row(
            children: [
              if (isBalance)
                Icon(Icons.subdirectory_arrow_right, size: 14, color: Colors.amber.shade800)
              else if (isSummary)
                const Icon(Icons.functions, size: 16, color: AppTheme.primaryNavy)
              else if (isHeader)
                const Icon(Icons.account_balance_wallet, size: 16, color: Color(0xFF059669))
              else
                Icon(_getItemIcon(row.key), size: 14, color: AppTheme.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        row.label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          color: isSummary
                              ? AppTheme.textMain
                              : (isHeader
                                  ? const Color(0xFF065F46)
                                  : (isBalance ? const Color(0xFF92400E) : AppTheme.textMain)),
                          fontWeight: isSummary || isHeader || isBalance ? FontWeight.w800 : FontWeight.w600,
                          fontSize: isSummary || isHeader ? 12 : 11.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!isBalance && !isSummary) ...[
                      const SizedBox(width: 6),
                      if (row.isManualOverride)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFFCD34D), width: 0.8),
                          ),
                          child: const Text(
                            'MANUAL',
                            style: TextStyle(color: Color(0xFF92400E), fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => _openEditBudgetsDialog(initialSchemeKey: row.key),
                        borderRadius: BorderRadius.circular(4),
                        child: const Padding(
                          padding: EdgeInsets.all(2.0),
                          child: Icon(Icons.edit_note, size: 16, color: Color(0xFF2563EB)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        // OEBC values
        _buildNumericCell(row.getOebc('PDY'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.getOebc('KKL'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.getOebc('MAHE'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.getOebc('YANAM'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.oebcTotal, isBalance: isBalance, isSummary: isSummary, isTotal: true, accentColor: const Color(0xFF1E40AF), hasRightBorder: true),

        // SC values
        _buildNumericCell(row.getSc('PDY'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.getSc('KKL'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.getSc('MAHE'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.getSc('YANAM'), isBalance: isBalance, isSummary: isSummary),
        _buildNumericCell(row.scTotal, isBalance: isBalance, isSummary: isSummary, isTotal: true, accentColor: const Color(0xFF6B21A8), hasRightBorder: true),

        // Combined Grand Total
        _buildNumericCell(
          row.grandTotal,
          isBalance: isBalance,
          isSummary: isSummary,
          isTotal: true,
          accentColor: isSummary && row.grandTotal < 0 ? AppTheme.errorRed : const Color(0xFF15803D),
        ),
      ],
    );
  }

  Widget _buildNumericCell(
    double val, {
    bool isBalance = false,
    bool isSummary = false,
    bool isTotal = false,
    Color? accentColor,
    bool hasRightBorder = false,
  }) {
    Color textColor;
    if (val < 0) {
      textColor = AppTheme.errorRed;
    } else if (accentColor != null) {
      textColor = accentColor;
    } else if (isBalance) {
      textColor = const Color(0xFF92400E);
    } else if (isSummary) {
      textColor = AppTheme.textMain;
    } else if (val == 0.0) {
      textColor = const Color(0xFF94A3B8);
    } else {
      textColor = AppTheme.textMain;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        border: hasRightBorder
            ? const Border(right: BorderSide(color: Color(0xFFCBD5E1), width: 1.5))
            : null,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          _formatAmt(val),
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: textColor,
            fontWeight: isTotal || isSummary || isBalance ? FontWeight.bold : FontWeight.w600,
            fontSize: 12,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  IconData _getItemIcon(String key) {
    if (key.contains('uniform')) return Icons.checkroom;
    if (key.contains('stitching')) return Icons.content_cut;
    if (key.contains('shoe')) return Icons.roller_skating;
    if (key.contains('bag')) return Icons.backpack_outlined;
    if (key.contains('cursive')) return Icons.draw_outlined;
    if (key.contains('samacheer')) return Icons.auto_stories;
    if (key.contains('ncert')) return Icons.menu_book;
    if (key.contains('notebook')) return Icons.note_alt_outlined;
    return Icons.category;
  }
}
