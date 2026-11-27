import 'dart:convert';

enum SchoolWisePiecesType {
  samacheer,
  ncert,
  vocationalTextbook,
  notebook,
  cursiveNotebook,
  exerciseNotebook,
  shoes,
  bags,
  shoesAndBags,
}

extension SchoolWisePiecesTypeExt on SchoolWisePiecesType {
  String get label {
    switch (this) {
      case SchoolWisePiecesType.samacheer:
        return 'Samacheer Textbooks';
      case SchoolWisePiecesType.ncert:
        return 'NCERT Textbooks';
      case SchoolWisePiecesType.vocationalTextbook:
        return 'Vocational Textbooks';
      case SchoolWisePiecesType.notebook:
        return 'All Notebooks';
      case SchoolWisePiecesType.cursiveNotebook:
        return 'Cursive Notebooks';
      case SchoolWisePiecesType.exerciseNotebook:
        return 'Exercise Notebooks';
      case SchoolWisePiecesType.shoes:
        return 'School Shoes (Pairs)';
      case SchoolWisePiecesType.bags:
        return 'School Bags (Pieces)';
      case SchoolWisePiecesType.shoesAndBags:
        return 'School Shoes & Bags';
    }
  }

  String get shortCode {
    switch (this) {
      case SchoolWisePiecesType.samacheer:
        return 'SAMACHEER_TB';
      case SchoolWisePiecesType.ncert:
        return 'NCERT_TB';
      case SchoolWisePiecesType.vocationalTextbook:
        return 'VOCATIONAL_TB';
      case SchoolWisePiecesType.notebook:
        return 'NOTEBOOK';
      case SchoolWisePiecesType.cursiveNotebook:
        return 'CURSIVE_NB';
      case SchoolWisePiecesType.exerciseNotebook:
        return 'EXERCISE_NB';
      case SchoolWisePiecesType.shoes:
        return 'SHOES';
      case SchoolWisePiecesType.bags:
        return 'BAGS';
      case SchoolWisePiecesType.shoesAndBags:
        return 'SHOES_AND_BAGS';
    }
  }
}

class DynamicPieceClassLevel {
  final int id;
  final String name;
  final int displayOrder;

  const DynamicPieceClassLevel({
    required this.id,
    required this.name,
    required this.displayOrder,
  });
}

class DynamicPieceCasteCategory {
  final int id;
  final String name;
  final String code;

  const DynamicPieceCasteCategory({
    required this.id,
    required this.name,
    required this.code,
  });
}

class DynamicSchemeItem {
  final int id;
  final String code;
  final String name;
  final int classLevelId;
  final String classLevelName;
  final int quantityPerStudent;
  final String? subject;
  final String? type;
  final bool isElective;
  final int class11Count;
  final int class11AccCount;
  final int class12Count;
  final int class12AccCount;
  final String? applicableClasses;
  final String? electiveRegions;
  final String? electiveRegionCounts;

  const DynamicSchemeItem({
    required this.id,
    required this.code,
    required this.name,
    required this.classLevelId,
    required this.classLevelName,
    required this.quantityPerStudent,
    this.subject,
    this.type,
    this.isElective = false,
    this.class11Count = 0,
    this.class11AccCount = 0,
    this.class12Count = 0,
    this.class12AccCount = 0,
    this.applicableClasses,
    this.electiveRegions,
    this.electiveRegionCounts,
  });

  bool isRegionEligible(String regionName) {
    if (!isElective) return true;
    final r = electiveRegions?.trim() ?? 'All Regions';
    if (r.isEmpty || r.toLowerCase().contains('all')) return true;
    final rLower = regionName.toLowerCase().trim();
    final norm = r.toLowerCase();
    if (rLower.contains('puducherry') || rLower.contains('pondicherry')) {
      return norm.contains('puducherry') || norm.contains('pondicherry') || norm.contains('pdy');
    }
    if (rLower.contains('karaikal')) return norm.contains('karaikal') || norm.contains('kkl');
    if (rLower.contains('mahe')) return norm.contains('mahe') || norm.contains('mah');
    if (rLower.contains('yanam')) return norm.contains('yanam') || norm.contains('ynm');
    return norm.contains(rLower);
  }

  Map<String, int> getRegionCounts(String regionName) {
    if (electiveRegionCounts != null && electiveRegionCounts!.isNotEmpty) {
      try {
        final decoded = jsonDecode(electiveRegionCounts!);
        if (decoded is Map) {
          final rLower = regionName.toLowerCase().trim();
          for (var entry in decoded.entries) {
            final kLower = entry.key.toString().toLowerCase().trim();
            final matches = (rLower.contains('puducherry') && (kLower.contains('puducherry') || kLower.contains('pondicherry'))) ||
                (rLower.contains('karaikal') && kLower.contains('karaikal')) ||
                (rLower.contains('mahe') && kLower.contains('mahe')) ||
                (rLower.contains('yanam') && kLower.contains('yanam')) ||
                kLower == rLower;
            if (matches && entry.value is Map) {
              final v = entry.value as Map;
              final c11 = (v['class_11'] as num? ?? v['11'] as num? ?? 0).toInt();
              final c11Acc = (v['class_11_acc'] as num? ?? v['11_acc'] as num? ?? v['11acc'] as num? ?? 0).toInt();
              final c12 = (v['class_12'] as num? ?? v['12'] as num? ?? 0).toInt();
              final c12Acc = (v['class_12_acc'] as num? ?? v['12_acc'] as num? ?? v['12acc'] as num? ?? 0).toInt();
              return {
                'class_11': c11,
                'class_11_acc': c11Acc,
                'class_12': c12,
                'class_12_acc': c12Acc,
              };
            }
          }
        }
      } catch (_) {}
    }
    return {
      'class_11': class11Count,
      'class_11_acc': class11AccCount,
      'class_12': class12Count,
      'class_12_acc': class12AccCount,
    };
  }

  bool get isAccountancy {
    final lowerCode = code.toLowerCase();
    final lowerName = name.toLowerCase();
    final lowerSub = (subject ?? '').toLowerCase();
    return lowerCode.contains('acc') ||
        lowerName.contains('accountan') ||
        lowerName.contains('accounts') ||
        lowerSub.contains('accountan') ||
        lowerSub.contains('acc');
  }
}

class DynamicSchoolPieceRow {
  final int schoolId;
  final String schoolName;
  final String udiseCode;
  final int zoneId;
  final String zoneName;
  final String zoneHeadName;
  final String zoneHeadDesignation;
  final String regionName;
  final String managementType;

  // [casteId][classId] -> total students
  final Map<int, Map<int, int>> studentCounts;

  // [casteId][classId] -> total pieces (aggregated per class)
  final Map<int, Map<int, int>> classPieces;

  // [casteId][itemId or itemId_classId] -> total pieces of specific book/notebook
  final Map<int, Map<dynamic, int>> itemPieces;

  // [casteId] -> total pieces across all classes/items
  final Map<int, int> casteTotalPieces;

  // [casteId] -> total students across all classes
  final Map<int, int> casteTotalStudents;

  // [classId] -> total pieces for this class across castes
  final Map<int, int> classGrandPieces;

  final int grandTotalPieces;
  final int grandTotalStudents;

  const DynamicSchoolPieceRow({
    required this.schoolId,
    required this.schoolName,
    required this.udiseCode,
    required this.zoneId,
    required this.zoneName,
    required this.zoneHeadName,
    required this.zoneHeadDesignation,
    required this.regionName,
    required this.managementType,
    required this.studentCounts,
    required this.classPieces,
    this.itemPieces = const {},
    required this.casteTotalPieces,
    required this.casteTotalStudents,
    required this.classGrandPieces,
    required this.grandTotalPieces,
    required this.grandTotalStudents,
  });

  int get totalStudents => grandTotalStudents;

  int getItemPieces(
    int casteId,
    int itemId, [
    int? classLevelId,
    String? streamKey,
  ]) {
    if (classLevelId != null && streamKey != null && streamKey.isNotEmpty) {
      final streamComposite =
          itemPieces[casteId]?['${itemId}_${classLevelId}_$streamKey'];
      if (streamComposite != null) return streamComposite;
    }
    if (classLevelId != null) {
      final composite = itemPieces[casteId]?['${itemId}_$classLevelId'];
      if (composite != null) return composite;
    }
    return itemPieces[casteId]?[itemId] ?? itemPieces[casteId]?['$itemId'] ?? 0;
  }

  int getSchoolOverallItemPieces(int itemId) {
    int total = 0;
    for (var casteMap in itemPieces.values) {
      for (var entry in casteMap.entries) {
        final key = entry.key.toString();
        if (key == '$itemId' || key.startsWith('${itemId}_')) {
          total += entry.value;
        }
      }
    }
    return total;
  }
}

class DynamicZonePieceGroup {
  final int zoneId;
  final String zoneName;
  final String zoneHeadName;
  final String zoneHeadDesignation;
  final String regionName;
  final List<DynamicSchoolPieceRow> schools;

  // Subtotals
  final Map<int, Map<int, int>> zoneClassPieces;
  final Map<int, Map<int, int>> zoneClassStudents;
  final Map<int, Map<dynamic, int>> zoneItemPieces;
  final Map<int, int> zoneCasteTotalPieces;
  final Map<int, int> zoneCasteTotalStudents;
  final Map<int, int> zoneClassGrandPieces;
  final int zoneGrandTotalPieces;
  final int zoneGrandTotalStudents;

  const DynamicZonePieceGroup({
    required this.zoneId,
    required this.zoneName,
    required this.zoneHeadName,
    required this.zoneHeadDesignation,
    this.regionName = '',
    required this.schools,
    required this.zoneClassPieces,
    required this.zoneClassStudents,
    this.zoneItemPieces = const {},
    required this.zoneCasteTotalPieces,
    required this.zoneCasteTotalStudents,
    required this.zoneClassGrandPieces,
    required this.zoneGrandTotalPieces,
    required this.zoneGrandTotalStudents,
  });

  int getItemPieces(
    int casteId,
    int itemId, [
    int? classLevelId,
    String? streamKey,
  ]) {
    if (classLevelId != null && streamKey != null && streamKey.isNotEmpty) {
      final streamComposite =
          zoneItemPieces[casteId]?['${itemId}_${classLevelId}_$streamKey'];
      if (streamComposite != null) return streamComposite;
    }
    if (classLevelId != null) {
      final composite = zoneItemPieces[casteId]?['${itemId}_$classLevelId'];
      if (composite != null) return composite;
    }
    return zoneItemPieces[casteId]?[itemId] ??
        zoneItemPieces[casteId]?['$itemId'] ??
        0;
  }

  int getZoneOverallItemPieces(int itemId) {
    int total = 0;
    for (var casteMap in zoneItemPieces.values) {
      for (var entry in casteMap.entries) {
        final key = entry.key.toString();
        if (key == '$itemId' || key.startsWith('${itemId}_')) {
          total += entry.value;
        }
      }
    }
    return total;
  }
}

class SchoolWisePiecesRequirementReportResult {
  final SchoolWisePiecesType reportType;
  final String title;
  final String academicYearName;
  final int academicYearId;
  final bool isActual;

  final List<DynamicPieceClassLevel> classLevels;
  final List<DynamicPieceCasteCategory> casteCategories;
  final List<DynamicSchemeItem> schemeItems;
  final List<DynamicZonePieceGroup> zoneGroups;

  final Map<int, Map<int, int>> overallClassPieces;
  final Map<int, Map<int, int>> overallClassStudents;
  final Map<int, Map<dynamic, int>> overallItemPieces;
  final Map<int, int> overallCasteTotalPieces;
  final Map<int, int> overallCasteTotalStudents;
  final Map<int, int> overallClassGrandPieces;

  final Map<int, int> piecesPerClass;

  // [regionName][itemId] -> godown stock quantity from directorate_godown_stocks
  final Map<String, Map<int, double>> regionalGodownStocks;

  final int totalSchools;
  final int totalBeneficiaries;
  final int totalPieces;

  const SchoolWisePiecesRequirementReportResult({
    required this.reportType,
    required this.title,
    required this.academicYearName,
    required this.academicYearId,
    required this.isActual,
    required this.classLevels,
    required this.casteCategories,
    this.schemeItems = const [],
    required this.zoneGroups,
    required this.overallClassPieces,
    required this.overallClassStudents,
    this.overallItemPieces = const {},
    required this.overallCasteTotalPieces,
    required this.overallCasteTotalStudents,
    required this.overallClassGrandPieces,
    this.piecesPerClass = const {},
    this.regionalGodownStocks = const {},
    required this.totalSchools,
    required this.totalBeneficiaries,
    required this.totalPieces,
  });

  int getItemPieces(
    int casteId,
    int itemId, [
    int? classLevelId,
    String? streamKey,
  ]) {
    if (classLevelId != null && streamKey != null && streamKey.isNotEmpty) {
      final streamComposite =
          overallItemPieces[casteId]?['${itemId}_${classLevelId}_$streamKey'];
      if (streamComposite != null) return streamComposite;
    }
    if (classLevelId != null) {
      final composite = overallItemPieces[casteId]?['${itemId}_$classLevelId'];
      if (composite != null) return composite;
    }
    return overallItemPieces[casteId]?[itemId] ??
        overallItemPieces[casteId]?['$itemId'] ??
        0;
  }

  int getOverallItemPieces(int itemId) {
    int total = 0;
    for (var casteMap in overallItemPieces.values) {
      for (var entry in casteMap.entries) {
        final key = entry.key.toString();
        if (key == '$itemId' || key.startsWith('${itemId}_')) {
          total += entry.value;
        }
      }
    }
    return total;
  }

  Map<int, double> getRegionalStockMap(String regionName) {
    final target = regionName.trim().toLowerCase();
    for (var entry in regionalGodownStocks.entries) {
      if (entry.key.trim().toLowerCase() == target) {
        return entry.value;
      }
    }
    for (var entry in regionalGodownStocks.entries) {
      final k = entry.key.trim().toLowerCase();
      if (k == 'all regions') continue;
      if (target.contains(k) || k.contains(target)) {
        return entry.value;
      }
    }
    return {};
  }

  int getOverallItemPiecesWithGodown(int itemId) {
    int total = getOverallItemPieces(itemId);
    for (var entry in regionalGodownStocks.entries) {
      if (entry.key.trim().toLowerCase() == 'all regions') continue;
      total += (entry.value[itemId] ?? 0.0).round();
    }
    return total;
  }

  int get totalPiecesWithGodown {
    int total = totalPieces;
    for (var entry in regionalGodownStocks.entries) {
      if (entry.key.trim().toLowerCase() == 'all regions') continue;
      for (var q in entry.value.values) {
        total += q.round();
      }
    }
    return total;
  }

  /// Builds dynamic column definitions with Tier 0 database piece rates and itemized books/notebooks
  List<DynamicPieceColumnDefinition> buildDynamicColumns({
    bool includeCounts = true,
    bool includePieces = true,
  }) {
    final List<DynamicPieceColumnDefinition> cols = [];

    for (var caste in casteCategories) {
      final cCode = caste.code;

      // 1. Student Counts by Standard
      if (includeCounts) {
        final countTitle = '($cCode Students)';
        // Only include standard classes (exclude sub-classes like Class 11 (Acc) from student census counts)
        final censusClassLevels = classLevels
            .where((cl) => !cl.name.toLowerCase().contains('acc'))
            .toList();
        for (var cl in censusClassLevels) {
          cols.add(
            DynamicPieceColumnDefinition(
              id: 'cnt_${caste.id}_${cl.id}',
              type: DynamicPieceColumnType.studentCount,
              tier0Rate: '',
              tier1Header: countTitle,
              tier2Header: cl.name,
              tier3Header: 'Students',
              columnWidth: 70.0,
              casteId: caste.id,
              classLevelId: cl.id,
              getSchoolRawValue: (r) => r.studentCounts[caste.id]?[cl.id] ?? 0,
              getSchoolDisplayValue: (r) {
                final v = r.studentCounts[caste.id]?[cl.id] ?? 0;
                return v > 0 ? '$v' : '-';
              },
              getZoneRawValue: (g) =>
                  g.zoneClassStudents[caste.id]?[cl.id] ?? 0,
              getZoneDisplayValue: (g) {
                final v = g.zoneClassStudents[caste.id]?[cl.id] ?? 0;
                return v > 0 ? '$v' : '-';
              },
              getOverallRawValue: (res) =>
                  res.overallClassStudents[caste.id]?[cl.id] ?? 0,
              getOverallDisplayValue: (res) {
                final v = res.overallClassStudents[caste.id]?[cl.id] ?? 0;
                return v > 0 ? '$v' : '-';
              },
            ),
          );
        }

        // Total Caste Students Column
        cols.add(
          DynamicPieceColumnDefinition(
            id: 'cnt_${caste.id}_total',
            type: DynamicPieceColumnType.casteTotal,
            tier0Rate: '',
            tier1Header: countTitle,
            tier2Header: 'Total $cCode',
            tier3Header: 'Total',
            columnWidth: 95.0,
            casteId: caste.id,
            getSchoolRawValue: (r) => r.casteTotalStudents[caste.id] ?? 0,
            getSchoolDisplayValue: (r) {
              final v = r.casteTotalStudents[caste.id] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getZoneRawValue: (g) => g.zoneCasteTotalStudents[caste.id] ?? 0,
            getZoneDisplayValue: (g) {
              final v = g.zoneCasteTotalStudents[caste.id] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getOverallRawValue: (res) =>
                res.overallCasteTotalStudents[caste.id] ?? 0,
            getOverallDisplayValue: (res) {
              final v = res.overallCasteTotalStudents[caste.id] ?? 0;
              return v > 0 ? '$v' : '-';
            },
          ),
        );
      }

      // 2. Itemized Pieces by Standard (individual Books & Notebooks from database)
      if (includePieces) {
        final piecesTitle = '($cCode Students Requirement in Pieces)';

        if (schemeItems.isNotEmpty) {
          // Output individual book/notebook columns grouped by class level
          final statutoryClassLevels = classLevels
              .where((cl) => !cl.name.toLowerCase().contains('acc'))
              .toList();
          for (var cl in statutoryClassLevels) {
            final classItems = schemeItems
                .where((it) => it.classLevelId == cl.id)
                .toList();
            final seenItemIds = <int>{};
            final uniqueClassItems = <DynamicSchemeItem>[];
            for (var it in classItems) {
              if (!seenItemIds.contains(it.id)) {
                seenItemIds.add(it.id);
                uniqueClassItems.add(it);
              }
            }
            uniqueClassItems.sort((a, b) {
              final aAcc = a.isAccountancy ? 1 : 0;
              final bAcc = b.isAccountancy ? 1 : 0;
              if (aAcc != bAcc) return aAcc.compareTo(bAcc);
              return a.id.compareTo(b.id);
            });

            final clNameLower = cl.name.toLowerCase();
            final isC11 =
                clNameLower.contains('class 11') ||
                clNameLower == 'xi' ||
                clNameLower.contains('11');
            final isC12 =
                clNameLower.contains('class 12') ||
                clNameLower == 'xii' ||
                clNameLower.contains('12');

            if (isC11) {
              // 1. Class 11 General Stream Columns
              final genItems = uniqueClassItems
                  .where(
                    (it) =>
                        !it.isAccountancy &&
                        (it.class11Count > 0 || it.class11AccCount == 0),
                  )
                  .toList();
              for (var it in genItems) {
                final rateStr = '${it.quantityPerStudent}';
                final itemTitle = it.name.trim();
                final streamKey = it.class11AccCount > 0 ? 'gen' : null;

                cols.add(
                  DynamicPieceColumnDefinition(
                    id: 'pcs_${caste.id}_item_${it.id}_${cl.id}${streamKey != null ? "_$streamKey" : ""}',
                    type: DynamicPieceColumnType.pieces,
                    tier0Rate: rateStr,
                    tier1Header: piecesTitle,
                    tier2Header: 'Class 11',
                    tier3Header: itemTitle,
                    columnWidth: 90.0,
                    casteId: caste.id,
                    classLevelId: cl.id,
                    itemId: it.id,
                    getSchoolRawValue: (r) =>
                        r.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getSchoolDisplayValue: (r) {
                      final v = r.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getZoneRawValue: (g) =>
                        g.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getZoneDisplayValue: (g) {
                      final v = g.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getOverallRawValue: (res) =>
                        res.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getOverallDisplayValue: (res) {
                      final v = res.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                  ),
                );
              }

              // 2. Class 11 Accountancy Stream Columns
              final accItems = uniqueClassItems
                  .where((it) => it.isAccountancy || it.class11AccCount > 0)
                  .toList();
              for (var it in accItems) {
                final rateStr = '${it.quantityPerStudent}';
                final itemTitle = it.name.trim();
                const streamKey = 'acc';

                cols.add(
                  DynamicPieceColumnDefinition(
                    id: 'pcs_${caste.id}_item_${it.id}_${cl.id}_acc',
                    type: DynamicPieceColumnType.pieces,
                    tier0Rate: rateStr,
                    tier1Header: piecesTitle,
                    tier2Header: 'Class 11 ACC',
                    tier3Header: itemTitle,
                    columnWidth: 90.0,
                    casteId: caste.id,
                    classLevelId: cl.id,
                    itemId: it.id,
                    getSchoolRawValue: (r) =>
                        r.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getSchoolDisplayValue: (r) {
                      final v = r.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getZoneRawValue: (g) =>
                        g.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getZoneDisplayValue: (g) {
                      final v = g.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getOverallRawValue: (res) =>
                        res.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getOverallDisplayValue: (res) {
                      final v = res.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                  ),
                );
              }
            } else if (isC12) {
              // 1. Class 12 General Stream Columns
              final genItems = uniqueClassItems
                  .where(
                    (it) =>
                        !it.isAccountancy &&
                        (it.class12Count > 0 || it.class12AccCount == 0),
                  )
                  .toList();
              for (var it in genItems) {
                final rateStr = '${it.quantityPerStudent}';
                final itemTitle = it.name.trim();
                final streamKey = it.class12AccCount > 0 ? 'gen' : null;

                cols.add(
                  DynamicPieceColumnDefinition(
                    id: 'pcs_${caste.id}_item_${it.id}_${cl.id}${streamKey != null ? "_$streamKey" : ""}',
                    type: DynamicPieceColumnType.pieces,
                    tier0Rate: rateStr,
                    tier1Header: piecesTitle,
                    tier2Header: 'Class 12',
                    tier3Header: itemTitle,
                    columnWidth: 90.0,
                    casteId: caste.id,
                    classLevelId: cl.id,
                    itemId: it.id,
                    getSchoolRawValue: (r) =>
                        r.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getSchoolDisplayValue: (r) {
                      final v = r.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getZoneRawValue: (g) =>
                        g.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getZoneDisplayValue: (g) {
                      final v = g.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getOverallRawValue: (res) =>
                        res.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getOverallDisplayValue: (res) {
                      final v = res.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                  ),
                );
              }

              // 2. Class 12 Accountancy Stream Columns
              final accItems = uniqueClassItems
                  .where((it) => it.isAccountancy || it.class12AccCount > 0)
                  .toList();
              for (var it in accItems) {
                final rateStr = '${it.quantityPerStudent}';
                final itemTitle = it.name.trim();
                const streamKey = 'acc';

                cols.add(
                  DynamicPieceColumnDefinition(
                    id: 'pcs_${caste.id}_item_${it.id}_${cl.id}_acc',
                    type: DynamicPieceColumnType.pieces,
                    tier0Rate: rateStr,
                    tier1Header: piecesTitle,
                    tier2Header: 'Class 12 ACC',
                    tier3Header: itemTitle,
                    columnWidth: 90.0,
                    casteId: caste.id,
                    classLevelId: cl.id,
                    itemId: it.id,
                    getSchoolRawValue: (r) =>
                        r.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getSchoolDisplayValue: (r) {
                      final v = r.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getZoneRawValue: (g) =>
                        g.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getZoneDisplayValue: (g) {
                      final v = g.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                    getOverallRawValue: (res) =>
                        res.getItemPieces(caste.id, it.id, cl.id, streamKey),
                    getOverallDisplayValue: (res) {
                      final v = res.getItemPieces(
                        caste.id,
                        it.id,
                        cl.id,
                        streamKey,
                      );
                      return v > 0 ? '$v' : '-';
                    },
                  ),
                );
              }
            } else {
              for (var it in uniqueClassItems) {
                final rateStr = '${it.quantityPerStudent}';
                final itemTitle = it.name.trim();

                cols.add(
                  DynamicPieceColumnDefinition(
                    id: 'pcs_${caste.id}_item_${it.id}_${cl.id}',
                    type: DynamicPieceColumnType.pieces,
                    tier0Rate: rateStr,
                    tier1Header: piecesTitle,
                    tier2Header: cl.name,
                    tier3Header: itemTitle,
                    columnWidth: 90.0,
                    casteId: caste.id,
                    classLevelId: cl.id,
                    itemId: it.id,
                    getSchoolRawValue: (r) =>
                        r.getItemPieces(caste.id, it.id, cl.id),
                    getSchoolDisplayValue: (r) {
                      final v = r.getItemPieces(caste.id, it.id, cl.id);
                      return v > 0 ? '$v' : '-';
                    },
                    getZoneRawValue: (g) =>
                        g.getItemPieces(caste.id, it.id, cl.id),
                    getZoneDisplayValue: (g) {
                      final v = g.getItemPieces(caste.id, it.id, cl.id);
                      return v > 0 ? '$v' : '-';
                    },
                    getOverallRawValue: (res) =>
                        res.getItemPieces(caste.id, it.id, cl.id),
                    getOverallDisplayValue: (res) {
                      final v = res.getItemPieces(caste.id, it.id, cl.id);
                      return v > 0 ? '$v' : '-';
                    },
                  ),
                );
              }
            }
          }
        } else {
          // Standard-aggregated piece columns if no items configured
          for (var cl in classLevels) {
            final rate = piecesPerClass[cl.id] ?? 0;
            final rateStr = rate > 0 ? '$rate' : '';

            String displayClassName = cl.name;
            if (cl.name.toLowerCase().contains('class 11') &&
                cl.name.toLowerCase().contains('acc')) {
              displayClassName = 'Class 11 ACC';
            } else if (cl.name.toLowerCase().contains('class 12') &&
                cl.name.toLowerCase().contains('acc')) {
              displayClassName = 'Class 12 ACC';
            }

            cols.add(
              DynamicPieceColumnDefinition(
                id: 'pcs_${caste.id}_${cl.id}',
                type: DynamicPieceColumnType.pieces,
                tier0Rate: rateStr,
                tier1Header: piecesTitle,
                tier2Header: displayClassName,
                tier3Header: 'Pieces',
                columnWidth: 80.0,
                casteId: caste.id,
                classLevelId: cl.id,
                getSchoolRawValue: (r) => r.classPieces[caste.id]?[cl.id] ?? 0,
                getSchoolDisplayValue: (r) {
                  final v = r.classPieces[caste.id]?[cl.id] ?? 0;
                  return v > 0 ? '$v' : '-';
                },
                getZoneRawValue: (g) =>
                    g.zoneClassPieces[caste.id]?[cl.id] ?? 0,
                getZoneDisplayValue: (g) {
                  final v = g.zoneClassPieces[caste.id]?[cl.id] ?? 0;
                  return v > 0 ? '$v' : '-';
                },
                getOverallRawValue: (res) =>
                    res.overallClassPieces[caste.id]?[cl.id] ?? 0,
                getOverallDisplayValue: (res) {
                  final v = res.overallClassPieces[caste.id]?[cl.id] ?? 0;
                  return v > 0 ? '$v' : '-';
                },
              ),
            );
          }
        }

        // Total Caste Pieces Column
        cols.add(
          DynamicPieceColumnDefinition(
            id: 'pcs_${caste.id}_total',
            type: DynamicPieceColumnType.casteTotal,
            tier0Rate: '',
            tier1Header: piecesTitle,
            tier2Header: 'Total $cCode',
            tier3Header: 'Total',
            columnWidth: 100.0,
            casteId: caste.id,
            getSchoolRawValue: (r) => r.casteTotalPieces[caste.id] ?? 0,
            getSchoolDisplayValue: (r) {
              final v = r.casteTotalPieces[caste.id] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getZoneRawValue: (g) => g.zoneCasteTotalPieces[caste.id] ?? 0,
            getZoneDisplayValue: (g) {
              final v = g.zoneCasteTotalPieces[caste.id] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getOverallRawValue: (res) =>
                res.overallCasteTotalPieces[caste.id] ?? 0,
            getOverallDisplayValue: (res) {
              final v = res.overallCasteTotalPieces[caste.id] ?? 0;
              return v > 0 ? '$v' : '-';
            },
          ),
        );
      }
    }

    // 3. Master Indent Summary Columns (One column per unique indent item across the entire scheme)
    if (includePieces && schemeItems.isNotEmpty) {
      final seenIndentIds = <int>{};
      final uniqueIndents = <DynamicSchemeItem>[];
      for (var it in schemeItems) {
        if (!seenIndentIds.contains(it.id)) {
          seenIndentIds.add(it.id);
          uniqueIndents.add(it);
        }
      }

      final isNb = reportType == SchoolWisePiecesType.exerciseNotebook ||
          reportType == SchoolWisePiecesType.cursiveNotebook ||
          reportType == SchoolWisePiecesType.notebook;

      for (int idx = 0; idx < uniqueIndents.length; idx++) {
        final it = uniqueIndents[idx];
        final indentLabel = isNb ? 'NOTE ${idx + 1}' : 'BOOK ${idx + 1}';

        cols.add(
          DynamicPieceColumnDefinition(
            id: 'indent_summary_${it.id}',
            type: DynamicPieceColumnType.indentSummary,
            tier0Rate: '',
            tier1Header: 'MASTER INDENT SUMMARY (PIECES)',
            tier2Header: indentLabel,
            tier3Header: it.name,
            columnWidth: 105.0,
            itemId: it.id,
            getSchoolRawValue: (r) => r.getSchoolOverallItemPieces(it.id),
            getSchoolDisplayValue: (r) {
              final v = r.getSchoolOverallItemPieces(it.id);
              return v > 0 ? '$v' : '-';
            },
            getZoneRawValue: (g) => g.getZoneOverallItemPieces(it.id),
            getZoneDisplayValue: (g) {
              final v = g.getZoneOverallItemPieces(it.id);
              return v > 0 ? '$v' : '-';
            },
            getOverallRawValue: (res) => res.getOverallItemPiecesWithGodown(it.id),
            getOverallDisplayValue: (res) {
              final v = res.getOverallItemPiecesWithGodown(it.id);
              return v > 0 ? '$v' : '-';
            },
            getGodownStock: (reg, res) => res.getRegionalStockMap(reg)[it.id] ?? 0.0,
          ),
        );
      }
    }

    // 4. State Grand Total Pieces Column
    if (includePieces) {
      cols.add(
        DynamicPieceColumnDefinition(
          id: 'gt_pieces',
          type: DynamicPieceColumnType.grandTotal,
          tier0Rate: '',
          tier1Header: 'Grand Total Across Castes (Pieces)',
          tier2Header: 'State Grand Total',
          tier3Header: 'Total Pieces',
          columnWidth: 110.0,
          getSchoolRawValue: (r) => r.grandTotalPieces,
          getSchoolDisplayValue: (r) {
            final v = r.grandTotalPieces;
            return v > 0 ? '$v' : '-';
          },
          getZoneRawValue: (g) => g.zoneGrandTotalPieces,
          getZoneDisplayValue: (g) {
            final v = g.zoneGrandTotalPieces;
            return v > 0 ? '$v' : '-';
          },
          getOverallRawValue: (res) => res.totalPiecesWithGodown,
          getOverallDisplayValue: (res) {
            final v = res.totalPiecesWithGodown;
            return v > 0 ? '$v' : '-';
          },
          getGodownStock: (reg, res) {
            double total = 0.0;
            final regMap = res.regionalGodownStocks[reg];
            if (regMap != null) {
              for (var q in regMap.values) {
                total += q;
              }
            }
            return total;
          },
        ),
      );
    }

    return cols;
  }
}

enum DynamicPieceColumnType { studentCount, pieces, casteTotal, grandTotal, indentSummary }

class DynamicPieceColumnDefinition {
  final String id;
  final DynamicPieceColumnType type;
  final String tier0Rate;
  final String tier1Header;
  final String tier2Header;
  final String tier3Header;
  final double columnWidth;
  final int? casteId;
  final int? classLevelId;
  final int? itemId;

  final dynamic Function(DynamicSchoolPieceRow row) getSchoolRawValue;
  final String Function(DynamicSchoolPieceRow row) getSchoolDisplayValue;

  final dynamic Function(DynamicZonePieceGroup group) getZoneRawValue;
  final String Function(DynamicZonePieceGroup group) getZoneDisplayValue;

  final dynamic Function(SchoolWisePiecesRequirementReportResult result)
  getOverallRawValue;
  final String Function(SchoolWisePiecesRequirementReportResult result)
  getOverallDisplayValue;

  final double Function(String regionName, SchoolWisePiecesRequirementReportResult result)? getGodownStock;

  const DynamicPieceColumnDefinition({
    required this.id,
    required this.type,
    this.tier0Rate = '',
    required this.tier1Header,
    required this.tier2Header,
    required this.tier3Header,
    this.columnWidth = 85.0,
    this.casteId,
    this.classLevelId,
    this.itemId,
    required this.getSchoolRawValue,
    required this.getSchoolDisplayValue,
    required this.getZoneRawValue,
    required this.getZoneDisplayValue,
    required this.getOverallRawValue,
    required this.getOverallDisplayValue,
    this.getGodownStock,
  });
}
