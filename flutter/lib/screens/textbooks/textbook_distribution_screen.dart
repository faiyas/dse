import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/textbook_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/stat_card.dart';

class TextbookDistributionScreen extends StatefulWidget {
  final String? fixedSyllabus; // 'NCERT' or 'Samacheer' or null
  final Widget? headerWidget;
  const TextbookDistributionScreen({
    super.key,
    this.fixedSyllabus,
    this.headerWidget,
  });

  @override
  State<TextbookDistributionScreen> createState() =>
      _TextbookDistributionScreenState();
}

class _TextbookDistributionScreenState
    extends State<TextbookDistributionScreen> {
  final TextbookRepository _repo = TextbookRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<TextbookDistributionModel> _distributions = [];
  List<SchoolItem> _schools = [];
  List<TextbookItemModel> _textbooks = [];
  int? _activeAyId;
  String _activeAyName = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  List<AcademicYear> _ayList = [];

  Future<void> _loadData([int? ayId]) async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    _ayList = ays;
    AcademicYear? ay;
    if (ayId != null) {
      ay = ays.where((y) => y.id == ayId).firstOrNull;
    }
    ay ??= await _ayRepo.getActiveAcademicYear() ?? ays.firstOrNull;
    final schools = await _schoolRepo.getSchools();
    final books = await _repo.getTextbooks(
      syllabusFilter: widget.fixedSyllabus,
      includeCrossSyllabusForNcert: widget.fixedSyllabus == 'NCERT',
      excludeCrossSyllabusForSamacheer: widget.fixedSyllabus == 'Samacheer',
    );

    if (ay != null) {
      _activeAyId = ay.id;
      _activeAyName = ay.name;
      final dists = await _repo.getTextbookDistributions(
        academicYearId: ay.id,
        syllabusFilter: widget.fixedSyllabus,
        includeCrossSyllabusForNcert: widget.fixedSyllabus == 'NCERT',
      );
      final schoolSeen = <int>{};
      final uniqueSchools = schools.where((s) => schoolSeen.add(s.id)).toList();
      final bookSeen = <int>{};
      final uniqueBooks = books.where((b) => bookSeen.add(b.id)).toList();

      setState(() {
        _distributions = dists;
        _schools = uniqueSchools;
        _textbooks = uniqueBooks;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  void _showAddDistributionDialog([TextbookDistributionModel? existing]) {
    int? selectedSchoolId =
        existing?.schoolId ?? (_schools.isNotEmpty ? _schools.first.id : null);
    List<int> selectedBookIds = existing != null
        ? [existing.textbookId]
        : _textbooks.map((b) => b.id).toList();

    int allocationMode = 0; // 0: Uniform, 1: Item-Specific, 2: Caste-Wise (SC/OEBC)

    final targetController = TextEditingController(
      text: existing != null ? existing.targetQuantity.toString() : '0',
    );
    final oldStockController = TextEditingController(
      text: existing != null ? existing.oldStock.toString() : '0',
    );
    final distController = TextEditingController(
      text: existing != null ? existing.distributedQuantity.toString() : '0',
    );

    final Map<int, TextEditingController> bookTargetControllers = {};
    final Map<int, TextEditingController> bookOldStockControllers = {};
    final Map<int, TextEditingController> bookDistControllers = {};

    final Map<int, TextEditingController> bookScTargetControllers = {};
    final Map<int, TextEditingController> bookScStockControllers = {};
    final Map<int, TextEditingController> bookScDistControllers = {};

    final Map<int, TextEditingController> bookOebcTargetControllers = {};
    final Map<int, TextEditingController> bookOebcStockControllers = {};
    final Map<int, TextEditingController> bookOebcDistControllers = {};

    for (var book in _textbooks) {
      final existingRecord = _distributions.where((d) => d.schoolId == selectedSchoolId && d.textbookId == book.id).firstOrNull;
      final existingTgt = existing?.textbookId == book.id ? existing!.targetQuantity : (existingRecord?.targetQuantity ?? 0);
      final existingOld = existing?.textbookId == book.id ? existing!.oldStock : (existingRecord?.oldStock ?? 0);
      final existingDist = existing?.textbookId == book.id ? existing!.distributedQuantity : (existingRecord?.distributedQuantity ?? 0);

      final existingSc = existing?.textbookId == book.id ? existing!.scBeneficiaries : (existingRecord?.scBeneficiaries ?? (existingTgt * 0.3).round());
      final existingOebc = existing?.textbookId == book.id ? existing!.oebcBeneficiaries : (existingRecord?.oebcBeneficiaries ?? (existingTgt - existingSc));

      bookTargetControllers[book.id] = TextEditingController(text: existingTgt.toString());
      bookOldStockControllers[book.id] = TextEditingController(text: existingOld.toString());
      bookDistControllers[book.id] = TextEditingController(text: existingDist.toString());

      bookScTargetControllers[book.id] = TextEditingController(text: existingSc.toString());
      bookScStockControllers[book.id] = TextEditingController(text: '0');
      bookScDistControllers[book.id] = TextEditingController(text: (existingDist * 0.3).round().toString());

      bookOebcTargetControllers[book.id] = TextEditingController(text: existingOebc.toString());
      bookOebcStockControllers[book.id] = TextEditingController(text: '0');
      bookOebcDistControllers[book.id] = TextEditingController(text: (existingDist - (existingDist * 0.3).round()).toString());
    }

    List<StudentCountRow> schoolCensusRows = [];
    bool isCensusLoading = false;
    int totalBoysCount = 0;
    int totalGirlsCount = 0;
    int totalCensusDemand = 0;
    int totalScBoys = 0;
    int totalScGirls = 0;
    int totalOebcBoys = 0;
    int totalOebcGirls = 0;

    if (_schools.isEmpty || _textbooks.isEmpty || _activeAyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Schools, textbooks, and active session must be set.'),
        ),
      );
      return;
    }

    Future<void> fetchClassWiseCensus(int schoolId, void Function(void Function()) setDialogState) async {
      setDialogState(() => isCensusLoading = true);
      try {
        final rows = await _studentRepo.getStudentCountsForSchool(
          schoolId: schoolId,
          academicYearId: _activeAyId!,
        );
        final casteCats = await _studentRepo.getCasteCategories();
        int totalB = 0;
        int totalG = 0;
        int total = 0;
        int scB = 0;
        int scG = 0;
        int oebcB = 0;
        int oebcG = 0;

        for (var r in rows) {
          totalB += r.boysCount;
          totalG += r.girlsCount;
          total += r.totalStudents;

          for (var entry in r.casteCounts.entries) {
            final catId = entry.key;
            final cat = casteCats.where((c) => c.id == catId).firstOrNull;
            final isSc = cat != null && (cat.code.toUpperCase() == 'SC' || cat.name.toUpperCase().contains('SCHEDULED'));
            final b = entry.value['boys'] ?? 0;
            final g = entry.value['girls'] ?? 0;
            if (isSc) {
              scB += b;
              scG += g;
            } else {
              oebcB += b;
              oebcG += g;
            }
          }
        }

        setDialogState(() {
          schoolCensusRows = rows;
          totalBoysCount = totalB;
          totalGirlsCount = totalG;
          totalCensusDemand = total;
          totalScBoys = scB;
          totalScGirls = scG;
          totalOebcBoys = oebcB;
          totalOebcGirls = oebcG;
          isCensusLoading = false;

          if (existing == null) {
            targetController.text = total > 0 ? total.toString() : '100';
            final oldStock = int.tryParse(oldStockController.text) ?? 0;
            final netDispatch = (total - oldStock) > 0 ? (total - oldStock) : 0;
            distController.text = netDispatch > 0 ? netDispatch.toString() : targetController.text;

            for (var book in _textbooks) {
              final bookClasses = book.classList;
              final matchingRows = schoolCensusRows.where((r) => bookClasses.contains(r.className) || r.classLevelId == book.classLevelId).toList();
              final targetClassRows = matchingRows.isNotEmpty ? matchingRows : schoolCensusRows;

              int bTotal = 0;
              int bSc = 0;
              int bOebc = 0;

              for (var mr in targetClassRows) {
                bTotal += mr.totalStudents;
                for (var entry in mr.casteCounts.entries) {
                  final catId = entry.key;
                  final cat = casteCats.where((c) => c.id == catId).firstOrNull;
                  final isSc = cat != null && (cat.code.toUpperCase() == 'SC' || cat.name.toUpperCase().contains('SCHEDULED'));
                  final b = entry.value['boys'] ?? 0;
                  final g = entry.value['girls'] ?? 0;
                  if (isSc) {
                    bSc += b + g;
                  } else {
                    bOebc += b + g;
                  }
                }
              }

              final bookDemand = bTotal > 0 ? bTotal : total;
              final oldStk = int.tryParse(bookOldStockControllers[book.id]?.text ?? '') ?? 0;
              final net = (bookDemand - oldStk) > 0 ? (bookDemand - oldStk) : 0;
              bookTargetControllers[book.id]?.text = bookDemand.toString();
              bookDistControllers[book.id]?.text = net.toString();

              final scDemand = bSc > 0 ? bSc : (scB + scG);
              final oebcDemand = bOebc > 0 ? bOebc : (oebcB + oebcG);

              bookScTargetControllers[book.id]?.text = scDemand.toString();
              bookScDistControllers[book.id]?.text = scDemand.toString();
              bookOebcTargetControllers[book.id]?.text = oebcDemand.toString();
              bookOebcDistControllers[book.id]?.text = oebcDemand.toString();
            }
          }
        });
      } catch (_) {
        setDialogState(() => isCensusLoading = false);
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          if (selectedSchoolId != null && schoolCensusRows.isEmpty && !isCensusLoading && existing == null) {
            fetchClassWiseCensus(selectedSchoolId!, setDialogState);
          }

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.menu_book, color: AppTheme.primaryNavy),
                const SizedBox(width: 8),
                Text(
                  existing == null
                      ? 'Log Textbook Distribution Entry'
                      : 'Edit Distribution Entry',
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 650,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<int>(
                      value: selectedSchoolId,
                      decoration: const InputDecoration(
                        labelText: 'Select Receiving School Unit*',
                        prefixIcon: Icon(Icons.school, size: 20),
                      ),
                      items: _schools
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(
                                '${s.name} (${s.udiseCode})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: existing == null
                          ? (val) {
                              if (val != null) {
                                setDialogState(() => selectedSchoolId = val);
                                fetchClassWiseCensus(val, setDialogState);
                              }
                            }
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.bgSlate,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.people, size: 16, color: AppTheme.primaryNavy),
                              const SizedBox(width: 6),
                              const Text(
                                'School Enrolled Student Census:',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                              const Spacer(),
                              if (isCensusLoading)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.green.shade100,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: Colors.green.shade400),
                                  ),
                                  child: Text(
                                    'Total: $totalCensusDemand (SC: ${totalScBoys + totalScGirls}, OEBC: ${totalOebcBoys + totalOebcGirls})',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.successGreen,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.indigo.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.indigo.shade200),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(
                                child: Text('1. Uniform', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                              selected: allocationMode == 0,
                              onSelected: (_) => setDialogState(() => allocationMode = 0),
                            ),
                          ),
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(
                                child: Text('2. Specific', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                              selected: allocationMode == 1,
                              onSelected: (_) => setDialogState(() => allocationMode = 1),
                            ),
                          ),
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(
                                child: Text('3. Caste-Wise', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                              selected: allocationMode == 2,
                              onSelected: (_) => setDialogState(() => allocationMode = 2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _textbooks.map((book) {
                        final isSelected = selectedBookIds.contains(book.id);
                        final isCross = book.isCrossSyllabusEligible || (book.syllabus.contains('Samacheer') && widget.fixedSyllabus == 'NCERT');
                        return FilterChip(
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${book.name} (${book.code})',
                                style: TextStyle(fontSize: 11, color: isSelected ? Colors.white : Colors.black87),
                              ),
                              if (isCross) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade200,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    'SAMACHEER - LANGUAGE',
                                    style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          selected: isSelected,
                          selectedColor: AppTheme.primaryNavy,
                          checkmarkColor: Colors.white,
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) selectedBookIds.add(book.id); else selectedBookIds.remove(book.id);
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    if (allocationMode == 0) ...[
                      TextField(
                        controller: targetController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Target Demand (Students)'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: distController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Dispatched / Issued Quantity'),
                      ),
                    ] else if (allocationMode == 1) ...[
                      ..._textbooks.where((b) => selectedBookIds.contains(b.id)).map((book) {
                        final isCross = book.isCrossSyllabusEligible || (book.syllabus.contains('Samacheer') && widget.fixedSyllabus == 'NCERT');
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.indigo.shade100)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), color: AppTheme.primaryNavy, child: Text(book.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11))),
                                  if (isCross) ...[
                                    const SizedBox(width: 6),
                                    Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.amber.shade100, border: Border.all(color: Colors.amber.shade700)), child: const Text('SAMACHEER - LANGUAGE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold))),
                                  ],
                                  const Spacer(),
                                  Text('Warehouse Available: ${book.totalStock} units', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo)),
                                ],
                              ),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: bookTargetControllers[book.id], decoration: const InputDecoration(labelText: 'Target (Census)', isDense: true))),
                                  const SizedBox(width: 8),
                                  Expanded(child: TextField(controller: bookDistControllers[book.id], decoration: const InputDecoration(labelText: 'Dispatched Qty', isDense: true))),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                    ] else ...[
                      ..._textbooks.where((b) => selectedBookIds.contains(b.id)).map((book) {
                        final isCross = book.isCrossSyllabusEligible || (book.syllabus.contains('Samacheer') && widget.fixedSyllabus == 'NCERT');
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(border: Border.all(color: Colors.purple.shade200)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), color: Colors.purple.shade800, child: Text(book.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11))),
                                  if (isCross) ...[
                                    const SizedBox(width: 6),
                                    Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.amber.shade100, border: Border.all(color: Colors.amber.shade700)), child: const Text('SAMACHEER - LANGUAGE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold))),
                                  ],
                                  Text('(${book.code})', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  const Spacer(),
                                  Text('Warehouse Stock: ${book.totalStock}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.purple)),
                                ],
                              ),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: bookScTargetControllers[book.id], decoration: const InputDecoration(labelText: 'SC Target', isDense: true))),
                                  const SizedBox(width: 8),
                                  Expanded(child: TextField(controller: bookScDistControllers[book.id], decoration: const InputDecoration(labelText: 'SC Dispatched', isDense: true))),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(8),
                                color: Colors.teal.shade50,
                                child: Row(
                                  children: [
                                    Expanded(child: TextField(controller: bookOebcTargetControllers[book.id], decoration: const InputDecoration(labelText: 'OEBC Target', isDense: true))),
                                    const SizedBox(width: 8),
                                    Expanded(child: TextField(controller: bookOebcDistControllers[book.id], decoration: const InputDecoration(labelText: 'OEBC Dispatched', isDense: true))),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton.icon(
                icon: const Icon(Icons.check_circle_outline, size: 16),
                onPressed: () async {
                  if (selectedSchoolId == null || selectedBookIds.isEmpty) return;
                  if (allocationMode == 0) {
                    final target = int.tryParse(targetController.text.trim()) ?? 0;
                    final oldStock = int.tryParse(oldStockController.text.trim()) ?? 0;
                    final dist = int.tryParse(distController.text.trim()) ?? 0;
                    final sc = (target * 0.3).round();
                    final oebc = target - sc;
                    for (var bookId in selectedBookIds) {
                      final book = _textbooks.where((b) => b.id == bookId).firstOrNull;
                      final isCross = (book?.syllabus.contains('Samacheer') ?? false) && (widget.fixedSyllabus == 'NCERT' || (book?.isCrossSyllabusEligible ?? false));
                      await _repo.saveTextbookDistribution(academicYearId: _activeAyId!, schoolId: selectedSchoolId!, textbookId: bookId, scBeneficiaries: sc, oebcBeneficiaries: oebc, oldStock: oldStock, distributedQuantity: dist, crossSyllabus: isCross);
                    }
                  } else if (allocationMode == 1) {
                    for (var bookId in selectedBookIds) {
                      final book = _textbooks.where((b) => b.id == bookId).firstOrNull;
                      final tgt = int.tryParse(bookTargetControllers[bookId]?.text ?? '') ?? 0;
                      final ostk = int.tryParse(bookOldStockControllers[bookId]?.text ?? '') ?? 0;
                      final d = int.tryParse(bookDistControllers[bookId]?.text ?? '') ?? 0;
                      final sc = (tgt * 0.3).round();
                      final oebc = tgt - sc;
                      final isCross = (book?.syllabus.contains('Samacheer') ?? false) && (widget.fixedSyllabus == 'NCERT' || (book?.isCrossSyllabusEligible ?? false));
                      await _repo.saveTextbookDistribution(academicYearId: _activeAyId!, schoolId: selectedSchoolId!, textbookId: bookId, scBeneficiaries: sc, oebcBeneficiaries: oebc, oldStock: ostk, distributedQuantity: d, crossSyllabus: isCross);
                    }
                  } else {
                    for (var bookId in selectedBookIds) {
                      final book = _textbooks.where((b) => b.id == bookId).firstOrNull;
                      final scT = int.tryParse(bookScTargetControllers[bookId]?.text ?? '') ?? 0;
                      final scS = int.tryParse(bookScStockControllers[bookId]?.text ?? '') ?? 0;
                      final scD = int.tryParse(bookScDistControllers[bookId]?.text ?? '') ?? 0;
                      final oebcT = int.tryParse(bookOebcTargetControllers[bookId]?.text ?? '') ?? 0;
                      final oebcS = int.tryParse(bookOebcStockControllers[bookId]?.text ?? '') ?? 0;
                      final oebcD = int.tryParse(bookOebcDistControllers[bookId]?.text ?? '') ?? 0;
                      final totalStk = scS + oebcS;
                      final totalDist = scD + oebcD;
                      final isCross = (book?.syllabus.contains('Samacheer') ?? false) && (widget.fixedSyllabus == 'NCERT' || (book?.isCrossSyllabusEligible ?? false));
                      await _repo.saveTextbookDistribution(academicYearId: _activeAyId!, schoolId: selectedSchoolId!, textbookId: bookId, scBeneficiaries: scT, oebcBeneficiaries: oebcT, oldStock: totalStk, distributedQuantity: totalDist, crossSyllabus: isCross);
                    }
                  }
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                },
                label: Text(existing == null ? 'Save Entry' : 'Update Entry'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDeleteDialog(TextbookDistributionModel item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning, color: Colors.red),
            SizedBox(width: 10),
            Text('Confirm Delete'),
          ],
        ),
        content: Text(
          'Are you sure you want to delete distribution record for "${item.schoolName}" - "${item.textbookName}"?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () async { await _repo.deleteTextbookDistribution(item.id); if (mounted) Navigator.pop(ctx); _loadData(); }, child: const Text('Delete')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    int totalTarget = 0;
    int totalStock = 0;
    int totalDistributed = 0;
    int totalPending = 0;

    for (var d in _distributions) {
      totalTarget += d.targetQuantity;
      totalStock += d.oldStock;
      totalDistributed += d.distributedQuantity;
      totalPending += d.pendingQuantity;
    }

    final totalWarehouseStock = _textbooks.fold<int>(0, (sum, b) => sum + b.totalStock);
    final totalWarehouseAvailable = (totalWarehouseStock - totalDistributed) > 0 ? (totalWarehouseStock - totalDistributed) : 0;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.headerWidget != null) widget.headerWidget!,
            Row(
              children: [
                Expanded(child: StatCard(title: 'Total Enrolled Demand', value: '$totalTarget', icon: Icons.assignment, color: AppTheme.primaryNavy, subtitle: 'Aggregated student census requirement')),
                const SizedBox(width: 16),
                Expanded(child: StatCard(title: 'Warehouse Available Stock', value: '$totalWarehouseAvailable', icon: Icons.inventory_2, color: Colors.blue, subtitle: 'Central warehouse available balance')),
                const SizedBox(width: 16),
                Expanded(child: StatCard(title: 'Dispatched Distribution', value: '$totalDistributed', icon: Icons.local_shipping, color: AppTheme.successGreen, subtitle: 'Issued to schools & students')),
                const SizedBox(width: 16),
                Expanded(child: StatCard(title: 'Pending Fulfillment', value: '$totalPending', icon: Icons.pending_actions, color: totalPending > 0 ? Colors.red : Colors.grey, subtitle: 'Net outstanding fulfillment')),
              ],
            ),
            const SizedBox(height: 20),
            if (_ayList.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade300)),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today, size: 16, color: AppTheme.primaryNavy),
                    const SizedBox(width: 8),
                    const Text('Academic Session: ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: _activeAyId,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy, fontSize: 13),
                        items: _ayList.map((ay) => DropdownMenuItem<int>(value: ay.id, child: Text(ay.name + (ay.isActive ? ' (Active)' : '')))).toList(),
                        onChanged: (newAyId) { if (newAyId != null) _loadData(newAyId); },
                      ),
                    ),
                    const Spacer(),
                    Text('Showing distribution logs for $_activeAyName', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ExcelActionToolbar(
              title: widget.fixedSyllabus != null ? '${widget.fixedSyllabus} Distribution Excel Operations' : 'Textbook Distribution Excel Operations',
              onGenerateTemplate: () => _excelService.generateTextbookDistributionsTemplate(),
              onImportExcel: (path) => _excelService.importTextbookDistributionsFromExcel(path),
              onExportData: () => _excelService.exportTextbookDistributionsToExcel(),
              onRefresh: _loadData,
            ),
            Expanded(
              child: AppDataTable<TextbookDistributionModel>(
                isLoading: _isLoading,
                data: _distributions,
                headerAction: ElevatedButton.icon(onPressed: () => _showAddDistributionDialog(), icon: const Icon(Icons.add), label: const Text('Log Textbook Distribution')),
                columns: [
                  AppDataTableColumn<TextbookDistributionModel>(label: 'School Name', builder: (item) => Text(item.schoolName, style: const TextStyle(fontWeight: FontWeight.bold))),
                  AppDataTableColumn<TextbookDistributionModel>(
                    label: 'Textbook Title',
                    builder: (item) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Text(item.textbookName, style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                            if (item.crossSyllabus || (item.syllabus == 'Samacheer' && widget.fixedSyllabus == 'NCERT')) ...[
                              const SizedBox(width: 6),
                              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.amber.shade100, border: Border.all(color: Colors.amber.shade700)), child: const Text('SAMACHEER - LANGUAGE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold))),
                            ],
                          ],
                        ),
                        Text('Syllabus: ${item.syllabus} • Rate: ₹ ${item.rate.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  AppDataTableColumn<TextbookDistributionModel>(label: 'Target Demand', isNumeric: true, builder: (item) => Text('${item.targetQuantity} books')),
                  AppDataTableColumn<TextbookDistributionModel>(label: 'Net Demand', isNumeric: true, builder: (item) => Text('${item.netProcurementQuantity} books', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo))),
                  AppDataTableColumn<TextbookDistributionModel>(label: 'Pending Balance', isNumeric: true, builder: (item) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: item.pendingQuantity > 0 ? Colors.red.shade50 : Colors.green.shade50, borderRadius: BorderRadius.circular(4)), child: Text('${item.pendingQuantity} books', style: TextStyle(fontWeight: FontWeight.bold, color: item.pendingQuantity > 0 ? Colors.red.shade800 : Colors.green.shade800)))),
                  AppDataTableColumn<TextbookDistributionModel>(label: 'Actions', builder: (item) => Row(children: [IconButton(icon: const Icon(Icons.edit, color: Colors.indigo, size: 18), onPressed: () => _showAddDistributionDialog(item)), IconButton(icon: const Icon(Icons.delete, color: Colors.red, size: 18), onPressed: () => _showDeleteDialog(item))])),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
