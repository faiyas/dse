class DynamicClassLevel {
  final int id;
  final String name;
  final int displayOrder;

  const DynamicClassLevel({
    required this.id,
    required this.name,
    required this.displayOrder,
  });
}

class DynamicUniformItem {
  final int id;
  final String name;
  final String code;
  final double ratePerMeter;
  final String itemType;

  const DynamicUniformItem({
    required this.id,
    required this.name,
    required this.code,
    this.ratePerMeter = 0.0,
    this.itemType = 'Garment',
  });
}

class DynamicCasteCategory {
  final int id;
  final String name;
  final String code;

  const DynamicCasteCategory({
    required this.id,
    required this.name,
    required this.code,
  });
}

class ClassGenderItemKey {
  final int classLevelId;
  final String gender; // 'Boys' or 'Girls'
  final int uniformItemId;

  const ClassGenderItemKey({
    required this.classLevelId,
    required this.gender,
    required this.uniformItemId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClassGenderItemKey &&
          runtimeType == other.runtimeType &&
          classLevelId == other.classLevelId &&
          gender == other.gender &&
          uniformItemId == other.uniformItemId;

  @override
  int get hashCode =>
      classLevelId.hashCode ^ gender.hashCode ^ uniformItemId.hashCode;
}

class DynamicSchoolClothRow {
  final int schoolId;
  final String schoolName;
  final String udiseCode;
  final int zoneId;
  final String zoneName;
  final String zoneHeadName;
  final String zoneHeadDesignation;
  final String regionName;
  final String managementType;

  // Student counts: [casteId][classId] -> {'boys': int, 'girls': int}
  final Map<int, Map<int, Map<String, int>>> studentCounts;

  // Meters: [casteId][classId][gender][itemId] -> double meters
  final Map<int, Map<int, Map<String, Map<int, double>>>> classItemMeters;

  // Category item totals: [casteId][itemId] -> double meters
  final Map<int, Map<int, double>> casteItemTotals;

  // Category student totals: [casteId] -> {'boys': int, 'girls': int, 'total': int}
  final Map<int, Map<String, int>> casteStudentTotals;

  // Grand totals across all castes: [itemId] -> double meters
  final Map<int, double> grandItemTotals;

  final int totalBoys;
  final int totalGirls;

  const DynamicSchoolClothRow({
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
    required this.classItemMeters,
    required this.casteItemTotals,
    required this.casteStudentTotals,
    required this.grandItemTotals,
    required this.totalBoys,
    required this.totalGirls,
  });

  int get totalStudents => totalBoys + totalGirls;
}

class DynamicZoneClothGroup {
  final int zoneId;
  final String zoneName;
  final String zoneHeadName;
  final String zoneHeadDesignation;
  final String regionName;
  final List<DynamicSchoolClothRow> schools;

  // Zone totals for class item meters: [casteId][classId][gender][itemId] -> double
  final Map<int, Map<int, Map<String, Map<int, double>>>> zoneClassItemMeters;

  // Zone totals for class student counts: [casteId][classId] -> {'boys': int, 'girls': int}
  final Map<int, Map<int, Map<String, int>>> zoneClassStudentCounts;

  // Zone totals for caste items: [casteId][itemId] -> double
  final Map<int, Map<int, double>> zoneCasteItemTotals;

  // Zone totals for caste students: [casteId] -> {'boys': int, 'girls': int, 'total': int}
  final Map<int, Map<String, int>> zoneCasteStudentTotals;

  // Zone grand totals for items: [itemId] -> double
  final Map<int, double> zoneGrandItemTotals;

  final int zoneTotalBoys;
  final int zoneTotalGirls;

  const DynamicZoneClothGroup({
    required this.zoneId,
    required this.zoneName,
    required this.zoneHeadName,
    required this.zoneHeadDesignation,
    required this.regionName,
    required this.schools,
    required this.zoneClassItemMeters,
    this.zoneClassStudentCounts = const {},
    required this.zoneCasteItemTotals,
    required this.zoneCasteStudentTotals,
    required this.zoneGrandItemTotals,
    required this.zoneTotalBoys,
    required this.zoneTotalGirls,
  });

  int get zoneTotalStudents => zoneTotalBoys + zoneTotalGirls;
}

class SchoolWiseClothRequirementReportResult {
  final int academicYearId;
  final String academicYearName;
  final int uniformSetCount;
  final bool isActual;
  final String? regionFilter;
  final String? zoneFilter;

  // Dynamic Metadata from Database
  final List<DynamicClassLevel> classLevels;
  final List<DynamicUniformItem> uniformItems;
  final List<DynamicCasteCategory> casteCategories;

  // Meter scale per set from uniform_configurations: [classId][gender][itemId] -> double
  final Map<int, Map<String, Map<int, double>>> meterScales;

  // Grouped rows
  final List<DynamicZoneClothGroup> zoneGroups;

  // State-wide Grand Totals
  final Map<int, Map<int, Map<String, Map<int, double>>>> overallClassItemMeters;
  final Map<int, Map<int, Map<String, int>>> overallClassStudentCounts;
  final Map<int, Map<int, double>> overallCasteItemTotals;
  final Map<int, Map<String, int>> overallCasteStudentTotals;
  final Map<int, double> overallGrandItemTotals;

  final int overallTotalBoys;
  final int overallTotalGirls;

  const SchoolWiseClothRequirementReportResult({
    required this.academicYearId,
    required this.academicYearName,
    required this.uniformSetCount,
    required this.isActual,
    this.regionFilter,
    this.zoneFilter,
    required this.classLevels,
    required this.uniformItems,
    required this.casteCategories,
    required this.meterScales,
    required this.zoneGroups,
    required this.overallClassItemMeters,
    this.overallClassStudentCounts = const {},
    required this.overallCasteItemTotals,
    required this.overallCasteStudentTotals,
    required this.overallGrandItemTotals,
    required this.overallTotalBoys,
    required this.overallTotalGirls,
  });

  int get totalSchools => zoneGroups.fold(0, (acc, g) => acc + g.schools.length);
  int get totalBeneficiaries => overallTotalBoys + overallTotalGirls;
  double get totalClothMeters =>
      overallGrandItemTotals.values.fold(0.0, (acc, v) => acc + v);

  /// Builds the complete list of statutory report columns dynamically from database models.
  List<DynamicUniformColumnDefinition> buildDynamicColumns({
    bool includeCounts = true,
    bool includeMeters = true,
  }) {
    final List<DynamicUniformColumnDefinition> cols = [];

    // Helper to format clean garment label for Tier 3 header
    String formatGarmentLabel(String itemName, String gender, int idx) {
      final lower = itemName.toLowerCase();
      if (lower.contains('shirt')) return 'Shirt';
      if (lower.contains('coat')) return 'Overcoat';
      if (lower.contains('chudi')) return 'Chudi Pant';
      if (lower.contains('pant') || lower.contains('skirt')) {
        if (gender == 'Boys') return 'Pant';
        // Girls: 6th to 12th Std (idx >= 7) -> 'Chudi Pant', Primary (idx < 7) -> 'Skirt'
        if (gender == 'Girls') return idx >= 7 ? 'Chudi Pant' : 'Skirt';
        return 'Pant/ Skirt';
      }
      return itemName;
    }

    // Helpers
    String formatShortClass(String raw) {
      final clean = raw.trim();
      final lower = clean.toLowerCase();
      if (lower.contains('lkg') || lower.contains('pre')) return 'LKG';
      if (lower.contains('ukg')) return 'UKG';
      final numMatch = RegExp(r'\d+').firstMatch(clean)?.group(0);
      if (numMatch != null) {
        final n = int.tryParse(numMatch);
        if (n != null) {
          const roman = [
            '', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII'
          ];
          if (n >= 1 && n <= 12) return roman[n];
        }
      }
      return clean.replaceAll('Class ', '').replaceAll('Standard ', '');
    }

    int resolveClassIndex(String raw) {
      final lower = raw.toLowerCase().trim();
      if (lower.contains('lkg') || lower.contains('pre')) return 0;
      if (lower.contains('ukg')) return 1;
      final numMatch = RegExp(r'\d+').firstMatch(lower)?.group(0);
      if (numMatch != null) {
        final n = int.tryParse(numMatch);
        if (n != null) return n + 1; // 1->2 (Class 1), 2->3, ..., 12->13
      }
      const romanMap = {
        'i': 2, 'ii': 3, 'iii': 4, 'iv': 5, 'v': 6, 'vi': 7,
        'vii': 8, 'viii': 9, 'ix': 10, 'x': 11, 'xi': 12, 'xii': 13
      };
      for (var e in romanMap.entries) {
        if (lower.endsWith(e.key) || lower == e.key) return e.value;
      }
      return 2;
    }

    // Pure Dynamic Database Lookup - Strictly from uniform_configurations, ZERO hardcoded fallbacks
    double getRate(int clId, String clName, String gender, int itemId) {
      final gUpper = gender.trim().toUpperCase();
      final scaleUpper = meterScales[clId]?[gUpper]?[itemId];
      if (scaleUpper != null && scaleUpper > 0) return scaleUpper;
      final scale = meterScales[clId]?[gender]?[itemId];
      if (scale != null && scale > 0) return scale;
      final scaleAll = meterScales[clId]?['ALL']?[itemId] ?? meterScales[clId]?['All']?[itemId];
      if (scaleAll != null && scaleAll > 0) return scaleAll;
      return 0.0;
    }

    String fmtRate(double r) {
      if (r <= 0) return '';
      if (r == r.roundToDouble()) return r.toInt().toString();
      return r.toStringAsFixed(r * 10 == (r * 10).roundToDouble() ? 1 : 2);
    }

    // ==========================================
    // 1. PART 1: STUDENT STRENGTH (CENSUS COUNTS)
    // ==========================================
    if (includeCounts) {
      for (var caste in casteCategories) {
        final cCode = caste.code;
        final cTitle = '($cCode Students)';

        for (var cl in classLevels) {
          final sName = formatShortClass(cl.name);

          // Boys count column
          cols.add(DynamicUniformColumnDefinition(
            id: 'cnt_${caste.id}_${cl.id}_boys',
            type: DynamicColumnType.studentCount,
            tier0Rate: '',
            tier1Header: cTitle,
            tier2Header: sName,
            tier3Header: 'Boys',
            columnWidth: 50.0,
            casteId: caste.id,
            classLevelId: cl.id,
            gender: 'Boys',
            getSchoolRawValue: (r) => r.studentCounts[caste.id]?[cl.id]?['boys'] ?? 0,
            getSchoolDisplayValue: (r) {
              final v = r.studentCounts[caste.id]?[cl.id]?['boys'] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getZoneRawValue: (g) => g.zoneClassStudentCounts[caste.id]?[cl.id]?['boys'] ?? 0,
            getZoneDisplayValue: (g) {
              final v = g.zoneClassStudentCounts[caste.id]?[cl.id]?['boys'] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getOverallRawValue: (res) => res.overallClassStudentCounts[caste.id]?[cl.id]?['boys'] ?? 0,
            getOverallDisplayValue: (res) {
              final v = res.overallClassStudentCounts[caste.id]?[cl.id]?['boys'] ?? 0;
              return v > 0 ? '$v' : '-';
            },
          ));

          // Girls count column
          cols.add(DynamicUniformColumnDefinition(
            id: 'cnt_${caste.id}_${cl.id}_girls',
            type: DynamicColumnType.studentCount,
            tier0Rate: '',
            tier1Header: cTitle,
            tier2Header: sName,
            tier3Header: 'Girls',
            columnWidth: 50.0,
            casteId: caste.id,
            classLevelId: cl.id,
            gender: 'Girls',
            getSchoolRawValue: (r) => r.studentCounts[caste.id]?[cl.id]?['girls'] ?? 0,
            getSchoolDisplayValue: (r) {
              final v = r.studentCounts[caste.id]?[cl.id]?['girls'] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getZoneRawValue: (g) => g.zoneClassStudentCounts[caste.id]?[cl.id]?['girls'] ?? 0,
            getZoneDisplayValue: (g) {
              final v = g.zoneClassStudentCounts[caste.id]?[cl.id]?['girls'] ?? 0;
              return v > 0 ? '$v' : '-';
            },
            getOverallRawValue: (res) => res.overallClassStudentCounts[caste.id]?[cl.id]?['girls'] ?? 0,
            getOverallDisplayValue: (res) {
              final v = res.overallClassStudentCounts[caste.id]?[cl.id]?['girls'] ?? 0;
              return v > 0 ? '$v' : '-';
            },
          ));
        }

        // Caste Total Boys
        cols.add(DynamicUniformColumnDefinition(
          id: 'cnt_${caste.id}_total_boys',
          type: DynamicColumnType.studentCount,
          tier0Rate: '',
          tier1Header: cTitle,
          tier2Header: 'Total ($cCode)',
          tier3Header: 'Boys',
          columnWidth: 60.0,
          casteId: caste.id,
          gender: 'Boys',
          getSchoolRawValue: (r) => r.casteStudentTotals[caste.id]?['boys'] ?? 0,
          getSchoolDisplayValue: (r) {
            final v = r.casteStudentTotals[caste.id]?['boys'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
          getZoneRawValue: (g) => g.zoneCasteStudentTotals[caste.id]?['boys'] ?? 0,
          getZoneDisplayValue: (g) {
            final v = g.zoneCasteStudentTotals[caste.id]?['boys'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
          getOverallRawValue: (res) => res.overallCasteStudentTotals[caste.id]?['boys'] ?? 0,
          getOverallDisplayValue: (res) {
            final v = res.overallCasteStudentTotals[caste.id]?['boys'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
        ));

        // Caste Total Girls
        cols.add(DynamicUniformColumnDefinition(
          id: 'cnt_${caste.id}_total_girls',
          type: DynamicColumnType.studentCount,
          tier0Rate: '',
          tier1Header: cTitle,
          tier2Header: 'Total ($cCode)',
          tier3Header: 'Girls',
          columnWidth: 60.0,
          casteId: caste.id,
          gender: 'Girls',
          getSchoolRawValue: (r) => r.casteStudentTotals[caste.id]?['girls'] ?? 0,
          getSchoolDisplayValue: (r) {
            final v = r.casteStudentTotals[caste.id]?['girls'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
          getZoneRawValue: (g) => g.zoneCasteStudentTotals[caste.id]?['girls'] ?? 0,
          getZoneDisplayValue: (g) {
            final v = g.zoneCasteStudentTotals[caste.id]?['girls'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
          getOverallRawValue: (res) => res.overallCasteStudentTotals[caste.id]?['girls'] ?? 0,
          getOverallDisplayValue: (res) {
            final v = res.overallCasteStudentTotals[caste.id]?['girls'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
        ));

        // Caste Grand Total Count
        cols.add(DynamicUniformColumnDefinition(
          id: 'cnt_${caste.id}_total_all',
          type: DynamicColumnType.studentCount,
          tier0Rate: '',
          tier1Header: cTitle,
          tier2Header: 'Total ($cCode)',
          tier3Header: 'Total',
          columnWidth: 65.0,
          casteId: caste.id,
          gender: 'Total',
          getSchoolRawValue: (r) => r.casteStudentTotals[caste.id]?['total'] ?? 0,
          getSchoolDisplayValue: (r) {
            final v = r.casteStudentTotals[caste.id]?['total'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
          getZoneRawValue: (g) => g.zoneCasteStudentTotals[caste.id]?['total'] ?? 0,
          getZoneDisplayValue: (g) {
            final v = g.zoneCasteStudentTotals[caste.id]?['total'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
          getOverallRawValue: (res) => res.overallCasteStudentTotals[caste.id]?['total'] ?? 0,
          getOverallDisplayValue: (res) {
            final v = res.overallCasteStudentTotals[caste.id]?['total'] ?? 0;
            return v > 0 ? '$v' : '-';
          },
        ));
      }
    }

    // ==========================================
    // 2. PART 2: CLOTH REQUIREMENTS (METERS)
    // ==========================================
    if (includeMeters) {
      for (var caste in casteCategories) {
        final cCode = caste.code;
        final cTitle = '($cCode Students Cloth Requirement in Meters)';

        for (var cl in classLevels) {
          final sName = formatShortClass(cl.name);
          final idx = resolveClassIndex(cl.name);

          for (final gender in ['Boys', 'Girls']) {
            final hasChudiConfig = gender == 'Girls' &&
                idx >= 7 &&
                uniformItems.any((it) =>
                    it.name.toLowerCase().contains('chudi') &&
                    getRate(cl.id, cl.name, 'Girls', it.id) > 0);

            for (final item in uniformItems) {
              final rate = getRate(cl.id, cl.name, gender, item.id);
              if (rate <= 0) continue;

              final lower = item.name.toLowerCase();
              final isBottom = lower.contains('pant') || lower.contains('skirt');
              final isChudi = lower.contains('chudi');

              // 6th to 12th Girls: ignore duplicate generic Pant/Skirt if Chudi Pant exists
              if (gender == 'Girls' && idx >= 7 && isBottom && !isChudi && hasChudiConfig) {
                continue;
              }

              final label = formatGarmentLabel(item.name, gender, idx);
              final colWidth = label.length > 7 ? 68.0 : 55.0;

                cols.add(DynamicUniformColumnDefinition(
                  id: 'mtr_${caste.id}_${cl.id}_${gender.toLowerCase()}_${item.id}',
                  type: DynamicColumnType.clothMeter,
                  tier0Rate: fmtRate(rate),
                  tier1Header: cTitle,
                  tier2Header: '$sName ($gender)',
                  tier3Header: label,
                  columnWidth: colWidth,
                  casteId: caste.id,
                  classLevelId: cl.id,
                  gender: gender,
                  uniformItemId: item.id,
                  getSchoolRawValue: (r) =>
                      r.classItemMeters[caste.id]?[cl.id]?[gender]?[item.id] ?? 0.0,
                  getSchoolDisplayValue: (r) {
                    final v = r.classItemMeters[caste.id]?[cl.id]?[gender]?[item.id] ?? 0.0;
                    return v > 0 ? v.toStringAsFixed(1) : '-';
                  },
                  getZoneRawValue: (g) =>
                      g.zoneClassItemMeters[caste.id]?[cl.id]?[gender]?[item.id] ?? 0.0,
                  getZoneDisplayValue: (g) {
                    final v = g.zoneClassItemMeters[caste.id]?[cl.id]?[gender]?[item.id] ?? 0.0;
                    return v > 0 ? v.toStringAsFixed(1) : '-';
                  },
                  getOverallRawValue: (res) =>
                      res.overallClassItemMeters[caste.id]?[cl.id]?[gender]?[item.id] ?? 0.0,
                  getOverallDisplayValue: (res) {
                    final v =
                        res.overallClassItemMeters[caste.id]?[cl.id]?[gender]?[item.id] ?? 0.0;
                    return v > 0 ? v.toStringAsFixed(1) : '-';
                  },
                ));
            }
          }
        }

        // Caste Totals for Cloth - Dynamically for each configured uniform item
        for (final item in uniformItems) {
          final label = formatGarmentLabel(item.name, 'Total', 99);
          cols.add(DynamicUniformColumnDefinition(
            id: 'mtr_${caste.id}_total_${item.id}',
            type: DynamicColumnType.clothMeter,
            tier0Rate: '',
            tier1Header: cTitle,
            tier2Header: 'Total ($cCode)',
            tier3Header: label,
            columnWidth: label.length > 7 ? 68.0 : 65.0,
            casteId: caste.id,
            uniformItemId: item.id,
            getSchoolRawValue: (r) => r.casteItemTotals[caste.id]?[item.id] ?? 0.0,
            getSchoolDisplayValue: (r) {
              final v = r.casteItemTotals[caste.id]?[item.id] ?? 0.0;
              return v > 0 ? v.toStringAsFixed(1) : '-';
            },
            getZoneRawValue: (g) => g.zoneCasteItemTotals[caste.id]?[item.id] ?? 0.0,
            getZoneDisplayValue: (g) {
              final v = g.zoneCasteItemTotals[caste.id]?[item.id] ?? 0.0;
              return v > 0 ? v.toStringAsFixed(1) : '-';
            },
            getOverallRawValue: (res) => res.overallCasteItemTotals[caste.id]?[item.id] ?? 0.0,
            getOverallDisplayValue: (res) {
              final v = res.overallCasteItemTotals[caste.id]?[item.id] ?? 0.0;
              return v > 0 ? v.toStringAsFixed(1) : '-';
            },
          ));
        }
      }

      // ==========================================
      // 3. PART 3: GRAND TOTAL ACROSS CASTES
      // ==========================================
      const gtTitle = 'Grand Total Across Castes (Meters)';

      for (final item in uniformItems) {
        cols.add(DynamicUniformColumnDefinition(
          id: 'gt_${item.id}',
          type: DynamicColumnType.summary,
          tier0Rate: '',
          tier1Header: gtTitle,
          tier2Header: 'Grand Total',
          tier3Header: item.name,
          columnWidth: 70.0,
          uniformItemId: item.id,
          getSchoolRawValue: (r) => r.grandItemTotals[item.id] ?? 0.0,
          getSchoolDisplayValue: (r) {
            final v = r.grandItemTotals[item.id] ?? 0.0;
            return v > 0 ? v.toStringAsFixed(1) : '-';
          },
          getZoneRawValue: (g) => g.zoneGrandItemTotals[item.id] ?? 0.0,
          getZoneDisplayValue: (g) {
            final v = g.zoneGrandItemTotals[item.id] ?? 0.0;
            return v > 0 ? v.toStringAsFixed(1) : '-';
          },
          getOverallRawValue: (res) => res.overallGrandItemTotals[item.id] ?? 0.0,
          getOverallDisplayValue: (res) {
            final v = res.overallGrandItemTotals[item.id] ?? 0.0;
            return v > 0 ? v.toStringAsFixed(1) : '-';
          },
        ));
      }

      cols.add(DynamicUniformColumnDefinition(
        id: 'gt_all_cloth',
        type: DynamicColumnType.summary,
        tier0Rate: '',
        tier1Header: gtTitle,
        tier2Header: 'Grand Total',
        tier3Header: 'Total Cloth (m)',
        columnWidth: 85.0,
        getSchoolRawValue: (r) => r.grandItemTotals.values.fold(0.0, (acc, v) => acc + v),
        getSchoolDisplayValue: (r) {
          final v = r.grandItemTotals.values.fold(0.0, (acc, v) => acc + v);
          return v > 0 ? v.toStringAsFixed(1) : '-';
        },
        getZoneRawValue: (g) => g.zoneGrandItemTotals.values.fold(0.0, (acc, v) => acc + v),
        getZoneDisplayValue: (g) {
          final v = g.zoneGrandItemTotals.values.fold(0.0, (acc, v) => acc + v);
          return v > 0 ? v.toStringAsFixed(1) : '-';
        },
        getOverallRawValue: (res) => res.totalClothMeters,
        getOverallDisplayValue: (res) {
          final v = res.totalClothMeters;
          return v > 0 ? v.toStringAsFixed(1) : '-';
        },
      ));
    }

    return cols;
  }
}

enum DynamicColumnType {
  studentCount,
  clothMeter,
  summary,
}

class DynamicUniformColumnDefinition {
  final String id;
  final DynamicColumnType type;
  final String tier0Rate;
  final String tier1Header;
  final String tier2Header;
  final String tier3Header;
  final double columnWidth;
  final int? casteId;
  final int? classLevelId;
  final String? gender;
  final int? uniformItemId;

  final dynamic Function(DynamicSchoolClothRow row) getSchoolRawValue;
  final String Function(DynamicSchoolClothRow row) getSchoolDisplayValue;

  final dynamic Function(DynamicZoneClothGroup group) getZoneRawValue;
  final String Function(DynamicZoneClothGroup group) getZoneDisplayValue;

  final dynamic Function(SchoolWiseClothRequirementReportResult result) getOverallRawValue;
  final String Function(SchoolWiseClothRequirementReportResult result) getOverallDisplayValue;

  const DynamicUniformColumnDefinition({
    required this.id,
    required this.type,
    this.tier0Rate = '',
    required this.tier1Header,
    required this.tier2Header,
    required this.tier3Header,
    this.columnWidth = 60.0,
    this.casteId,
    this.classLevelId,
    this.gender,
    this.uniformItemId,
    required this.getSchoolRawValue,
    required this.getSchoolDisplayValue,
    required this.getZoneRawValue,
    required this.getZoneDisplayValue,
    required this.getOverallRawValue,
    required this.getOverallDisplayValue,
  });
}
