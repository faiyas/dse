import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/app_theme.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/master_dropdown_repository.dart';
import '../../../repositories/student_repository.dart';
import '../../../repositories/textbook_repository.dart';
import '../../../services/excel_service.dart';
import '../../../widgets/app_data_table.dart';
import '../../../widgets/excel_action_toolbar.dart';
import '../../../widgets/samacheer_section_stepper_header.dart';

class _RegionCountEntry {
  String region;
  final TextEditingController class11Controller;
  final TextEditingController class11AccController;
  final TextEditingController class12Controller;
  final TextEditingController class12AccController;

  _RegionCountEntry({
    required this.region,
    String c11 = '',
    String c11Acc = '',
    String c12 = '',
    String c12Acc = '',
  }) : class11Controller = TextEditingController(text: c11),
       class11AccController = TextEditingController(text: c11Acc),
       class12Controller = TextEditingController(text: c12),
       class12AccController = TextEditingController(text: c12Acc);
}

class SamacheerCatalogScreen extends StatefulWidget {
  const SamacheerCatalogScreen({super.key});

  @override
  State<SamacheerCatalogScreen> createState() => _SamacheerCatalogScreenState();
}

class _SamacheerCatalogScreenState extends State<SamacheerCatalogScreen> {
  final TextbookRepository _repo = TextbookRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final MasterDropdownRepository _masterRepo = MasterDropdownRepository();
  final ExcelService _excelService = ExcelService();

  List<TextbookItemModel> _books = [];
  List<ClassLevelItem> _classLevels = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _classFilter = 'All Classes';
  String _subjectFilter = 'All Subjects';
  String _mediumFilter = 'All Mediums';

  List<String> _subjects = [];
  List<String> _mediums = [];

  List<TextbookItemModel> get _filteredBooks {
    return _books.where((b) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final match =
            b.name.toLowerCase().contains(q) ||
            b.code.toLowerCase().contains(q) ||
            b.subject.toLowerCase().contains(q);
        if (!match) return false;
      }
      if (_classFilter != 'All Classes') {
        final cTokens = (b.applicableClasses ?? b.className)
            .split(',')
            .map((c) => c.trim().toLowerCase())
            .toList();
        final match =
            cTokens.contains(_classFilter.toLowerCase()) ||
            b.className.toLowerCase() == _classFilter.toLowerCase();
        if (!match) return false;
      }
      if (_subjectFilter != 'All Subjects' && b.subject != _subjectFilter) {
        return false;
      }
      if (_mediumFilter != 'All Mediums' && b.medium != _mediumFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final data = await _repo.getTextbooks(syllabusFilter: 'Samacheer');
    final cls = await _studentRepo.getClassLevels();
    final dbSubjects = await _masterRepo.getOptionValues(
      'Subject',
      activeOnly: true,
    );
    final dbMediums = await _masterRepo.getOptionValues(
      'Medium',
      activeOnly: true,
    );

    setState(() {
      _books = data;
      _classLevels = cls;
      _subjects = dbSubjects.isNotEmpty
          ? dbSubjects.toSet().toList()
          : [
              'Tamil',
              'English',
              'Mathematics',
              'Science',
              'Social Science',
              'Physics',
              'Chemistry',
              'Biology',
              'Accountancy',
              'Economics',
              'Commerce',
              'History',
            ];
      _mediums = dbMediums.isNotEmpty
          ? dbMediums.toSet().toList()
          : ['Tamil', 'English', 'Malayalam', 'Telugu'];
      _isLoading = false;
    });
  }

  void _showBookDialog([TextbookItemModel? existing]) {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final codeController = TextEditingController(text: existing?.code ?? '');
    final rateController = TextEditingController(
      text: existing != null ? existing.rate.toString() : '',
    );
    final applicableClassesController = TextEditingController(
      text: existing?.applicableClasses ?? existing?.className ?? 'Class 1',
    );

    String subject =
        existing?.subject ?? (_subjects.isNotEmpty ? _subjects.first : 'Tamil');
    String medium =
        existing?.medium ?? (_mediums.isNotEmpty ? _mediums.first : 'Tamil');
    String bookType =
        existing?.bookType ??
        (subject.toLowerCase().contains('tamil') ||
                (existing?.name.toLowerCase().contains('tamil') ?? false)
            ? 'LANGUAGE'
            : 'GENERAL');
    bool crossSyllabusAllowed =
        existing?.crossSyllabusAllowed ??
        (bookType == 'LANGUAGE' || subject.toLowerCase().contains('tamil'));
    bool isVocational = existing?.isVocational ?? false;

    bool isElective =
        existing?.isElective ??
        (applicableClassesController.text.contains('11') ||
            applicableClassesController.text.contains('12'));

    const allAvailableRegions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    final List<_RegionCountEntry> regionEntries = [];
    final parsedMap = existing?.parsedElectiveRegionCounts ?? {};
    if (parsedMap.isNotEmpty) {
      parsedMap.forEach((r, counts) {
        final regName = allAvailableRegions.firstWhere(
          (reg) => reg.toLowerCase() == r.toLowerCase(),
          orElse: () => 'Puducherry',
        );
        final c11 = counts['class_11'] ?? 0;
        final c11Acc = counts['class_11_acc'] ?? 0;
        final c12 = counts['class_12'] ?? 0;
        final c12Acc = counts['class_12_acc'] ?? 0;
        regionEntries.add(
          _RegionCountEntry(
            region: regName,
            c11: c11 > 0 ? '$c11' : '',
            c11Acc: c11Acc > 0 ? '$c11Acc' : '',
            c12: c12 > 0 ? '$c12' : '',
            c12Acc: c12Acc > 0 ? '$c12Acc' : '',
          ),
        );
      });
    } else if (isElective &&
        ((existing?.class11Count ?? 0) > 0 ||
            (existing?.class11AccCount ?? 0) > 0 ||
            (existing?.class12Count ?? 0) > 0 ||
            (existing?.class12AccCount ?? 0) > 0)) {
      final reg =
          (existing?.electiveRegions != null &&
              existing!.electiveRegions != 'All Regions' &&
              existing.electiveRegions.isNotEmpty)
          ? existing.electiveRegions.split(',').first.trim()
          : 'Puducherry';
      final c11 = existing?.class11Count ?? 0;
      final c11Acc = existing?.class11AccCount ?? 0;
      final c12 = existing?.class12Count ?? 0;
      final c12Acc = existing?.class12AccCount ?? 0;
      regionEntries.add(
        _RegionCountEntry(
          region: reg,
          c11: c11 > 0 ? '$c11' : '',
          c11Acc: c11Acc > 0 ? '$c11Acc' : '',
          c12: c12 > 0 ? '$c12' : '',
          c12Acc: c12Acc > 0 ? '$c12Acc' : '',
        ),
      );
    }
    if (isElective && regionEntries.isEmpty) {
      regionEntries.add(_RegionCountEntry(region: 'Puducherry'));
    }

    if (!_subjects.contains(subject)) _subjects.add(subject);
    if (!_mediums.contains(medium)) _mediums.add(medium);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'Add Samacheer Kalvi Textbook Master'
                : 'Edit Samacheer Textbook',
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 620,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText:
                          'Book Title* (e.g. Samacheer Tamil Language Reader)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeController,
                    decoration: const InputDecoration(
                      labelText: 'Book Code* (e.g. SAM_TAMIL_C68)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!isElective) ...[
                    TextField(
                      controller: applicableClassesController,
                      decoration: const InputDecoration(
                        labelText:
                            'Applicable Classes* (comma separated, e.g. Class 6, Class 7, Class 8)',
                        helperText:
                            'Supports single or multiple classes mapping for this book',
                      ),
                      onChanged: (val) {
                        if (val.contains('11') || val.contains('12')) {
                          setDialogState(() => isElective = true);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: subject,
                          decoration: const InputDecoration(
                            labelText: 'Subject*',
                          ),
                          items: _subjects
                              .toSet()
                              .map(
                                (s) =>
                                    DropdownMenuItem(value: s, child: Text(s)),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() {
                                subject = val;
                                if (subject.toLowerCase().contains('tamil') ||
                                    subject.toLowerCase().contains(
                                      'language',
                                    )) {
                                  bookType = 'LANGUAGE';
                                  crossSyllabusAllowed = true;
                                }
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: medium,
                          decoration: const InputDecoration(
                            labelText: 'Medium*',
                          ),
                          items: _mediums
                              .toSet()
                              .map(
                                (m) =>
                                    DropdownMenuItem(value: m, child: Text(m)),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => medium = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: rateController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Unit Price Rate (₹)*',
                      prefixIcon: Icon(Icons.currency_rupee, size: 16),
                    ),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: isElective,
                    title: const Text(
                      'Higher Secondary Stream Specific Book (Class 11 / 12)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'Enables dedicated regional student counts for Class 11, Class 11 (Acc), Class 12, and Class 12 (Acc)',
                      style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    ),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (val) {
                      setDialogState(() {
                        isElective = val ?? false;
                        if (isElective) {
                          applicableClassesController.text =
                              'Class 11, Class 11 (Acc), Class 12, Class 12 (Acc)';
                          if (regionEntries.isEmpty) {
                            regionEntries.add(
                              _RegionCountEntry(region: 'Puducherry'),
                            );
                          }
                        }
                      });
                    },
                  ),
                  if (isElective) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.teal.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on,
                                size: 16,
                                color: Colors.teal,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Stream Enrolled Student Counts per Region',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.teal,
                                ),
                              ),
                              const Spacer(),
                              if (regionEntries.length < 4)
                                OutlinedButton.icon(
                                  onPressed: () {
                                    final usedRegions = regionEntries
                                        .map((e) => e.region)
                                        .toSet();
                                    final nextRegion = allAvailableRegions
                                        .firstWhere(
                                          (r) => !usedRegions.contains(r),
                                          orElse: () => 'Puducherry',
                                        );
                                    setDialogState(() {
                                      regionEntries.add(
                                        _RegionCountEntry(region: nextRegion),
                                      );
                                    });
                                  },
                                  icon: const Icon(Icons.add, size: 14),
                                  label: const Text(
                                    'Add Region',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (regionEntries.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'No regions added yet. Click "+ Add Region" to configure stream counts.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            )
                          else
                            ...regionEntries.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final item = entry.value;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Colors.grey.shade300,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: 150,
                                          child:
                                              DropdownButtonFormField<String>(
                                                isExpanded: true,
                                                value: allAvailableRegions
                                                    .firstWhere(
                                                      (ar) =>
                                                          ar.toLowerCase() ==
                                                          item.region
                                                              .trim()
                                                              .toLowerCase(),
                                                      orElse: () =>
                                                          'Puducherry',
                                                    ),
                                                decoration:
                                                    const InputDecoration(
                                                      labelText: 'Region',
                                                      isDense: true,
                                                      contentPadding:
                                                          EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 8,
                                                          ),
                                                    ),
                                                items: allAvailableRegions.map((
                                                  r,
                                                ) {
                                                  final isAlreadyUsed =
                                                      regionEntries.any(
                                                        (e) =>
                                                            e != item &&
                                                            e.region == r,
                                                      );
                                                  return DropdownMenuItem(
                                                    value: r,
                                                    enabled: !isAlreadyUsed,
                                                    child: Text(
                                                      r,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: isAlreadyUsed
                                                            ? Colors.grey
                                                            : Colors.black87,
                                                      ),
                                                    ),
                                                  );
                                                }).toList(),
                                                onChanged: (val) {
                                                  if (val != null) {
                                                    setDialogState(
                                                      () => item.region = val,
                                                    );
                                                  }
                                                },
                                              ),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: Colors.redAccent,
                                          ),
                                          tooltip: 'Remove ${item.region}',
                                          onPressed: () {
                                            setDialogState(() {
                                              regionEntries.removeAt(idx);
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: item.class11Controller,
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(
                                              labelText: 'Class 11 (XI)',
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: TextField(
                                            controller:
                                                item.class11AccController,
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(
                                              labelText: 'XI (Acc)',
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: TextField(
                                            controller: item.class12Controller,
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(
                                              labelText: 'Class 12 (XII)',
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: TextField(
                                            controller:
                                                item.class12AccController,
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(
                                              labelText: 'XII (Acc)',
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    value: crossSyllabusAllowed,
                    title: const Text(
                      'Distribute Exclusively to NCERT Schools (Samacheer Cross-Syllabus)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'Enables this Samacheer book to be distributed exclusively to NCERT students, while procurement and financing remain booked under Samacheer',
                      style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    ),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (val) {
                      setDialogState(() => crossSyllabusAllowed = val ?? false);
                    },
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    value: isVocational,
                    title: const Text(
                      'Vocational / Skill Education Subject (Add-on Elective)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'Marks this textbook as an elective vocational trade (e.g. IT, Physical Activity Trainer, Beauty & Wellness). Automatically tracked for Vocational indents and annexures.',
                      style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    ),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (val) {
                      setDialogState(() => isVocational = val ?? false);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final code = codeController.text.trim().toUpperCase();
                final rate = double.tryParse(rateController.text.trim());
                final stock = existing?.totalStock ?? 0;
                final appClassesStr = isElective
                    ? 'Class 11, Class 11 (Acc), Class 12, Class 12 (Acc)'
                    : applicableClassesController.text.trim();

                Map<String, Map<String, int>> electiveRegionCountsMap = {};
                int totalC11 = 0;
                int totalC11Acc = 0;
                int totalC12 = 0;
                int totalC12Acc = 0;
                final List<String> activeRegions = [];

                if (isElective) {
                  for (var item in regionEntries) {
                    final c11 =
                        int.tryParse(item.class11Controller.text.trim()) ?? 0;
                    final c11Acc =
                        int.tryParse(item.class11AccController.text.trim()) ??
                        0;
                    final c12 =
                        int.tryParse(item.class12Controller.text.trim()) ?? 0;
                    final c12Acc =
                        int.tryParse(item.class12AccController.text.trim()) ??
                        0;
                    if (c11 < 0 || c11Acc < 0 || c12 < 0 || c12Acc < 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Regional student counts must be non-negative integers.',
                          ),
                        ),
                      );
                      return;
                    }
                    if (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0) {
                      electiveRegionCountsMap[item.region] = {
                        'class_11': c11,
                        'class_11_acc': c11Acc,
                        'class_12': c12,
                        'class_12_acc': c12Acc,
                      };
                      activeRegions.add(item.region);
                      totalC11 += c11;
                      totalC11Acc += c11Acc;
                      totalC12 += c12;
                      totalC12Acc += c12Acc;
                    }
                  }
                }
                final electiveRegionCountsJson =
                    isElective && electiveRegionCountsMap.isNotEmpty
                    ? jsonEncode(electiveRegionCountsMap)
                    : null;
                final electiveRegionsStr =
                    isElective && activeRegions.isNotEmpty
                    ? activeRegions.join(', ')
                    : 'All Regions';

                final rawClassNames = appClassesStr
                    .split(',')
                    .map((c) => c.trim().toLowerCase())
                    .where((c) => c.isNotEmpty)
                    .toList();

                final List<int> matchedClassIds = [];
                for (var rcn in rawClassNames) {
                  final normRcn = rcn.replaceAll(' ', '');
                  final match = _classLevels
                      .where((cl) =>
                          cl.name.trim().toLowerCase() == rcn ||
                          cl.name.replaceAll(' ', '').toLowerCase() == normRcn)
                      .firstOrNull;
                  if (match != null && !matchedClassIds.contains(match.id)) {
                    matchedClassIds.add(match.id);
                  }
                }

                int? primaryClassId = matchedClassIds.isNotEmpty
                    ? matchedClassIds.first
                    : (_classLevels.isNotEmpty ? _classLevels.first.id : 0);

                if (name.isNotEmpty && code.isNotEmpty && rate != null) {
                  if (existing == null) {
                    await _repo.addTextbook(
                      name: name,
                      code: code,
                      syllabus: 'Samacheer',
                      classLevelId: primaryClassId,
                      subject: subject,
                      medium: medium,
                      rate: rate,
                      totalStock: stock,
                      bookType: bookType,
                      crossSyllabusAllowed: crossSyllabusAllowed,
                      applicableClasses: appClassesStr.isNotEmpty
                          ? appClassesStr
                          : null,
                      classLevelIds: matchedClassIds.isNotEmpty
                          ? matchedClassIds
                          : [primaryClassId],
                      isElective: isElective,
                      class11Count: totalC11,
                      class11AccCount: totalC11Acc,
                      class12Count: totalC12,
                      class12AccCount: totalC12Acc,
                      electiveRegions: electiveRegionsStr,
                      electiveRegionCounts: electiveRegionCountsJson,
                      isVocational: isVocational,
                    );
                  } else {
                    await _repo.updateTextbook(
                      id: existing.id,
                      name: name,
                      code: code,
                      syllabus: existing.syllabus,
                      classLevelId: primaryClassId,
                      subject: subject,
                      medium: medium,
                      rate: rate,
                      totalStock: stock,
                      bookType: existing.bookType,
                      crossSyllabusAllowed: crossSyllabusAllowed,
                      applicableClasses: appClassesStr.isNotEmpty
                          ? appClassesStr
                          : null,
                      classLevelIds: matchedClassIds.isNotEmpty
                          ? matchedClassIds
                          : [primaryClassId],
                      isElective: isElective,
                      class11Count: totalC11,
                      class11AccCount: totalC11Acc,
                      class12Count: totalC12,
                      class12AccCount: totalC12Acc,
                      electiveRegions: electiveRegionsStr,
                      electiveRegionCounts: electiveRegionCountsJson,
                      isVocational: isVocational,
                    );
                  }
                  Navigator.pop(ctx);
                  _loadData();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Please fill all required fields correctly.',
                      ),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
              child: Text(existing == null ? 'Save Book' : 'Update Book'),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _promptCustomValue(String title, String hint) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $title'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(TextbookItemModel book) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Confirm Deletion'),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "${book.name}" (${book.code})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteTextbook(book.id);
              if (mounted) Navigator.pop(ctx);
              _loadData();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SamacheerSectionStepperHeader(
              activeTab: AppTab.samacheerCatalog,
            ),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Samacheer Catalog Excel Operations',
              onGenerateTemplate: () => _excelService.generateTextbooksTemplate(
                syllabusFilter: 'Samacheer',
              ),
              onImportExcel: (path) =>
                  _excelService.importTextbooksFromExcel(path),
              onExportData: () => _excelService.exportTextbooksToExcel(
                syllabusFilter: 'Samacheer',
              ),
              onRefresh: _loadData,
            ),
            Expanded(
              child: AppDataTable<TextbookItemModel>(
                isLoading: _isLoading,
                data: _filteredBooks,
                searchHint: 'Search by book code, title, subject...',
                onSearchChanged: (val) => setState(() => _searchQuery = val),
                filterWidgets: [
                  Container(
                    height: 38,
                    width: 150,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value:
                            ([
                              'All Classes',
                              ..._classLevels.map((c) => c.name),
                            ].contains(_classFilter))
                            ? _classFilter
                            : 'All Classes',
                        isExpanded: true,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.primaryNavy,
                          fontWeight: FontWeight.w600,
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'All Classes',
                            child: Text('All Classes'),
                          ),
                          ..._classLevels.map(
                            (c) => DropdownMenuItem(
                              value: c.name,
                              child: Text(c.name),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _classFilter = val);
                        },
                      ),
                    ),
                  ),
                  Container(
                    height: 38,
                    width: 150,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value:
                            ([
                              'All Subjects',
                              ..._subjects,
                            ].contains(_subjectFilter))
                            ? _subjectFilter
                            : 'All Subjects',
                        isExpanded: true,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.primaryNavy,
                          fontWeight: FontWeight.w600,
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'All Subjects',
                            child: Text('All Subjects'),
                          ),
                          ..._subjects.toSet().map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _subjectFilter = val);
                          }
                        },
                      ),
                    ),
                  ),
                  Container(
                    height: 38,
                    width: 150,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value:
                            ([
                              'All Mediums',
                              ..._mediums,
                            ].contains(_mediumFilter))
                            ? _mediumFilter
                            : 'All Mediums',
                        isExpanded: true,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.primaryNavy,
                          fontWeight: FontWeight.w600,
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'All Mediums',
                            child: Text('All Mediums'),
                          ),
                          ..._mediums.toSet().map(
                            (m) => DropdownMenuItem(value: m, child: Text(m)),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _mediumFilter = val);
                        },
                      ),
                    ),
                  ),
                ],
                itemType: 'Samacheer Book',
                onBulkDelete: (items) async {
                  await _repo.bulkDeleteTextbooks(
                    items.map((i) => i.id).toList(),
                  );
                  await _loadData();
                },
                headerAction: ElevatedButton.icon(
                  onPressed: () => _showBookDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Samacheer Book'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                ),
                columns: [
                  AppDataTableColumn<TextbookItemModel>(
                    label: 'S.No',
                    builder: (b) => Text(
                      '${_books.indexOf(b) + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  AppDataTableColumn<TextbookItemModel>(
                    label: 'Code',
                    builder: (b) => Text(
                      b.code,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                  ),
                  AppDataTableColumn<TextbookItemModel>(
                    label: 'Title',
                    builder: (b) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Text(
                              b.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (b.isCrossSyllabusEligible) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade100,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: Colors.amber.shade700,
                                  ),
                                ),
                                child: Text(
                                  b.isLanguage
                                      ? 'SAMACHEER - LANGUAGE'
                                      : 'CROSS-SYLLABUS',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber.shade900,
                                  ),
                                ),
                              ),
                            ],
                            if (b.isVocational) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.purple.shade100,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: Colors.purple.shade700,
                                  ),
                                ),
                                child: Text(
                                  'VOCATIONAL',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.purple.shade900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '${b.subject} • ${b.medium} Medium',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppDataTableColumn<TextbookItemModel>(
                    label: 'Applicable Classes',
                    builder: (b) => Chip(
                      label: Text(
                        b.applicableClasses ?? b.className,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      backgroundColor: Colors.teal.withValues(alpha: 0.08),
                    ),
                  ),
                  AppDataTableColumn<TextbookItemModel>(
                    label: 'Rate',
                    builder: (b) => Text(
                      '₹ ${b.rate.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.successGreen,
                      ),
                    ),
                  ),
                  AppDataTableColumn<TextbookItemModel>(
                    label: 'Actions',
                    builder: (b) => Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.teal,
                            size: 18,
                          ),
                          tooltip: 'Edit Book',
                          onPressed: () => _showBookDialog(b),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.red,
                            size: 18,
                          ),
                          tooltip: 'Delete Book',
                          onPressed: () => _showDeleteDialog(b),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SamacheerSectionFooterNav(
              currentTab: AppTab.samacheerCatalog,
            ),
          ],
        ),
      ),
    );
  }
}
