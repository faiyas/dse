import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import '../database/database_helper.dart';
import '../models/cloth_material_requirement_model.dart';
import '../models/sanction_report_model.dart';
import '../models/stitching_cost_model.dart';
import '../repositories/warehouse_stock_repository.dart';
import 'report_service.dart';

class ExcelImportResult {
  final int totalRowsProcessed;
  final int rowsInserted;
  final int rowsUpdated;
  final int rowsSkipped;
  final int rowsFailed;
  final List<String> errorMessages;
  final int _rowsInsertedOrUpdatedOverride;

  ExcelImportResult({
    required this.totalRowsProcessed,
    this.rowsInserted = 0,
    this.rowsUpdated = 0,
    this.rowsSkipped = 0,
    int? rowsInsertedOrUpdated,
    required this.rowsFailed,
    required this.errorMessages,
  }) : _rowsInsertedOrUpdatedOverride = rowsInsertedOrUpdated ?? 0;

  int get rowsInsertedOrUpdated =>
      _rowsInsertedOrUpdatedOverride > 0
          ? _rowsInsertedOrUpdatedOverride
          : (rowsInserted + rowsUpdated);
  bool get isSuccess => rowsFailed == 0;
}

class ExcelService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  static String getCellAddress(int colIndex, int rowIndex) {
    String colLetter = '';
    int temp = colIndex;
    while (temp >= 0) {
      colLetter = String.fromCharCode((temp % 26) + 65) + colLetter;
      temp = (temp ~/ 26) - 1;
    }
    return '$colLetter${rowIndex + 1}';
  }

  static String getCellValueString(Data? cell) {
    if (cell == null || cell.value == null) return '';
    try {
      final val = cell.value;
      if (val == null) return '';
      return val.toString().trim();
    } catch (_) {
      return '';
    }
  }

  static String normalizeFilePath(String path) {
    var clean = path.trim();
    clean = clean.replaceAll('"', '').replaceAll("'", '');
    // Strip leading slashes/backslashes before drive letter e.g. \C:\ -> C:\
    clean = clean.replaceAll(RegExp(r'^[/\\]+'), '');
    // Strip trailing slashes/backslashes after extension e.g. .xlsx\ -> .xlsx
    clean = clean.replaceAll(RegExp(r'[/\\]+$'), '');
    if (Platform.isWindows) {
      clean = clean.replaceAll('/', '\\');
    }
    return clean;
  }

  static bool isClassEnabled(String? configuredClasses, String className) {
    if (configuredClasses == null) return true;
    final trimmed = configuredClasses.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'all') return true;
    final allowed = trimmed.split(',').map((c) => c.trim().toLowerCase()).toSet();
    return allowed.contains(className.trim().toLowerCase());
  }

  static Future<void> openFileWithSystemDefault(String filePath) async {
    final clean = normalizeFilePath(filePath);
    if (clean.isEmpty) return;
    try {
      if (Platform.isWindows) {
        final res = await Process.run('cmd.exe', ['/c', 'start', '""', clean], runInShell: true);
        if (res.exitCode != 0) {
          await Process.run('explorer.exe', [clean]);
        }
      } else if (Platform.isMacOS) {
        await Process.run('open', [clean]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [clean]);
      }
    } catch (_) {}
  }

  Future<String> saveExcelWithPicker(
    Excel excel,
    String defaultFileName,
  ) async {
    final bytes = excel.save();
    if (bytes == null) return '';

    String? savePath;
    try {
      savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Select Location to Save Excel File',
        fileName: defaultFileName,
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
    } catch (_) {}

    if (savePath == null || savePath.trim().isEmpty) {
      final tempDir = Directory.systemTemp.createTempSync('dse_excel_');
      savePath = '${tempDir.path}${Platform.pathSeparator}$defaultFileName';
    }

    if (!savePath.toLowerCase().endsWith('.xlsx')) {
      savePath = '$savePath.xlsx';
    }

    savePath = normalizeFilePath(savePath);

    try {
      final file = File(savePath);
      await file.writeAsBytes(bytes);
      return savePath;
    } catch (e) {
      final extIndex = savePath.lastIndexOf('.');
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7);
      final fallbackPath = extIndex != -1
          ? '${savePath.substring(0, extIndex)}_$timestamp${savePath.substring(extIndex)}'
          : '${savePath}_$timestamp.xlsx';

      final fallbackFile = File(fallbackPath);
      await fallbackFile.writeAsBytes(bytes);
      return fallbackPath;
    }
  }

  // ---------------------------------------------------------------------------
  // 1. STUDENT CENSUS MATRIX (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateStudentCountTemplate({
    int? schoolId,
    int? zoneId,
    int? regionId,
    List<int>? schoolIds,
    String? filterLabel,
    int? academicYearId,
    String schoolSortOrder = 'asc',
  }) async {
    final excel = Excel.createExcel();

    final Sheet sheet = excel['Student_Census_Template'];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    String sql = '''
      SELECT s.id, s.udise_code, s.name as school_name, s.management_type,
             z.id as zone_id, z.code as zone_code, z.name as zone_name,
             r.id as region_id, r.code as region_code, r.name as region_name
      FROM schools s
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
    ''';
    List<dynamic> args = [];
    List<String> whereClauses = [];

    if (schoolIds != null && schoolIds.isNotEmpty) {
      whereClauses.add('s.id IN (${schoolIds.join(",")})');
    } else if (schoolId != null) {
      whereClauses.add('s.id = ?');
      args.add(schoolId);
    } else if (zoneId != null) {
      whereClauses.add('s.zone_id = ?');
      args.add(zoneId);
    } else if (regionId != null) {
      whereClauses.add('z.region_id = ?');
      args.add(regionId);
    }

    if (whereClauses.isNotEmpty) {
      sql += ' WHERE ${whereClauses.join(" AND ")}';
    }
    final schoolOrderDirection = (schoolSortOrder.toLowerCase() == 'desc') ? 'DESC' : 'ASC';
    sql += '''
      ORDER BY 
        CASE 
          WHEN LOWER(COALESCE(r.name, '')) LIKE '%puducherry%' OR UPPER(COALESCE(r.code, '')) = 'PDY' THEN 1
          WHEN LOWER(COALESCE(r.name, '')) LIKE '%karaikal%' OR UPPER(COALESCE(r.code, '')) = 'KKL' THEN 2
          WHEN LOWER(COALESCE(r.name, '')) LIKE '%mahe%' OR UPPER(COALESCE(r.code, '')) = 'MAH' THEN 3
          WHEN LOWER(COALESCE(r.name, '')) LIKE '%yanam%' OR UPPER(COALESCE(r.code, '')) = 'YNM' THEN 4
          ELSE 5
        END,
        COALESCE(r.id, 999) ASC,
        r.name ASC,
        COALESCE(z.id, 999) ASC,
        z.code ASC,
        z.name ASC,
        s.name $schoolOrderDirection,
        s.udise_code $schoolOrderDirection
    ''';

    final schools = await db.rawQuery(sql, args);

    final sections = [
      'BOYS (OEBC)',
      'GIRLS (OEBC)',
      'BOYS (SC)',
      'GIRLS (SC)',
    ];

    for (var sec in sections) {
      // 1. Section Header Banner
      sheet.appendRow([TextCellValue(sec)]);

      // 2. Class Level Headers
      sheet.appendRow([
        TextCellValue('REGION_CODE'),
        TextCellValue('REGION_NAME'),
        TextCellValue('ZONE_CODE'),
        TextCellValue('ZONE_NAME'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('LKG'),
        TextCellValue('UKG'),
        TextCellValue('I'),
        TextCellValue('II'),
        TextCellValue('III'),
        TextCellValue('IV'),
        TextCellValue('V'),
        TextCellValue('VI'),
        TextCellValue('VII'),
        TextCellValue('VIII'),
        TextCellValue('IX'),
        TextCellValue('X'),
        TextCellValue('XI'),
        TextCellValue('XII'),
      ]);

      // 3. Existing Filtered Database Schools (if any)
      if (schools.isNotEmpty) {
        for (var school in schools) {
          final rCode = (school['region_code'] as String? ?? 'PDY').trim();
          final rName = (school['region_name'] as String? ?? 'Puducherry').trim();
          final zCode = (school['zone_code'] as String? ?? 'ZONE_I').trim();
          final zName = (school['zone_name'] as String? ?? 'Zone I').trim();
          final udise = (school['udise_code'] as String? ?? '').trim();
          final sName = (school['school_name'] as String? ?? '').trim();

          final rowCells = <CellValue>[
            TextCellValue(rCode),
            TextCellValue(rName),
            TextCellValue(zCode),
            TextCellValue(zName),
            TextCellValue(udise),
            TextCellValue(sName),
          ];
          for (int c = 1; c <= 14; c++) {
            rowCells.add(IntCellValue(0));
          }
          sheet.appendRow(rowCells);
        }
      } else {
        // Sample School Rows for each statutory region and zone
        final sampleData = [
          ['PDY', 'Puducherry', 'ZONE_I', 'Zone I', '34020100101', 'Government Primary School Puducherry'],
          ['PDY', 'Puducherry', 'ZONE_II', 'Zone II', '34020100201', 'Government Middle School Puducherry'],
          ['KKL', 'Karaikal', 'ZONE_KKL_I', 'Zone I Karaikal', '34020200101', 'Government High School Karaikal'],
          ['MAH', 'Mahe', 'ZONE_MAH_I', 'Zone I Mahe', '34020300101', 'Government Higher Secondary School Mahe'],
          ['YNM', 'Yanam', 'ZONE_YNM_I', 'Zone I Yanam', '34020400101', 'Government High School Yanam'],
        ];
        for (var s in sampleData) {
          final sRow = <CellValue>[
            TextCellValue(s[0]),
            TextCellValue(s[1]),
            TextCellValue(s[2]),
            TextCellValue(s[3]),
            TextCellValue(s[4]),
            TextCellValue(s[5]),
            IntCellValue(0), IntCellValue(0), IntCellValue(12), IntCellValue(10), IntCellValue(14),
            IntCellValue(11), IntCellValue(15), IntCellValue(13), IntCellValue(16), IntCellValue(14),
            IntCellValue(15), IntCellValue(14), IntCellValue(16), IntCellValue(15),
          ];
          sheet.appendRow(sRow);
        }
      }

      // 4. 5 Manual Blank Entry Rows for adding new schools
      for (int i = 0; i < 5; i++) {
        final blankRow = <CellValue>[
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
        ];
        for (int c = 1; c <= 14; c++) {
          blankRow.add(TextCellValue(''));
        }
        sheet.appendRow(blankRow);
      }

      // Spacer Row between sections
      sheet.appendRow([TextCellValue('')]);
    }

    String fileName = 'Student_Census_Template.xlsx';
    if (filterLabel != null && filterLabel.isNotEmpty) {
      final sanitized = filterLabel.replaceAll(RegExp(r'[^\w\s-]'), '').replaceAll(' ', '_');
      fileName = 'Student_Census_Template_${sanitized}.xlsx';
    }

    return await saveExcelWithPicker(excel, fileName);
  }

  Future<ExcelImportResult> importStudentCountsFromExcel({
    required String filePath,
    required int academicYearId,
  }) async {
    int totalProcessed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    try {
      final bytes = await File(filePath).readAsBytes();
      final excel = Excel.decodeBytes(bytes);

      final db = await _dbHelper.database;
      final schoolsRes = await db.query('schools');
      final classRes = await db.query('class_levels');
      final casteRes = await db.query('caste_categories');
      final zonesRes = await db.query('zones');
      final regionsRes = await db.query('regions');

      String normalizeStr(String input) {
        return input
            .toLowerCase()
            .replaceAll(RegExp(r'[\s\u00A0\u200B\-\_\.\,\/\(\)]+'), ' ')
            .trim();
      }

      String normalizeUdiseCode(String input) {
        return input.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      }

      final Map<String, int> udiseToSchoolId = {};
      final Map<String, int> nameToSchoolId = {};
      for (var s in schoolsRes) {
        final uCode = (s['udise_code'] as String? ?? '').trim().toLowerCase();
        final sName = (s['name'] as String? ?? '').trim().toLowerCase();
        final sId = s['id'] as int?;
        if (uCode.isNotEmpty && sId != null) {
          udiseToSchoolId[uCode] = sId;
          udiseToSchoolId[normalizeUdiseCode(uCode)] = sId;
        }
        if (sName.isNotEmpty && sId != null) {
          nameToSchoolId[sName] = sId;
          nameToSchoolId[normalizeStr(sName)] = sId;
        }
      }

      final Map<String, int> zoneCodeToId = {};
      final Map<String, int> zoneNameToId = {};
      for (var z in zonesRes) {
        final zCode = (z['code'] as String? ?? '').trim().toLowerCase();
        final zName = (z['name'] as String? ?? '').trim().toLowerCase();
        final zId = z['id'] as int?;
        if (zCode.isNotEmpty && zId != null) {
          zoneCodeToId[zCode] = zId;
          zoneCodeToId[normalizeStr(zCode)] = zId;
        }
        if (zName.isNotEmpty && zId != null) {
          zoneNameToId[zName] = zId;
          zoneNameToId[normalizeStr(zName)] = zId;
        }
      }

      final Map<String, int> regionCodeToId = {};
      final Map<String, int> regionNameToId = {};
      for (var r in regionsRes) {
        final rCode = (r['code'] as String? ?? '').trim().toLowerCase();
        final rName = (r['name'] as String? ?? '').trim().toLowerCase();
        final rId = r['id'] as int?;
        if (rCode.isNotEmpty && rId != null) {
          regionCodeToId[rCode] = rId;
          regionCodeToId[normalizeStr(rCode)] = rId;
        }
        if (rName.isNotEmpty && rId != null) {
          regionNameToId[rName] = rId;
          regionNameToId[normalizeStr(rName)] = rId;
        }
      }

      final Map<String, int> classNameToId = {};
      for (var cl in classRes) {
        final cName = (cl['name'] as String? ?? '').toLowerCase().trim();
        final cId = cl['id'] as int?;
        if (cName.isNotEmpty && cId != null) {
          classNameToId[cName] = cId;
          classNameToId[cName.replaceAll('class ', '')] = cId;
        }
      }

      int? resolveClassId(String input) {
        final raw = input.trim().toLowerCase();
        if (classNameToId.containsKey(raw)) return classNameToId[raw];
        final numOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
        if (numOnly.isNotEmpty && classNameToId.containsKey('class $numOnly')) {
          return classNameToId['class $numOnly'];
        }
        if (raw == 'lkg' || raw == 'l.k.g') return classNameToId['lkg'];
        if (raw == 'ukg' || raw == 'u.k.g') return classNameToId['ukg'];
        if (raw == 'i' || raw == '1' || raw == 'class 1' || raw == 'std 1') return classNameToId['class 1'] ?? classNameToId['1'];
        if (raw == 'ii' || raw == '2' || raw == 'class 2' || raw == 'std 2') return classNameToId['class 2'] ?? classNameToId['2'];
        if (raw == 'iii' || raw == '3' || raw == 'class 3' || raw == 'std 3') return classNameToId['class 3'] ?? classNameToId['3'];
        if (raw == 'iv' || raw == '4' || raw == 'class 4' || raw == 'std 4') return classNameToId['class 4'] ?? classNameToId['4'];
        if (raw == 'v' || raw == '5' || raw == 'class 5' || raw == 'std 5') return classNameToId['class 5'] ?? classNameToId['5'];
        if (raw == 'vi' || raw == '6' || raw == 'class 6' || raw == 'std 6') return classNameToId['class 6'] ?? classNameToId['6'];
        if (raw == 'vii' || raw == '7' || raw == 'class 7' || raw == 'std 7') return classNameToId['class 7'] ?? classNameToId['7'];
        if (raw == 'viii' || raw == '8' || raw == 'class 8' || raw == 'std 8') return classNameToId['class 8'] ?? classNameToId['8'];
        if (raw == 'ix' || raw == '9' || raw == 'class 9' || raw == 'std 9') return classNameToId['class 9'] ?? classNameToId['9'];
        if (raw == 'x' || raw == '10' || raw == 'class 10' || raw == 'std 10') return classNameToId['class 10'] ?? classNameToId['10'];
        if (raw == 'xi' || raw == '11' || raw == 'class 11' || raw == 'std 11') return classNameToId['class 11'] ?? classNameToId['11'];
        if (raw == 'xii' || raw == '12' || raw == 'class 12' || raw == 'std 12') return classNameToId['class 12'] ?? classNameToId['12'];
        return null;
      }

      final Map<String, int> casteCodeToId = {};
      for (var c in casteRes) {
        final cCode = (c['code'] as String? ?? '').toUpperCase().trim();
        final cId = c['id'] as int?;
        if (cCode.isNotEmpty && cId != null) casteCodeToId[cCode] = cId;
      }

      if (!casteCodeToId.containsKey('SC')) {
        final id = await db.insert('caste_categories', {
          'name': 'Scheduled Caste',
          'code': 'SC',
        });
        casteCodeToId['SC'] = id;
      }
      if (!casteCodeToId.containsKey('OEBC')) {
        final id = await db.insert('caste_categories', {
          'name': 'Other Economically Backward Class',
          'code': 'OEBC',
        });
        casteCodeToId['OEBC'] = id;
      }

      final int scCasteId = casteCodeToId['SC']!;
      final int oebcCasteId = casteCodeToId['OEBC']!;
      final now = DateTime.now().toIso8601String();

      // schoolId -> classId -> { 'sc_boys': X, 'sc_girls': Y, 'oebc_boys': Z, 'oebc_girls': W }
      final Map<int, Map<int, Map<String, int>>> aggregatedData = {};

      for (var table in excel.tables.keys) {
        final sheet = excel.tables[table];
        if (sheet == null || sheet.rows.isEmpty) continue;

        String activeGender = 'Boys';
        String activeCaste = 'OEBC';
        Map<int, int> colToClassId = {};
        int? regionCodeCol;
        int? regionNameCol;
        int? zoneCodeCol;
        int? zoneNameCol;
        int? udiseCodeCol;
        int? schoolNameCol;

        for (int i = 0; i < sheet.rows.length; i++) {
          try {
            final row = sheet.rows[i];
            if (row.isEmpty) continue;

            final firstCellStr = getCellValueString(row.first).trim();
            if (firstCellStr.isEmpty && row.every((c) => getCellValueString(c).trim().isEmpty)) continue;
            final upperCellStr = firstCellStr.toUpperCase().replaceAll('_', ' ');

            // 1. Detect Category Section Headers
            if (upperCellStr.contains('BOYS') && upperCellStr.contains('OEBC')) {
              activeGender = 'Boys'; activeCaste = 'OEBC'; continue;
            } else if (upperCellStr.contains('GIRLS') && upperCellStr.contains('OEBC')) {
              activeGender = 'Girls'; activeCaste = 'OEBC'; continue;
            } else if (upperCellStr.contains('BOYS') && upperCellStr.contains('SC')) {
              activeGender = 'Boys'; activeCaste = 'SC'; continue;
            } else if (upperCellStr.contains('GIRLS') && upperCellStr.contains('SC')) {
              activeGender = 'Girls'; activeCaste = 'SC'; continue;
            }

            // 2. Detect Class Header Row
            final isHeaderRow = row.any((c) {
                  final v = getCellValueString(c).toUpperCase().replaceAll('_', ' ').trim();
                  return v == 'SCHOOL NAME' || v == 'UDISE CODE' || v == 'REGION CODE' || v == 'ZONE CODE' || v == 'SCHOOL' || v == 'UDISE';
                }) ||
                row.skip(1).any((c) {
                  final v = getCellValueString(c).toUpperCase().trim();
                  return v == 'LKG' || v == 'UKG' || v == 'I' || v == 'II' || v == 'CLASS 1' || v == 'STD 1';
                });

            if (isHeaderRow) {
              colToClassId = {};
              regionCodeCol = null;
              regionNameCol = null;
              zoneCodeCol = null;
              zoneNameCol = null;
              udiseCodeCol = null;
              schoolNameCol = null;

              for (int c = 0; c < row.length; c++) {
                final rawH = getCellValueString(row[c]).toUpperCase().replaceAll('_', ' ').trim();
                if (rawH.isEmpty) continue;

                if (rawH == 'REGION CODE' || rawH == 'REGION ID' || rawH == 'REGIONCODE') {
                  regionCodeCol = c;
                } else if (rawH == 'REGION NAME' || rawH == 'REGION' || rawH == 'REGIONNAME') {
                  regionNameCol = c;
                } else if (rawH == 'ZONE CODE' || rawH == 'ZONE ID' || rawH == 'ZONECODE') {
                  zoneCodeCol = c;
                } else if (rawH == 'ZONE NAME' || rawH == 'ZONE' || rawH == 'ZONENAME') {
                  zoneNameCol = c;
                } else if (rawH == 'UDISE CODE' || rawH == 'UDISE' || rawH == 'UDISECODE' || rawH == 'SCHOOL CODE') {
                  udiseCodeCol = c;
                } else if (rawH == 'SCHOOL NAME' || rawH == 'SCHOOL' || rawH == 'SCHOOLNAME' || rawH == 'NAME OF SCHOOL') {
                  schoolNameCol = c;
                } else {
                  final cid = resolveClassId(rawH);
                  if (cid != null) {
                    colToClassId[c] = cid;
                  }
                }
              }
              continue;
            }

            // 3. Process Data Rows
            String rCodeVal = regionCodeCol != null && regionCodeCol < row.length ? getCellValueString(row[regionCodeCol]).trim() : '';
            String rNameVal = regionNameCol != null && regionNameCol < row.length ? getCellValueString(row[regionNameCol]).trim() : '';
            String zCodeVal = zoneCodeCol != null && zoneCodeCol < row.length ? getCellValueString(row[zoneCodeCol]).trim() : '';
            String zNameVal = zoneNameCol != null && zoneNameCol < row.length ? getCellValueString(row[zoneNameCol]).trim() : '';
            String udiseVal = udiseCodeCol != null && udiseCodeCol < row.length ? getCellValueString(row[udiseCodeCol]).trim() : '';
            String schoolNameVal = schoolNameCol != null && schoolNameCol < row.length ? getCellValueString(row[schoolNameCol]).trim() : '';

            // Fallback for legacy single-column format
            if (schoolNameVal.isEmpty && udiseVal.isEmpty) {
              schoolNameVal = firstCellStr;
            }
            if (schoolNameVal.isEmpty && udiseVal.isEmpty) continue;

            int? targetSchoolId;

            // a) Exact or Normalized UDISE Code Match
            if (udiseVal.isNotEmpty) {
              final normU = normalizeUdiseCode(udiseVal);
              if (udiseToSchoolId.containsKey(udiseVal.toLowerCase())) {
                targetSchoolId = udiseToSchoolId[udiseVal.toLowerCase()];
              } else if (normU.isNotEmpty && udiseToSchoolId.containsKey(normU)) {
                targetSchoolId = udiseToSchoolId[normU];
              }
            }

            // b) Exact or Normalized School Name Match
            if (targetSchoolId == null && schoolNameVal.isNotEmpty) {
              final normN = normalizeStr(schoolNameVal);
              if (nameToSchoolId.containsKey(schoolNameVal.toLowerCase())) {
                targetSchoolId = nameToSchoolId[schoolNameVal.toLowerCase()];
              } else if (normN.isNotEmpty && nameToSchoolId.containsKey(normN)) {
                targetSchoolId = nameToSchoolId[normN];
              }
            }

            // c) Hyphenated "Code - Name" or "Name - Zone"
            final combined = schoolNameVal.isNotEmpty ? schoolNameVal : udiseVal;
            if (targetSchoolId == null && combined.contains('-')) {
              final parts = combined.split('-');
              final uPart = parts[0].trim().toLowerCase();
              final nPart = parts.sublist(1).join('-').trim().toLowerCase();
              final normUPart = normalizeUdiseCode(uPart);
              final normNPart = normalizeStr(nPart);

              if (udiseToSchoolId.containsKey(uPart)) {
                targetSchoolId = udiseToSchoolId[uPart];
              } else if (normUPart.isNotEmpty && udiseToSchoolId.containsKey(normUPart)) {
                targetSchoolId = udiseToSchoolId[normUPart];
              } else if (nameToSchoolId.containsKey(nPart)) {
                targetSchoolId = nameToSchoolId[nPart];
              } else if (normNPart.isNotEmpty && nameToSchoolId.containsKey(normNPart)) {
                targetSchoolId = nameToSchoolId[normNPart];
              } else if (nameToSchoolId.containsKey(uPart)) {
                targetSchoolId = nameToSchoolId[uPart];
              }
            }

            // d) Substring / Fuzzy match on School Name
            if (targetSchoolId == null && schoolNameVal.isNotEmpty) {
              final lowerInput = schoolNameVal.toLowerCase();
              final normInput = normalizeStr(schoolNameVal);
              for (var s in schoolsRes) {
                final dbName = (s['name'] as String? ?? '').trim().toLowerCase();
                final normDbName = normalizeStr(dbName);
                final sId = s['id'] as int?;
                if (dbName.isNotEmpty && sId != null) {
                  if (dbName == lowerInput ||
                      (normInput.isNotEmpty && normDbName == normInput) ||
                      dbName.contains(lowerInput) ||
                      lowerInput.contains(dbName) ||
                      (normInput.length > 5 && normDbName.contains(normInput))) {
                    targetSchoolId = sId;
                    break;
                  }
                }
              }
            }

            // e) Auto-create school if new
            if (targetSchoolId == null) {
              int targetZoneId = 1;
              if (zCodeVal.isNotEmpty && zoneCodeToId.containsKey(zCodeVal.toLowerCase())) {
                targetZoneId = zoneCodeToId[zCodeVal.toLowerCase()]!;
              } else if (zNameVal.isNotEmpty && zoneNameToId.containsKey(zNameVal.toLowerCase())) {
                targetZoneId = zoneNameToId[zNameVal.toLowerCase()]!;
              } else if (zonesRes.isNotEmpty) {
                targetZoneId = (zonesRes.first['id'] as int? ?? 1);
              }

              final isNumericCode = RegExp(r'^\d+$').hasMatch(udiseVal.isNotEmpty ? udiseVal : schoolNameVal);
              final codeToSave = udiseVal.isNotEmpty
                  ? udiseVal
                  : (isNumericCode ? schoolNameVal : 'UDISE_${i + 1}_${DateTime.now().microsecondsSinceEpoch}');
              final nameToSave = schoolNameVal.isNotEmpty
                  ? schoolNameVal
                  : (isNumericCode ? 'School $udiseVal' : udiseVal);
              final isAided = nameToSave.toLowerCase().contains('aided') || nameToSave.toLowerCase().contains('aid');
              final mgmtToSave = isAided ? 'Government-Aided' : 'Government';

              try {
                final newSchoolId = await db.insert('schools', {
                  'zone_id': targetZoneId,
                  'name': nameToSave,
                  'udise_code': codeToSave,
                  'management_type': mgmtToSave,
                  'status': 'Active',
                  'created_at': now,
                  'updated_at': now,
                });
                targetSchoolId = newSchoolId;
                nameToSchoolId[nameToSave.toLowerCase()] = newSchoolId;
                udiseToSchoolId[codeToSave.toLowerCase()] = newSchoolId;
              } catch (_) {
                final reCheck = await db.query('schools', where: 'udise_code = ? OR name = ?', whereArgs: [codeToSave, nameToSave]);
                if (reCheck.isNotEmpty) {
                  targetSchoolId = reCheck.first['id'] as int?;
                }
              }
            }

            if (targetSchoolId == null || targetSchoolId <= 0) {
              final cellRef = getCellAddress(0, i);
              errors.add('Sheet "$table", Cell $cellRef: Could not resolve school for "${schoolNameVal.isNotEmpty ? schoolNameVal : udiseVal}"');
              failedCount++;
              continue;
            }

            // Populate class values for this school
            aggregatedData.putIfAbsent(targetSchoolId, () => {});
            final schoolBucket = aggregatedData[targetSchoolId]!;

            bool hadAnyClassValue = false;
            final isBoys = activeGender == 'Boys';
            final isSC = activeCaste == 'SC';
            final key = isSC
                ? (isBoys ? 'sc_boys' : 'sc_girls')
                : (isBoys ? 'oebc_boys' : 'oebc_girls');

            for (var entry in colToClassId.entries) {
              final colIdx = entry.key;
              final classId = entry.value;
              if (colIdx >= row.length) continue;

              final rawVal = getCellValueString(row[colIdx]).replaceAll(',', '').trim();
              final countVal = int.tryParse(rawVal) ?? 0;
              if (countVal < 0) continue;

              schoolBucket.putIfAbsent(classId, () => {
                'sc_boys': 0,
                'sc_girls': 0,
                'oebc_boys': 0,
                'oebc_girls': 0,
              });

              schoolBucket[classId]![key] = countVal;
              hadAnyClassValue = true;
            }

            if (hadAnyClassValue) {
              totalProcessed++;
            }
          } catch (err) {
            failedCount++;
            final cellRef = getCellAddress(0, i);
            errors.add('Sheet "$table", Cell $cellRef: $err');
          }
        }
      }

      // Batch save into SQLite Database inside a fast Transaction
      if (aggregatedData.isNotEmpty) {
        await db.transaction((txn) async {
          for (var schoolEntry in aggregatedData.entries) {
            final sId = schoolEntry.key;
            final classMap = schoolEntry.value;

            for (var cEntry in classMap.entries) {
              final clId = cEntry.key;
              final counts = cEntry.value;

              final scB = counts['sc_boys'] ?? 0;
              final scG = counts['sc_girls'] ?? 0;
              final oebcB = counts['oebc_boys'] ?? 0;
              final oebcG = counts['oebc_girls'] ?? 0;

              final totalB = scB + oebcB;
              final totalG = scG + oebcG;

              final exist = await txn.query(
                'student_counts',
                where: 'school_id = ? AND academic_year_id = ? AND class_level_id = ?',
                whereArgs: [sId, academicYearId, clId],
              );

              int scId = 0;
              if (exist.isNotEmpty) {
                scId = exist.first['id'] as int;
                await txn.update(
                  'student_counts',
                  {
                    'boys_count': totalB,
                    'girls_count': totalG,
                    'updated_at': now,
                  },
                  where: 'id = ?',
                  whereArgs: [scId],
                );
              } else {
                scId = await txn.insert('student_counts', {
                  'school_id': sId,
                  'academic_year_id': academicYearId,
                  'class_level_id': clId,
                  'boys_count': totalB,
                  'girls_count': totalG,
                  'created_at': now,
                  'updated_at': now,
                });
              }

              if (scId > 0) {
                // Save SC Caste Counts
                final scExist = await txn.query(
                  'caste_student_counts',
                  where: 'student_count_id = ? AND caste_category_id = ?',
                  whereArgs: [scId, scCasteId],
                );
                if (scExist.isNotEmpty) {
                  await txn.update(
                    'caste_student_counts',
                    {'boys_count': scB, 'girls_count': scG},
                    where: 'id = ?',
                    whereArgs: [scExist.first['id']],
                  );
                } else {
                  await txn.insert('caste_student_counts', {
                    'student_count_id': scId,
                    'caste_category_id': scCasteId,
                    'boys_count': scB,
                    'girls_count': scG,
                  });
                }

                // Save OEBC Caste Counts
                final oebcExist = await txn.query(
                  'caste_student_counts',
                  where: 'student_count_id = ? AND caste_category_id = ?',
                  whereArgs: [scId, oebcCasteId],
                );
                if (oebcExist.isNotEmpty) {
                  await txn.update(
                    'caste_student_counts',
                    {'boys_count': oebcB, 'girls_count': oebcG},
                    where: 'id = ?',
                    whereArgs: [oebcExist.first['id']],
                  );
                } else {
                  await txn.insert('caste_student_counts', {
                    'student_count_id': scId,
                    'caste_category_id': oebcCasteId,
                    'boys_count': oebcB,
                    'girls_count': oebcG,
                  });
                }
              }
              successCount++;
            }
          }
        });
      }
    } catch (e) {
      failedCount++;
      errors.add('Excel File Error: $e');
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportStudentCountsToExcel(
    int academicYearId, {
    int? schoolId,
    String schoolSortOrder = 'asc',
  }) async {
    final reportService = ReportService();
    final matrixReport = await reportService.generateSplittedMatrixReport(
      academicYearId,
      reportTitle: 'Uniform Distribution Management System | Admin DMS',
      code: 'Official_DMS_Matrix_Export',
      includeUniformDetails: true,
    );

    final excel = Excel.createExcel();
    final Sheet matrixSheet = excel['Official_DMS_Matrix_Export'];
    excel.delete('Sheet1');

    // Row 1: Title Banner
    matrixSheet.appendRow([TextCellValue(matrixReport.title)]);
    // Row 2: Headers
    matrixSheet.appendRow(
      matrixReport.headers.map((h) => TextCellValue(h)).toList(),
    );

    // Rows: Sections & Matrix values
    for (var r in matrixReport.rows) {
      final cellValues = <CellValue>[];
      for (int i = 0; i < r.cells.length; i++) {
        final cellStr = r.cells[i].trim();
        if (cellStr.isEmpty) {
          cellValues.add(TextCellValue(''));
        } else {
          final intVal = int.tryParse(cellStr);
          final doubleVal = double.tryParse(cellStr);
          if (intVal != null) {
            cellValues.add(IntCellValue(intVal));
          } else if (doubleVal != null) {
            cellValues.add(DoubleCellValue(doubleVal));
          } else {
            cellValues.add(TextCellValue(cellStr));
          }
        }
      }
      matrixSheet.appendRow(cellValues);
    }

    // Sheet 2: School Level Granular Census Details
    final Sheet detailSheet = excel['School_Level_Census_Details'];
    detailSheet.appendRow([
      TextCellValue('Region Name'),
      TextCellValue('Zone Name'),
      TextCellValue('UDISE Code'),
      TextCellValue('School Name'),
      TextCellValue('Class Level'),
      TextCellValue('SC Boys'),
      TextCellValue('SC Girls'),
      TextCellValue('OEBC Boys'),
      TextCellValue('OEBC Girls'),
      TextCellValue('Total Boys'),
      TextCellValue('Total Girls'),
      TextCellValue('Total Enrolled'),
    ]);

    final db = await _dbHelper.database;
    final schoolOrderDirection = (schoolSortOrder.toLowerCase() == 'desc') ? 'DESC' : 'ASC';
    String sql = '''
      SELECT s.udise_code, s.name as school_name, z.name as zone_name, r.name as region_name,
             cl.name as class_name, sc.id as sc_id, sc.boys_count, sc.girls_count
      FROM student_counts sc
      JOIN schools s ON sc.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      JOIN class_levels cl ON sc.class_level_id = cl.id
      WHERE sc.academic_year_id = ?
    ''';
    List<dynamic> args = [academicYearId];
    if (schoolId != null) {
      sql += ' AND sc.school_id = ?';
      args.add(schoolId);
    }
    sql += ' ORDER BY r.name ASC, z.name ASC, s.name $schoolOrderDirection, cl.display_order ASC';

    final res = await db.rawQuery(sql, args);

    final castes = await db.query('caste_categories');
    int? scCasteId;
    int? oebcCasteId;
    for (var c in castes) {
      final code = (c['code'] as String).toUpperCase().trim();
      if (code == 'SC') scCasteId = c['id'] as int;
      if (code == 'OEBC') oebcCasteId = c['id'] as int;
    }

    for (var r in res) {
      final scTableId = r['sc_id'] as int;
      final boys = r['boys_count'] as int;
      final girls = r['girls_count'] as int;

      int scB = 0, scG = 0, oebcB = 0, oebcG = 0;
      final casteCounts = await db.query(
        'caste_student_counts',
        where: 'student_count_id = ?',
        whereArgs: [scTableId],
      );
      for (var cc in casteCounts) {
        final cId = cc['caste_category_id'] as int;
        if (cId == scCasteId) {
          scB = (cc['boys_count'] as int?) ?? 0;
          scG = (cc['girls_count'] as int?) ?? 0;
        } else if (cId == oebcCasteId) {
          oebcB = (cc['boys_count'] as int?) ?? 0;
          oebcG = (cc['girls_count'] as int?) ?? 0;
        }
      }

      detailSheet.appendRow([
        TextCellValue(r['region_name'] as String? ?? ''),
        TextCellValue(r['zone_name'] as String? ?? ''),
        TextCellValue(r['udise_code'] as String? ?? ''),
        TextCellValue(r['school_name'] as String? ?? ''),
        TextCellValue(r['class_name'] as String? ?? ''),
        IntCellValue(scB),
        IntCellValue(scG),
        IntCellValue(oebcB),
        IntCellValue(oebcG),
        IntCellValue(boys),
        IntCellValue(girls),
        IntCellValue(boys + girls),
      ]);
    }

    return await saveExcelWithPicker(
      excel,
      'Official_DMS_Student_Census_Export.xlsx',
    );
  }

  // ---------------------------------------------------------------------------
  // 2. SCHOOL DIRECTORY (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  // ---------------------------------------------------------------------------
  // 2. SCHOOL DIRECTORY (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateSchoolsTemplate() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Schools_Template'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('UDISE_CODE'),
      TextCellValue('SCHOOL_NAME'),
      TextCellValue('ZONE_CODE'),
      TextCellValue('MANAGEMENT_TYPE'),
      TextCellValue('HEADMASTER_NAME'),
      TextCellValue('PHONE'),
      TextCellValue('PINCODE'),
      TextCellValue('UNIFORM_ENABLED'),
      TextCellValue('UNIFORM_CLASSES'),
      TextCellValue('NCERT_ENABLED'),
      TextCellValue('NCERT_CLASSES'),
      TextCellValue('SAMACHEER_ENABLED'),
      TextCellValue('SAMACHEER_CLASSES'),
      TextCellValue('CURSIVE_NOTEBOOK_ENABLED'),
      TextCellValue('CURSIVE_NOTEBOOK_CLASSES'),
      TextCellValue('EXERCISE_NOTEBOOK_ENABLED'),
      TextCellValue('EXERCISE_NOTEBOOK_CLASSES'),
    ]);

    final db = await _dbHelper.database;
    const sql = '''
      SELECT s.*, z.code as zone_code,
             b.uniform_enabled, b.uniform_classes,
             b.ncert_enabled, b.ncert_classes,
             b.samacheer_enabled, b.samacheer_classes,
             b.cursive_notebook_enabled, b.cursive_notebook_classes,
             b.exercise_notebook_enabled, b.exercise_notebook_classes
      FROM schools s
      JOIN zones z ON s.zone_id = z.id
      LEFT JOIN school_benefit_settings b ON s.id = b.school_id
      ORDER BY s.id ASC
    ''';
    final existingSchools = await db.rawQuery(sql);

    if (existingSchools.isNotEmpty) {
      for (var s in existingSchools) {
        sheet.appendRow([
          TextCellValue(s['udise_code'] as String),
          TextCellValue(s['name'] as String),
          TextCellValue(s['zone_code'] as String),
          TextCellValue(s['management_type'] as String? ?? 'Government'),
          TextCellValue(s['headmaster_name'] as String? ?? '—'),
          TextCellValue(s['phone'] as String? ?? '—'),
          TextCellValue(s['address'] as String? ?? '—'),
          IntCellValue(s['uniform_enabled'] as int? ?? 1),
          TextCellValue(
            s['uniform_classes'] as String? ??
                'Class 1, Class 2, Class 3, Class 4, Class 5, Class 6, Class 7, Class 8',
          ),
          IntCellValue(s['ncert_enabled'] as int? ?? 1),
          TextCellValue(
            s['ncert_classes'] as String? ??
                'Class 6, Class 7, Class 8, Class 9, Class 10, Class 11, Class 12',
          ),
          IntCellValue(s['samacheer_enabled'] as int? ?? 1),
          TextCellValue(
            s['samacheer_classes'] as String? ??
                'Class 1, Class 2, Class 3, Class 4, Class 5, Class 6, Class 7, Class 8, Class 9, Class 10',
          ),
          IntCellValue(s['cursive_notebook_enabled'] as int? ?? 1),
          TextCellValue(
            s['cursive_notebook_classes'] as String? ??
                'Class 1, Class 2, Class 3, Class 4, Class 5',
          ),
          IntCellValue(s['exercise_notebook_enabled'] as int? ?? 1),
          TextCellValue(
            s['exercise_notebook_classes'] as String? ??
                'Class 6, Class 7, Class 8, Class 9, Class 10',
          ),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('33010100999'),
        TextCellValue('Government High School'),
        TextCellValue('ZONE_NORTH_1'),
        TextCellValue('Government'),
        TextCellValue('Dr. K. Raman'),
        TextCellValue('9876543210'),
        TextCellValue('605001'),
        IntCellValue(1),
        TextCellValue(
          'Class 1, Class 2, Class 3, Class 4, Class 5, Class 6, Class 7, Class 8',
        ),
        IntCellValue(1),
        TextCellValue(
          'Class 6, Class 7, Class 8, Class 9, Class 10, Class 11, Class 12',
        ),
        IntCellValue(1),
        TextCellValue(
          'Class 1, Class 2, Class 3, Class 4, Class 5, Class 6, Class 7, Class 8, Class 9, Class 10',
        ),
        IntCellValue(1),
        TextCellValue('Class 1, Class 2, Class 3, Class 4, Class 5'),
        IntCellValue(1),
        TextCellValue('Class 6, Class 7, Class 8, Class 9, Class 10'),
      ]);
    }

    return await saveExcelWithPicker(excel, 'Schools_Import_Template.xlsx');
  }

  Future<ExcelImportResult> importSchoolsFromExcel(
    String filePath, {
    String duplicateMode = 'update', // 'update', 'skip', 'import_new'
  }) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int totalProcessed = 0;
    int insertedCount = 0;
    int updatedCount = 0;
    int skippedCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    final db = await _dbHelper.database;
    final zonesRes = await db.query('zones');

    final Map<String, int> zoneCodeToId = {};
    for (var z in zonesRes) {
      final zCode = (z['code'] as String? ?? '').toUpperCase().trim();
      final zId = z['id'] as int?;
      if (zCode.isNotEmpty && zId != null) zoneCodeToId[zCode] = zId;
    }

    final defaultZoneId =
        zonesRes.isNotEmpty ? zonesRes.first['id'] as int : 1;
    final now = DateTime.now().toIso8601String();

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      // Detect header row index mapping
      final Map<String, int> colMap = {};
      final headerRow = sheet.rows.first;
      for (int c = 0; c < headerRow.length; c++) {
        final val = headerRow[c]?.value?.toString().trim().toUpperCase() ?? '';
        if (val.isNotEmpty) {
          colMap[val] = c;
        }
      }

      int getColIdx(List<String> candidates, int fallbackIdx) {
        for (var cand in candidates) {
          if (colMap.containsKey(cand)) return colMap[cand]!;
        }
        return fallbackIdx;
      }

      final hasMgmtHeader = colMap.containsKey('MANAGEMENT_TYPE') ||
          colMap.containsKey('MANAGEMENT TYPE') ||
          colMap.containsKey('MANAGEMENT') ||
          colMap.containsKey('SCHOOL_MANAGEMENT_TYPE');

      final udiseIdx = getColIdx(['UDISE_CODE', 'UDISE CODE', 'UDISE'], 0);
      final nameIdx = getColIdx(['SCHOOL_NAME', 'SCHOOL NAME', 'NAME'], 1);
      final zCodeIdx = getColIdx(['ZONE_CODE', 'ZONE CODE', 'ZONE'], 2);

      final mgmtIdx = hasMgmtHeader
          ? getColIdx(['MANAGEMENT_TYPE', 'MANAGEMENT TYPE', 'MANAGEMENT', 'SCHOOL_MANAGEMENT_TYPE'], 3)
          : -1;

      final offset = (hasMgmtHeader || mgmtIdx == 3) ? 1 : 0;
      final hmNameIdx = getColIdx(['HEADMASTER_NAME', 'HEADMASTER NAME', 'HEADMASTER', 'HM NAME'], 3 + offset);
      final phoneIdx = getColIdx(['PHONE', 'MOBILE', 'CONTACT'], 4 + offset);
      final addressIdx = getColIdx(['PINCODE', 'ADDRESS', 'LOCATION'], 5 + offset);

      final uEnableIdx = getColIdx(['UNIFORM_ENABLED', 'UNIFORM ENABLED'], 6 + offset);
      final uClassesIdx = getColIdx(['UNIFORM_CLASSES', 'UNIFORM CLASSES'], 7 + offset);

      final nEnableIdx = getColIdx(['NCERT_ENABLED', 'NCERT ENABLED'], 8 + offset);
      final nClassesIdx = getColIdx(['NCERT_CLASSES', 'NCERT CLASSES'], 9 + offset);

      final sEnableIdx = getColIdx(['SAMACHEER_ENABLED', 'SAMACHEER ENABLED'], 10 + offset);
      final sClassesIdx = getColIdx(['SAMACHEER_CLASSES', 'SAMACHEER CLASSES'], 11 + offset);

      final cursEnableIdx = getColIdx(['CURSIVE_NOTEBOOK_ENABLED', 'CURSIVE NOTEBOOK ENABLED'], 12 + offset);
      final cursClassesIdx = getColIdx(['CURSIVE_NOTEBOOK_CLASSES', 'CURSIVE NOTEBOOK CLASSES'], 13 + offset);

      final exeEnableIdx = getColIdx(['EXERCISE_NOTEBOOK_ENABLED', 'EXERCISE NOTEBOOK ENABLED'], 14 + offset);
      final exeClassesIdx = getColIdx(['EXERCISE_NOTEBOOK_CLASSES', 'EXERCISE NOTEBOOK CLASSES'], 15 + offset);

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        totalProcessed++;
        final udise = udiseIdx < row.length ? (row[udiseIdx]?.value?.toString().trim() ?? '') : '';
        final name = nameIdx < row.length ? (row[nameIdx]?.value?.toString().trim() ?? '') : '';
        final zCode = zCodeIdx < row.length ? (row[zCodeIdx]?.value?.toString().trim().toUpperCase() ?? '') : '';

        String mgmtType = 'Government';
        if (mgmtIdx != -1 && mgmtIdx < row.length) {
          final rawMgmt = row[mgmtIdx]?.value?.toString().trim() ?? '';
          if (rawMgmt.isNotEmpty) {
            final lowerMgmt = rawMgmt.toLowerCase();
            if (lowerMgmt.contains('aided') || lowerMgmt.contains('aid')) {
              mgmtType = 'Government-Aided';
            } else {
              mgmtType = 'Government';
            }
          }
        } else if (name.toLowerCase().contains('aided')) {
          mgmtType = 'Government-Aided';
        }

        final hmName = hmNameIdx < row.length ? row[hmNameIdx]?.value?.toString().trim() : null;
        final phone = phoneIdx < row.length ? row[phoneIdx]?.value?.toString().trim() : null;
        final address = addressIdx < row.length ? row[addressIdx]?.value?.toString().trim() : null;

        final uEnable = uEnableIdx < row.length ? (int.tryParse(row[uEnableIdx]?.value?.toString() ?? '1') ?? 1) : 1;
        final uClasses = uClassesIdx < row.length ? row[uClassesIdx]?.value?.toString().trim() : null;

        final nEnable = nEnableIdx < row.length ? (int.tryParse(row[nEnableIdx]?.value?.toString() ?? '1') ?? 1) : 1;
        final nClasses = nClassesIdx < row.length ? row[nClassesIdx]?.value?.toString().trim() : null;

        final sEnable = sEnableIdx < row.length ? (int.tryParse(row[sEnableIdx]?.value?.toString() ?? '1') ?? 1) : 1;
        final sClasses = sClassesIdx < row.length ? row[sClassesIdx]?.value?.toString().trim() : null;

        final cursEnable = cursEnableIdx < row.length ? (int.tryParse(row[cursEnableIdx]?.value?.toString() ?? '1') ?? 1) : 1;
        final cursClasses = cursClassesIdx < row.length ? row[cursClassesIdx]?.value?.toString().trim() : null;

        final exeEnable = exeEnableIdx < row.length ? (int.tryParse(row[exeEnableIdx]?.value?.toString() ?? '1') ?? 1) : 1;
        final exeClasses = exeClassesIdx < row.length ? row[exeClassesIdx]?.value?.toString().trim() : null;

        if (udise.isEmpty || name.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: UDISE Code and School Name are mandatory.');
          continue;
        }

        final zoneId = zoneCodeToId[zCode] ?? defaultZoneId;

        try {
          await db.transaction((txn) async {
            final exist = await txn.query(
              'schools',
              where: 'udise_code = ?',
              whereArgs: [udise],
            );

            int sId = 0;
            if (exist.isNotEmpty) {
              if (duplicateMode == 'skip') {
                skippedCount++;
                return;
              } else if (duplicateMode == 'import_new') {
                final newUdise = '${udise}_NEW_${i + 1}';
                sId = await txn.insert('schools', {
                  'zone_id': zoneId,
                  'name': '$name (New)',
                  'udise_code': newUdise,
                  'management_type': mgmtType,
                  'address': address,
                  'headmaster_name': hmName,
                  'phone': phone,
                  'status': 'Active',
                  'created_at': now,
                  'updated_at': now,
                });
                insertedCount++;
              } else {
                // Default: Update Existing
                sId = exist.first['id'] as int;
                await txn.update(
                  'schools',
                  {
                    'zone_id': zoneId,
                    'name': name,
                    'management_type': mgmtType,
                    'address': address,
                    'headmaster_name': hmName,
                    'phone': phone,
                    'updated_at': now,
                  },
                  where: 'id = ?',
                  whereArgs: [sId],
                );
                updatedCount++;
              }
            } else {
              sId = await txn.insert('schools', {
                'zone_id': zoneId,
                'name': name,
                'udise_code': udise,
                'management_type': mgmtType,
                'address': address,
                'headmaster_name': hmName,
                'phone': phone,
                'status': 'Active',
                'created_at': now,
                'updated_at': now,
              });
              insertedCount++;
            }

            final sbsExist = await txn.query(
              'school_benefit_settings',
              where: 'school_id = ?',
              whereArgs: [sId],
            );
            if (sbsExist.isNotEmpty) {
              await txn.update(
                'school_benefit_settings',
                {
                  'uniform_enabled': uEnable,
                  'uniform_classes': uClasses,
                  'ncert_enabled': nEnable,
                  'ncert_classes': nClasses,
                  'samacheer_enabled': sEnable,
                  'samacheer_classes': sClasses,
                  'cursive_notebook_enabled': cursEnable,
                  'cursive_notebook_classes': cursClasses,
                  'exercise_notebook_enabled': exeEnable,
                  'exercise_notebook_classes': exeClasses,
                },
                where: 'school_id = ?',
                whereArgs: [sId],
              );
            } else {
              await txn.insert('school_benefit_settings', {
                'school_id': sId,
                'uniform_enabled': uEnable,
                'uniform_classes': uClasses,
                'ncert_enabled': nEnable,
                'ncert_classes': nClasses,
                'samacheer_enabled': sEnable,
                'samacheer_classes': sClasses,
                'cursive_notebook_enabled': cursEnable,
                'cursive_notebook_classes': cursClasses,
                'exercise_notebook_enabled': exeEnable,
                'exercise_notebook_classes': exeClasses,
              });
            }
          });
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1} ($name): Import failed ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInserted: insertedCount,
      rowsUpdated: updatedCount,
      rowsSkipped: skippedCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportSchoolsToExcel() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT s.udise_code, s.name as school_name, z.name as zone_name, r.name as region_name,
             s.headmaster_name, s.phone, s.address as pincode,
             sbs.uniform_enabled, sbs.uniform_classes,
             sbs.ncert_enabled, sbs.ncert_classes,
             sbs.samacheer_enabled, sbs.samacheer_classes,
             sbs.cursive_notebook_enabled, sbs.cursive_notebook_classes,
             sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes
      FROM schools s
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      ORDER BY s.name ASC
    ''';

    final res = await db.rawQuery(sql);

    final excel = Excel.createExcel();
    final Sheet sheet = excel['School_Directory_Export'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('UDISE Code'),
      TextCellValue('School Name'),
      TextCellValue('Zone'),
      TextCellValue('Region'),
      TextCellValue('Headmaster'),
      TextCellValue('Phone'),
      TextCellValue('Pincode'),
      TextCellValue('Uniform Scheme'),
      TextCellValue('Uniform Classes'),
      TextCellValue('NCERT Scheme'),
      TextCellValue('NCERT Classes'),
      TextCellValue('Samacheer Scheme'),
      TextCellValue('Samacheer Classes'),
      TextCellValue('Cursive Notebook Scheme'),
      TextCellValue('Cursive Notebook Classes'),
      TextCellValue('Exercise Notebook Scheme'),
      TextCellValue('Exercise Notebook Classes'),
    ]);

    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['udise_code'] as String),
        TextCellValue(r['school_name'] as String),
        TextCellValue(r['zone_name'] as String),
        TextCellValue(r['region_name'] as String),
        TextCellValue(r['headmaster_name'] as String? ?? '—'),
        TextCellValue(r['phone'] as String? ?? '—'),
        TextCellValue(r['pincode'] as String? ?? '—'),
        TextCellValue(
          (r['uniform_enabled'] as int? ?? 1) == 1 ? 'Active' : 'Disabled',
        ),
        TextCellValue(r['uniform_classes'] as String? ?? 'All'),
        TextCellValue(
          (r['ncert_enabled'] as int? ?? 1) == 1 ? 'Active' : 'Disabled',
        ),
        TextCellValue(r['ncert_classes'] as String? ?? 'All'),
        TextCellValue(
          (r['samacheer_enabled'] as int? ?? 1) == 1 ? 'Active' : 'Disabled',
        ),
        TextCellValue(r['samacheer_classes'] as String? ?? 'All'),
        TextCellValue(
          (r['cursive_notebook_enabled'] as int? ?? 1) == 1
              ? 'Active'
              : 'Disabled',
        ),
        TextCellValue(r['cursive_notebook_classes'] as String? ?? 'All'),
        TextCellValue(
          (r['exercise_notebook_enabled'] as int? ?? 1) == 1
              ? 'Active'
              : 'Disabled',
        ),
        TextCellValue(r['exercise_notebook_classes'] as String? ?? 'All'),
      ]);
    }

    return await saveExcelWithPicker(excel, 'School_Directory_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 3. UNIFORM ITEM MASTER (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateUniformItemsTemplate() async {
    await _dbHelper.ensureUniformSchemaPublic();
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Uniform_Items_Template'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('ITEM_CODE'),
      TextCellValue('ITEM_NAME'),
      TextCellValue('ITEM_TYPE'), // 'Garment', 'Shoe', 'Bag'
      TextCellValue('UNIT'),
      TextCellValue('RATE_OR_PRICE'),
      TextCellValue('DESCRIPTION'),
    ]);

    final db = await _dbHelper.database;
    final existingData = await db.query(
      'uniform_items',
      orderBy: 'id ASC',
      limit: 20,
    );

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        final rate = (r['rate_per_meter'] as num?)?.toDouble() ?? 0.0;
        sheet.appendRow([
          TextCellValue(r['code'] as String),
          TextCellValue(r['name'] as String),
          TextCellValue((r['item_type'] as String?) ?? 'Garment'),
          TextCellValue(r['unit'] as String),
          DoubleCellValue(rate),
          TextCellValue(r['description'] as String? ?? '—'),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('UNI_SHIRT'),
        TextCellValue('Half Sleeve Shirt'),
        TextCellValue('Garment'),
        TextCellValue('Meters'),
        DoubleCellValue(61.81),
        TextCellValue('Standard Blue Uniform Shirt'),
      ]);
      sheet.appendRow([
        TextCellValue('SHOE_OXFORD'),
        TextCellValue('Black Oxford School Shoes'),
        TextCellValue('Shoe'),
        TextCellValue('Pairs'),
        DoubleCellValue(350.0),
        TextCellValue('Boys/Girls Standard School Shoes'),
      ]);
      sheet.appendRow([
        TextCellValue('BAG_BACKPACK'),
        TextCellValue('School Backpack Waterproof'),
        TextCellValue('Bag'),
        TextCellValue('Pieces'),
        DoubleCellValue(450.0),
        TextCellValue('Primary School Backpack'),
      ]);
    }

    return await saveExcelWithPicker(excel, 'Uniform_Items_Template.xlsx');
  }

  Future<ExcelImportResult> importUniformItemsFromExcel(String filePath) async {
    await _dbHelper.ensureUniformSchemaPublic();
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int totalProcessed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    final db = await _dbHelper.database;

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        totalProcessed++;
        final code = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final name = row.length > 1
            ? row[1]?.value?.toString().trim() ?? ''
            : '';

        String itemType = 'Garment';
        String unit = 'Meters';
        double ratePerMeter = 0.0;
        String? desc;

        if (row.length >= 6) {
          itemType = row[2]?.value?.toString().trim() ?? 'Garment';
          unit = row[3]?.value?.toString().trim() ?? 'Meters';
          final rateVal = row[4]?.value?.toString().replaceAll('₹', '').replaceAll(',', '').trim();
          ratePerMeter = double.tryParse(rateVal ?? '') ?? 0.0;
          desc = row[5]?.value?.toString().trim();
        } else if (row.length == 5) {
          final c2 = row[2]?.value?.toString().trim() ?? '';
          if (['garment', 'shoe', 'bag'].contains(c2.toLowerCase())) {
            itemType = c2;
            unit = row[3]?.value?.toString().trim() ?? 'Meters';
            final rateVal = row[4]?.value?.toString().replaceAll('₹', '').replaceAll(',', '').trim();
            ratePerMeter = double.tryParse(rateVal ?? '') ?? 0.0;
          } else {
            unit = c2;
            final rateVal = row[3]?.value?.toString().replaceAll('₹', '').replaceAll(',', '').trim();
            ratePerMeter = double.tryParse(rateVal ?? '') ?? 0.0;
            desc = row[4]?.value?.toString().trim();
          }
        } else if (row.length == 4) {
          unit = row[2]?.value?.toString().trim() ?? 'Meters';
          final rateVal = row[3]?.value?.toString().replaceAll('₹', '').replaceAll(',', '').trim();
          ratePerMeter = double.tryParse(rateVal ?? '') ?? 0.0;
        }

        if (code.isEmpty || name.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: Code and Name are required.');
          continue;
        }

        try {
          final exist = await db.query(
            'uniform_items',
            where: 'code = ?',
            whereArgs: [code],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'uniform_items',
              {
                'name': name,
                'item_type': itemType,
                'unit': unit,
                'rate_per_meter': ratePerMeter,
                'description': desc,
              },
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('uniform_items', {
              'code': code,
              'name': name,
              'item_type': itemType,
              'unit': unit,
              'rate_per_meter': ratePerMeter,
              'description': desc,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportUniformItemsToExcel() async {
    await _dbHelper.ensureUniformSchemaPublic();
    final db = await _dbHelper.database;
    final res = await db.query('uniform_items', orderBy: 'id ASC');

    final excel = Excel.createExcel();
    final Sheet sheet = excel['Uniform_Items_Export'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('Item Code'),
      TextCellValue('Item Name'),
      TextCellValue('Category'),
      TextCellValue('Unit'),
      TextCellValue('Price / Rate (₹)'),
      TextCellValue('Description'),
    ]);

    for (var r in res) {
      final rate = (r['rate_per_meter'] as num?)?.toDouble() ?? 0.0;
      sheet.appendRow([
        TextCellValue(r['code'] as String),
        TextCellValue(r['name'] as String),
        TextCellValue((r['item_type'] as String?) ?? 'Garment'),
        TextCellValue(r['unit'] as String),
        DoubleCellValue(rate),
        TextCellValue(r['description'] as String? ?? '—'),
      ]);
    }

    return await saveExcelWithPicker(excel, 'Uniform_Items_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 4. TEXTBOOK MASTER CATALOG (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateTextbooksTemplate({String? syllabusFilter}) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final excel = Excel.createExcel();
    final sheetName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Template'
        : 'Textbooks_Template';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('BOOK_CODE'),
      TextCellValue('BOOK_NAME'),
      TextCellValue('SYLLABUS'),
      TextCellValue('APPLICABLE_CLASSES'),
      TextCellValue('SUBJECT'),
      TextCellValue('MEDIUM'),
      TextCellValue('UNIT_RATE'),
      TextCellValue('IS_ELECTIVE'),
      // Per-region elective counts (cols 8–23)
      TextCellValue('PUDUCHERRY_11'),
      TextCellValue('PUDUCHERRY_11ACC'),
      TextCellValue('PUDUCHERRY_12'),
      TextCellValue('PUDUCHERRY_12ACC'),
      TextCellValue('KARAIKAL_11'),
      TextCellValue('KARAIKAL_11ACC'),
      TextCellValue('KARAIKAL_12'),
      TextCellValue('KARAIKAL_12ACC'),
      TextCellValue('MAHE_11'),
      TextCellValue('MAHE_11ACC'),
      TextCellValue('MAHE_12'),
      TextCellValue('MAHE_12ACC'),
      TextCellValue('YANAM_11'),
      TextCellValue('YANAM_11ACC'),
      TextCellValue('YANAM_12'),
      TextCellValue('YANAM_12ACC'),
      TextCellValue('CROSS_SYLLABUS_ALLOWED'),
    ]);

    final db = await _dbHelper.database;
    String sql = '''
      SELECT t.*, cl.name as class_name
      FROM textbooks t
      JOIN class_levels cl ON t.class_level_id = cl.id
    ''';
    List<dynamic> args = [];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      sql += ' WHERE t.syllabus = ?';
      args.add(syllabusFilter);
    }
    sql += ' ORDER BY cl.display_order ASC, t.name ASC LIMIT 30';

    final existingData = await db.rawQuery(sql, args);

    const _tbRegions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    const _tbRegionKeys = ['class_11', 'class_11_acc', 'class_12', 'class_12_acc'];

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        final isCross = (r['cross_syllabus_allowed'] as int? ?? 0) == 1;
        final isElec = (r['is_elective'] as int? ?? 0) == 1;
        final appClasses = (r['applicable_classes'] as String?) ?? (r['class_name'] as String);
        // Parse region counts JSON
        Map<String, Map<String, int>> regionMap = {};
        if (isElec) {
          final jsonStr = r['elective_region_counts'] as String?;
          if (jsonStr != null && jsonStr.isNotEmpty) {
            try {
              final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
              decoded.forEach((reg, val) {
                if (val is Map<String, dynamic>) {
                  regionMap[reg] = {
                    'class_11': (val['class_11'] as num? ?? 0).toInt(),
                    'class_11_acc': (val['class_11_acc'] as num? ?? 0).toInt(),
                    'class_12': (val['class_12'] as num? ?? 0).toInt(),
                    'class_12_acc': (val['class_12_acc'] as num? ?? 0).toInt(),
                  };
                }
              });
            } catch (_) {}
          }
          if (regionMap.isEmpty) {
            regionMap['Puducherry'] = {
              'class_11': (r['class_11_count'] as int? ?? 0),
              'class_11_acc': (r['class_11_acc_count'] as int? ?? 0),
              'class_12': (r['class_12_count'] as int? ?? 0),
              'class_12_acc': (r['class_12_acc_count'] as int? ?? 0),
            };
          }
        }
        final List<CellValue> regionCells = [];
        for (var reg in _tbRegions) {
          for (var key in _tbRegionKeys) {
            regionCells.add(IntCellValue(regionMap[reg]?[key] ?? 0));
          }
        }
        sheet.appendRow([
          TextCellValue(r['code'] as String),
          TextCellValue(r['name'] as String),
          TextCellValue(r['syllabus'] as String),
          TextCellValue(appClasses),
          TextCellValue(r['subject'] as String),
          TextCellValue(r['medium'] as String),
          DoubleCellValue((r['rate'] as num).toDouble()),
          TextCellValue(isElec ? 'YES' : 'NO'),
          ...regionCells,
          TextCellValue(isCross ? 'YES' : 'NO'),
        ]);
      }
    } else {
      if (syllabusFilter == 'Samacheer') {
        sheet.appendRow([
          TextCellValue('SAM_TAM_C6'),
          TextCellValue('Tamil Language Primer Class 6-8'),
          TextCellValue('Samacheer'),
          TextCellValue('Class 6, Class 7, Class 8'),
          TextCellValue('Tamil'),
          TextCellValue('Tamil'),
          DoubleCellValue(45.0),
          TextCellValue('NO'),
          // 16 zeros
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          TextCellValue('YES'),
        ]);
        sheet.appendRow([
          TextCellValue('SAM_HIST_C11'),
          TextCellValue('Higher Secondary History Part 1'),
          TextCellValue('Samacheer'),
          TextCellValue('Class 11, Class 11 (Acc), Class 12, Class 12 (Acc)'),
          TextCellValue('History'),
          TextCellValue('English'),
          DoubleCellValue(65.0),
          TextCellValue('YES'),
          // Puducherry sample
          IntCellValue(55), IntCellValue(35), IntCellValue(48), IntCellValue(30),
          // Others zero
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          TextCellValue('NO'),
        ]);
      } else {
        sheet.appendRow([
          TextCellValue('NCERT_MATH_C1'),
          TextCellValue('Mathematics Part 1'),
          TextCellValue('NCERT'),
          TextCellValue('Class 1'),
          TextCellValue('Mathematics'),
          TextCellValue('English'),
          DoubleCellValue(50.0),
          TextCellValue('NO'),
          // 16 zeros
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
          TextCellValue('NO'),
        ]);
      }
    }

    final fileName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Textbooks_Template.xlsx'
        : 'Textbooks_Import_Template.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  Future<ExcelImportResult> importTextbooksFromExcel(String filePath) async {
    await _dbHelper.ensureTextbookConfigSchemaPublic();
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];

    final db = await _dbHelper.database;
    final classRes = await db.query('class_levels');

    final Map<String, int> classNameToId = {};
    final Map<int, String> idToClassName = {};

    String normalizeClassKey(String input) {
      return input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    }

    for (var cl in classRes) {
      final cName = (cl['name'] as String).trim();
      final cId = cl['id'] as int;
      final cLower = cName.toLowerCase();
      classNameToId[cLower] = cId;
      classNameToId[normalizeClassKey(cName)] = cId;
      idToClassName[cId] = cName;

      final numStr = cLower.replaceAll(RegExp(r'[^0-9]'), '');
      if (numStr.isNotEmpty) {
        classNameToId[numStr] = cId;
        classNameToId['class $numStr'] = cId;
        classNameToId['class$numStr'] = cId;
        classNameToId['std $numStr'] = cId;
        classNameToId['std$numStr'] = cId;
        classNameToId['standard $numStr'] = cId;
      }
      if (cLower.contains('lkg') || cLower.contains('pre-primary 1') || cLower == 'pp1') {
        classNameToId['lkg'] = cId;
        classNameToId['pp1'] = cId;
        classNameToId['preprimary1'] = cId;
      }
      if (cLower.contains('ukg') || cLower.contains('pre-primary 2') || cLower == 'pp2') {
        classNameToId['ukg'] = cId;
        classNameToId['pp2'] = cId;
        classNameToId['preprimary2'] = cId;
      }
      if (cLower.contains('11') && (cLower.contains('acc') || cLower.contains('account'))) {
        classNameToId['class 11 (acc)'] = cId;
        classNameToId['class 11 acc'] = cId;
        classNameToId['class11acc'] = cId;
        classNameToId['11 acc'] = cId;
        classNameToId['11acc'] = cId;
        classNameToId['11(acc)'] = cId;
        classNameToId['xi acc'] = cId;
        classNameToId['xi (acc)'] = cId;
      } else if (cLower.contains('11')) {
        classNameToId['class 11'] = cId;
        classNameToId['class11'] = cId;
        classNameToId['class 11 (non-acc)'] = cId;
        classNameToId['class 11 non-acc'] = cId;
        classNameToId['11'] = cId;
        classNameToId['class xi'] = cId;
        classNameToId['xi'] = cId;
      }
      if (cLower.contains('12') && (cLower.contains('acc') || cLower.contains('account'))) {
        classNameToId['class 12 (acc)'] = cId;
        classNameToId['class 12 acc'] = cId;
        classNameToId['class12acc'] = cId;
        classNameToId['12 acc'] = cId;
        classNameToId['12acc'] = cId;
        classNameToId['12(acc)'] = cId;
        classNameToId['xii acc'] = cId;
        classNameToId['xii (acc)'] = cId;
      } else if (cLower.contains('12')) {
        classNameToId['class 12'] = cId;
        classNameToId['class12'] = cId;
        classNameToId['class 12 (non-acc)'] = cId;
        classNameToId['class 12 non-acc'] = cId;
        classNameToId['12'] = cId;
        classNameToId['class xii'] = cId;
        classNameToId['xii'] = cId;
      }
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        totalProcessed++;
        final code = row.isNotEmpty
            ? row[0]?.value?.toString().trim().toUpperCase() ?? ''
            : '';
        final name = row.length > 1
            ? row[1]?.value?.toString().trim() ?? ''
            : '';
        final syllabus = row.length > 2
            ? row[2]?.value?.toString().trim() ?? 'NCERT'
            : 'NCERT';
        final classNameStr = row.length > 3
            ? row[3]?.value?.toString().trim() ?? ''
            : '';
        final subject = row.length > 4
            ? row[4]?.value?.toString().trim() ?? ''
            : '';
        final medium = row.length > 5
            ? row[5]?.value?.toString().trim() ?? 'English'
            : 'English';
        final rate = row.length > 6
            ? double.tryParse(row[6]?.value?.toString() ?? '0') ?? 0.0
            : 0.0;

        // Support both old template (with STOCK column at index 7) and new template (without STOCK)
        int isElecCol = 7;
        int crossCol = 24; // after 16 per-region columns

        // Per-region column indices
        final Map<String, Map<String, int>> tbRegionColMap = {
          'Puducherry': {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
          'Karaikal':   {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
          'Mahe':       {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
          'Yanam':      {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
        };
        // Legacy total-count fallback
        int c11Col = -1, c11AccCol = -1, c12Col = -1, c12AccCol = -1;

        // Detect if old template has STOCK at col 7 by checking if col 7 is numeric
        final col7Str = row.length > 7 ? row[7]?.value?.toString().trim().toUpperCase() ?? '' : '';
        if (int.tryParse(col7Str) != null && row.length > 8 && (row[8]?.value?.toString().trim().toUpperCase() == 'YES' || row[8]?.value?.toString().trim().toUpperCase() == 'NO')) {
          isElecCol = 8;
          c11Col = 9;
          c12Col = 10;
          crossCol = 11;
        } else {
          // New template: per-region columns at 8..23, cross at 24
          // These will be detected via header row; fall back to positional for headerless files
          tbRegionColMap['Puducherry']!['class_11'] = 8;
          tbRegionColMap['Puducherry']!['class_11_acc'] = 9;
          tbRegionColMap['Puducherry']!['class_12'] = 10;
          tbRegionColMap['Puducherry']!['class_12_acc'] = 11;
          tbRegionColMap['Karaikal']!['class_11'] = 12;
          tbRegionColMap['Karaikal']!['class_11_acc'] = 13;
          tbRegionColMap['Karaikal']!['class_12'] = 14;
          tbRegionColMap['Karaikal']!['class_12_acc'] = 15;
          tbRegionColMap['Mahe']!['class_11'] = 16;
          tbRegionColMap['Mahe']!['class_11_acc'] = 17;
          tbRegionColMap['Mahe']!['class_12'] = 18;
          tbRegionColMap['Mahe']!['class_12_acc'] = 19;
          tbRegionColMap['Yanam']!['class_11'] = 20;
          tbRegionColMap['Yanam']!['class_11_acc'] = 21;
          tbRegionColMap['Yanam']!['class_12'] = 22;
          tbRegionColMap['Yanam']!['class_12_acc'] = 23;
        }

        final isElecInput = row.length > isElecCol
            ? (row[isElecCol]?.value?.toString().trim().toUpperCase() ?? '')
            : '';

        // Read per-region counts and build elective_region_counts JSON
        Map<String, Map<String, int>> electiveRegionCountsMap = {};
        int c11 = 0, c11Acc = 0, c12 = 0, c12Acc = 0;
        bool hasTbRegionCols = tbRegionColMap.values.any((m) => m.values.any((v) => v != -1));

        if (hasTbRegionCols) {
          for (var region in tbRegionColMap.keys) {
            final colMap = tbRegionColMap[region]!;
            int r11 = colMap['class_11'] != -1 && row.length > colMap['class_11']! ? (int.tryParse(row[colMap['class_11']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            int r11a = colMap['class_11_acc'] != -1 && row.length > colMap['class_11_acc']! ? (int.tryParse(row[colMap['class_11_acc']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            int r12 = colMap['class_12'] != -1 && row.length > colMap['class_12']! ? (int.tryParse(row[colMap['class_12']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            int r12a = colMap['class_12_acc'] != -1 && row.length > colMap['class_12_acc']! ? (int.tryParse(row[colMap['class_12_acc']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            if (r11 > 0 || r11a > 0 || r12 > 0 || r12a > 0) {
              electiveRegionCountsMap[region] = {'class_11': r11, 'class_11_acc': r11a, 'class_12': r12, 'class_12_acc': r12a};
              c11 += r11; c11Acc += r11a; c12 += r12; c12Acc += r12a;
            }
          }
        } else {
          // Backwards compat: legacy total-count columns
          c11 = c11Col != -1 && row.length > c11Col ? int.tryParse(row[c11Col]?.value?.toString().trim() ?? '0') ?? 0 : 0;
          c11Acc = c11AccCol != -1 && row.length > c11AccCol ? int.tryParse(row[c11AccCol]?.value?.toString().trim() ?? '0') ?? 0 : 0;
          c12 = c12Col != -1 && row.length > c12Col ? int.tryParse(row[c12Col]?.value?.toString().trim() ?? '0') ?? 0 : 0;
          c12Acc = c12AccCol != -1 && row.length > c12AccCol ? int.tryParse(row[c12AccCol]?.value?.toString().trim() ?? '0') ?? 0 : 0;
          if (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0) {
            electiveRegionCountsMap['Puducherry'] = {'class_11': c11, 'class_11_acc': c11Acc, 'class_12': c12, 'class_12_acc': c12Acc};
          }
        }
        final electiveRegionCountsJson = electiveRegionCountsMap.isNotEmpty ? jsonEncode(electiveRegionCountsMap) : null;
        final crossInput = row.length > crossCol
            ? (row[crossCol]?.value?.toString().trim().toUpperCase() ?? '')
            : '';

        // Parse single or multiple comma-separated classes directly from classNameStr
        final rawClasses = classNameStr
            .split(',')
            .map((c) => c.trim())
            .where((c) => c.isNotEmpty)
            .toList();

        final List<int> validClassIds = [];
        final List<String> validClassNames = [];

        for (var rawC in rawClasses) {
          int? matchedId = classNameToId[rawC.toLowerCase()];
          matchedId ??= classNameToId[normalizeClassKey(rawC)];
          if (matchedId != null && !validClassIds.contains(matchedId)) {
            validClassIds.add(matchedId);
            validClassNames.add(idToClassName[matchedId] ?? rawC);
          }
        }

        if (code.isEmpty || name.isEmpty || (validClassIds.isEmpty && !classNameStr.contains('11') && !classNameStr.contains('12'))) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Code, Name, and at least one valid Class Level are mandatory.',
          );
          continue;
        }

        final primaryClassId = validClassIds.isNotEmpty ? validClassIds.first : (classRes.isNotEmpty ? classRes.first['id'] as int : 0);
        final applicableClassesText = validClassNames.isNotEmpty ? validClassNames.join(', ') : classNameStr;

        final isLang = subject.toLowerCase().contains('tamil') ||
            name.toLowerCase().contains('tamil') ||
            subject.toLowerCase().contains('language');

        bool isElec = isElecInput == 'YES' || isElecInput == 'Y' || isElecInput == '1' || isElecInput == 'TRUE' || c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0 || classNameStr.contains('11') || classNameStr.contains('12');

        bool isCross = crossInput == 'YES' || crossInput == 'Y' || crossInput == '1' || crossInput == 'TRUE';
        if (crossInput.isEmpty && syllabus.toLowerCase().contains('samacheer') && isLang) {
          isCross = true;
        }

        try {
          final exist = await db.query(
            'textbooks',
            where: 'code = ?',
            whereArgs: [code],
          );
          int tbId;
          if (exist.isNotEmpty) {
            tbId = exist.first['id'] as int;
            final existingStock = (exist.first['total_stock'] as int? ?? 0);
            await db.update(
              'textbooks',
              {
                'name': name,
                'syllabus': syllabus,
                'class_level_id': primaryClassId,
                'subject': subject,
                'medium': medium,
                'rate': rate,
                'total_stock': existingStock,
                'book_type': isLang ? 'LANGUAGE' : 'GENERAL',
                'cross_syllabus_allowed': (syllabus.toLowerCase().contains('samacheer') && isCross) ? 1 : 0,
                'applicable_classes': applicableClassesText,
                'is_elective': isElec ? 1 : 0,
                'class_11_count': c11,
                'class_11_acc_count': c11Acc,
                'class_12_count': c12,
                'class_12_acc_count': c12Acc,
                'elective_region_counts': electiveRegionCountsJson,
                if (electiveRegionCountsMap.isNotEmpty) 'elective_regions': electiveRegionCountsMap.keys.join(', '),
              },
              where: 'id = ?',
              whereArgs: [tbId],
            );
          } else {
            tbId = await db.insert('textbooks', {
              'code': code,
              'name': name,
              'syllabus': syllabus,
              'class_level_id': primaryClassId,
              'subject': subject,
              'medium': medium,
              'rate': rate,
              'total_stock': 0,
              'book_type': isLang ? 'LANGUAGE' : 'GENERAL',
              'cross_syllabus_allowed': (syllabus.toLowerCase().contains('samacheer') && isCross) ? 1 : 0,
              'applicable_classes': applicableClassesText,
              'is_elective': isElec ? 1 : 0,
              'class_11_count': c11,
              'class_11_acc_count': c11Acc,
              'class_12_count': c12,
              'class_12_acc_count': c12Acc,
              'elective_region_counts': electiveRegionCountsJson,
              'elective_regions': electiveRegionCountsMap.isNotEmpty ? electiveRegionCountsMap.keys.join(', ') : 'All Regions',
            });
          }

          // Update class mappings in textbook_configurations
          await db.delete(
            'textbook_configurations',
            where: 'textbook_id = ?',
            whereArgs: [tbId],
          );
          for (var cId in validClassIds) {
            await db.insert('textbook_configurations', {
              'class_level_id': cId,
              'textbook_id': tbId,
              'quantity_per_student': 1,
            });
          }

          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportTextbooksToExcel({String? syllabusFilter}) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT tb.*, cl.name as class_name
      FROM textbooks tb
      JOIN class_levels cl ON tb.class_level_id = cl.id
    ''';
    List<dynamic> args = [];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      sql += ' WHERE tb.syllabus = ?';
      args.add(syllabusFilter);
    }
    sql += ' ORDER BY cl.display_order ASC, tb.name ASC';

    final res = await db.rawQuery(sql, args);

    final excel = Excel.createExcel();
    final sheetName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Catalog_Export'
        : 'Textbook_Catalog_Export';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('Book Code'),
      TextCellValue('Textbook Name'),
      TextCellValue('Syllabus'),
      TextCellValue('Class Level(s)'),
      TextCellValue('Subject'),
      TextCellValue('Medium'),
      TextCellValue('Unit Price (\u20b9)'),
      TextCellValue('Warehouse Stock'),
      TextCellValue('Is Elective'),
      // Per-region columns
      TextCellValue('PUDUCHERRY_11'), TextCellValue('PUDUCHERRY_11ACC'),
      TextCellValue('PUDUCHERRY_12'), TextCellValue('PUDUCHERRY_12ACC'),
      TextCellValue('KARAIKAL_11'),   TextCellValue('KARAIKAL_11ACC'),
      TextCellValue('KARAIKAL_12'),   TextCellValue('KARAIKAL_12ACC'),
      TextCellValue('MAHE_11'),       TextCellValue('MAHE_11ACC'),
      TextCellValue('MAHE_12'),       TextCellValue('MAHE_12ACC'),
      TextCellValue('YANAM_11'),      TextCellValue('YANAM_11ACC'),
      TextCellValue('YANAM_12'),      TextCellValue('YANAM_12ACC'),
      TextCellValue('Cross-Syllabus Allowed'),
    ]);

    const _exRegions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    const _exKeys = ['class_11', 'class_11_acc', 'class_12', 'class_12_acc'];

    for (var r in res) {
      final isCross = (r['cross_syllabus_allowed'] as int? ?? 0) == 1;
      final isElec = (r['is_elective'] as int? ?? 0) == 1;
      final appClasses = (r['applicable_classes'] as String?) ?? (r['class_name'] as String);
      // Parse region JSON
      Map<String, Map<String, int>> regionMap = {};
      if (isElec) {
        final jsonStr = r['elective_region_counts'] as String?;
        if (jsonStr != null && jsonStr.isNotEmpty) {
          try {
            final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
            decoded.forEach((reg, val) {
              if (val is Map<String, dynamic>) {
                regionMap[reg] = {
                  'class_11': (val['class_11'] as num? ?? 0).toInt(),
                  'class_11_acc': (val['class_11_acc'] as num? ?? 0).toInt(),
                  'class_12': (val['class_12'] as num? ?? 0).toInt(),
                  'class_12_acc': (val['class_12_acc'] as num? ?? 0).toInt(),
                };
              }
            });
          } catch (_) {}
        }
        if (regionMap.isEmpty) {
          regionMap['Puducherry'] = {
            'class_11': r['class_11_count'] as int? ?? 0,
            'class_11_acc': r['class_11_acc_count'] as int? ?? 0,
            'class_12': r['class_12_count'] as int? ?? 0,
            'class_12_acc': r['class_12_acc_count'] as int? ?? 0,
          };
        }
      }
      final List<CellValue> regionCells = [];
      for (var reg in _exRegions) {
        for (var key in _exKeys) {
          regionCells.add(IntCellValue(regionMap[reg]?[key] ?? 0));
        }
      }
      sheet.appendRow([
        TextCellValue(r['code'] as String),
        TextCellValue(r['name'] as String),
        TextCellValue(r['syllabus'] as String),
        TextCellValue(appClasses),
        TextCellValue(r['subject'] as String),
        TextCellValue(r['medium'] as String),
        DoubleCellValue((r['rate'] as num).toDouble()),
        IntCellValue(r['total_stock'] as int),
        TextCellValue(isElec ? 'YES' : 'NO'),
        ...regionCells,
        TextCellValue(isCross ? 'YES' : 'NO'),
      ]);
    }

    return await saveExcelWithPicker(excel, '$sheetName.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 4B. TEXTBOOK CONFIGURATIONS / ALLOCATION RULES (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateTextbookConfigsTemplate({String? syllabusFilter}) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Textbook_Allocation_Rules'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('CLASS_NAME'),
      TextCellValue('BOOK_CODE_OR_NAME'),
      TextCellValue('SYLLABUS'),
      TextCellValue('COPIES_PER_STUDENT'),
    ]);

    final db = await _dbHelper.database;
    String sql = '''
      SELECT tc.*, cl.name as class_name, tb.code as book_code, tb.name as book_name, tb.syllabus
      FROM textbook_configurations tc
      JOIN class_levels cl ON tc.class_level_id = cl.id
      JOIN textbooks tb ON tc.textbook_id = tb.id
    ''';
    List<dynamic> args = [];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      sql += ' WHERE tb.syllabus = ?';
      args.add(syllabusFilter);
    }
    sql += ' ORDER BY cl.display_order ASC, tb.name ASC LIMIT 20';

    final res = await db.rawQuery(sql, args);

    if (res.isNotEmpty) {
      for (var r in res) {
        sheet.appendRow([
          TextCellValue(r['class_name'] as String? ?? 'Class 1'),
          TextCellValue(r['book_code'] as String? ?? r['book_name'] as String? ?? ''),
          TextCellValue(r['syllabus'] as String? ?? (syllabusFilter ?? 'NCERT')),
          IntCellValue(r['quantity_per_student'] as int? ?? 1),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('Class 1'),
        TextCellValue('NCERT_MATH_C1'),
        TextCellValue(syllabusFilter ?? 'NCERT'),
        IntCellValue(1),
      ]);
      sheet.appendRow([
        TextCellValue('Class 6'),
        TextCellValue('SCI_C6_SAMACHEER'),
        TextCellValue(syllabusFilter ?? 'Samacheer'),
        IntCellValue(1),
      ]);
    }

    final fileName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Allocation_Rules_Template.xlsx'
        : 'Textbook_Allocation_Rules_Template.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  Future<ExcelImportResult> importTextbookConfigsFromExcel(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];

    final db = await _dbHelper.database;
    final classRes = await db.query('class_levels');
    final Map<String, int> classMap = {};
    for (var c in classRes) {
      final name = (c['name'] as String).toLowerCase().trim();
      final id = c['id'] as int;
      classMap[name] = id;
      classMap[name.replaceAll('class ', '')] = id;
    }

    final bookRes = await db.query('textbooks');
    final Map<String, int> bookMap = {};
    for (var b in bookRes) {
      final id = b['id'] as int;
      final code = (b['code'] as String).toUpperCase().trim();
      final name = (b['name'] as String).toUpperCase().trim();
      bookMap[code] = id;
      bookMap[name] = id;
      bookMap.putIfAbsent(name.split(' ').first, () => id);
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;
      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;

        totalProcessed++;
        final cName = row.isNotEmpty ? getCellValueString(row[0]).toLowerCase() : '';
        final bCode = row.length > 1 ? getCellValueString(row[1]).toUpperCase() : '';
        final qPerStudent = row.length > 3
            ? int.tryParse(getCellValueString(row[3])) ?? 1
            : 1;

        final classId = classMap[cName];
        final bookId = bookMap[bCode];

        if (classId == null || bookId == null) {
          failedCount++;
          final cellRef = getCellAddress(0, i);
          errors.add(
            'Sheet "$table", Cell $cellRef: Class "$cName" or Textbook "$bCode" not resolved.',
          );
          continue;
        }

        try {
          final exist = await db.query(
            'textbook_configurations',
            where: 'class_level_id = ? AND textbook_id = ?',
            whereArgs: [classId, bookId],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'textbook_configurations',
              {'quantity_per_student': qPerStudent},
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('textbook_configurations', {
              'class_level_id': classId,
              'textbook_id': bookId,
              'quantity_per_student': qPerStudent,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Sheet "$table", Row ${i + 1}: Error ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportTextbookConfigsToExcel({String? syllabusFilter}) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT tc.*, cl.name as class_name, tb.code as book_code, tb.name as book_name, tb.syllabus
      FROM textbook_configurations tc
      JOIN class_levels cl ON tc.class_level_id = cl.id
      JOIN textbooks tb ON tc.textbook_id = tb.id
    ''';
    List<dynamic> args = [];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      sql += ' WHERE tb.syllabus = ?';
      args.add(syllabusFilter);
    }
    sql += ' ORDER BY cl.display_order ASC, tb.name ASC';

    final res = await db.rawQuery(sql, args);
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Textbook_Allocation_Rules_Export'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('Class Level'),
      TextCellValue('Textbook Code'),
      TextCellValue('Textbook Title'),
      TextCellValue('Syllabus'),
      TextCellValue('Copies Per Student'),
    ]);

    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['class_name'] as String),
        TextCellValue(r['book_code'] as String),
        TextCellValue(r['book_name'] as String),
        TextCellValue(r['syllabus'] as String),
        IntCellValue(r['quantity_per_student'] as int),
      ]);
    }

    final fileName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Allocation_Rules_Export.xlsx'
        : 'Textbook_Allocation_Rules_Export.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  Future<String> generateTextbookMasterTemplate({String? syllabusFilter}) =>
      generateTextbookConfigsTemplate(syllabusFilter: syllabusFilter);

  Future<String> generateTextbookDistributionsTemplate({
    String? syllabusFilter,
    int allocationMode = 1,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Distributions_Template'
        : 'Textbook_Distributions_Template';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    final ayRes = await db.query('academic_years', where: 'is_active = 1', limit: 1);
    final anyAy = ayRes.isNotEmpty ? ayRes : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    final activeAyName = anyAy.isNotEmpty ? (anyAy.first['name'] as String? ?? '').trim() : '';
    final activeAyId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;
    List<Map<String, dynamic>> schools;
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      final isNcert = syllabusFilter == 'NCERT';
      final col = isNcert ? 'ncert_enabled' : 'samacheer_enabled';
      schools = await db.rawQuery('''
        SELECT s.*, sbs.ncert_classes, sbs.samacheer_classes 
        FROM schools s 
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND COALESCE(sbs.$col, 1) = 1 
        ORDER BY s.name ASC
      ''');
    } else {
      schools = await db.rawQuery('''
        SELECT s.*, sbs.ncert_classes, sbs.samacheer_classes 
        FROM schools s 
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND (COALESCE(sbs.ncert_enabled, 1) = 1 OR COALESCE(sbs.samacheer_enabled, 1) = 1) 
        ORDER BY s.name ASC
      ''');
    }
    String bookSql = 'SELECT tb.*, cl.name as class_name FROM textbooks tb LEFT JOIN class_levels cl ON tb.class_level_id = cl.id';
    List<dynamic> bookArgs = [];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      bookSql += ' WHERE tb.syllabus = ?';
      bookArgs.add(syllabusFilter);
    }
    bookSql += ' ORDER BY tb.name ASC';
    final books = await db.rawQuery(bookSql, bookArgs);

    final casteCats = await db.query('caste_categories');

    if (allocationMode == 0) {
      // 1. ALL ITEMS (Consolidated per School)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('TOTAL_CENSUS_DEMAND'),
        TextCellValue('TOTAL_DISTRIBUTED_QTY'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';
        final tClasses = syllabusFilter == 'NCERT' ? s['ncert_classes'] as String? : s['samacheer_classes'] as String?;

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        int totalCensus = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(tClasses, cName)) {
            totalCensus += ((cr['boys_count'] as num? ?? 0) + (cr['girls_count'] as num? ?? 0)).toInt();
          }
        }
        if (totalCensus == 0) totalCensus = 100;

        sheet.appendRow([
          TextCellValue(activeAyName),
          TextCellValue(uCode),
          TextCellValue(sName),
          IntCellValue(totalCensus),
          IntCellValue(totalCensus),
        ]);
      }
    } else if (allocationMode == 1) {
      // 2. ITEM-SPECIFIC (Per Title Breakdown with Available Stock)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('BOOK_CODE'),
        TextCellValue('TEXTBOOK_NAME'),
        TextCellValue('CLASS'),
        TextCellValue('TARGET_DEMAND'),
        TextCellValue('AVAILABLE_WAREHOUSE_STOCK'),
        TextCellValue('TOTAL_DISTRIBUTED_QTY'),
        TextCellValue('CROSS_SYLLABUS'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';
        final tClasses = syllabusFilter == 'NCERT' ? s['ncert_classes'] as String? : s['samacheer_classes'] as String?;

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        int schoolTotal = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(tClasses, cName)) {
            schoolTotal += ((cr['boys_count'] as num? ?? 0) + (cr['girls_count'] as num? ?? 0)).toInt();
          }
        }

        for (var b in books) {
          final bClassId = b['class_level_id'] as int?;
          final bCode = b['code'] as String? ?? '';
          final bName = b['name'] as String? ?? '';
          final bClass = b['class_name'] as String? ?? '';
          final bStock = (b['total_stock'] as num? ?? 0).toInt();
          final isCross = (b['cross_syllabus_allowed'] as int? ?? 0) == 1;
          final isElec = (b['is_elective'] as int? ?? 0) == 1;
          final c11 = (b['class_11_count'] as num? ?? 0).toInt();
          final c12 = (b['class_12_count'] as num? ?? 0).toInt();
          final classAllowed = isClassEnabled(tClasses, bClass);

          int bookDemand = 0;
          if (classAllowed) {
            if (isElec) {
              if (bClass.contains('11') && !bClass.contains('12')) {
                bookDemand = c11 > 0 ? c11 : (c11 + c12);
              } else if (bClass.contains('12') && !bClass.contains('11')) {
                bookDemand = c12 > 0 ? c12 : (c11 + c12);
              } else {
                bookDemand = (c11 + c12);
              }
            } else {
              for (var cr in countRows) {
                if (bClassId != null && cr['class_level_id'] == bClassId) {
                  bookDemand += ((cr['boys_count'] as num? ?? 0) + (cr['girls_count'] as num? ?? 0)).toInt();
                }
              }
            }
          }
          if (bookDemand == 0 && classAllowed) bookDemand = isElec ? (c11 + c12 > 0 ? c11 + c12 : 50) : (schoolTotal > 0 ? schoolTotal : 50);

          sheet.appendRow([
            TextCellValue(activeAyName),
            TextCellValue(uCode),
            TextCellValue(sName),
            TextCellValue(bCode),
            TextCellValue(bName),
            TextCellValue(bClass),
            IntCellValue(bookDemand),
            IntCellValue(bStock),
            IntCellValue(bookDemand),
            TextCellValue(isCross ? 'CROSS-SYLLABUS' : 'STANDARD'),
          ]);
        }
      }
    } else {
      // 3. CASTE-WISE (SC & OEBC / General Split with Available Stock)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('BOOK_CODE'),
        TextCellValue('TEXTBOOK_NAME'),
        TextCellValue('CLASS'),
        TextCellValue('AVAILABLE_WAREHOUSE_STOCK'),
        TextCellValue('SC_TARGET_QTY'),
        TextCellValue('SC_DISPATCHED_QTY'),
        TextCellValue('OEBC_TARGET_QTY'),
        TextCellValue('OEBC_DISPATCHED_QTY'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';
        final tClasses = syllabusFilter == 'NCERT' ? s['ncert_classes'] as String? : s['samacheer_classes'] as String?;

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        int totalSc = 0;
        int totalOebc = 0;

        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (!isClassEnabled(tClasses, cName)) continue;

          final scId = cr['id'] as int;
          final casteRows = await db.query(
            'caste_student_counts',
            where: 'student_count_id = ?',
            whereArgs: [scId],
          );
          for (var cRow in casteRows) {
            final catId = cRow['caste_category_id'] as int;
            final cat = casteCats.where((c) => c['id'] == catId).firstOrNull;
            final isSc = cat != null && ((cat['code'] as String? ?? '').toUpperCase() == 'SC' || (cat['name'] as String? ?? '').toUpperCase().contains('SCHEDULED'));
            final sum = ((cRow['boys_count'] as num? ?? 0) + (cRow['girls_count'] as num? ?? 0)).toInt();
            if (isSc) totalSc += sum; else totalOebc += sum;
          }
        }

        for (var b in books) {
          final bClassId = b['class_level_id'] as int?;
          final bCode = b['code'] as String? ?? '';
          final bName = b['name'] as String? ?? '';
          final bClass = b['class_name'] as String? ?? '';
          final bStock = (b['total_stock'] as num? ?? 0).toInt();
          final isElec = (b['is_elective'] as int? ?? 0) == 1;
          final c11 = (b['class_11_count'] as num? ?? 0).toInt();
          final c12 = (b['class_12_count'] as num? ?? 0).toInt();
          final classAllowed = isClassEnabled(tClasses, bClass);

          int itemSc = 0;
          int itemOebc = 0;

          if (classAllowed) {
            if (isElec) {
              int elecTarget = 0;
              if (bClass.contains('11') && !bClass.contains('12')) {
                elecTarget = c11 > 0 ? c11 : (c11 + c12);
              } else if (bClass.contains('12') && !bClass.contains('11')) {
                elecTarget = c12 > 0 ? c12 : (c11 + c12);
              } else {
                elecTarget = (c11 + c12);
              }
              if (elecTarget == 0) elecTarget = 50;
              itemSc = (elecTarget * 0.3).round();
              itemOebc = elecTarget - itemSc;
            } else {
              for (var cr in countRows) {
                if (bClassId != null && cr['class_level_id'] == bClassId) {
                  final scId = cr['id'] as int;
                  final casteRows = await db.query(
                    'caste_student_counts',
                    where: 'student_count_id = ?',
                    whereArgs: [scId],
                  );
                  for (var cRow in casteRows) {
                    final catId = cRow['caste_category_id'] as int;
                    final cat = casteCats.where((c) => c['id'] == catId).firstOrNull;
                    final isSc = cat != null && ((cat['code'] as String? ?? '').toUpperCase() == 'SC' || (cat['name'] as String? ?? '').toUpperCase().contains('SCHEDULED'));
                    final sum = ((cRow['boys_count'] as num? ?? 0) + (cRow['girls_count'] as num? ?? 0)).toInt();
                    if (isSc) itemSc += sum; else itemOebc += sum;
                  }
                }
              }
            }
          }

          if (itemSc == 0 && itemOebc == 0 && classAllowed) {
            if (isElec) {
              final elecTarget = (c11 + c12 > 0 ? c11 + c12 : 50);
              itemSc = (elecTarget * 0.3).round();
              itemOebc = elecTarget - itemSc;
            } else {
              itemSc = totalSc > 0 ? totalSc : 30;
              itemOebc = totalOebc > 0 ? totalOebc : 70;
            }
          }

          sheet.appendRow([
            TextCellValue(activeAyName),
            TextCellValue(uCode),
            TextCellValue(sName),
            TextCellValue(bCode),
            TextCellValue(bName),
            TextCellValue(bClass),
            IntCellValue(bStock),
            IntCellValue(itemSc),
            IntCellValue(itemSc),
            IntCellValue(itemOebc),
            IntCellValue(itemOebc),
          ]);
        }
      }
    }

    final modeSuffix = allocationMode == 0 ? '_AllItems' : (allocationMode == 1 ? '_ItemSpecific' : '_CasteWise');
    final fileName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Distributions_Template$modeSuffix.xlsx'
        : 'Textbook_Distributions_Template$modeSuffix.xlsx';
    return await saveExcelWithPicker(excel, fileName);
  }

  Future<ExcelImportResult> importTextbookDistributionsFromExcel(
    String filePath,
  ) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;

    final ayRes = await db.query('academic_years');
    final Map<String, int> ayMap = {};
    for (var a in ayRes) {
      ayMap[(a['name'] as String).trim()] = a['id'] as int;
    }

    final schoolRes = await db.query('schools');
    final Map<String, int> schoolMap = {};
    final Map<int, String> schoolNameMap = {};
    for (var s in schoolRes) {
      final uCode = (s['udise_code'] as String? ?? '').trim().toLowerCase();
      final sName = (s['name'] as String? ?? '').trim().toLowerCase();
      final sId = s['id'] as int?;
      if (sId != null) {
        schoolNameMap[sId] = s['name'] as String? ?? '';
        if (uCode.isNotEmpty) schoolMap[uCode] = sId;
        if (sName.isNotEmpty) {
          schoolMap[sName] = sId;
          schoolMap.putIfAbsent(sName.replaceAll(RegExp(r'[^a-z0-9]'), ''), () => sId);
        }
      }
    }

    final bookRes = await db.query('textbooks');
    final Map<String, int> bookMap = {};
    final Map<int, String> bookNameMap = {};
    final Map<int, int> bookStockMap = {};
    final List<int> allBookIds = [];
    for (var b in bookRes) {
      final id = b['id'] as int;
      allBookIds.add(id);
      final code = (b['code'] as String).toUpperCase().trim();
      final name = (b['name'] as String).toUpperCase().trim();
      final stock = (b['total_stock'] as num? ?? 0).toInt();
      bookStockMap[id] = stock;
      bookNameMap[id] = b['name'] as String? ?? code;
      bookMap[code] = id;
      bookMap[name] = id;
      bookMap.putIfAbsent(name.split(' ').first, () => id);
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows[0].map((c) => getCellValueString(c).toUpperCase().trim()).toList();
      final isConsolidated = headerRow.contains('TOTAL_CENSUS_DEMAND') || (!headerRow.contains('BOOK_CODE') && !headerRow.contains('BOOK_CODE_OR_NAME'));
      final isCasteWise = headerRow.contains('SC_DISPATCHED_QTY') || headerRow.contains('SC_TARGET_QTY');

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;
        totalProcessed++;

        final ayName = row.isNotEmpty ? getCellValueString(row[0]) : '';
        final schoolInput = row.length > 1 ? getCellValueString(row[1]).toLowerCase() : '';
        final ayId = ayMap[ayName] ?? (ayMap.isNotEmpty ? ayMap.values.first : 1);

        int? schoolId = schoolMap[schoolInput];
        if (schoolId == null && row.length > 2) {
          final sNameAlt = getCellValueString(row[2]).toLowerCase();
          schoolId = schoolMap[sNameAlt] ?? schoolMap[sNameAlt.replaceAll(RegExp(r'[^a-z0-9]'), '')];
        }
        if (schoolId == null && schoolInput.isNotEmpty) {
          final cleanKey = schoolInput.replaceAll(RegExp(r'[^a-z0-9]'), '');
          schoolId = schoolMap[cleanKey];
          if (schoolId == null) {
            for (var entry in schoolMap.entries) {
              if (entry.key.contains(schoolInput) || schoolInput.contains(entry.key)) {
                schoolId = entry.value;
                break;
              }
            }
          }
        }

        if (schoolId == null) {
          failedCount++;
          errors.add('Row ${i + 1}: School "$schoolInput" not resolved in database.');
          continue;
        }

        final schoolDisplayName = schoolNameMap[schoolId] ?? schoolInput;

        try {
          if (isConsolidated) {
            // Mode 0: Consolidated
            final distQty = row.length > 4 ? int.tryParse(getCellValueString(row[4]).replaceAll(',', '')) ?? 0 : (row.length > 3 ? int.tryParse(getCellValueString(row[3]).replaceAll(',', '')) ?? 0 : 0);
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            for (var bId in allBookIds) {
              final bStock = bookStockMap[bId] ?? 0;
              final bName = bookNameMap[bId] ?? 'Book #$bId';

              if (bStock == 0 && distQty > 0) {
                errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$bName" - Requested $distQty copies, but Central Warehouse Stock is 0!');
              } else if (distQty > bStock) {
                errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$bName" - Requested $distQty copies, but Warehouse Stock only has $bStock copies (Deficit: ${distQty - bStock})!');
              }

              final exist = await db.query(
                'textbook_distributions',
                where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
                whereArgs: [ayId, schoolId, bId],
              );
              if (exist.isNotEmpty) {
                await db.update(
                  'textbook_distributions',
                  {'sc_beneficiaries': sc, 'oebc_beneficiaries': oebc, 'old_stock': 0, 'distributed_quantity': distQty},
                  where: 'id = ?',
                  whereArgs: [exist.first['id']],
                );
              } else {
                await db.insert('textbook_distributions', {
                  'academic_year_id': ayId,
                  'school_id': schoolId,
                  'textbook_id': bId,
                  'sc_beneficiaries': sc,
                  'oebc_beneficiaries': oebc,
                  'old_stock': 0,
                  'distributed_quantity': distQty,
                });
              }
            }
            successCount++;
          } else if (isCasteWise) {
            // Mode 2: Caste-Wise
            final bCode = row.length > 3 ? getCellValueString(row[3]).toUpperCase() : (row.length > 2 ? getCellValueString(row[2]).toUpperCase() : '');
            final bookId = bookMap[bCode];
            if (bookId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Book Code "$bCode" not found.');
              continue;
            }

            final bStock = bookStockMap[bookId] ?? 0;
            final bName = bookNameMap[bookId] ?? bCode;

            // Find index of SC_DISPATCHED_QTY & OEBC_DISPATCHED_QTY
            int scDistIdx = headerRow.indexOf('SC_DISPATCHED_QTY');
            int oebcDistIdx = headerRow.indexOf('OEBC_DISPATCHED_QTY');
            if (scDistIdx == -1) scDistIdx = row.length > 8 ? 8 : 7;
            if (oebcDistIdx == -1) oebcDistIdx = row.length > 10 ? 10 : 9;

            final scDist = row.length > scDistIdx ? int.tryParse(getCellValueString(row[scDistIdx]).replaceAll(',', '')) ?? 0 : 0;
            final oebcDist = row.length > oebcDistIdx ? int.tryParse(getCellValueString(row[oebcDistIdx]).replaceAll(',', '')) ?? 0 : 0;
            final totalDist = scDist + oebcDist;

            if (bStock == 0 && totalDist > 0) {
              errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $totalDist copies, but Central Warehouse Stock is 0!');
            } else if (totalDist > bStock) {
              errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $totalDist copies, but Warehouse Stock only has $bStock copies (Deficit: ${totalDist - bStock})!');
            }

            final exist = await db.query(
              'textbook_distributions',
              where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
              whereArgs: [ayId, schoolId, bookId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'textbook_distributions',
                {'sc_beneficiaries': scDist, 'oebc_beneficiaries': oebcDist, 'old_stock': 0, 'distributed_quantity': totalDist},
                where: 'id = ?',
                whereArgs: [exist.first['id']],
              );
            } else {
              await db.insert('textbook_distributions', {
                'academic_year_id': ayId,
                'school_id': schoolId,
                'textbook_id': bookId,
                'sc_beneficiaries': scDist,
                'oebc_beneficiaries': oebcDist,
                'old_stock': 0,
                'distributed_quantity': totalDist,
              });
            }
            successCount++;
          } else {
            // Mode 1: Item-Specific
            final bCode = row.length > 3 ? getCellValueString(row[3]).toUpperCase() : (row.length > 2 ? getCellValueString(row[2]).toUpperCase() : '');
            final bookId = bookMap[bCode];
            if (bookId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Book Code "$bCode" not found.');
              continue;
            }

            final bStock = bookStockMap[bookId] ?? 0;
            final bName = bookNameMap[bookId] ?? bCode;

            int distIdx = headerRow.indexOf('TOTAL_DISTRIBUTED_QTY');
            if (distIdx == -1) distIdx = row.length > 8 ? 8 : (row.length > 7 ? 7 : 4);

            final distQty = row.length > distIdx ? int.tryParse(getCellValueString(row[distIdx]).replaceAll(',', '')) ?? 0 : 0;
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            if (bStock == 0 && distQty > 0) {
              errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $distQty copies, but Central Warehouse Stock is 0!');
            } else if (distQty > bStock) {
              errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $distQty copies, but Warehouse Stock only has $bStock copies (Deficit: ${distQty - bStock})!');
            }

            final exist = await db.query(
              'textbook_distributions',
              where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
              whereArgs: [ayId, schoolId, bookId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'textbook_distributions',
                {'sc_beneficiaries': sc, 'oebc_beneficiaries': oebc, 'old_stock': 0, 'distributed_quantity': distQty},
                where: 'id = ?',
                whereArgs: [exist.first['id']],
              );
            } else {
              await db.insert('textbook_distributions', {
                'academic_year_id': ayId,
                'school_id': schoolId,
                'textbook_id': bookId,
                'sc_beneficiaries': sc,
                'oebc_beneficiaries': oebc,
                'old_stock': 0,
                'distributed_quantity': distQty,
              });
            }
            successCount++;
          }
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportTextbookDistributionsToExcel({
    String? syllabusFilter,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT td.*, ay.name as ay_name, s.name as school_name, s.udise_code,
             tb.name as book_name, tb.code as book_code, tb.syllabus as book_syllabus, tb.rate, tb.cross_syllabus_allowed
      FROM textbook_distributions td
      JOIN academic_years ay ON td.academic_year_id = ay.id
      JOIN schools s ON td.school_id = s.id
      JOIN textbooks tb ON td.textbook_id = tb.id
    ''';
    List<dynamic> args = [];
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      sql += ' WHERE tb.syllabus = ?';
      args.add(syllabusFilter);
    }
    sql += ' ORDER BY s.name ASC, tb.name ASC';

    final res = await db.rawQuery(sql, args);
    final excel = Excel.createExcel();
    final sheetName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Distributions_Export'
        : 'Textbook_Distributions_Export';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Academic Session'),
      TextCellValue('UDISE Code'),
      TextCellValue('School Name'),
      TextCellValue('Book Code'),
      TextCellValue('Textbook Title'),
      TextCellValue('Book Board'),
      TextCellValue('Distribution Type'),
      TextCellValue('SC Beneficiaries'),
      TextCellValue('OEBC Beneficiaries'),
      TextCellValue('Target Demand (Students)'),
      TextCellValue('Distributed Copies'),
      TextCellValue('Pending Copies'),
    ]);
    for (var r in res) {
      final sc = r['sc_beneficiaries'] as int;
      final oebc = r['oebc_beneficiaries'] as int;
      final target = sc + oebc;
      final dist = r['distributed_quantity'] as int;
      final rem = target - dist;
      final pending = rem > 0 ? rem : 0;

      final bookSyllabus = (r['book_syllabus'] as String? ?? 'General');
      final isCross = (r['cross_syllabus_allowed'] as int? ?? 0) == 1 || (r['cross_syllabus'] as int? ?? 0) == 1;

      sheet.appendRow([
        TextCellValue(r['ay_name'] as String),
        TextCellValue(r['udise_code'] as String),
        TextCellValue(r['school_name'] as String),
        TextCellValue(r['book_code'] as String),
        TextCellValue(r['book_name'] as String),
        TextCellValue(bookSyllabus),
        TextCellValue(isCross ? 'CROSS-SYLLABUS (NCERT RECIPIENT)' : 'STANDARD DISTRIBUTION'),
        IntCellValue(sc),
        IntCellValue(oebc),
        IntCellValue(target),
        IntCellValue(dist),
        IntCellValue(pending),
      ]);
    }
    final fileName = syllabusFilter != null && syllabusFilter.isNotEmpty
        ? '${syllabusFilter}_Textbook_Distributions_Export.xlsx'
        : 'Textbook_Distributions_Export.xlsx';
    return await saveExcelWithPicker(excel, fileName);
  }

  // ---------------------------------------------------------------------------
  // 5. NOTEBOOK MASTER CATALOG (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateNotebooksTemplate() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Notebooks_Template'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('NOTEBOOK_CODE'),
      TextCellValue('NOTEBOOK_NAME'),
      TextCellValue('TYPE'),
      TextCellValue('APPLICABLE_CLASSES'),
      TextCellValue('RULING_TYPE'),
      TextCellValue('PAGE_COUNT'),
      TextCellValue('UNIT_RATE'),
      TextCellValue('IS_ELECTIVE'),
      // Per-region elective counts (cols 8–23)
      TextCellValue('PUDUCHERRY_11'),
      TextCellValue('PUDUCHERRY_11ACC'),
      TextCellValue('PUDUCHERRY_12'),
      TextCellValue('PUDUCHERRY_12ACC'),
      TextCellValue('KARAIKAL_11'),
      TextCellValue('KARAIKAL_11ACC'),
      TextCellValue('KARAIKAL_12'),
      TextCellValue('KARAIKAL_12ACC'),
      TextCellValue('MAHE_11'),
      TextCellValue('MAHE_11ACC'),
      TextCellValue('MAHE_12'),
      TextCellValue('MAHE_12ACC'),
      TextCellValue('YANAM_11'),
      TextCellValue('YANAM_11ACC'),
      TextCellValue('YANAM_12'),
      TextCellValue('YANAM_12ACC'),
    ]);

    final db = await _dbHelper.database;
    const sql = '''
      SELECT ni.*, cl.name as class_name
      FROM notebook_items ni
      JOIN class_levels cl ON ni.class_level_id = cl.id
      ORDER BY cl.display_order ASC, ni.name ASC
      LIMIT 20
    ''';
    final existingData = await db.rawQuery(sql);

    const _nbRegions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    const _nbRegionKeys = ['class_11', 'class_11_acc', 'class_12', 'class_12_acc'];

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        final isElec = (r['is_elective'] as int? ?? 0) == 1;
        final appClasses = (r['applicable_classes'] as String?) ?? (r['class_name'] as String);
        // Parse region counts JSON
        Map<String, Map<String, int>> regionMap = {};
        if (isElec) {
          final jsonStr = r['elective_region_counts'] as String?;
          if (jsonStr != null && jsonStr.isNotEmpty) {
            try {
              final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
              decoded.forEach((reg, val) {
                if (val is Map<String, dynamic>) {
                  regionMap[reg] = {
                    'class_11': (val['class_11'] as num? ?? 0).toInt(),
                    'class_11_acc': (val['class_11_acc'] as num? ?? 0).toInt(),
                    'class_12': (val['class_12'] as num? ?? 0).toInt(),
                    'class_12_acc': (val['class_12_acc'] as num? ?? 0).toInt(),
                  };
                }
              });
            } catch (_) {}
          }
          // Fallback: put totals under Puducherry if no region JSON
          if (regionMap.isEmpty) {
            regionMap['Puducherry'] = {
              'class_11': (r['class_11_count'] as int? ?? 0),
              'class_11_acc': (r['class_11_acc_count'] as int? ?? 0),
              'class_12': (r['class_12_count'] as int? ?? 0),
              'class_12_acc': (r['class_12_acc_count'] as int? ?? 0),
            };
          }
        }

        final List<CellValue> regionCells = [];
        for (var reg in _nbRegions) {
          for (var key in _nbRegionKeys) {
            regionCells.add(IntCellValue(regionMap[reg]?[key] ?? 0));
          }
        }

        sheet.appendRow([
          TextCellValue(r['code'] as String),
          TextCellValue(r['name'] as String),
          TextCellValue(r['type'] as String),
          TextCellValue(appClasses),
          TextCellValue(r['ruling_type'] as String),
          IntCellValue(r['page_count'] as int),
          DoubleCellValue((r['rate'] as num).toDouble()),
          TextCellValue(isElec ? 'YES' : 'NO'),
          ...regionCells,
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('NB_CURSIVE_4L'),
        TextCellValue('English Cursive Four Line'),
        TextCellValue('Cursive'),
        TextCellValue('Class 1'),
        TextCellValue('Four Line'),
        IntCellValue(80),
        DoubleCellValue(25.0),
        TextCellValue('NO'),
        // 16 zeros for non-elective
        IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
        IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
        IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
        IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
      ]);
      // Sample elective notebook — Puducherry counts filled, others zero
      sheet.appendRow([
        TextCellValue('NB_EXERCISE_ACCOUNTS'),
        TextCellValue('Higher Secondary Accounts Notebook'),
        TextCellValue('Exercise'),
        TextCellValue('Class 11, Class 11 (Acc), Class 12, Class 12 (Acc)'),
        TextCellValue('Single Line'),
        IntCellValue(192),
        DoubleCellValue(45.0),
        TextCellValue('YES'),
        // Puducherry
        IntCellValue(40), IntCellValue(35), IntCellValue(40), IntCellValue(30),
        // Karaikal, Mahe, Yanam — zeros as example
        IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
        IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
        IntCellValue(0), IntCellValue(0), IntCellValue(0), IntCellValue(0),
      ]);
    }

    return await saveExcelWithPicker(excel, 'Notebooks_Import_Template.xlsx');
  }

  static String normalizeNotebookType(String? input) {
    if (input == null) return 'Exercise';
    final s = input.trim().toLowerCase();
    if (s.contains('cur')) return 'Cursive';
    if (s.contains('exe')) return 'Exercise';
    if (s.contains('prac')) return 'Practical';
    if (s.contains('jour')) return 'Journal';
    if (s.isNotEmpty) {
      return input.trim()[0].toUpperCase() + input.trim().substring(1).toLowerCase();
    }
    return 'Exercise';
  }

  static String normalizeRulingType(String? input) {
    if (input == null) return 'Single Line';
    final s = input.trim().toLowerCase();
    if (s.contains('four') || s.contains('4')) return 'Four Line';
    if (s.contains('two') || s.contains('2')) return 'Two Line';
    if (s.contains('single') || s.contains('1')) return 'Single Line';
    if (s.contains('unruled') || s.contains('blank') || s.contains('plain')) return 'Unruled';
    if (s.contains('square') || s.contains('grid') || s.contains('check')) return 'Square Grid';
    if (s.contains('acc')) return 'Accounts Line';
    if (input.trim().isNotEmpty) return input.trim();
    return 'Single Line';
  }

  Future<ExcelImportResult> importNotebooksFromExcel(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];

    final db = await _dbHelper.database;
    final classRes = await db.query('class_levels', orderBy: 'display_order ASC');

    final Map<String, int> classMap = {};
    final Map<int, String> idToClassName = {};

    for (var cl in classRes) {
      final cName = (cl['name'] as String).trim();
      final cId = cl['id'] as int;
      final cLower = cName.toLowerCase();
      classMap[cLower] = cId;
      idToClassName[cId] = cName;

      final numStr = cLower.replaceAll(RegExp(r'[^0-9]'), '');
      if (numStr.isNotEmpty) {
        classMap[numStr] = cId;
        classMap['class $numStr'] = cId;
        classMap['class$numStr'] = cId;
        classMap['std $numStr'] = cId;
        classMap['std$numStr'] = cId;
        classMap['standard $numStr'] = cId;
      }
      if (cLower.contains('lkg') || cLower.contains('pre-primary 1') || cLower == 'pp1') {
        classMap['lkg'] = cId;
        classMap['pp1'] = cId;
        classMap['pre-primary 1'] = cId;
      }
      if (cLower.contains('ukg') || cLower.contains('pre-primary 2') || cLower == 'pp2') {
        classMap['ukg'] = cId;
        classMap['pp2'] = cId;
        classMap['pre-primary 2'] = cId;
      }
      if (cLower.contains('11') && (cLower.contains('acc') || cLower.contains('account'))) {
        classMap['class 11 (acc)'] = cId;
        classMap['class 11 acc'] = cId;
        classMap['11 acc'] = cId;
        classMap['11(acc)'] = cId;
        classMap['xi acc'] = cId;
        classMap['xi (acc)'] = cId;
      } else if (cLower.contains('11')) {
        classMap['class 11'] = cId;
        classMap['class 11 (non-acc)'] = cId;
        classMap['class 11 non-acc'] = cId;
        classMap['11'] = cId;
        classMap['class xi'] = cId;
        classMap['xi'] = cId;
      }
      if (cLower.contains('12') && (cLower.contains('acc') || cLower.contains('account'))) {
        classMap['class 12 (acc)'] = cId;
        classMap['class 12 acc'] = cId;
        classMap['12 acc'] = cId;
        classMap['12(acc)'] = cId;
        classMap['xii acc'] = cId;
        classMap['xii (acc)'] = cId;
      } else if (cLower.contains('12')) {
        classMap['class 12'] = cId;
        classMap['class 12 (non-acc)'] = cId;
        classMap['class 12 non-acc'] = cId;
        classMap['12'] = cId;
        classMap['class xii'] = cId;
        classMap['xii'] = cId;
      }

      const romanMap = {
        '1': 'i', '2': 'ii', '3': 'iii', '4': 'iv', '5': 'v',
        '6': 'vi', '7': 'vii', '8': 'viii', '9': 'ix', '10': 'x',
      };
      if (numStr.isNotEmpty && romanMap.containsKey(numStr)) {
        final r = romanMap[numStr]!;
        classMap[r] = cId;
        classMap['class $r'] = cId;
        classMap['class$r'] = cId;
        classMap['std $r'] = cId;
      }
    }

    List<int> resolveClassIds(String input) {
      final List<int> result = [];
      final clean = input.trim().toLowerCase();
      if (clean.isEmpty) return result;

      if (clean == 'all' || clean == 'all classes' || clean == '1-12' || clean == '1 to 12') {
        return classRes.map((c) => c['id'] as int).toList();
      }

      final rangeMatch = RegExp(
        r'^(?:class|std|standard)?\s*(\d{1,2})\s*(?:to|-)\s*(?:class|std|standard)?\s*(\d{1,2})$',
        caseSensitive: false,
      ).firstMatch(clean);
      if (rangeMatch != null) {
        final start = int.tryParse(rangeMatch.group(1)!) ?? 1;
        final end = int.tryParse(rangeMatch.group(2)!) ?? 1;
        for (int num = start; num <= end; num++) {
          final id = classMap['$num'];
          if (id != null && !result.contains(id)) result.add(id);
        }
        if (result.isNotEmpty) return result;
      }

      final parts = clean
          .split(RegExp(r'[,/;]'))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty);
      for (var part in parts) {
        if (classMap.containsKey(part)) {
          final id = classMap[part]!;
          if (!result.contains(id)) result.add(id);
          continue;
        }
        final stripped = part
            .replaceAll('class', '')
            .replaceAll('std', '')
            .replaceAll('standard', '')
            .replaceAll('grade', '')
            .trim();
        if (classMap.containsKey(stripped)) {
          final id = classMap[stripped]!;
          if (!result.contains(id)) result.add(id);
          continue;
        }
        for (var cl in classRes) {
          final cName = (cl['name'] as String).toLowerCase();
          if (cName == part || part.contains(cName) || cName.contains(part)) {
            final id = cl['id'] as int;
            if (!result.contains(id)) result.add(id);
            break;
          }
        }
      }
      return result;
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;

      int codeCol = 0;
      int nameCol = 1;
      int typeCol = 2;
      int classCol = 3;
      int rulingCol = 4;
      int pagesCol = 5;
      int rateCol = 6;
      int isElecCol = 7;

      // Per-region column indices (default -1 = not present)
      // Order: [PUDUCHERRY, KARAIKAL, MAHE, YANAM] x [11, 11ACC, 12, 12ACC]
      final Map<String, Map<String, int>> regionColMap = {
        'Puducherry': {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
        'Karaikal':   {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
        'Mahe':       {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
        'Yanam':      {'class_11': -1, 'class_11_acc': -1, 'class_12': -1, 'class_12_acc': -1},
      };
      // Legacy total-count columns fallback
      int c11Col = -1;
      int c11AccCol = -1;
      int c12Col = -1;
      int c12AccCol = -1;

      int startRow = 0;
      if (sheet.rows.isNotEmpty) {
        final headerRow = sheet.rows.first;
        bool foundHeader = false;
        for (int c = 0; c < headerRow.length; c++) {
          final val = headerRow[c]?.value?.toString().trim().toUpperCase().replaceAll(' ', '_').replaceAll('(', '').replaceAll(')', '') ?? '';
          if (val.contains('CODE')) { codeCol = c; foundHeader = true; }
          else if (val.contains('NAME') || val.contains('TITLE') || val.contains('DESC')) { nameCol = c; foundHeader = true; }
          else if (val == 'TYPE' || val.contains('NOTEBOOK_TYPE') || val.contains('CATEGORY')) { typeCol = c; foundHeader = true; }
          else if (val.contains('CLASS') || val.contains('STANDARD') || val.contains('STD')) { classCol = c; foundHeader = true; }
          else if (val.contains('RULING') || val.contains('LINE')) { rulingCol = c; foundHeader = true; }
          else if (val.contains('PAGE') || val.contains('PGS')) { pagesCol = c; foundHeader = true; }
          else if (val.contains('RATE') || val.contains('PRICE') || val.contains('COST') || val.contains('UNIT')) { rateCol = c; foundHeader = true; }
          else if (val.contains('ELECTIVE') || val.contains('STREAM')) { isElecCol = c; foundHeader = true; }
          // Per-region detection
          else if (val.startsWith('PUDUCHERRY') || val.startsWith('PDY') || val.startsWith('PUDU')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC')) regionColMap['Puducherry']!['class_11_acc'] = c;
            else if (val.contains('11')) regionColMap['Puducherry']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC')) regionColMap['Puducherry']!['class_12_acc'] = c;
            else if (val.contains('12')) regionColMap['Puducherry']!['class_12'] = c;
          }
          else if (val.startsWith('KARAIKAL') || val.startsWith('KKL') || val.startsWith('KRL')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC')) regionColMap['Karaikal']!['class_11_acc'] = c;
            else if (val.contains('11')) regionColMap['Karaikal']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC')) regionColMap['Karaikal']!['class_12_acc'] = c;
            else if (val.contains('12')) regionColMap['Karaikal']!['class_12'] = c;
          }
          else if (val.startsWith('MAHE') || val.startsWith('MAH')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC')) regionColMap['Mahe']!['class_11_acc'] = c;
            else if (val.contains('11')) regionColMap['Mahe']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC')) regionColMap['Mahe']!['class_12_acc'] = c;
            else if (val.contains('12')) regionColMap['Mahe']!['class_12'] = c;
          }
          else if (val.startsWith('YANAM') || val.startsWith('YNM')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC')) regionColMap['Yanam']!['class_11_acc'] = c;
            else if (val.contains('11')) regionColMap['Yanam']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC')) regionColMap['Yanam']!['class_12_acc'] = c;
            else if (val.contains('12')) regionColMap['Yanam']!['class_12'] = c;
          }
          // Legacy total-count columns
          else if (val == 'CLASS_11_COUNT' || val == 'CLASS_11') { c11Col = c; foundHeader = true; }
          else if (val == 'CLASS_11_ACC_COUNT' || val == 'CLASS_11_ACC') { c11AccCol = c; foundHeader = true; }
          else if (val == 'CLASS_12_COUNT' || val == 'CLASS_12') { c12Col = c; foundHeader = true; }
          else if (val == 'CLASS_12_ACC_COUNT' || val == 'CLASS_12_ACC') { c12AccCol = c; foundHeader = true; }
        }
        if (foundHeader) {
          startRow = 1;
        }
      }

      for (int i = startRow; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        final rawCode = (row.length > codeCol ? row[codeCol]?.value?.toString() : '') ?? '';
        final rawName = (row.length > nameCol ? row[nameCol]?.value?.toString() : '') ?? '';

        if (rawCode.toUpperCase().contains('NOTEBOOK_CODE') || rawCode.toUpperCase().contains('CODE') && rawName.toUpperCase().contains('NAME')) {
          continue;
        }

        totalProcessed++;
        final code = rawCode.trim().toUpperCase();
        final name = rawName.trim();
        final rawType = (row.length > typeCol ? row[typeCol]?.value?.toString() : '') ?? 'Exercise';
        final type = normalizeNotebookType(rawType);

        final classNameStr = (row.length > classCol ? row[classCol]?.value?.toString()?.trim() : '') ?? '';
        final rawRuling = (row.length > rulingCol ? row[rulingCol]?.value?.toString() : '') ?? 'Single Line';
        final rulingType = normalizeRulingType(rawRuling);

        final pageCount = row.length > pagesCol
            ? int.tryParse(row[pagesCol]?.value?.toString() ?? '80') ?? 80
            : 80;
        final rate = row.length > rateCol
            ? double.tryParse(row[rateCol]?.value?.toString() ?? '0') ?? 0.0
            : 0.0;

        final isElecInput = (row.length > isElecCol ? row[isElecCol]?.value?.toString()?.trim().toUpperCase() : '') ?? '';

        // Read per-region counts and build elective_region_counts JSON
        bool hasRegionCols = regionColMap.values.any((m) => m.values.any((v) => v != -1));
        Map<String, Map<String, int>> electiveRegionCountsMap = {};
        int c11 = 0, c11Acc = 0, c12 = 0, c12Acc = 0;

        if (hasRegionCols) {
          for (var region in regionColMap.keys) {
            final colMap = regionColMap[region]!;
            int r11 = colMap['class_11'] != -1 && row.length > colMap['class_11']! ? (int.tryParse(row[colMap['class_11']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            int r11a = colMap['class_11_acc'] != -1 && row.length > colMap['class_11_acc']! ? (int.tryParse(row[colMap['class_11_acc']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            int r12 = colMap['class_12'] != -1 && row.length > colMap['class_12']! ? (int.tryParse(row[colMap['class_12']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            int r12a = colMap['class_12_acc'] != -1 && row.length > colMap['class_12_acc']! ? (int.tryParse(row[colMap['class_12_acc']!]?.value?.toString().trim() ?? '0') ?? 0) : 0;
            if (r11 > 0 || r11a > 0 || r12 > 0 || r12a > 0) {
              electiveRegionCountsMap[region] = {'class_11': r11, 'class_11_acc': r11a, 'class_12': r12, 'class_12_acc': r12a};
              c11 += r11; c11Acc += r11a; c12 += r12; c12Acc += r12a;
            }
          }
        } else {
          // Backwards compat: legacy total-count columns → treat as Puducherry
          c11 = c11Col != -1 && row.length > c11Col ? (int.tryParse(row[c11Col]?.value?.toString().trim() ?? '0') ?? 0) : 0;
          c11Acc = c11AccCol != -1 && row.length > c11AccCol ? (int.tryParse(row[c11AccCol]?.value?.toString().trim() ?? '0') ?? 0) : 0;
          c12 = c12Col != -1 && row.length > c12Col ? (int.tryParse(row[c12Col]?.value?.toString().trim() ?? '0') ?? 0) : 0;
          c12Acc = c12AccCol != -1 && row.length > c12AccCol ? (int.tryParse(row[c12AccCol]?.value?.toString().trim() ?? '0') ?? 0) : 0;
          if (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0) {
            electiveRegionCountsMap['Puducherry'] = {'class_11': c11, 'class_11_acc': c11Acc, 'class_12': c12, 'class_12_acc': c12Acc};
          }
        }
        final electiveRegionCountsJson = electiveRegionCountsMap.isNotEmpty ? jsonEncode(electiveRegionCountsMap) : null;

        if (code.isEmpty || name.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: Notebook Code and Notebook Name are mandatory.');
          continue;
        }

        final validClassIds = resolveClassIds(classNameStr);
        final List<String> validClassNames = validClassIds
            .map((id) => idToClassName[id] ?? '')
            .where((n) => n.isNotEmpty)
            .toList();

        final primaryClassId = validClassIds.isNotEmpty
            ? validClassIds.first
            : (classRes.isNotEmpty ? classRes.first['id'] as int : 0);
        final applicableClassesText = validClassNames.isNotEmpty
            ? validClassNames.join(', ')
            : (classNameStr.isNotEmpty ? classNameStr : 'Class 1');

        final isElecLower = isElecInput.toLowerCase();
        bool isElec = isElecLower == 'yes' || isElecLower == 'y' || isElecLower == '1' || isElecLower == 'true' ||
                      isElecLower == 'elective' || isElecLower == 'stream' ||
                      c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0 ||
                      classNameStr.toLowerCase().contains('11') || classNameStr.toLowerCase().contains('12');

        try {
          final exist = await db.query(
            'notebook_items',
            where: 'UPPER(code) = ?',
            whereArgs: [code],
          );
          if (exist.isNotEmpty) {
            final existingStock = (exist.first['total_stock'] as int? ?? 0);
            await db.update(
              'notebook_items',
              {
                'name': name,
                'type': type,
                'class_level_id': primaryClassId,
                'ruling_type': rulingType,
                'page_count': pageCount,
                'rate': rate,
                'total_stock': existingStock,
                'applicable_classes': applicableClassesText,
                'is_elective': isElec ? 1 : 0,
                'class_11_count': c11,
                'class_11_acc_count': c11Acc,
                'class_12_count': c12,
                'class_12_acc_count': c12Acc,
                'elective_region_counts': electiveRegionCountsJson,
                if (electiveRegionCountsMap.isNotEmpty) 'elective_regions': electiveRegionCountsMap.keys.join(', '),
              },
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('notebook_items', {
              'code': code,
              'name': name,
              'type': type,
              'class_level_id': primaryClassId,
              'ruling_type': rulingType,
              'page_count': pageCount,
              'rate': rate,
              'total_stock': 0,
              'applicable_classes': applicableClassesText,
              'is_elective': isElec ? 1 : 0,
              'class_11_count': c11,
              'class_11_acc_count': c11Acc,
              'class_12_count': c12,
              'class_12_acc_count': c12Acc,
              'elective_region_counts': electiveRegionCountsJson,
              'elective_regions': electiveRegionCountsMap.isNotEmpty ? electiveRegionCountsMap.keys.join(', ') : 'All Regions',
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportNotebooksToExcel({String? typeFilter}) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT ni.*, cl.name as class_name
      FROM notebook_items ni
      JOIN class_levels cl ON ni.class_level_id = cl.id
    ''';
    List<dynamic> args = [];
    if (typeFilter != null && typeFilter.isNotEmpty && typeFilter != 'All Types') {
      sql += ' WHERE LOWER(ni.type) = LOWER(?)';
      args.add(typeFilter);
    }
    sql += ' ORDER BY cl.display_order ASC, ni.name ASC';
    final rows = await db.rawQuery(sql, args);

    final excel = Excel.createExcel();
    final Sheet sheet = excel['Notebook_Catalog_Export'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('Notebook Code'),
      TextCellValue('Notebook Name'),
      TextCellValue('Type'),
      TextCellValue('Applicable Classes'),
      TextCellValue('Ruling'),
      TextCellValue('Pages'),
      TextCellValue('Unit Rate (₹)'),
      TextCellValue('Is Elective / Stream'),
      // Per-region columns
      TextCellValue('PUDUCHERRY_11'), TextCellValue('PUDUCHERRY_11ACC'),
      TextCellValue('PUDUCHERRY_12'), TextCellValue('PUDUCHERRY_12ACC'),
      TextCellValue('KARAIKAL_11'),   TextCellValue('KARAIKAL_11ACC'),
      TextCellValue('KARAIKAL_12'),   TextCellValue('KARAIKAL_12ACC'),
      TextCellValue('MAHE_11'),       TextCellValue('MAHE_11ACC'),
      TextCellValue('MAHE_12'),       TextCellValue('MAHE_12ACC'),
      TextCellValue('YANAM_11'),      TextCellValue('YANAM_11ACC'),
      TextCellValue('YANAM_12'),      TextCellValue('YANAM_12ACC'),
    ]);

    const _expRegions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    const _expKeys = ['class_11', 'class_11_acc', 'class_12', 'class_12_acc'];

    for (var r in rows) {
      final isElec = (r['is_elective'] as int? ?? 0) == 1;
      Map<String, Map<String, int>> regionMap = {};
      if (isElec) {
        final jsonStr = r['elective_region_counts'] as String?;
        if (jsonStr != null && jsonStr.isNotEmpty) {
          try {
            final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
            decoded.forEach((reg, val) {
              if (val is Map<String, dynamic>) {
                regionMap[reg] = {
                  'class_11': (val['class_11'] as num? ?? 0).toInt(),
                  'class_11_acc': (val['class_11_acc'] as num? ?? 0).toInt(),
                  'class_12': (val['class_12'] as num? ?? 0).toInt(),
                  'class_12_acc': (val['class_12_acc'] as num? ?? 0).toInt(),
                };
              }
            });
          } catch (_) {}
        }
        if (regionMap.isEmpty) {
          regionMap['Puducherry'] = {
            'class_11': r['class_11_count'] as int? ?? 0,
            'class_11_acc': r['class_11_acc_count'] as int? ?? 0,
            'class_12': r['class_12_count'] as int? ?? 0,
            'class_12_acc': r['class_12_acc_count'] as int? ?? 0,
          };
        }
      }
      final List<CellValue> regionCells = [];
      for (var reg in _expRegions) {
        for (var key in _expKeys) {
          regionCells.add(IntCellValue(regionMap[reg]?[key] ?? 0));
        }
      }
      sheet.appendRow([
        TextCellValue(r['code'] as String? ?? ''),
        TextCellValue(r['name'] as String? ?? ''),
        TextCellValue(r['type'] as String? ?? ''),
        TextCellValue((r['applicable_classes'] as String?) ?? (r['class_name'] as String? ?? '')),
        TextCellValue(r['ruling_type'] as String? ?? ''),
        IntCellValue(r['page_count'] as int? ?? 80),
        DoubleCellValue((r['rate'] as num?)?.toDouble() ?? 0.0),
        TextCellValue(isElec ? 'YES' : 'NO'),
        ...regionCells,
      ]);
    }

    return await saveExcelWithPicker(excel, 'Notebook_Catalog_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 5B. NOTEBOOK CONFIGURATIONS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateNotebookConfigsTemplate() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Notebook_Configs_Template'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('CLASS_NAME'),
      TextCellValue('NOTEBOOK_CODE'),
      TextCellValue('NOTEBOOK_NAME'),
      TextCellValue('QUANTITY_PER_STUDENT'),
    ]);

    final db = await _dbHelper.database;
    const sql = '''
      SELECT nc.*, cl.name as class_name, ni.code as notebook_code, ni.name as notebook_name
      FROM notebook_configurations nc
      JOIN class_levels cl ON nc.class_level_id = cl.id
      JOIN notebook_items ni ON nc.notebook_item_id = ni.id
      ORDER BY cl.display_order ASC
      LIMIT 25
    ''';
    final res = await db.rawQuery(sql);

    if (res.isNotEmpty) {
      for (var r in res) {
        sheet.appendRow([
          TextCellValue(r['class_name'] as String? ?? ''),
          TextCellValue(r['notebook_code'] as String? ?? ''),
          TextCellValue(r['notebook_name'] as String? ?? ''),
          IntCellValue(r['quantity_per_student'] as int? ?? 1),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('Class 1'),
        TextCellValue('NB_CURSIVE_1'),
        TextCellValue('Cursive Writing Four Lines (80 Pgs)'),
        IntCellValue(2),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Notebook_Configs_Template.xlsx');
  }

  Future<ExcelImportResult> importNotebookConfigsFromExcel(String filePath) async {

    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;

    final classRes = await db.query('class_levels');
    final Map<String, int> classMap = {};
    for (var c in classRes) {
      final name = (c['name'] as String).toLowerCase().trim();
      final id = c['id'] as int;
      classMap[name] = id;
      final numOnly = name.replaceAll(RegExp(r'[^0-9]'), '');
      if (numOnly.isNotEmpty) {
        classMap[numOnly] = id;
        classMap['class $numOnly'] = id;
        classMap['class$numOnly'] = id;
        classMap['std $numOnly'] = id;
      }
      if (name.contains('lkg') || name.contains('pp1')) classMap['lkg'] = id;
      if (name.contains('ukg') || name.contains('pp2')) classMap['ukg'] = id;
      if (name.contains('11') && name.contains('acc')) classMap['11 acc'] = id;
      if (name.contains('12') && name.contains('acc')) classMap['12 acc'] = id;
    }

    final itemRes = await db.query('notebook_items');
    final Map<String, int> itemMap = {};
    for (var i in itemRes) {
      final id = i['id'] as int;
      final code = (i['code'] as String).toUpperCase().trim();
      final name = (i['name'] as String).toUpperCase().trim();
      itemMap[code] = id;
      itemMap[code.toLowerCase()] = id;
      itemMap[name] = id;
      itemMap[name.toLowerCase()] = id;
      itemMap[code.replaceAll('NB_', '')] = id;
      itemMap[code.replaceAll('NB_', '').toLowerCase()] = id;
      itemMap[name.split('(').first.trim()] = id;
      itemMap[name.split('(').first.trim().toLowerCase()] = id;
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;

      int classCol = 0;
      int codeCol = 1;
      int nameCol = 2;
      int qtyCol = 3;

      int startRow = 0;
      if (sheet.rows.isNotEmpty) {
        final headerRow = sheet.rows.first;
        bool foundHeader = false;
        for (int c = 0; c < headerRow.length; c++) {
          final val = headerRow[c]?.value?.toString().trim().toUpperCase().replaceAll(' ', '_') ?? '';
          if (val.contains('CLASS') || val.contains('STD')) { classCol = c; foundHeader = true; }
          else if (val.contains('CODE') || val.contains('ITEM_CODE')) { codeCol = c; foundHeader = true; }
          else if (val.contains('NAME') || val.contains('ITEM')) { nameCol = c; foundHeader = true; }
          else if (val.contains('QTY') || val.contains('QUANTITY') || val.contains('MULTIPLIER')) { qtyCol = c; foundHeader = true; }
        }
        if (foundHeader) startRow = 1;
      }

      for (int i = startRow; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;

        final rawClass = (row.length > classCol ? row[classCol]?.value?.toString() : '') ?? '';
        final rawCode = (row.length > codeCol ? row[codeCol]?.value?.toString() : '') ?? '';
        final rawName = (row.length > nameCol ? row[nameCol]?.value?.toString() : '') ?? '';

        if (rawClass.toUpperCase().contains('CLASS_NAME') || rawCode.toUpperCase().contains('NOTEBOOK_CODE')) {
          continue;
        }

        totalProcessed++;
        final cName = rawClass.trim();
        final nCode = rawCode.trim().toUpperCase();
        final nName = rawName.trim().toUpperCase();
        final qtyStr = row.length > qtyCol ? row[qtyCol]?.value?.toString() ?? '1' : '1';
        final qty = int.tryParse(qtyStr) ?? 1;

        int? classId = classMap[cName.toLowerCase()];
        if (classId == null) {
          final stripped = cName.toLowerCase().replaceAll('class', '').replaceAll('std', '').trim();
          classId = classMap[stripped];
        }

        int? itemId = itemMap[nCode];
        if (itemId == null && nName.isNotEmpty) {
          itemId = itemMap[nName];
          if (itemId == null) {
            itemId = itemMap[nName.toLowerCase()];
          }
        }
        if (itemId == null && nCode.isNotEmpty) {
          itemId = itemMap[nCode.toLowerCase()];
        }

        if (classId == null || itemId == null) {
          failedCount++;
          errors.add('Row ${i + 1}: Class "$cName" or Notebook "$nCode" not matched in catalog.');
          continue;
        }

        try {
          final exist = await db.query(
            'notebook_configurations',
            where: 'class_level_id = ? AND notebook_item_id = ?',
            whereArgs: [classId, itemId],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'notebook_configurations',
              {'quantity_per_student': qty},
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('notebook_configurations', {
              'class_level_id': classId,
              'notebook_item_id': itemId,
              'quantity_per_student': qty,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportNotebookConfigsToExcel() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Notebook_Configurations'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Class Level'),
      TextCellValue('Notebook Code'),
      TextCellValue('Notebook Name'),
      TextCellValue('Type'),
      TextCellValue('Ruling'),
      TextCellValue('Page Count'),
      TextCellValue('Multiplier Per Student'),
    ]);

    final db = await _dbHelper.database;
    const sql = '''
      SELECT nc.*, cl.name as class_name, ni.code as notebook_code, ni.name as notebook_name,
             ni.type as notebook_type, ni.ruling_type, ni.page_count
      FROM notebook_configurations nc
      JOIN class_levels cl ON nc.class_level_id = cl.id
      JOIN notebook_items ni ON nc.notebook_item_id = ni.id
      ORDER BY cl.display_order ASC, ni.name ASC
    ''';
    final res = await db.rawQuery(sql);

    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['class_name'] as String? ?? ''),
        TextCellValue(r['notebook_code'] as String? ?? ''),
        TextCellValue(r['notebook_name'] as String? ?? ''),
        TextCellValue(r['notebook_type'] as String? ?? ''),
        TextCellValue(r['ruling_type'] as String? ?? 'Standard'),
        IntCellValue(r['page_count'] as int? ?? 80),
        IntCellValue(r['quantity_per_student'] as int? ?? 1),
      ]);
    }

    return await saveExcelWithPicker(excel, 'Notebook_Configurations_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 6. REGIONS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateRegionsTemplate() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Regions_Template'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('REGION_CODE'),
      TextCellValue('REGION_NAME'),
      TextCellValue('DESCRIPTION'),
    ]);
    final db = await _dbHelper.database;
    final existingData = await db.query(
      'regions',
      orderBy: 'id ASC',
      limit: 20,
    );

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        sheet.appendRow([
          TextCellValue(r['code'] as String),
          TextCellValue(r['name'] as String),
          TextCellValue(r['description'] as String? ?? '—'),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('REG_NORTH'),
        TextCellValue('Northern Division'),
        TextCellValue('North Sub-District Region'),
      ]);
    }

    return await saveExcelWithPicker(excel, 'Regions_Template.xlsx');
  }

  Future<ExcelImportResult> importRegionsFromExcel(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;
      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;
        final code = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final name = row.length > 1
            ? row[1]?.value?.toString().trim() ?? ''
            : '';
        final desc = row.length > 2 ? row[2]?.value?.toString().trim() : null;

        if (code.isEmpty || name.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: Code and Name are required.');
          continue;
        }

        try {
          final exist = await db.query(
            'regions',
            where: 'code = ?',
            whereArgs: [code],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'regions',
              {'name': name, 'description': desc, 'updated_at': now},
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('regions', {
              'code': code,
              'name': name,
              'description': desc,
              'status': 'Active',
              'created_at': now,
              'updated_at': now,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }
    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportRegionsToExcel() async {
    final db = await _dbHelper.database;
    final res = await db.query('regions', orderBy: 'id ASC');
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Regions_Export'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Region Code'),
      TextCellValue('Region Name'),
      TextCellValue('Description'),
      TextCellValue('Status'),
    ]);
    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['code'] as String),
        TextCellValue(r['name'] as String),
        TextCellValue(r['description'] as String? ?? '—'),
        TextCellValue(r['status'] as String),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Regions_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 7. ZONES (TEMPLATE / IMPORT / EXPORT - WITH HEAD NAME, DESIGNATION, PHONE)
  // ---------------------------------------------------------------------------
  Future<String> generateZonesTemplate() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Zones_Template'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('ZONE_CODE'),
      TextCellValue('ZONE_NAME'),
      TextCellValue('REGION_CODE'),
      TextCellValue('HEAD_NAME'),
      TextCellValue('HEAD_DESIGNATION'),
      TextCellValue('PHONE'),
    ]);
    final db = await _dbHelper.database;
    const sql = '''
      SELECT z.*, r.code as region_code
      FROM zones z
      LEFT JOIN regions r ON z.region_id = r.id
      ORDER BY z.id ASC
    ''';
    final existingData = await db.rawQuery(sql);

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        sheet.appendRow([
          TextCellValue(r['code'] as String),
          TextCellValue(r['name'] as String),
          TextCellValue(r['region_code'] as String? ?? 'REG_NORTH'),
          TextCellValue(r['head_name'] as String? ?? '—'),
          TextCellValue(r['head_designation'] as String? ?? '—'),
          TextCellValue(r['phone'] as String? ?? '—'),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('ZONE_NORTH_1'),
        TextCellValue('North Zone 1'),
        TextCellValue('REG_NORTH'),
        TextCellValue('Dr. S. Kumar'),
        TextCellValue('Block Education Officer (BEO)'),
        TextCellValue('9876543210'),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Zones_Template.xlsx');
  }

  Future<ExcelImportResult> importZonesFromExcel(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;
    final regionsRes = await db.query('regions');

    final Map<String, int> regionCodeToId = {};
    for (var r in regionsRes) {
      regionCodeToId[(r['code'] as String).toUpperCase()] = r['id'] as int;
    }
    final defaultRegionId = regionsRes.isNotEmpty
        ? regionsRes.first['id'] as int
        : 1;
    final now = DateTime.now().toIso8601String();

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;
      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;
        final code = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final name = row.length > 1
            ? row[1]?.value?.toString().trim() ?? ''
            : '';
        final regCode = row.length > 2
            ? row[2]?.value?.toString().trim().toUpperCase() ?? ''
            : '';
        final headName = row.length > 3
            ? row[3]?.value?.toString().trim()
            : null;
        final headDesig = row.length > 4
            ? row[4]?.value?.toString().trim()
            : null;
        final phone = row.length > 5 ? row[5]?.value?.toString().trim() : null;

        if (code.isEmpty || name.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: Code and Name are mandatory.');
          continue;
        }

        final regionId = regionCodeToId[regCode] ?? defaultRegionId;

        try {
          final exist = await db.query(
            'zones',
            where: 'code = ?',
            whereArgs: [code],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'zones',
              {
                'region_id': regionId,
                'name': name,
                'head_name': headName,
                'head_designation': headDesig,
                'phone': phone,
                'updated_at': now,
              },
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('zones', {
              'region_id': regionId,
              'code': code,
              'name': name,
              'head_name': headName,
              'head_designation': headDesig,
              'phone': phone,
              'status': 'Active',
              'created_at': now,
              'updated_at': now,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }
    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportZonesToExcel() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT z.*, r.name as region_name
      FROM zones z
      LEFT JOIN regions r ON z.region_id = r.id
      ORDER BY z.id ASC
    ''';
    final res = await db.rawQuery(sql);
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Zones_Export'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Zone Code'),
      TextCellValue('Zone Name'),
      TextCellValue('Region'),
      TextCellValue('Head / Officer Name'),
      TextCellValue('Designation'),
      TextCellValue('Phone'),
      TextCellValue('Status'),
    ]);
    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['code'] as String),
        TextCellValue(r['name'] as String),
        TextCellValue(r['region_name'] as String? ?? '—'),
        TextCellValue(r['head_name'] as String? ?? '—'),
        TextCellValue(r['head_designation'] as String? ?? '—'),
        TextCellValue(r['phone'] as String? ?? '—'),
        TextCellValue(r['status'] as String),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Zones_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 8. GLOBAL BUDGETS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateBudgetsTemplate() async {
    await _dbHelper.ensureBudgetSchemaPublic();
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Budgets_Template'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('ACADEMIC_YEAR'),
      TextCellValue('CLOTH_BUDGET'),
      TextCellValue('STITCHING_BUDGET'),
      TextCellValue('SHOE_BUDGET'),
      TextCellValue('BAG_BUDGET'),
      TextCellValue('NCERT_BUDGET'),
      TextCellValue('SAMACHEER_BUDGET'),
      TextCellValue('CURSIVE_NOTEBOOK_BUDGET'),
      TextCellValue('EXERCISE_NOTEBOOK_BUDGET'),
    ]);
    final db = await _dbHelper.database;
    const sql = '''
      SELECT gb.*, ay.name as academic_year_name
      FROM global_budgets gb
      JOIN academic_years ay ON gb.academic_year_id = ay.id
      ORDER BY ay.id DESC
      LIMIT 20
    ''';
    final existingData = await db.rawQuery(sql);
    final ayList = await db.query('academic_years', orderBy: 'id DESC');

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        sheet.appendRow([
          TextCellValue(r['academic_year_name'] as String),
          DoubleCellValue((r['cloth_budget'] as num? ?? 0.0).toDouble()),
          DoubleCellValue((r['stitching_budget'] as num? ?? 0.0).toDouble()),
          DoubleCellValue((r['shoe_budget'] as num? ?? 0.0).toDouble()),
          DoubleCellValue((r['bag_budget'] as num? ?? 0.0).toDouble()),
          DoubleCellValue((r['ncert_books'] as num? ?? 0.0).toDouble()),
          DoubleCellValue((r['samacheer_books'] as num? ?? 0.0).toDouble()),
          DoubleCellValue((r['ncert_notes'] as num? ?? 0.0).toDouble()),
          DoubleCellValue((r['samacheer_notes'] as num? ?? 0.0).toDouble()),
        ]);
      }
    } else {
      for (var ay in ayList) {
        sheet.appendRow([
          TextCellValue(ay['name'] as String),
          DoubleCellValue(15000000.0),
          DoubleCellValue(5000000.0),
          DoubleCellValue(3500000.0),
          DoubleCellValue(2500000.0),
          DoubleCellValue(8000000.0),
          DoubleCellValue(12000000.0),
          DoubleCellValue(3000000.0),
          DoubleCellValue(4000000.0),
        ]);
      }
    }
    return await saveExcelWithPicker(excel, 'Global_Budget_Import_Template.xlsx');
  }

  Future<ExcelImportResult> importBudgetsFromExcel(String filePath) async {
    await _dbHelper.ensureBudgetSchemaPublic();
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, insertedCount = 0, updatedCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;
    final ayRes = await db.query('academic_years');

    final Map<String, int> ayNameToId = {};
    for (var a in ayRes) {
      ayNameToId[(a['name'] as String).trim()] = a['id'] as int;
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;
      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;
        final ayName = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';

        double clothB = 0.0;
        double stitchB = 0.0;
        double shoeB = 0.0;
        double bagB = 0.0;
        double ncertB = 0.0;
        double samB = 0.0;
        double cursB = 0.0;
        double exeB = 0.0;

        if (row.length >= 9) {
          clothB = double.tryParse(row[1]?.value?.toString() ?? '0') ?? 0.0;
          stitchB = double.tryParse(row[2]?.value?.toString() ?? '0') ?? 0.0;
          shoeB = double.tryParse(row[3]?.value?.toString() ?? '0') ?? 0.0;
          bagB = double.tryParse(row[4]?.value?.toString() ?? '0') ?? 0.0;
          ncertB = double.tryParse(row[5]?.value?.toString() ?? '0') ?? 0.0;
          samB = double.tryParse(row[6]?.value?.toString() ?? '0') ?? 0.0;
          cursB = double.tryParse(row[7]?.value?.toString() ?? '0') ?? 0.0;
          exeB = double.tryParse(row[8]?.value?.toString() ?? '0') ?? 0.0;
        } else if (row.length >= 7) {
          // Legacy format compatibility
          clothB = double.tryParse(row[1]?.value?.toString() ?? '0') ?? 0.0;
          stitchB = double.tryParse(row[2]?.value?.toString() ?? '0') ?? 0.0;
          ncertB = double.tryParse(row[3]?.value?.toString() ?? '0') ?? 0.0;
          samB = double.tryParse(row[4]?.value?.toString() ?? '0') ?? 0.0;
          cursB = double.tryParse(row[5]?.value?.toString() ?? '0') ?? 0.0;
          exeB = double.tryParse(row[6]?.value?.toString() ?? '0') ?? 0.0;
        }

        final ayId = ayNameToId[ayName];
        if (ayId == null) {
          failedCount++;
          errors.add('Row ${i + 1}: Academic Year "$ayName" not found in system.');
          continue;
        }

        try {
          final exist = await db.query(
            'global_budgets',
            where: 'academic_year_id = ?',
            whereArgs: [ayId],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'global_budgets',
              {
                'cloth_budget': clothB,
                'stitching_budget': stitchB,
                'shoe_budget': shoeB,
                'bag_budget': bagB,
                'ncert_books': ncertB,
                'samacheer_books': samB,
                'ncert_notes': cursB,
                'samacheer_notes': exeB,
              },
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
            updatedCount++;
          } else {
            await db.insert('global_budgets', {
              'academic_year_id': ayId,
              'cloth_budget': clothB,
              'stitching_budget': stitchB,
              'shoe_budget': shoeB,
              'bag_budget': bagB,
              'ncert_books': ncertB,
              'samacheer_books': samB,
              'ncert_notes': cursB,
              'samacheer_notes': exeB,
            });
            insertedCount++;
          }
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Import failed ($e).');
        }
      }
    }
    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInserted: insertedCount,
      rowsUpdated: updatedCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportBudgetsToExcel() async {
    await _dbHelper.ensureBudgetSchemaPublic();
    final db = await _dbHelper.database;
    const sql = '''
      SELECT gb.*, ay.name as academic_year_name
      FROM global_budgets gb
      JOIN academic_years ay ON gb.academic_year_id = ay.id
      ORDER BY ay.id DESC
    ''';
    final res = await db.rawQuery(sql);
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Global_Budgets_Export'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Academic Session'),
      TextCellValue('Cloth Budget (₹)'),
      TextCellValue('Stitching Budget (₹)'),
      TextCellValue('Shoe Budget (₹)'),
      TextCellValue('Bag Budget (₹)'),
      TextCellValue('NCERT Budget (₹)'),
      TextCellValue('Samacheer Budget (₹)'),
      TextCellValue('Cursive Notebook Budget (₹)'),
      TextCellValue('Exercise Notebook Budget (₹)'),
    ]);
    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['academic_year_name'] as String),
        DoubleCellValue((r['cloth_budget'] as num? ?? 0.0).toDouble()),
        DoubleCellValue((r['stitching_budget'] as num? ?? 0.0).toDouble()),
        DoubleCellValue((r['shoe_budget'] as num? ?? 0.0).toDouble()),
        DoubleCellValue((r['bag_budget'] as num? ?? 0.0).toDouble()),
        DoubleCellValue((r['ncert_books'] as num? ?? 0.0).toDouble()),
        DoubleCellValue((r['samacheer_books'] as num? ?? 0.0).toDouble()),
        DoubleCellValue((r['ncert_notes'] as num? ?? 0.0).toDouble()),
        DoubleCellValue((r['samacheer_notes'] as num? ?? 0.0).toDouble()),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Global_Budgets_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 9. UNIFORM CONFIGURATIONS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateUniformConfigsTemplate() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Uniform_Configs_Template'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('CLASS_NAME'),
      TextCellValue('GENDER'),
      TextCellValue('ITEM_CODE'),
      TextCellValue('METER_PER_SET'),
    ]);

    final db = await _dbHelper.database;
    const sql = '''
      SELECT uc.*, cl.name as class_name, ui.code as item_code
      FROM uniform_configurations uc
      JOIN class_levels cl ON uc.class_level_id = cl.id
      JOIN uniform_items ui ON uc.uniform_item_id = ui.id
      ORDER BY cl.display_order ASC
      LIMIT 20
    ''';
    final res = await db.rawQuery(sql);

    if (res.isNotEmpty) {
      for (var r in res) {
        sheet.appendRow([
          TextCellValue(r['class_name'] as String),
          TextCellValue(r['gender'] as String),
          TextCellValue(r['item_code'] as String),
          DoubleCellValue((r['meter'] as num).toDouble()),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('Class 1'),
        TextCellValue('Boys'),
        TextCellValue('UNI_SHIRT'),
        DoubleCellValue(1.00),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Uniform_Configs_Template.xlsx');
  }

  Future<ExcelImportResult> importUniformConfigsFromExcel(
    String filePath,
  ) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;

    final classRes = await db.query('class_levels');
    final Map<String, int> classMap = {};
    for (var c in classRes) {
      final name = (c['name'] as String).toLowerCase().trim();
      final id = c['id'] as int;
      classMap[name] = id;
      classMap[name.replaceAll('class ', '')] = id;
      if (name == 'class 1' || name == 'class i') { classMap['class 1'] = id; classMap['class i'] = id; }
      if (name == 'class 2' || name == 'class ii') { classMap['class 2'] = id; classMap['class ii'] = id; }
      if (name == 'class 3' || name == 'class iii') { classMap['class 3'] = id; classMap['class iii'] = id; }
      if (name == 'class 4' || name == 'class iv') { classMap['class 4'] = id; classMap['class iv'] = id; }
      if (name == 'class 5' || name == 'class v') { classMap['class 5'] = id; classMap['class v'] = id; }
      if (name == 'class 6' || name == 'class vi') { classMap['class 6'] = id; classMap['class vi'] = id; }
      if (name == 'class 7' || name == 'class vii') { classMap['class 7'] = id; classMap['class vii'] = id; }
      if (name == 'class 8' || name == 'class viii') { classMap['class 8'] = id; classMap['class viii'] = id; }
      if (name == 'class 9' || name == 'class ix') { classMap['class 9'] = id; classMap['class ix'] = id; }
      if (name == 'class 10' || name == 'class x') { classMap['class 10'] = id; classMap['class x'] = id; }
      if (name == 'class 11' || name == 'class xi') { classMap['class 11'] = id; classMap['class xi'] = id; }
      if (name == 'class 12' || name == 'class xii') { classMap['class 12'] = id; classMap['class xii'] = id; }
    }

    final itemRes = await db.query('uniform_items');
    final Map<String, int> itemMap = {};
    for (var i in itemRes) {
      final id = i['id'] as int;
      final code = (i['code'] as String).toUpperCase().trim();
      final name = (i['name'] as String).toUpperCase().trim();
      itemMap[code] = id;
      itemMap[name] = id;
      itemMap[code.replaceAll(RegExp(r'^UNI_'), '')] = id;
      itemMap.putIfAbsent(name.split(' ').first, () => id);
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;
      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;
        final cName = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final gender = row.length > 1
            ? row[1]?.value?.toString().trim() ?? 'Boys'
            : 'Boys';
        final iCode = row.length > 2
            ? row[2]?.value?.toString().trim().toUpperCase() ?? ''
            : '';
        final meter = row.length > 3
            ? double.tryParse(row[3]?.value?.toString() ?? '1.0') ?? 1.0
            : 1.0;

        final classId = classMap[cName.toLowerCase()];
        final itemId = itemMap[iCode];

        if (classId == null || itemId == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Class "$cName" or Garment Code "$iCode" not found.',
          );
          continue;
        }

        try {
          final exist = await db.query(
            'uniform_configurations',
            where: 'class_level_id = ? AND gender = ? AND uniform_item_id = ?',
            whereArgs: [classId, gender, itemId],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'uniform_configurations',
              {'meter': meter},
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('uniform_configurations', {
              'class_level_id': classId,
              'gender': gender,
              'uniform_item_id': itemId,
              'meter': meter,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }
    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportUniformConfigsToExcel() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT uc.*, cl.name as class_name, ui.name as item_name, ui.code as item_code
      FROM uniform_configurations uc
      JOIN class_levels cl ON uc.class_level_id = cl.id
      JOIN uniform_items ui ON uc.uniform_item_id = ui.id
      ORDER BY cl.display_order ASC
    ''';
    final res = await db.rawQuery(sql);
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Uniform_Configs_Export'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Class Level'),
      TextCellValue('Gender'),
      TextCellValue('Garment Code'),
      TextCellValue('Garment Name'),
      TextCellValue('Fabric Required Per Set (m)'),
    ]);
    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['class_name'] as String),
        TextCellValue(r['gender'] as String),
        TextCellValue(r['item_code'] as String),
        TextCellValue(r['item_name'] as String),
        DoubleCellValue((r['meter'] as num).toDouble()),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Uniform_Configs_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 10. TAILORING COSTS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateTailoringCostsTemplate() async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Tailoring_Costs_Template'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('CLASS_NAME'),
      TextCellValue('GENDER'),
      TextCellValue('ITEM_CODE'),
      TextCellValue('STITCHING_RATE_PER_SET'),
    ]);

    final db = await _dbHelper.database;
    const sql = '''
      SELECT tc.*, cl.name as class_name, ui.code as item_code
      FROM tailoring_costs tc
      JOIN class_levels cl ON tc.class_level_id = cl.id
      JOIN uniform_items ui ON tc.uniform_item_id = ui.id
      ORDER BY cl.display_order ASC
      LIMIT 20
    ''';
    final res = await db.rawQuery(sql);

    if (res.isNotEmpty) {
      for (var r in res) {
        sheet.appendRow([
          TextCellValue(r['class_name'] as String),
          TextCellValue(r['gender'] as String),
          TextCellValue(r['item_code'] as String),
          DoubleCellValue((r['cost'] as num).toDouble()),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('Class 1'),
        TextCellValue('Boys'),
        TextCellValue('UNI_SHIRT'),
        DoubleCellValue(75.00),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Tailoring_Costs_Template.xlsx');
  }

  Future<ExcelImportResult> importTailoringCostsFromExcel(
    String filePath,
  ) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;

    final classRes = await db.query('class_levels');
    final Map<String, int> classMap = {};
    for (var c in classRes) {
      final name = (c['name'] as String).toLowerCase().trim();
      final id = c['id'] as int;
      classMap[name] = id;
      classMap[name.replaceAll('class ', '')] = id;
      if (name == 'class 1' || name == 'class i') { classMap['class 1'] = id; classMap['class i'] = id; }
      if (name == 'class 2' || name == 'class ii') { classMap['class 2'] = id; classMap['class ii'] = id; }
      if (name == 'class 3' || name == 'class iii') { classMap['class 3'] = id; classMap['class iii'] = id; }
      if (name == 'class 4' || name == 'class iv') { classMap['class 4'] = id; classMap['class iv'] = id; }
      if (name == 'class 5' || name == 'class v') { classMap['class 5'] = id; classMap['class v'] = id; }
      if (name == 'class 6' || name == 'class vi') { classMap['class 6'] = id; classMap['class vi'] = id; }
      if (name == 'class 7' || name == 'class vii') { classMap['class 7'] = id; classMap['class vii'] = id; }
      if (name == 'class 8' || name == 'class viii') { classMap['class 8'] = id; classMap['class viii'] = id; }
      if (name == 'class 9' || name == 'class ix') { classMap['class 9'] = id; classMap['class ix'] = id; }
      if (name == 'class 10' || name == 'class x') { classMap['class 10'] = id; classMap['class x'] = id; }
      if (name == 'class 11' || name == 'class xi') { classMap['class 11'] = id; classMap['class xi'] = id; }
      if (name == 'class 12' || name == 'class xii') { classMap['class 12'] = id; classMap['class xii'] = id; }
    }

    final itemRes = await db.query('uniform_items');
    final Map<String, int> itemMap = {};
    for (var i in itemRes) {
      final id = i['id'] as int;
      final code = (i['code'] as String).toUpperCase().trim();
      final name = (i['name'] as String).toUpperCase().trim();
      itemMap[code] = id;
      itemMap[name] = id;
      itemMap[code.replaceAll(RegExp(r'^UNI_'), '')] = id;
      itemMap.putIfAbsent(name.split(' ').first, () => id);
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;
      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;
        final cName = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final gender = row.length > 1
            ? row[1]?.value?.toString().trim() ?? 'Boys'
            : 'Boys';
        final iCode = row.length > 2
            ? row[2]?.value?.toString().trim().toUpperCase() ?? ''
            : '';
        final cost = row.length > 3
            ? double.tryParse(row[3]?.value?.toString() ?? '75.0') ?? 75.0
            : 75.0;

        final classId = classMap[cName.toLowerCase()];
        final itemId = itemMap[iCode];

        if (classId == null || itemId == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Class "$cName" or Garment Code "$iCode" not found.',
          );
          continue;
        }

        try {
          final exist = await db.query(
            'tailoring_costs',
            where: 'class_level_id = ? AND gender = ? AND uniform_item_id = ?',
            whereArgs: [classId, gender, itemId],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'tailoring_costs',
              {'cost': cost},
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('tailoring_costs', {
              'class_level_id': classId,
              'gender': gender,
              'uniform_item_id': itemId,
              'cost': cost,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }
    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportTailoringCostsToExcel() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT tc.*, cl.name as class_name, ui.name as item_name, ui.code as item_code
      FROM tailoring_costs tc
      JOIN class_levels cl ON tc.class_level_id = cl.id
      JOIN uniform_items ui ON tc.uniform_item_id = ui.id
      ORDER BY cl.display_order ASC
    ''';
    final res = await db.rawQuery(sql);
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Tailoring_Costs_Export'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Class Level'),
      TextCellValue('Gender'),
      TextCellValue('Garment Code'),
      TextCellValue('Garment Name'),
      TextCellValue('Stitching Rate Per Set (₹)'),
    ]);
    for (var r in res) {
      sheet.appendRow([
        TextCellValue(r['class_name'] as String),
        TextCellValue(r['gender'] as String),
        TextCellValue(r['item_code'] as String),
        TextCellValue(r['item_name'] as String),
        DoubleCellValue((r['cost'] as num).toDouble()),
      ]);
    }
    return await saveExcelWithPicker(excel, 'Tailoring_Costs_Export.xlsx');
  }

  // ---------------------------------------------------------------------------
  // 11. UNIFORM DISTRIBUTIONS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateUniformDistributionsTemplate({
    int allocationMode = 1,
  }) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Uniform_Distributions_Template'];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    final ayRes = await db.query('academic_years', where: 'is_active = 1', limit: 1);
    final anyAy = ayRes.isNotEmpty ? ayRes : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    final activeAyName = anyAy.isNotEmpty ? (anyAy.first['name'] as String? ?? '').trim() : '';
    final activeAyId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;

    final schools = await db.rawQuery('''
      SELECT s.*, sbs.uniform_classes 
      FROM schools s 
      LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
      WHERE s.status = 'Active' AND COALESCE(sbs.uniform_enabled, 1) = 1 
      ORDER BY s.name ASC
    ''');
    final items = await db.query('uniform_items', orderBy: 'id ASC');
    final casteCats = await db.query('caste_categories');

    if (allocationMode == 0) {
      // 1. ALL ITEMS (Consolidated per School)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('TOTAL_CENSUS_DEMAND'),
        TextCellValue('TOTAL_DISTRIBUTED_SETS'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';
        final uClasses = s['uniform_classes'] as String?;

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        int totalCensus = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(uClasses, cName)) {
            totalCensus += ((cr['boys_count'] as num? ?? 0) + (cr['girls_count'] as num? ?? 0)).toInt();
          }
        }
        if (totalCensus == 0) totalCensus = 100;

        sheet.appendRow([
          TextCellValue(activeAyName),
          TextCellValue(uCode),
          TextCellValue(sName),
          IntCellValue(totalCensus),
          IntCellValue(totalCensus),
        ]);
      }
    } else if (allocationMode == 1) {
      // 2. ITEM-SPECIFIC (Per Garment Item with Available Stock)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('GARMENT_CODE'),
        TextCellValue('GARMENT_NAME'),
        TextCellValue('GENDER_APPLICABILITY'),
        TextCellValue('TARGET_DEMAND'),
        TextCellValue('AVAILABLE_WAREHOUSE_STOCK'),
        TextCellValue('TOTAL_DISTRIBUTED_SETS'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';
        final uClasses = s['uniform_classes'] as String?;

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        int totalBoys = 0;
        int totalGirls = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(uClasses, cName)) {
            totalBoys += (cr['boys_count'] as num? ?? 0).toInt();
            totalGirls += (cr['girls_count'] as num? ?? 0).toInt();
          }
        }
        final totalAll = totalBoys + totalGirls;

        for (var item in items) {
          final iCode = item['code'] as String? ?? '';
          final iName = item['name'] as String? ?? '';
          final genderApp = (item['gender_applicability'] as String? ?? 'All').toLowerCase();
          final iStock = (item['total_stock'] as num? ?? 0).toInt();

          int demand = totalAll;
          if (genderApp.contains('boy')) {
            demand = totalBoys > 0 ? totalBoys : (totalAll * 0.5).round();
          } else if (genderApp.contains('girl')) {
            demand = totalGirls > 0 ? totalGirls : (totalAll * 0.5).round();
          }
          if (demand == 0) demand = 50;

          sheet.appendRow([
            TextCellValue(activeAyName),
            TextCellValue(uCode),
            TextCellValue(sName),
            TextCellValue(iCode),
            TextCellValue(iName),
            TextCellValue(item['gender_applicability'] as String? ?? 'All'),
            IntCellValue(demand),
            IntCellValue(iStock),
            IntCellValue(demand),
          ]);
        }
      }
    } else {
      // 3. CASTE-WISE (with Available Stock)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('GARMENT_CODE'),
        TextCellValue('GARMENT_NAME'),
        TextCellValue('AVAILABLE_WAREHOUSE_STOCK'),
        TextCellValue('SC_TARGET_SETS'),
        TextCellValue('SC_DISPATCHED_SETS'),
        TextCellValue('OEBC_TARGET_SETS'),
        TextCellValue('OEBC_DISPATCHED_SETS'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';
        final uClasses = s['uniform_classes'] as String?;

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        int totalSc = 0;
        int totalOebc = 0;

        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (!isClassEnabled(uClasses, cName)) continue;

          final scId = cr['id'] as int;
          final casteRows = await db.query(
            'caste_student_counts',
            where: 'student_count_id = ?',
            whereArgs: [scId],
          );
          for (var cRow in casteRows) {
            final catId = cRow['caste_category_id'] as int;
            final cat = casteCats.where((c) => c['id'] == catId).firstOrNull;
            final isSc = cat != null && ((cat['code'] as String? ?? '').toUpperCase() == 'SC' || (cat['name'] as String? ?? '').toUpperCase().contains('SCHEDULED'));
            final sum = ((cRow['boys_count'] as num? ?? 0) + (cRow['girls_count'] as num? ?? 0)).toInt();
            if (isSc) totalSc += sum; else totalOebc += sum;
          }
        }

        for (var item in items) {
          final iCode = item['code'] as String? ?? '';
          final iName = item['name'] as String? ?? '';
          final iStock = (item['total_stock'] as num? ?? 0).toInt();

          int itemSc = totalSc > 0 ? totalSc : 30;
          int itemOebc = totalOebc > 0 ? totalOebc : 70;

          sheet.appendRow([
            TextCellValue(activeAyName),
            TextCellValue(uCode),
            TextCellValue(sName),
            TextCellValue(iCode),
            TextCellValue(iName),
            IntCellValue(iStock),
            IntCellValue(itemSc),
            IntCellValue(itemSc),
            IntCellValue(itemOebc),
            IntCellValue(itemOebc),
          ]);
        }
      }
    }

    final modeSuffix = allocationMode == 0 ? '_AllItems' : (allocationMode == 1 ? '_ItemSpecific' : '_CasteWise');
    return await saveExcelWithPicker(
      excel,
      'Uniform_Distributions_Template$modeSuffix.xlsx',
    );
  }

  Future<ExcelImportResult> importUniformDistributionsFromExcel(
    String filePath,
  ) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;

    final ayRes = await db.query('academic_years');
    final Map<String, int> ayMap = {};
    for (var a in ayRes) {
      ayMap[(a['name'] as String).trim()] = a['id'] as int;
    }

    final schoolRes = await db.query('schools');
    final Map<String, int> schoolMap = {};
    final Map<int, String> schoolNameMap = {};
    for (var s in schoolRes) {
      final uCode = (s['udise_code'] as String? ?? '').trim().toLowerCase();
      final sName = (s['name'] as String? ?? '').trim().toLowerCase();
      final sId = s['id'] as int?;
      if (sId != null) {
        schoolNameMap[sId] = s['name'] as String? ?? '';
        if (uCode.isNotEmpty) schoolMap[uCode] = sId;
        if (sName.isNotEmpty) {
          schoolMap[sName] = sId;
          schoolMap.putIfAbsent(sName.replaceAll(RegExp(r'[^a-z0-9]'), ''), () => sId);
        }
      }
    }

    final itemRes = await db.query('uniform_items');
    final Map<String, int> itemMap = {};
    final Map<int, String> itemNameMap = {};
    final Map<int, int> itemStockMap = {};
    final List<int> allItemIds = [];
    for (var i in itemRes) {
      final id = i['id'] as int;
      allItemIds.add(id);
      final code = (i['code'] as String).toUpperCase().trim();
      final name = (i['name'] as String).toUpperCase().trim();
      final stock = (i['total_stock'] as num? ?? 0).toInt();
      itemStockMap[id] = stock;
      itemNameMap[id] = i['name'] as String? ?? code;
      itemMap[code] = id;
      itemMap[name] = id;
      itemMap[code.replaceAll(RegExp(r'^UNI_'), '')] = id;
      itemMap.putIfAbsent(name.split(' ').first, () => id);
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows[0].map((c) => getCellValueString(c).toUpperCase().trim()).toList();
      final isConsolidated = headerRow.contains('TOTAL_CENSUS_DEMAND') || (!headerRow.contains('GARMENT_CODE') && !headerRow.contains('ITEM_CODE_OR_NAME'));
      final isCasteWise = headerRow.contains('SC_DISPATCHED_SETS') || headerRow.contains('SC_TARGET_SETS') || headerRow.contains('SC_DISPATCHED_QTY');

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;
        totalProcessed++;

        final ayName = row.isNotEmpty ? getCellValueString(row[0]) : '';
        final schoolInput = row.length > 1 ? getCellValueString(row[1]).toLowerCase() : '';
        final ayId = ayMap[ayName] ?? (ayMap.isNotEmpty ? ayMap.values.first : 1);

        int? schoolId = schoolMap[schoolInput];
        if (schoolId == null && row.length > 2) {
          final sNameAlt = getCellValueString(row[2]).toLowerCase();
          schoolId = schoolMap[sNameAlt] ?? schoolMap[sNameAlt.replaceAll(RegExp(r'[^a-z0-9]'), '')];
        }
        if (schoolId == null && schoolInput.isNotEmpty) {
          final cleanKey = schoolInput.replaceAll(RegExp(r'[^a-z0-9]'), '');
          schoolId = schoolMap[cleanKey];
          if (schoolId == null) {
            for (var entry in schoolMap.entries) {
              if (entry.key.contains(schoolInput) || schoolInput.contains(entry.key)) {
                schoolId = entry.value;
                break;
              }
            }
          }
        }

        if (schoolId == null) {
          failedCount++;
          errors.add('Row ${i + 1}: School "$schoolInput" not resolved in database.');
          continue;
        }

        final schoolDisplayName = schoolNameMap[schoolId] ?? schoolInput;

        try {
          if (isConsolidated) {
            // Mode 0: Consolidated
            final distSets = row.length > 4 ? int.tryParse(getCellValueString(row[4]).replaceAll(',', '')) ?? 0 : (row.length > 3 ? int.tryParse(getCellValueString(row[3]).replaceAll(',', '')) ?? 0 : 0);

            for (var itemId in allItemIds) {
              final iStock = itemStockMap[itemId] ?? 0;
              final iName = itemNameMap[itemId] ?? 'Garment #$itemId';

              if (iStock == 0 && distSets > 0) {
                errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$iName" - Requested $distSets sets, but Central Warehouse Stock is 0!');
              } else if (distSets > iStock) {
                errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$iName" - Requested $distSets sets, but Warehouse Stock only has $iStock sets (Deficit: ${distSets - iStock})!');
              }

              final exist = await db.query(
                'uniform_distributions',
                where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
                whereArgs: [ayId, schoolId, itemId],
              );
              if (exist.isNotEmpty) {
                await db.update(
                  'uniform_distributions',
                  {'target_qty': distSets, 'old_stock': 0, 'distributed_qty': distSets},
                  where: 'id = ?',
                  whereArgs: [exist.first['id']],
                );
              } else {
                await db.insert('uniform_distributions', {
                  'academic_year_id': ayId,
                  'school_id': schoolId,
                  'uniform_item_id': itemId,
                  'target_qty': distSets,
                  'old_stock': 0,
                  'distributed_qty': distSets,
                });
              }
            }
            successCount++;
          } else if (isCasteWise) {
            // Mode 2: Caste-Wise
            final iCode = row.length > 3 ? getCellValueString(row[3]).toUpperCase() : (row.length > 2 ? getCellValueString(row[2]).toUpperCase() : '');
            final itemId = itemMap[iCode];
            if (itemId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Garment Code "$iCode" not found.');
              continue;
            }

            final iStock = itemStockMap[itemId] ?? 0;
            final iName = itemNameMap[itemId] ?? iCode;

            int scDistIdx = headerRow.indexOf('SC_DISPATCHED_SETS');
            int oebcDistIdx = headerRow.indexOf('OEBC_DISPATCHED_SETS');
            if (scDistIdx == -1) scDistIdx = headerRow.indexOf('SC_DISPATCHED_QTY');
            if (oebcDistIdx == -1) oebcDistIdx = headerRow.indexOf('OEBC_DISPATCHED_QTY');
            if (scDistIdx == -1) scDistIdx = row.length > 7 ? 7 : 6;
            if (oebcDistIdx == -1) oebcDistIdx = row.length > 9 ? 9 : 8;

            final scDist = row.length > scDistIdx ? int.tryParse(getCellValueString(row[scDistIdx]).replaceAll(',', '')) ?? 0 : 0;
            final oebcDist = row.length > oebcDistIdx ? int.tryParse(getCellValueString(row[oebcDistIdx]).replaceAll(',', '')) ?? 0 : 0;
            final totalDist = scDist + oebcDist;

            if (iStock == 0 && totalDist > 0) {
              errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $totalDist sets, but Central Warehouse Stock is 0!');
            } else if (totalDist > iStock) {
              errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $totalDist sets, but Warehouse Stock only has $iStock sets (Deficit: ${totalDist - iStock})!');
            }

            final exist = await db.query(
              'uniform_distributions',
              where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
              whereArgs: [ayId, schoolId, itemId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'uniform_distributions',
                {'target_qty': totalDist, 'old_stock': 0, 'distributed_qty': totalDist},
                where: 'id = ?',
                whereArgs: [exist.first['id']],
              );
            } else {
              await db.insert('uniform_distributions', {
                'academic_year_id': ayId,
                'school_id': schoolId,
                'uniform_item_id': itemId,
                'target_qty': totalDist,
                'old_stock': 0,
                'distributed_qty': totalDist,
              });
            }
            successCount++;
          } else {
            // Mode 1: Item-Specific
            final iCode = row.length > 3 ? getCellValueString(row[3]).toUpperCase() : (row.length > 2 ? getCellValueString(row[2]).toUpperCase() : '');
            final itemId = itemMap[iCode];
            if (itemId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Garment Code "$iCode" not found.');
              continue;
            }

            final iStock = itemStockMap[itemId] ?? 0;
            final iName = itemNameMap[itemId] ?? iCode;

            int oStockIdx = headerRow.indexOf('OLD_SCHOOL_STOCK');
            final oStock = (oStockIdx != -1 && row.length > oStockIdx)
                ? int.tryParse(getCellValueString(row[oStockIdx]).replaceAll(',', '')) ?? 0
                : 0;

            int distIdx = headerRow.indexOf('TOTAL_DISTRIBUTED_SETS');
            if (distIdx == -1) distIdx = headerRow.indexOf('TOTAL_DISTRIBUTED_QTY');
            if (distIdx == -1) distIdx = row.isNotEmpty ? (row.length - 1) : 0;

            final targetQty = row.length > 6 ? int.tryParse(getCellValueString(row[6]).replaceAll(',', '')) ?? 0 : 0;
            final distQty = row.length > distIdx ? int.tryParse(getCellValueString(row[distIdx]).replaceAll(',', '')) ?? 0 : 0;

            if (iStock == 0 && distQty > 0) {
              errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $distQty sets, but Central Warehouse Stock is 0!');
            } else if (distQty > iStock) {
              errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $distQty sets, but Warehouse Stock only has $iStock sets (Deficit: ${distQty - iStock})!');
            }

            final exist = await db.query(
              'uniform_distributions',
              where: 'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
              whereArgs: [ayId, schoolId, itemId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'uniform_distributions',
                {'target_qty': targetQty > 0 ? targetQty : distQty, 'old_stock': oStock, 'distributed_qty': distQty},
                where: 'id = ?',
                whereArgs: [exist.first['id']],
              );
            } else {
              await db.insert('uniform_distributions', {
                'academic_year_id': ayId,
                'school_id': schoolId,
                'uniform_item_id': itemId,
                'target_qty': targetQty > 0 ? targetQty : distQty,
                'old_stock': oStock,
                'distributed_qty': distQty,
              });
            }
            successCount++;
          }
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }
    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportUniformDistributionsToExcel() async {
    final db = await _dbHelper.database;
    const sql = '''
      SELECT ud.*, ay.name as ay_name, s.name as school_name, s.udise_code, ui.name as item_name, ui.code as item_code
      FROM uniform_distributions ud
      JOIN academic_years ay ON ud.academic_year_id = ay.id
      JOIN schools s ON ud.school_id = s.id
      JOIN uniform_items ui ON ud.uniform_item_id = ui.id
      ORDER BY s.name ASC
    ''';
    final res = await db.rawQuery(sql);
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Uniform_Distributions_Export'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Academic Session'),
      TextCellValue('UDISE Code'),
      TextCellValue('School Name'),
      TextCellValue('Garment Code'),
      TextCellValue('Garment Name'),
      TextCellValue('Target Required Sets'),
      TextCellValue('Old Stock Sets'),
      TextCellValue('Distributed Sets'),
      TextCellValue('Pending Sets'),
    ]);
    for (var r in res) {
      final target = r['target_qty'] as int;
      final oldS = r['old_stock'] as int;
      final dist = r['distributed_qty'] as int;
      final rem = target - (oldS + dist);
      final pending = rem > 0 ? rem : 0;

      sheet.appendRow([
        TextCellValue(r['ay_name'] as String),
        TextCellValue(r['udise_code'] as String),
        TextCellValue(r['school_name'] as String),
        TextCellValue(r['item_code'] as String),
        TextCellValue(r['item_name'] as String),
        IntCellValue(target),
        IntCellValue(oldS),
        IntCellValue(dist),
        IntCellValue(pending),
      ]);
    }
    return await saveExcelWithPicker(
      excel,
      'Uniform_Distributions_Export.xlsx',
    );
  }

  // ---------------------------------------------------------------------------
  // 13. NOTEBOOK DISTRIBUTIONS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateNotebookDistributionsTemplate({
    String? typeFilter,
    int allocationMode = 1,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = typeFilter != null && typeFilter.isNotEmpty
        ? '${typeFilter}_Notebook_Distributions_Template'
        : 'Notebook_Distributions_Template';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    final ayRes = await db.query('academic_years', where: 'is_active = 1', limit: 1);
    final anyAy = ayRes.isNotEmpty ? ayRes : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    final activeAyName = anyAy.isNotEmpty ? (anyAy.first['name'] as String? ?? '').trim() : '';
    final activeAyId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;

    List<Map<String, dynamic>> schools;
    if (typeFilter != null && typeFilter.isNotEmpty) {
      final isCur = typeFilter == 'Cursive';
      final col = isCur ? 'cursive_notebook_enabled' : 'exercise_notebook_enabled';
      schools = await db.rawQuery('''
        SELECT s.*, sbs.cursive_notebook_classes, sbs.exercise_notebook_classes 
        FROM schools s 
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND COALESCE(sbs.$col, 1) = 1 
        ORDER BY s.name ASC
      ''');
    } else {
      schools = await db.rawQuery('''
        SELECT s.*, sbs.cursive_notebook_classes, sbs.exercise_notebook_classes 
        FROM schools s 
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND (COALESCE(sbs.cursive_notebook_enabled, 1) = 1 OR COALESCE(sbs.exercise_notebook_enabled, 1) = 1) 
        ORDER BY s.name ASC
      ''');
    }
    String noteSql = 'SELECT ni.*, cl.name as class_name FROM notebook_items ni LEFT JOIN class_levels cl ON ni.class_level_id = cl.id';
    List<dynamic> noteArgs = [];
    if (typeFilter != null && typeFilter.isNotEmpty) {
      noteSql += ' WHERE ni.type = ?';
      noteArgs.add(typeFilter);
    }
    noteSql += ' ORDER BY cl.display_order ASC, ni.name ASC';
    final notes = await db.rawQuery(noteSql, noteArgs);

    final casteCats = await db.query('caste_categories');

    if (allocationMode == 0) {
      // 1. ALL ITEMS (Consolidated per School)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('TOTAL_CENSUS_DEMAND'),
        TextCellValue('TOTAL_DISTRIBUTED_QTY'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';
        final nClasses = typeFilter == 'Cursive'
            ? s['cursive_notebook_classes'] as String?
            : (typeFilter == 'Exercise' ? s['exercise_notebook_classes'] as String? : '${s['cursive_notebook_classes'] ?? ''}, ${s['exercise_notebook_classes'] ?? ''}');

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        int totalCensus = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(nClasses, cName)) {
            totalCensus += ((cr['boys_count'] as num? ?? 0) + (cr['girls_count'] as num? ?? 0)).toInt();
          }
        }
        if (totalCensus == 0) totalCensus = 100;

        sheet.appendRow([
          TextCellValue(activeAyName),
          TextCellValue(uCode),
          TextCellValue(sName),
          IntCellValue(totalCensus),
          IntCellValue(totalCensus),
        ]);
      }
    } else if (allocationMode == 1) {
      // 2. ITEM-SPECIFIC (Per Notebook Title with Available Stock)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('NOTEBOOK_CODE'),
        TextCellValue('NOTEBOOK_TITLE'),
        TextCellValue('TYPE'),
        TextCellValue('CLASS'),
        TextCellValue('TARGET_DEMAND'),
        TextCellValue('AVAILABLE_WAREHOUSE_STOCK'),
        TextCellValue('TOTAL_DISTRIBUTED_QTY'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        for (var n in notes) {
          final nClassId = n['class_level_id'] as int?;
          final nCode = n['code'] as String? ?? '';
          final nName = n['name'] as String? ?? '';
          final nType = n['type'] as String? ?? 'Exercise';
          final nClass = n['class_name'] as String? ?? '';
          final nStock = (n['total_stock'] as num? ?? 0).toInt();

          final isCur = nType.toLowerCase().contains('cursive');
          final nClasses = isCur ? s['cursive_notebook_classes'] as String? : s['exercise_notebook_classes'] as String?;
          final classAllowed = isClassEnabled(nClasses, nClass);

          int itemDemand = 0;
          if (classAllowed) {
            for (var cr in countRows) {
              if (nClassId != null && cr['class_level_id'] == nClassId) {
                itemDemand += ((cr['boys_count'] as num? ?? 0) + (cr['girls_count'] as num? ?? 0)).toInt();
              }
            }
          }

          sheet.appendRow([
            TextCellValue(activeAyName),
            TextCellValue(uCode),
            TextCellValue(sName),
            TextCellValue(nCode),
            TextCellValue(nName),
            TextCellValue(nType),
            TextCellValue(nClass),
            IntCellValue(itemDemand),
            IntCellValue(nStock),
            IntCellValue(itemDemand),
          ]);
        }
      }
    } else {
      // 3. CASTE-WISE (with Available Stock)
      sheet.appendRow([
        TextCellValue('ACADEMIC_YEAR'),
        TextCellValue('UDISE_CODE'),
        TextCellValue('SCHOOL_NAME'),
        TextCellValue('NOTEBOOK_CODE'),
        TextCellValue('NOTEBOOK_TITLE'),
        TextCellValue('CLASS'),
        TextCellValue('AVAILABLE_WAREHOUSE_STOCK'),
        TextCellValue('SC_TARGET_QTY'),
        TextCellValue('SC_DISPATCHED_QTY'),
        TextCellValue('OEBC_TARGET_QTY'),
        TextCellValue('OEBC_DISPATCHED_QTY'),
      ]);

      for (var s in schools) {
        final schoolId = s['id'] as int;
        final uCode = s['udise_code'] as String? ?? '';
        final sName = s['name'] as String? ?? '';

        final countRows = await db.rawQuery('''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''', [schoolId, activeAyId]);

        for (var n in notes) {
          final nClassId = n['class_level_id'] as int?;
          final nCode = n['code'] as String? ?? '';
          final nName = n['name'] as String? ?? '';
          final nType = n['type'] as String? ?? 'Exercise';
          final nClass = n['class_name'] as String? ?? '';
          final nStock = (n['total_stock'] as num? ?? 0).toInt();

          final isCur = nType.toLowerCase().contains('cursive');
          final nClasses = isCur ? s['cursive_notebook_classes'] as String? : s['exercise_notebook_classes'] as String?;
          final classAllowed = isClassEnabled(nClasses, nClass);

          int itemSc = 0;
          int itemOebc = 0;

          if (classAllowed) {
            for (var cr in countRows) {
              if (nClassId != null && cr['class_level_id'] == nClassId) {
                final scId = cr['id'] as int;
                final casteRows = await db.query(
                  'caste_student_counts',
                  where: 'student_count_id = ?',
                  whereArgs: [scId],
                );
                for (var cRow in casteRows) {
                  final catId = cRow['caste_category_id'] as int;
                  final cat = casteCats.where((c) => c['id'] == catId).firstOrNull;
                  final isSc = cat != null && ((cat['code'] as String? ?? '').toUpperCase() == 'SC' || (cat['name'] as String? ?? '').toUpperCase().contains('SCHEDULED'));
                  final sum = ((cRow['boys_count'] as num? ?? 0) + (cRow['girls_count'] as num? ?? 0)).toInt();
                  if (isSc) itemSc += sum; else itemOebc += sum;
                }
              }
            }
          }

          sheet.appendRow([
            TextCellValue(activeAyName),
            TextCellValue(uCode),
            TextCellValue(sName),
            TextCellValue(nCode),
            TextCellValue(nName),
            TextCellValue(nClass),
            IntCellValue(nStock),
            IntCellValue(itemSc),
            IntCellValue(itemSc),
            IntCellValue(itemOebc),
            IntCellValue(itemOebc),
          ]);
        }
      }
    }

    final modeSuffix = allocationMode == 0 ? '_AllItems' : (allocationMode == 1 ? '_ItemSpecific' : '_CasteWise');
    return await saveExcelWithPicker(
      excel,
      'Notebook_Distributions_Template$modeSuffix.xlsx',
    );
  }

  Future<ExcelImportResult> importNotebookDistributionsFromExcel(
    String filePath,
  ) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;

    final ayRes = await db.query('academic_years');
    final Map<String, int> ayMap = {};
    for (var a in ayRes) {
      ayMap[(a['name'] as String).trim()] = a['id'] as int;
    }

    final schoolRes = await db.query('schools');
    final Map<String, int> schoolMap = {};
    final Map<int, String> schoolNameMap = {};
    for (var s in schoolRes) {
      final uCode = (s['udise_code'] as String? ?? '').trim().toLowerCase();
      final sName = (s['name'] as String? ?? '').trim().toLowerCase();
      final sId = s['id'] as int?;
      if (sId != null) {
        schoolNameMap[sId] = s['name'] as String? ?? '';
        if (uCode.isNotEmpty) schoolMap[uCode] = sId;
        if (sName.isNotEmpty) {
          schoolMap[sName] = sId;
          schoolMap.putIfAbsent(sName.replaceAll(RegExp(r'[^a-z0-9]'), ''), () => sId);
        }
      }
    }

    final noteRes = await db.query('notebook_items');
    final Map<String, int> noteMap = {};
    final Map<int, String> noteNameMap = {};
    final Map<int, int> noteStockMap = {};
    final List<int> allNoteIds = [];
    for (var n in noteRes) {
      final id = n['id'] as int;
      allNoteIds.add(id);
      final code = (n['code'] as String).toUpperCase().trim();
      final name = (n['name'] as String).toUpperCase().trim();
      final stock = (n['total_stock'] as num? ?? 0).toInt();
      noteStockMap[id] = stock;
      noteNameMap[id] = n['name'] as String? ?? code;
      noteMap[code] = id;
      noteMap[name] = id;
      noteMap.putIfAbsent(name.split(' ').first, () => id);
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows[0].map((c) => getCellValueString(c).toUpperCase().trim()).toList();
      final isConsolidated = headerRow.contains('TOTAL_CENSUS_DEMAND') || (!headerRow.contains('NOTEBOOK_CODE') && !headerRow.contains('NOTEBOOK_CODE_OR_NAME'));
      final isCasteWise = headerRow.contains('SC_DISPATCHED_QTY') || headerRow.contains('SC_TARGET_QTY');

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;
        totalProcessed++;

        final ayName = row.isNotEmpty ? getCellValueString(row[0]) : '';
        final schoolInput = row.length > 1 ? getCellValueString(row[1]).toLowerCase() : '';
        final ayId = ayMap[ayName] ?? (ayMap.isNotEmpty ? ayMap.values.first : 1);

        int? schoolId = schoolMap[schoolInput];
        if (schoolId == null && row.length > 2) {
          final sNameAlt = getCellValueString(row[2]).toLowerCase();
          schoolId = schoolMap[sNameAlt] ?? schoolMap[sNameAlt.replaceAll(RegExp(r'[^a-z0-9]'), '')];
        }
        if (schoolId == null && schoolInput.isNotEmpty) {
          final cleanKey = schoolInput.replaceAll(RegExp(r'[^a-z0-9]'), '');
          schoolId = schoolMap[cleanKey];
          if (schoolId == null) {
            for (var entry in schoolMap.entries) {
              if (entry.key.contains(schoolInput) || schoolInput.contains(entry.key)) {
                schoolId = entry.value;
                break;
              }
            }
          }
        }

        if (schoolId == null) {
          failedCount++;
          errors.add('Row ${i + 1}: School "$schoolInput" not resolved in database.');
          continue;
        }

        final schoolDisplayName = schoolNameMap[schoolId] ?? schoolInput;

        try {
          if (isConsolidated) {
            // Mode 0: Consolidated
            final distQty = row.length > 4 ? int.tryParse(getCellValueString(row[4]).replaceAll(',', '')) ?? 0 : (row.length > 3 ? int.tryParse(getCellValueString(row[3]).replaceAll(',', '')) ?? 0 : 0);
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            for (var nId in allNoteIds) {
              final nStock = noteStockMap[nId] ?? 0;
              final nName = noteNameMap[nId] ?? 'Notebook #$nId';

              if (nStock == 0 && distQty > 0) {
                errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$nName" - Requested $distQty copies, but Central Warehouse Stock is 0!');
              } else if (distQty > nStock) {
                errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$nName" - Requested $distQty copies, but Warehouse Stock only has $nStock copies (Deficit: ${distQty - nStock})!');
              }

              final exist = await db.query(
                'notebook_distributions',
                where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
                whereArgs: [ayId, schoolId, nId],
              );
              if (exist.isNotEmpty) {
                await db.update(
                  'notebook_distributions',
                  {'sc_beneficiaries': sc, 'oebc_beneficiaries': oebc, 'old_stock': 0, 'distributed_quantity': distQty},
                  where: 'id = ?',
                  whereArgs: [exist.first['id']],
                );
              } else {
                await db.insert('notebook_distributions', {
                  'academic_year_id': ayId,
                  'school_id': schoolId,
                  'notebook_item_id': nId,
                  'sc_beneficiaries': sc,
                  'oebc_beneficiaries': oebc,
                  'old_stock': 0,
                  'distributed_quantity': distQty,
                });
              }
            }
            successCount++;
          } else if (isCasteWise) {
            // Mode 2: Caste-Wise
            final nCode = row.length > 3 ? getCellValueString(row[3]).toUpperCase() : (row.length > 2 ? getCellValueString(row[2]).toUpperCase() : '');
            final noteId = noteMap[nCode];
            if (noteId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Notebook Code "$nCode" not found.');
              continue;
            }

            final nStock = noteStockMap[noteId] ?? 0;
            final nName = noteNameMap[noteId] ?? nCode;

            int scDistIdx = headerRow.indexOf('SC_DISPATCHED_QTY');
            int oebcDistIdx = headerRow.indexOf('OEBC_DISPATCHED_QTY');
            if (scDistIdx == -1) scDistIdx = row.length > 8 ? 8 : 7;
            if (oebcDistIdx == -1) oebcDistIdx = row.length > 10 ? 10 : 9;

            final scDist = row.length > scDistIdx ? int.tryParse(getCellValueString(row[scDistIdx]).replaceAll(',', '')) ?? 0 : 0;
            final oebcDist = row.length > oebcDistIdx ? int.tryParse(getCellValueString(row[oebcDistIdx]).replaceAll(',', '')) ?? 0 : 0;
            final totalDist = scDist + oebcDist;

            if (nStock == 0 && totalDist > 0) {
              errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $totalDist copies, but Central Warehouse Stock is 0!');
            } else if (totalDist > nStock) {
              errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $totalDist copies, but Warehouse Stock only has $nStock copies (Deficit: ${totalDist - nStock})!');
            }

            final exist = await db.query(
              'notebook_distributions',
              where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
              whereArgs: [ayId, schoolId, noteId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'notebook_distributions',
                {'sc_beneficiaries': scDist, 'oebc_beneficiaries': oebcDist, 'old_stock': 0, 'distributed_quantity': totalDist},
                where: 'id = ?',
                whereArgs: [exist.first['id']],
              );
            } else {
              await db.insert('notebook_distributions', {
                'academic_year_id': ayId,
                'school_id': schoolId,
                'notebook_item_id': noteId,
                'sc_beneficiaries': scDist,
                'oebc_beneficiaries': oebcDist,
                'old_stock': 0,
                'distributed_quantity': totalDist,
              });
            }
            successCount++;
          } else {
            // Mode 1: Item-Specific
            final nCode = row.length > 3 ? getCellValueString(row[3]).toUpperCase() : (row.length > 2 ? getCellValueString(row[2]).toUpperCase() : '');
            final noteId = noteMap[nCode];
            if (noteId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Notebook Code "$nCode" not found.');
              continue;
            }

            final nStock = noteStockMap[noteId] ?? 0;
            final nName = noteNameMap[noteId] ?? nCode;

            int oStockIdx = headerRow.indexOf('OLD_SCHOOL_STOCK');
            final oStock = (oStockIdx != -1 && row.length > oStockIdx)
                ? int.tryParse(getCellValueString(row[oStockIdx]).replaceAll(',', '')) ?? 0
                : 0;

            int distIdx = headerRow.indexOf('TOTAL_DISTRIBUTED_QTY');
            if (distIdx == -1) distIdx = headerRow.indexOf('TOTAL_DISTRIBUTED_SETS');
            if (distIdx == -1) distIdx = row.isNotEmpty ? (row.length - 1) : 0;

            final distQty = row.length > distIdx ? int.tryParse(getCellValueString(row[distIdx]).replaceAll(',', '')) ?? 0 : 0;
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            if (nStock == 0 && distQty > 0) {
              errors.add('🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $distQty copies, but Central Warehouse Stock is 0!');
            } else if (distQty > nStock) {
              errors.add('⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $distQty copies, but Warehouse Stock only has $nStock copies (Deficit: ${distQty - nStock})!');
            }

            final exist = await db.query(
              'notebook_distributions',
              where: 'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
              whereArgs: [ayId, schoolId, noteId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'notebook_distributions',
                {'sc_beneficiaries': sc, 'oebc_beneficiaries': oebc, 'old_stock': oStock, 'distributed_quantity': distQty},
                where: 'id = ?',
                whereArgs: [exist.first['id']],
              );
            } else {
              await db.insert('notebook_distributions', {
                'academic_year_id': ayId,
                'school_id': schoolId,
                'notebook_item_id': noteId,
                'sc_beneficiaries': sc,
                'oebc_beneficiaries': oebc,
                'old_stock': oStock,
                'distributed_quantity': distQty,
              });
            }
            successCount++;
          }
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }
    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportNotebookDistributionsToExcel({String? typeFilter}) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT nd.*, ay.name as ay_name, s.name as school_name, s.udise_code, ni.name as item_name, ni.code as item_code, ni.type as item_type
      FROM notebook_distributions nd
      JOIN academic_years ay ON nd.academic_year_id = ay.id
      JOIN schools s ON nd.school_id = s.id
      JOIN notebook_items ni ON nd.notebook_item_id = ni.id
    ''';
    List<dynamic> args = [];
    if (typeFilter != null && typeFilter.isNotEmpty) {
      sql += ' WHERE ni.type = ?';
      args.add(typeFilter);
    }
    sql += ' ORDER BY s.name ASC';

    final res = await db.rawQuery(sql, args);
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Notebook_Distributions_Export'];
    excel.delete('Sheet1');
    sheet.appendRow([
      TextCellValue('Academic Session'),
      TextCellValue('UDISE Code'),
      TextCellValue('School Name'),
      TextCellValue('Notebook Code'),
      TextCellValue('Notebook Name'),
      TextCellValue('Target Required Notebooks'),
      TextCellValue('Old Stock Notebooks'),
      TextCellValue('Distributed Notebooks'),
      TextCellValue('Pending Notebooks'),
    ]);
    for (var r in res) {
      final sc = r['sc_beneficiaries'] as int? ?? 0;
      final oebc = r['oebc_beneficiaries'] as int? ?? 0;
      final target = sc + oebc;
      final oldS = r['old_stock'] as int? ?? 0;
      final dist = r['distributed_quantity'] as int? ?? 0;
      final rem = target - (oldS + dist);
      final pending = rem > 0 ? rem : 0;

      sheet.appendRow([
        TextCellValue(r['ay_name'] as String? ?? ''),
        TextCellValue(r['udise_code'] as String? ?? ''),
        TextCellValue(r['school_name'] as String? ?? ''),
        TextCellValue(r['item_code'] as String? ?? ''),
        TextCellValue(r['item_name'] as String? ?? ''),
        IntCellValue(target),
        IntCellValue(oldS),
        IntCellValue(dist),
        IntCellValue(pending),
      ]);
    }
    return await saveExcelWithPicker(
      excel,
      'Notebook_Distributions_Export.xlsx',
    );
  }

  // ---------------------------------------------------------------------------
  // 12. MASTER DROPDOWNS (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateMasterDropdownsTemplate({String? category}) async {
    await _dbHelper.ensureMasterDropdownSchemaPublic();
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Master_Dropdowns_Template'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('CATEGORY'),
      TextCellValue('OPTION_VALUE'),
      TextCellValue('DISPLAY_ORDER'),
      TextCellValue('IS_ACTIVE'),
    ]);

    final db = await _dbHelper.database;
    String whereClause = '';
    List<dynamic> whereArgs = [];
    if (category != null && category.isNotEmpty) {
      whereClause = 'WHERE category = ?';
      whereArgs = [category];
    }

    final existing = await db.rawQuery(
      'SELECT * FROM master_dropdown_options $whereClause ORDER BY category ASC, display_order ASC, id ASC',
      whereArgs,
    );

    if (existing.isNotEmpty) {
      for (var r in existing) {
        sheet.appendRow([
          TextCellValue(r['category'] as String),
          TextCellValue(r['value'] as String),
          IntCellValue(r['display_order'] as int? ?? 0),
          IntCellValue(r['is_active'] as int? ?? 1),
        ]);
      }
    } else {
      final sampleCategory = category ?? 'Subject';
      sheet.appendRow([
        TextCellValue(sampleCategory),
        TextCellValue('Mathematics'),
        IntCellValue(1),
        IntCellValue(1),
      ]);
      sheet.appendRow([
        TextCellValue(sampleCategory),
        TextCellValue('Science'),
        IntCellValue(2),
        IntCellValue(1),
      ]);
    }

    final fileName = category != null
        ? 'Master_${category}_Template.xlsx'
        : 'Master_Dropdowns_Template.xlsx';
    return await saveExcelWithPicker(excel, fileName);
  }

  Future<ExcelImportResult> importMasterDropdownsFromExcel(String filePath) async {
    await _dbHelper.ensureMasterDropdownSchemaPublic();
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int totalProcessed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    final db = await _dbHelper.database;

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        totalProcessed++;
        final category = row.isNotEmpty ? row[0]?.value?.toString().trim() ?? '' : '';
        final value = row.length > 1 ? row[1]?.value?.toString().trim() ?? '' : '';
        final orderStr = row.length > 2 ? row[2]?.value?.toString().trim() ?? '0' : '0';
        final activeStr = row.length > 3 ? row[3]?.value?.toString().trim() ?? '1' : '1';

        final displayOrder = int.tryParse(orderStr) ?? 0;
        final isActive = activeStr == '1' || activeStr.toLowerCase() == 'true' || activeStr.toLowerCase() == 'active' ? 1 : 0;

        if (category.isEmpty || value.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: Category and Option Value are required.');
          continue;
        }

        try {
          final exist = await db.query(
            'master_dropdown_options',
            where: 'category = ? AND LOWER(TRIM(value)) = ?',
            whereArgs: [category, value.toLowerCase().trim()],
          );
          if (exist.isNotEmpty) {
            await db.update(
              'master_dropdown_options',
              {
                'display_order': displayOrder,
                'is_active': isActive,
              },
              where: 'id = ?',
              whereArgs: [exist.first['id']],
            );
          } else {
            await db.insert('master_dropdown_options', {
              'category': category,
              'value': value,
              'display_order': displayOrder,
              'is_active': isActive,
            });
          }
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Error ($e).');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportMasterDropdownsToExcel({String? category}) async {
    await _dbHelper.ensureMasterDropdownSchemaPublic();
    final db = await _dbHelper.database;
    String whereClause = '';
    List<dynamic> whereArgs = [];
    if (category != null && category.isNotEmpty) {
      whereClause = 'WHERE category = ?';
      whereArgs = [category];
    }

    final res = await db.rawQuery(
      'SELECT * FROM master_dropdown_options $whereClause ORDER BY category ASC, display_order ASC, id ASC',
      whereArgs,
    );

    final excel = Excel.createExcel();
    final Sheet sheet = excel['Master_Dropdown_Options'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('Category'),
      TextCellValue('Option Value'),
      TextCellValue('Display Order'),
      TextCellValue('Status'),
    ]);

    for (var r in res) {
      final active = (r['is_active'] as int? ?? 1) == 1 ? 'Active' : 'Inactive';
      sheet.appendRow([
        TextCellValue(r['category'] as String),
        TextCellValue(r['value'] as String),
        IntCellValue(r['display_order'] as int? ?? 0),
        TextCellValue(active),
      ]);
    }

    final fileName = category != null
        ? 'Master_${category}_Export.xlsx'
        : 'Master_Dropdown_Options_Export.xlsx';
    return await saveExcelWithPicker(excel, fileName);
  }

  // ---------------------------------------------------------------------------
  // 13. STATUTORY CLOTH MATERIAL & STITCHING EXPENDITURE REPORTS (OFFICIAL G.O.)
  // ---------------------------------------------------------------------------
  Future<String> generateStatutoryClothRequirementReport({
    required int academicYearId,
    required String academicYearName,
  }) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Cloth_Material_Requirement'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('GOVERNMENT OF PUDUCHERRY - DIRECTORATE OF SCHOOL EDUCATION'),
    ]);
    sheet.appendRow([
      TextCellValue('REQUIREMENT OF CLOTH MATERIALS IN RESPECT OF PUDUCHERRY / KARAIKAL / MAHE / YANAM REGIONS'),
    ]);
    sheet.appendRow([
      TextCellValue('Academic Session: $academicYearName'),
    ]);
    sheet.appendRow([]);

    sheet.appendRow([
      TextCellValue('Item / Material Description'),
      TextCellValue('Rate per Metre (Rs.)'),
      TextCellValue('Puducherry Req (m)'),
      TextCellValue('Puducherry Cost (Rs.)'),
      TextCellValue('Karaikal Req (m)'),
      TextCellValue('Karaikal Cost (Rs.)'),
      TextCellValue('Mahe Req (m)'),
      TextCellValue('Mahe Cost (Rs.)'),
      TextCellValue('Yanam Req (m)'),
      TextCellValue('Yanam Cost (Rs.)'),
      TextCellValue('Total Requirement (Metres)'),
      TextCellValue('Total Cost (Rs.)'),
    ]);

    final db = await _dbHelper.database;
    final uniformItems = await db.query('uniform_items');
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    double grandTotalMeters = 0;
    double grandTotalCost = 0;

    for (var u in uniformItems) {
      final name = u['name'] as String;
      final ratePerMeter = (u['rate_per_meter'] as num?)?.toDouble() ?? 0.0;
      final itemId = u['id'] as int;

      final List<CellValue> rowCells = [
        TextCellValue(name),
        DoubleCellValue(ratePerMeter),
      ];

      double itemTotalMeters = 0;
      double itemTotalCost = 0;

      for (var regName in regions) {
        // Query total meters for this region dynamically
        final metersRes = await db.rawQuery('''
          SELECT SUM(
            (CASE 
              WHEN LOWER(uc.gender) = 'boys' THEN sc.boys_count
              WHEN LOWER(uc.gender) = 'girls' THEN sc.girls_count
              ELSE (sc.boys_count + sc.girls_count)
            END) * uc.meter * 2
          ) as total_meters
          FROM student_counts sc
          JOIN schools s ON sc.school_id = s.id
          JOIN zones z ON s.zone_id = z.id
          JOIN regions r ON z.region_id = r.id
          JOIN uniform_configurations uc ON uc.class_level_id = sc.class_level_id AND uc.uniform_item_id = ?
          WHERE sc.academic_year_id = ? 
            AND LOWER(r.name) = LOWER(?)
        ''', [itemId, academicYearId, regName]);

        double regMeters = (metersRes.first['total_meters'] as num?)?.toDouble() ?? 0.0;
        double regCost = regMeters * ratePerMeter;

        itemTotalMeters += regMeters;
        itemTotalCost += regCost;

        rowCells.add(DoubleCellValue(regMeters));
        rowCells.add(DoubleCellValue(regCost));
      }

      rowCells.add(DoubleCellValue(itemTotalMeters));
      rowCells.add(DoubleCellValue(itemTotalCost));

      grandTotalMeters += itemTotalMeters;
      grandTotalCost += itemTotalCost;

      sheet.appendRow(rowCells);
    }

    sheet.appendRow([]);
    sheet.appendRow([
      TextCellValue('GRAND TOTAL'),
      TextCellValue('—'),
      TextCellValue('—'),
      TextCellValue('—'),
      TextCellValue('—'),
      TextCellValue('—'),
      TextCellValue('—'),
      TextCellValue('—'),
      TextCellValue('—'),
      TextCellValue('—'),
      DoubleCellValue(grandTotalMeters),
      DoubleCellValue(grandTotalCost),
    ]);

    return await saveExcelWithPicker(
      excel,
      'Statutory_Cloth_Material_Requirement_${academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Official Cloth Material Requirement Excel Workbook Generator (Exact Standard Layout)
  /// Official Cloth Material Requirement Excel Generator (17-Column Table per Region)
  Future<String> generateOfficialClothMaterialRequirementExcel(
    ClothMaterialRequirementReportResult reportResult, {
    String? regionFilter,
  }) async {
    final excel = Excel.createExcel();

    final headers = [
      'Standard',
      'I',
      'II',
      'III',
      'IV',
      'V',
      'VI',
      'VII',
      'VIII',
      'Total I to VIII',
      'LKG & UKG',
      'IX',
      'X',
      'XI',
      'XII',
      'Total IX to XII',
      'Total',
    ];

    final isAll = regionFilter == null ||
        regionFilter.toUpperCase() == 'ALL' ||
        regionFilter.toLowerCase().contains('all') ||
        regionFilter.trim().isEmpty;

    var targetEntries = isAll
        ? reportResult.regionalStatements.entries.toList()
        : reportResult.regionalStatements.entries
            .where((e) =>
                e.key.toLowerCase() == regionFilter.toLowerCase() ||
                regionFilter.toLowerCase().contains(e.key.toLowerCase()) ||
                e.key.toLowerCase().contains(regionFilter.toLowerCase()))
            .toList();

    if (targetEntries.isEmpty) {
      targetEntries = reportResult.regionalStatements.entries.toList();
    }

    for (var entry in targetEntries) {
      final regName = entry.key;
      final stmt = entry.value;
      final sheet = excel[regName];

      sheet.appendRow([
        TextCellValue(stmt.heading.toUpperCase()),
      ]);
      sheet.appendRow([
        TextCellValue('Directorate of School Education, Puducherry'),
      ]);
      sheet.appendRow([]);

      sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());

      void appendSection(String sectionTitle, List<ClothMaterialRequirementRow> rows) {
        sheet.appendRow([
          TextCellValue('--- $sectionTitle ---'),
        ]);
        for (var r in rows) {
          final isMeter = r.label.contains('material') ||
              r.label.contains('Skirt') ||
              r.label.contains('Chudi') ||
              r.label.contains('Overcoat');

          final rowCells = <CellValue>[
            TextCellValue(r.label),
            if (isMeter) ...[
              DoubleCellValue(r.std1.toDouble()),
              DoubleCellValue(r.std2.toDouble()),
              DoubleCellValue(r.std3.toDouble()),
              DoubleCellValue(r.std4.toDouble()),
              DoubleCellValue(r.std5.toDouble()),
              DoubleCellValue(r.std6.toDouble()),
              DoubleCellValue(r.std7.toDouble()),
              DoubleCellValue(r.std8.toDouble()),
              DoubleCellValue(r.total1To8.toDouble()),
              DoubleCellValue(r.lkgUkg.toDouble()),
              DoubleCellValue(r.std9.toDouble()),
              DoubleCellValue(r.std10.toDouble()),
              DoubleCellValue(r.std11.toDouble()),
              DoubleCellValue(r.std12.toDouble()),
              DoubleCellValue(r.total9To12.toDouble()),
              DoubleCellValue(r.grandTotal.toDouble()),
            ] else ...[
              IntCellValue(r.std1.toInt()),
              IntCellValue(r.std2.toInt()),
              IntCellValue(r.std3.toInt()),
              IntCellValue(r.std4.toInt()),
              IntCellValue(r.std5.toInt()),
              IntCellValue(r.std6.toInt()),
              IntCellValue(r.std7.toInt()),
              IntCellValue(r.std8.toInt()),
              IntCellValue(r.total1To8.toInt()),
              IntCellValue(r.lkgUkg.toInt()),
              IntCellValue(r.std9.toInt()),
              IntCellValue(r.std10.toInt()),
              IntCellValue(r.std11.toInt()),
              IntCellValue(r.std12.toInt()),
              IntCellValue(r.total9To12.toInt()),
              IntCellValue(r.grandTotal.toInt()),
            ]
          ];
          sheet.appendRow(rowCells);
        }
      }

      appendSection('BOYS (OEBC)', stmt.boysOebcRows);
      appendSection('GIRLS (OEBC)', stmt.girlsOebcRows);
      appendSection('BOYS (SC)', stmt.boysScRows);
      appendSection('Girls (SC)', stmt.girlsScRows);
      appendSection('Standard wise Student Strength', stmt.studentStrengthRows);
    }

    if (excel.tables.keys.length > 1) {
      excel.delete('Sheet1');
    }

    final regSuffix = (regionFilter != null && !isAll && regionFilter.trim().isNotEmpty)
        ? '_${regionFilter.replaceAll(" ", "_")}'
        : '';

    return await saveExcelWithPicker(
      excel,
      'Requirement_of_Cloth_Materials$regSuffix\_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Official Stitching Charges Statements Excel Workbook Generator (Exact Two-Statement Layout)
  Future<String> generateOfficialStitchingCostExcel(
    StitchingCostReportResult reportResult, {
    String? categoryTab,
  }) async {
    final excel = Excel.createExcel();

    void buildStatementSheet(String sheetName, StitchingCostStatementData stmt) {
      final sheet = excel[sheetName];

      sheet.appendRow([
        TextCellValue(stmt.title.toUpperCase()),
      ]);
      sheet.appendRow([
        TextCellValue('Directorate of School Education, Puducherry - Academic Year ${stmt.academicYearName}'),
      ]);
      sheet.appendRow([]);

      // Multi-level Header
      sheet.appendRow([
        TextCellValue('Item'),
        TextCellValue('Rate for two sets'),
        TextCellValue('Puducherry Region'),
        TextCellValue(''),
        TextCellValue('Karaikal Region'),
        TextCellValue(''),
        TextCellValue('Mahe Region'),
        TextCellValue(''),
        TextCellValue('Yanam Region'),
        TextCellValue(''),
        TextCellValue('Grand Total (Rs.)'),
      ]);

      sheet.appendRow([
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('No. of Students'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('No. of Students'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('No. of Students'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('No. of Students'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue(''),
      ]);

      for (var r in stmt.rows) {
        if (r.isSectionHeader) {
          sheet.appendRow([
            TextCellValue(r.item),
          ]);
        } else {
          sheet.appendRow([
            TextCellValue(r.item),
            r.isSubtotal || r.isGrandTotal
                ? TextCellValue('—')
                : DoubleCellValue(r.rateForTwoSets),
            IntCellValue(r.puducherryStudents),
            DoubleCellValue(r.puducherryCost),
            IntCellValue(r.karaikalStudents),
            DoubleCellValue(r.karaikalCost),
            IntCellValue(r.maheStudents),
            DoubleCellValue(r.maheCost),
            IntCellValue(r.yanamStudents),
            DoubleCellValue(r.yanamCost),
            DoubleCellValue(r.grandTotalCost),
          ]);
        }
      }
    }

    if (categoryTab == 'OEBC') {
      buildStatementSheet('OEBC_Stitching_Charges', reportResult.oebcStatement);
    } else if (categoryTab == 'SC') {
      buildStatementSheet('SC_Stitching_Charges', reportResult.scStatement);
    } else {
      buildStatementSheet('OEBC_Stitching_Charges', reportResult.oebcStatement);
      buildStatementSheet('SC_Stitching_Charges', reportResult.scStatement);
    }

    if (excel.tables.keys.length > 1) {
      excel.delete('Sheet1');
    }

    final catSuffix = (categoryTab != null && categoryTab != 'ALL') ? '_$categoryTab' : '';

    return await saveExcelWithPicker(
      excel,
      'Stitching_Charges_Expenditure_Statement$catSuffix\_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Official Statutory Expenditure Sanction Statement Excel Generator (Separated OEBC & SC Worksheets)
  Future<String> generateOfficialSanctionReportExcel(
    SanctionReportResult reportResult, {
    String? categoryTab,
  }) async {
    final excel = Excel.createExcel();

    void buildStatementSheet(String sheetName, List<SanctionStatementData> statements, {SanctionItemRow? grandTotal}) {
      final Sheet sheet = excel[sheetName];

      sheet.appendRow([
        TextCellValue('DIRECTORATE OF SCHOOL EDUCATION, PUDUCHERRY'),
      ]);
      sheet.appendRow([
        TextCellValue('SCHEME OF FREE SUPPLY OF UNIFORMS • STATUTORY EXPENDITURE SANCTION'),
      ]);
      sheet.appendRow([
        TextCellValue('ACADEMIC SESSION: ${reportResult.academicYearName} • MODE: ${reportResult.isActualMode ? "ACTUAL SANCTION" : "EXPECTED ESTIMATION"}'),
      ]);
      sheet.appendRow([]);

      // Multi-level Header
      sheet.appendRow([
        TextCellValue('Item'),
        TextCellValue('Rate per metre (Rs.)'),
        TextCellValue('Puducherry Region'),
        TextCellValue(''),
        TextCellValue('Karaikal Region'),
        TextCellValue(''),
        TextCellValue('Mahe Region'),
        TextCellValue(''),
        TextCellValue('Yanam Region'),
        TextCellValue(''),
        TextCellValue('Total Requirement'),
        TextCellValue('Total cost (Rs.)'),
      ]);

      sheet.appendRow([
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Actual requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Cost (Rs.)'),
      ]);

      for (var stmt in statements) {
        sheet.appendRow([
          TextCellValue(stmt.heading.toUpperCase()),
        ]);

        for (var r in stmt.rows) {
          sheet.appendRow([
            TextCellValue(r.item),
            DoubleCellValue(r.ratePerUnit),
            DoubleCellValue(r.puducherryReq),
            DoubleCellValue(r.puducherryCost),
            DoubleCellValue(r.karaikalReq),
            DoubleCellValue(r.karaikalCost),
            DoubleCellValue(r.maheReq),
            DoubleCellValue(r.maheCost),
            DoubleCellValue(r.yanamReq),
            DoubleCellValue(r.yanamCost),
            DoubleCellValue(r.totalRequirement),
            DoubleCellValue(r.totalCost),
          ]);
        }

        // Subtotal Row
        final tot = stmt.totalRow;
        sheet.appendRow([
          TextCellValue(tot.item),
          TextCellValue('—'),
          DoubleCellValue(tot.puducherryReq),
          DoubleCellValue(tot.puducherryCost),
          DoubleCellValue(tot.karaikalReq),
          DoubleCellValue(tot.karaikalCost),
          DoubleCellValue(tot.maheReq),
          DoubleCellValue(tot.maheCost),
          DoubleCellValue(tot.yanamReq),
          DoubleCellValue(tot.yanamCost),
          DoubleCellValue(tot.totalRequirement),
          DoubleCellValue(tot.totalCost),
        ]);
        sheet.appendRow([]);
      }

      if (grandTotal != null) {
        sheet.appendRow([
          TextCellValue(grandTotal.item.toUpperCase()),
          TextCellValue('—'),
          DoubleCellValue(grandTotal.puducherryReq),
          DoubleCellValue(grandTotal.puducherryCost),
          DoubleCellValue(grandTotal.karaikalReq),
          DoubleCellValue(grandTotal.karaikalCost),
          DoubleCellValue(grandTotal.maheReq),
          DoubleCellValue(grandTotal.maheCost),
          DoubleCellValue(grandTotal.yanamReq),
          DoubleCellValue(grandTotal.yanamCost),
          DoubleCellValue(grandTotal.totalRequirement),
          DoubleCellValue(grandTotal.totalCost),
        ]);
      }
    }

    if (categoryTab == 'SC') {
      buildStatementSheet('SC_Uniform_Sanction', [
        reportResult.statement1,
        reportResult.statement2,
      ], grandTotal: reportResult.scCombinedGrandTotalRow);
    } else if (categoryTab == 'OEBC') {
      buildStatementSheet('OEBC_Uniform_Sanction', [
        reportResult.oebcStatement1,
        reportResult.oebcStatement2,
      ], grandTotal: reportResult.oebcCombinedGrandTotalRow);
    } else {
      buildStatementSheet('SC_Uniform_Sanction', [
        reportResult.statement1,
        reportResult.statement2,
      ], grandTotal: reportResult.scCombinedGrandTotalRow);
      buildStatementSheet('OEBC_Uniform_Sanction', [
        reportResult.oebcStatement1,
        reportResult.oebcStatement2,
      ], grandTotal: reportResult.oebcCombinedGrandTotalRow);
      buildStatementSheet('Consolidated_Sanction', [
        reportResult.statement1,
        reportResult.statement2,
        reportResult.oebcStatement1,
        reportResult.oebcStatement2,
      ], grandTotal: reportResult.allCategoriesCombinedGrandTotalRow);
    }

    if (excel.tables.keys.length > 1) {
      excel.delete('Sheet1');
    }

    final catSuffix = (categoryTab != null && categoryTab != 'ALL') ? '_$categoryTab' : '';

    return await saveExcelWithPicker(
      excel,
      'Uniform_Sanction_Expenditure_Statement$catSuffix\_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  // ---------------------------------------------------------------------------
  // 17. WAREHOUSE STOCK MANAGEMENT (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateWarehouseStockTemplate({
    required String schemeType, // 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'
  }) async {
    final excel = Excel.createExcel();
    final sheetName = '${schemeType}_Warehouse_Stock_Template';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    final ayRes = await db.query('academic_years', where: 'is_active = 1', limit: 1);
    final anyAy = ayRes.isNotEmpty ? ayRes : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    final activeAyName = anyAy.isNotEmpty ? (anyAy.first['name'] as String? ?? '').trim() : '';
    final activeAyId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;

    final repo = WarehouseStockRepository();
    final items = await repo.getWarehouseStockSummary(
      academicYearId: activeAyId,
      schemeType: schemeType,
    );

    sheet.appendRow([
      TextCellValue('ACADEMIC_YEAR'),
      TextCellValue('ITEM_CODE'),
      TextCellValue('ITEM_NAME'),
      TextCellValue('CATEGORY_OR_CLASS'),
      TextCellValue('UNIT_SPECIFICATION'), // 'Meters', 'Pairs', 'Pieces'
      TextCellValue('PREVIOUS_YEAR_OLD_STOCK'),
      TextCellValue('NEW_INWARD_STOCK_RECEIVED'),
      TextCellValue('REMARKS'),
    ]);

    for (var item in items) {
      sheet.appendRow([
        TextCellValue(activeAyName),
        TextCellValue(item.itemCode),
        TextCellValue(item.itemName),
        TextCellValue(item.itemCategoryOrClass),
        TextCellValue(item.specification),
        DoubleCellValue(item.openingStock),
        DoubleCellValue(item.receivedStock),
        TextCellValue(item.remarks ?? ''),
      ]);
    }

    return await saveExcelWithPicker(excel, '${schemeType}_Warehouse_Stock_Template.xlsx');
  }

  Future<ExcelImportResult> importWarehouseStockFromExcel({
    required String filePath,
    required String schemeType,
    required int academicYearId,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final repo = WarehouseStockRepository();

    // Fetch catalog products map for matching
    final existingSummary = await repo.getWarehouseStockSummary(
      academicYearId: academicYearId,
      schemeType: schemeType,
    );
    final Map<String, WarehouseStockItemModel> codeToItemMap = {};
    final Map<String, WarehouseStockItemModel> nameToItemMap = {};
    for (var item in existingSummary) {
      codeToItemMap[item.itemCode.toUpperCase().trim()] = item;
      nameToItemMap[item.itemName.toUpperCase().trim()] = item;
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows[0].map((c) => getCellValueString(c).toUpperCase().trim()).toList();
      int codeIdx = headerRow.indexOf('ITEM_CODE');
      if (codeIdx == -1) codeIdx = headerRow.indexOf('CODE');
      if (codeIdx == -1) codeIdx = 1;

      int nameIdx = headerRow.indexOf('ITEM_NAME');
      if (nameIdx == -1) nameIdx = 2;

      int oldStockIdx = headerRow.indexOf('PREVIOUS_YEAR_OLD_STOCK');
      if (oldStockIdx == -1) oldStockIdx = headerRow.indexOf('OLD_STOCK');
      if (oldStockIdx == -1) oldStockIdx = headerRow.indexOf('OPENING_STOCK');

      int inwardIdx = headerRow.indexOf('NEW_INWARD_STOCK_RECEIVED');
      if (inwardIdx == -1) inwardIdx = headerRow.indexOf('RECEIVED_STOCK');
      if (inwardIdx == -1) inwardIdx = headerRow.indexOf('INWARD_QUANTITY');
      if (inwardIdx == -1) inwardIdx = headerRow.indexOf('QUANTITY');

      int remarksIdx = headerRow.indexOf('REMARKS');

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;
        totalProcessed++;

        final code = row.length > codeIdx ? getCellValueString(row[codeIdx]).toUpperCase().trim() : '';
        final name = row.length > nameIdx ? getCellValueString(row[nameIdx]).toUpperCase().trim() : '';

        WarehouseStockItemModel? matchedItem = codeToItemMap[code] ?? nameToItemMap[name];
        if (matchedItem == null) {
          // Try fuzzy fallback
          for (var entry in codeToItemMap.entries) {
            if (entry.key.contains(code) || code.contains(entry.key)) {
              matchedItem = entry.value;
              break;
            }
          }
        }

        if (matchedItem == null) {
          failedCount++;
          errors.add('Row ${i + 1}: Item Code "$code" / Name "$name" not found in $schemeType Catalog.');
          continue;
        }

        try {
          final oldStockStr = (oldStockIdx != -1 && row.length > oldStockIdx)
              ? getCellValueString(row[oldStockIdx]).replaceAll(',', '').trim()
              : '0';
          final inwardStockStr = (inwardIdx != -1 && row.length > inwardIdx)
              ? getCellValueString(row[inwardIdx]).replaceAll(',', '').trim()
              : (row.length > 6 ? getCellValueString(row[6]).replaceAll(',', '').trim() : '0');

          final oldStock = double.tryParse(oldStockStr) ?? 0.0;
          final inwardStock = double.tryParse(inwardStockStr) ?? 0.0;
          final remarks = (remarksIdx != -1 && row.length > remarksIdx)
              ? getCellValueString(row[remarksIdx]).trim()
              : null;

          await repo.saveStockEntry(
            academicYearId: academicYearId,
            schemeType: schemeType,
            itemId: matchedItem.itemId,
            openingStock: oldStock,
            receivedStock: inwardStock,
            stockUnit: matchedItem.specification,
            remarks: remarks,
          );
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${i + 1}: Save error ($e)');
        }
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  Future<String> exportWarehouseStockToExcel({
    required String schemeType,
    required int academicYearId,
  }) async {
    final db = await _dbHelper.database;
    final ayRes = await db.query('academic_years', where: 'id = ?', whereArgs: [academicYearId]);
    final ayName = ayRes.isNotEmpty ? (ayRes.first['name'] as String? ?? '').trim() : '';

    final repo = WarehouseStockRepository();
    final items = await repo.getWarehouseStockSummary(
      academicYearId: academicYearId,
      schemeType: schemeType,
    );

    final excel = Excel.createExcel();
    final sheetName = '${schemeType}_Stock_Ledger';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    if (schemeType == 'UNIFORM') {
      sheet.appendRow([
        TextCellValue('Academic Session'),
        TextCellValue('Item Code'),
        TextCellValue('Product Name'),
        TextCellValue('Category / Type'),
        TextCellValue('Unit'),
        TextCellValue('Opening Old Stock'),
        TextCellValue('New Inward Received'),
        TextCellValue('Total Warehouse Available'),
        TextCellValue('School Demand (Units/Mtrs)'),
        TextCellValue('School Demand (Sets/Beneficiaries)'),
        TextCellValue('Distributed to Schools'),
        TextCellValue('Closing Stock Balance'),
        TextCellValue('Stock Status'),
        TextCellValue('Remarks'),
      ]);

      for (var item in items) {
        final defStr = item.isShoe || item.isBag
            ? '${item.deficit.toInt()} ${item.specification}'
            : '${item.deficit.toStringAsFixed(1)} Mtrs';
        final status = item.isOutOfStock
            ? 'NO STOCK'
            : (item.hasShortage ? 'DEFICIT (-$defStr)' : 'IN STOCK');

        sheet.appendRow([
          TextCellValue(ayName),
          TextCellValue(item.itemCode),
          TextCellValue(item.itemName),
          TextCellValue(item.itemCategoryOrClass),
          TextCellValue(item.specification),
          DoubleCellValue(item.openingStock),
          DoubleCellValue(item.receivedStock),
          DoubleCellValue(item.totalAvailableStock),
          DoubleCellValue(item.isGarment ? item.neededMeters : item.neededStock.toDouble()),
          IntCellValue(item.neededSets),
          DoubleCellValue(item.distributedStock),
          DoubleCellValue(item.closingBalance),
          TextCellValue(status),
          TextCellValue(item.remarks ?? ''),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('Academic Session'),
        TextCellValue('Item Code'),
        TextCellValue('Product Name'),
        TextCellValue('Class / Category'),
        TextCellValue('Specification'),
        TextCellValue('Opening Old Stock (Prev Year)'),
        TextCellValue('New Inward / Received Stock'),
        TextCellValue('Total Warehouse Available'),
        TextCellValue('Distributed to Schools'),
        TextCellValue('Current Remaining Balance'),
        TextCellValue('Stock Status'),
        TextCellValue('Remarks'),
      ]);

      for (var item in items) {
        final status = item.isOutOfStock
            ? 'NO STOCK'
            : (item.hasShortage ? 'DEFICIT (${item.deficit.round()})' : 'IN STOCK');

        sheet.appendRow([
          TextCellValue(ayName),
          TextCellValue(item.itemCode),
          TextCellValue(item.itemName),
          TextCellValue(item.itemCategoryOrClass),
          TextCellValue(item.specification),
          DoubleCellValue(item.openingStock),
          DoubleCellValue(item.receivedStock),
          DoubleCellValue(item.totalAvailableStock),
          DoubleCellValue(item.distributedStock),
          DoubleCellValue(item.closingBalance),
          TextCellValue(status),
          TextCellValue(item.remarks ?? ''),
        ]);
      }
    }

    return await saveExcelWithPicker(
      excel,
      '${schemeType}_Warehouse_Stock_Ledger_${ayName.replaceAll("-", "_")}.xlsx',
    );
  }
}

