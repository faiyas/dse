import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import '../database/database_helper.dart';
import '../models/cloth_material_requirement_model.dart';
import '../models/school_wise_cloth_requirement_model.dart';
import '../models/school_wise_pieces_requirement_model.dart';
import '../models/sanction_report_model.dart';
import '../models/stitching_cost_model.dart';
import '../repositories/warehouse_stock_repository.dart';
import '../repositories/zone_head_stock_repository.dart';
import 'report_service.dart';
import '../models/scheme_financial_abstract_model.dart';
import '../models/item_wise_indent_model.dart';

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

  int get rowsInsertedOrUpdated => _rowsInsertedOrUpdatedOverride > 0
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

  static String normalizeHeaderKey(String input) {
    return input
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), ' ')
        .trim();
  }

  static int findColumnIndex(
    List<String> rawHeaders,
    List<String> candidatePatterns, {
    int fallback = -1,
  }) {
    final normalizedHeaders = rawHeaders.map(normalizeHeaderKey).toList();
    final normalizedCandidates =
        candidatePatterns.map(normalizeHeaderKey).toList();

    // 1. Exact raw match (case insensitive)
    for (var c in candidatePatterns) {
      final idx = rawHeaders.indexOf(c.toUpperCase().trim());
      if (idx != -1) return idx;
    }

    // 2. Exact normalized match
    for (var c in normalizedCandidates) {
      if (c.isEmpty) continue;
      final idx = normalizedHeaders.indexOf(c);
      if (idx != -1) return idx;
    }

    // 3. Normalized header contains candidate token or starts/ends with candidate
    for (var c in normalizedCandidates) {
      if (c.length < 2) continue;
      for (int i = 0; i < normalizedHeaders.length; i++) {
        final h = normalizedHeaders[i];
        if (h == c ||
            h.startsWith('$c ') ||
            h.endsWith(' $c') ||
            h.contains(' $c ')) {
          return i;
        }
      }
    }

    // 4. Substring contains match for longer patterns (>= 3 chars)
    for (var c in normalizedCandidates) {
      if (c.length >= 3) {
        for (int i = 0; i < normalizedHeaders.length; i++) {
          if (normalizedHeaders[i].contains(c)) {
            return i;
          }
        }
      }
    }

    return fallback;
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
    final allowed = trimmed
        .split(',')
        .map((c) => c.trim().toLowerCase())
        .toSet();
    return allowed.contains(className.trim().toLowerCase());
  }

  static Future<void> openFileWithSystemDefault(String filePath) async {
    final clean = normalizeFilePath(filePath);
    if (clean.isEmpty) return;
    try {
      if (Platform.isWindows) {
        final res = await Process.run('cmd.exe', [
          '/c',
          'start',
          '""',
          clean,
        ], runInShell: true);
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
      final timestamp = DateTime.now().millisecondsSinceEpoch
          .toString()
          .substring(7);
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
    final schoolOrderDirection = (schoolSortOrder.toLowerCase() == 'desc')
        ? 'DESC'
        : 'ASC';
    sql +=
        '''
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

    final sections = ['BOYS (OEBC)', 'GIRLS (OEBC)', 'BOYS (SC)', 'GIRLS (SC)'];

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
        TextCellValue('XI (ACC)'),
        TextCellValue('XII'),
        TextCellValue('XII (ACC)'),
      ]);

      // 3. Existing Filtered Database Schools (if any)
      if (schools.isNotEmpty) {
        for (var school in schools) {
          final rCode = (school['region_code'] as String? ?? 'PDY').trim();
          final rName = (school['region_name'] as String? ?? 'Puducherry')
              .trim();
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
          for (int c = 1; c <= 16; c++) {
            rowCells.add(IntCellValue(0));
          }
          sheet.appendRow(rowCells);
        }
      } else {
        // Sample School Rows for each statutory region and zone
        final sampleData = [
          [
            'PDY',
            'Puducherry',
            'ZONE_I',
            'Zone I',
            '34020100101',
            'Government Primary School Puducherry',
          ],
          [
            'PDY',
            'Puducherry',
            'ZONE_II',
            'Zone II',
            '34020100201',
            'Government Middle School Puducherry',
          ],
          [
            'KKL',
            'Karaikal',
            'ZONE_KKL_I',
            'Zone I Karaikal',
            '34020200101',
            'Government High School Karaikal',
          ],
          [
            'MAH',
            'Mahe',
            'ZONE_MAH_I',
            'Zone I Mahe',
            '34020300101',
            'Government Higher Secondary School Mahe',
          ],
          [
            'YNM',
            'Yanam',
            'ZONE_YNM_I',
            'Zone I Yanam',
            '34020400101',
            'Government High School Yanam',
          ],
        ];
        for (var s in sampleData) {
          final sRow = <CellValue>[
            TextCellValue(s[0]),
            TextCellValue(s[1]),
            TextCellValue(s[2]),
            TextCellValue(s[3]),
            TextCellValue(s[4]),
            TextCellValue(s[5]),
            IntCellValue(0),
            IntCellValue(0),
            IntCellValue(12),
            IntCellValue(10),
            IntCellValue(14),
            IntCellValue(11),
            IntCellValue(15),
            IntCellValue(13),
            IntCellValue(16),
            IntCellValue(14),
            IntCellValue(15),
            IntCellValue(14),
            IntCellValue(16),
            IntCellValue(0),
            IntCellValue(15),
            IntCellValue(0),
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
        for (int c = 1; c <= 16; c++) {
          blankRow.add(TextCellValue(''));
        }
        sheet.appendRow(blankRow);
      }

      // Spacer Row between sections
      sheet.appendRow([TextCellValue('')]);
    }

    String fileName = 'Student_Census_Template.xlsx';
    if (filterLabel != null && filterLabel.isNotEmpty) {
      final sanitized = filterLabel
          .replaceAll(RegExp(r'[^\w\s-]'), '')
          .replaceAll(' ', '_');
      fileName = 'Student_Census_Template_$sanitized.xlsx';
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
          classNameToId[cName.replaceAll('(', '').replaceAll(')', '').trim()] =
              cId;
          classNameToId[cName
                  .replaceAll('class ', '')
                  .replaceAll('(', '')
                  .replaceAll(')', '')
                  .trim()] =
              cId;
        }
      }

      int? resolveClassId(String input) {
        final raw = input.trim().toLowerCase();
        if (classNameToId.containsKey(raw)) return classNameToId[raw];

        // 1. Accountancy streams (must be checked BEFORE numOnly stripping)
        if (raw.contains('acc')) {
          if (raw.contains('11') || raw.contains('xi')) {
            return classNameToId['class 11 (acc)'] ??
                classNameToId['11 (acc)'] ??
                classNameToId['class 11 acc'] ??
                classNameToId['11 acc'] ??
                45;
          }
          if (raw.contains('12') || raw.contains('xii')) {
            return classNameToId['class 12 (acc)'] ??
                classNameToId['12 (acc)'] ??
                classNameToId['class 12 acc'] ??
                classNameToId['12 acc'] ??
                46;
          }
        }

        // 2. Numeric-only fallback for standard classes (only if not an accountancy stream)
        final numOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
        if (numOnly.isNotEmpty && classNameToId.containsKey('class $numOnly')) {
          return classNameToId['class $numOnly'];
        }

        if (raw == 'lkg' || raw == 'l.k.g') return classNameToId['lkg'];
        if (raw == 'ukg' || raw == 'u.k.g') return classNameToId['ukg'];
        if (raw == 'i' || raw == '1' || raw == 'class 1' || raw == 'std 1')
          return classNameToId['class 1'] ?? classNameToId['1'];
        if (raw == 'ii' || raw == '2' || raw == 'class 2' || raw == 'std 2')
          return classNameToId['class 2'] ?? classNameToId['2'];
        if (raw == 'iii' || raw == '3' || raw == 'class 3' || raw == 'std 3')
          return classNameToId['class 3'] ?? classNameToId['3'];
        if (raw == 'iv' || raw == '4' || raw == 'class 4' || raw == 'std 4')
          return classNameToId['class 4'] ?? classNameToId['4'];
        if (raw == 'v' || raw == '5' || raw == 'class 5' || raw == 'std 5')
          return classNameToId['class 5'] ?? classNameToId['5'];
        if (raw == 'vi' || raw == '6' || raw == 'class 6' || raw == 'std 6')
          return classNameToId['class 6'] ?? classNameToId['6'];
        if (raw == 'vii' || raw == '7' || raw == 'class 7' || raw == 'std 7')
          return classNameToId['class 7'] ?? classNameToId['7'];
        if (raw == 'viii' || raw == '8' || raw == 'class 8' || raw == 'std 8')
          return classNameToId['class 8'] ?? classNameToId['8'];
        if (raw == 'ix' || raw == '9' || raw == 'class 9' || raw == 'std 9')
          return classNameToId['class 9'] ?? classNameToId['9'];
        if (raw == 'x' || raw == '10' || raw == 'class 10' || raw == 'std 10')
          return classNameToId['class 10'] ?? classNameToId['10'];
        if (raw == 'xi' || raw == '11' || raw == 'class 11' || raw == 'std 11')
          return classNameToId['class 11'] ?? classNameToId['11'];
        if (raw == 'xii' || raw == '12' || raw == 'class 12' || raw == 'std 12')
          return classNameToId['class 12'] ?? classNameToId['12'];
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
        int? zoneCodeCol;
        int? zoneNameCol;
        int? udiseCodeCol;
        int? schoolNameCol;

        for (int i = 0; i < sheet.rows.length; i++) {
          try {
            final row = sheet.rows[i];
            if (row.isEmpty) continue;

            final firstCellStr = getCellValueString(row.first).trim();
            if (firstCellStr.isEmpty &&
                row.every((c) => getCellValueString(c).trim().isEmpty))
              continue;
            final upperCellStr = firstCellStr.toUpperCase().replaceAll(
              '_',
              ' ',
            );

            // 1. Detect Category Section Headers
            if (upperCellStr.contains('BOYS') &&
                upperCellStr.contains('OEBC')) {
              activeGender = 'Boys';
              activeCaste = 'OEBC';
              continue;
            } else if (upperCellStr.contains('GIRLS') &&
                upperCellStr.contains('OEBC')) {
              activeGender = 'Girls';
              activeCaste = 'OEBC';
              continue;
            } else if (upperCellStr.contains('BOYS') &&
                upperCellStr.contains('SC')) {
              activeGender = 'Boys';
              activeCaste = 'SC';
              continue;
            } else if (upperCellStr.contains('GIRLS') &&
                upperCellStr.contains('SC')) {
              activeGender = 'Girls';
              activeCaste = 'SC';
              continue;
            }

            // 2. Detect Class Header Row
            final isHeaderRow =
                row.any((c) {
                  final v = getCellValueString(
                    c,
                  ).toUpperCase().replaceAll('_', ' ').trim();
                  return v == 'SCHOOL NAME' ||
                      v == 'UDISE CODE' ||
                      v == 'REGION CODE' ||
                      v == 'ZONE CODE' ||
                      v == 'SCHOOL' ||
                      v == 'UDISE';
                }) ||
                row.skip(1).any((c) {
                  final v = getCellValueString(c).toUpperCase().trim();
                  return v == 'LKG' ||
                      v == 'UKG' ||
                      v == 'I' ||
                      v == 'II' ||
                      v == 'CLASS 1' ||
                      v == 'STD 1';
                });

            if (isHeaderRow) {
              colToClassId = {};
              zoneCodeCol = null;
              zoneNameCol = null;
              udiseCodeCol = null;
              schoolNameCol = null;

              for (int c = 0; c < row.length; c++) {
                final rawH = getCellValueString(
                  row[c],
                ).toUpperCase().replaceAll('_', ' ').trim();
                if (rawH.isEmpty) continue;

                if (rawH == 'ZONE CODE' ||
                    rawH == 'ZONE ID' ||
                    rawH == 'ZONECODE') {
                  zoneCodeCol = c;
                } else if (rawH == 'ZONE NAME' ||
                    rawH == 'ZONE' ||
                    rawH == 'ZONENAME') {
                  zoneNameCol = c;
                } else if (rawH == 'UDISE CODE' ||
                    rawH == 'UDISE' ||
                    rawH == 'UDISECODE' ||
                    rawH == 'SCHOOL CODE') {
                  udiseCodeCol = c;
                } else if (rawH == 'SCHOOL NAME' ||
                    rawH == 'SCHOOL' ||
                    rawH == 'SCHOOLNAME' ||
                    rawH == 'NAME OF SCHOOL') {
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
            String zCodeVal = zoneCodeCol != null && zoneCodeCol < row.length
                ? getCellValueString(row[zoneCodeCol]).trim()
                : '';
            String zNameVal = zoneNameCol != null && zoneNameCol < row.length
                ? getCellValueString(row[zoneNameCol]).trim()
                : '';
            String udiseVal = udiseCodeCol != null && udiseCodeCol < row.length
                ? getCellValueString(row[udiseCodeCol]).trim()
                : '';
            String schoolNameVal =
                schoolNameCol != null && schoolNameCol < row.length
                ? getCellValueString(row[schoolNameCol]).trim()
                : '';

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
              } else if (normU.isNotEmpty &&
                  udiseToSchoolId.containsKey(normU)) {
                targetSchoolId = udiseToSchoolId[normU];
              }
            }

            // b) Exact or Normalized School Name Match
            if (targetSchoolId == null && schoolNameVal.isNotEmpty) {
              final normN = normalizeStr(schoolNameVal);
              if (nameToSchoolId.containsKey(schoolNameVal.toLowerCase())) {
                targetSchoolId = nameToSchoolId[schoolNameVal.toLowerCase()];
              } else if (normN.isNotEmpty &&
                  nameToSchoolId.containsKey(normN)) {
                targetSchoolId = nameToSchoolId[normN];
              }
            }

            // c) Hyphenated "Code - Name" or "Name - Zone"
            final combined = schoolNameVal.isNotEmpty
                ? schoolNameVal
                : udiseVal;
            if (targetSchoolId == null && combined.contains('-')) {
              final parts = combined.split('-');
              final uPart = parts[0].trim().toLowerCase();
              final nPart = parts.sublist(1).join('-').trim().toLowerCase();
              final normUPart = normalizeUdiseCode(uPart);
              final normNPart = normalizeStr(nPart);

              if (udiseToSchoolId.containsKey(uPart)) {
                targetSchoolId = udiseToSchoolId[uPart];
              } else if (normUPart.isNotEmpty &&
                  udiseToSchoolId.containsKey(normUPart)) {
                targetSchoolId = udiseToSchoolId[normUPart];
              } else if (nameToSchoolId.containsKey(nPart)) {
                targetSchoolId = nameToSchoolId[nPart];
              } else if (normNPart.isNotEmpty &&
                  nameToSchoolId.containsKey(normNPart)) {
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
                final dbName = (s['name'] as String? ?? '')
                    .trim()
                    .toLowerCase();
                final normDbName = normalizeStr(dbName);
                final sId = s['id'] as int?;
                if (dbName.isNotEmpty && sId != null) {
                  if (dbName == lowerInput ||
                      (normInput.isNotEmpty && normDbName == normInput) ||
                      (normInput.length > 8 &&
                          (dbName.contains(lowerInput) ||
                              lowerInput.contains(dbName))) ||
                      (normInput.length > 8 &&
                          normDbName.contains(normInput))) {
                    targetSchoolId = sId;
                    break;
                  }
                }
              }
            }

            // e) Auto-create school if new
            if (targetSchoolId == null) {
              int targetZoneId = 1;
              if (zCodeVal.isNotEmpty &&
                  zoneCodeToId.containsKey(zCodeVal.toLowerCase())) {
                targetZoneId = zoneCodeToId[zCodeVal.toLowerCase()]!;
              } else if (zNameVal.isNotEmpty &&
                  zoneNameToId.containsKey(zNameVal.toLowerCase())) {
                targetZoneId = zoneNameToId[zNameVal.toLowerCase()]!;
              } else if (zonesRes.isNotEmpty) {
                targetZoneId = (zonesRes.first['id'] as int? ?? 1);
              }

              final isNumericCode = RegExp(
                r'^\d+$',
              ).hasMatch(udiseVal.isNotEmpty ? udiseVal : schoolNameVal);
              final codeToSave = udiseVal.isNotEmpty
                  ? udiseVal
                  : (isNumericCode
                        ? schoolNameVal
                        : 'UDISE_${i + 1}_${DateTime.now().microsecondsSinceEpoch}');
              final nameToSave = schoolNameVal.isNotEmpty
                  ? schoolNameVal
                  : (isNumericCode ? 'School $udiseVal' : udiseVal);
              final isAided =
                  nameToSave.toLowerCase().contains('aided') ||
                  nameToSave.toLowerCase().contains('aid');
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
                final reCheck = await db.query(
                  'schools',
                  where: 'udise_code = ? OR name = ?',
                  whereArgs: [codeToSave, nameToSave],
                );
                if (reCheck.isNotEmpty) {
                  targetSchoolId = reCheck.first['id'] as int?;
                }
              }
            }

            if (targetSchoolId == null || targetSchoolId <= 0) {
              final cellRef = getCellAddress(0, i);
              errors.add(
                'Sheet "$table", Cell $cellRef: Could not resolve school for "${schoolNameVal.isNotEmpty ? schoolNameVal : udiseVal}"',
              );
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

              final rawVal = getCellValueString(
                row[colIdx],
              ).replaceAll(',', '').trim();
              final countVal = int.tryParse(rawVal) ?? 0;
              if (countVal < 0) continue;

              schoolBucket.putIfAbsent(
                classId,
                () => {
                  'sc_boys': 0,
                  'sc_girls': 0,
                  'oebc_boys': 0,
                  'oebc_girls': 0,
                },
              );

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
                where:
                    'school_id = ? AND academic_year_id = ? AND class_level_id = ?',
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
    final schoolOrderDirection = (schoolSortOrder.toLowerCase() == 'desc')
        ? 'DESC'
        : 'ASC';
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
    sql +=
        ' ORDER BY r.name ASC, z.name ASC, s.name $schoolOrderDirection, cl.display_order ASC';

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
    final Map<String, int> zoneNameToId = {};
    for (var z in zonesRes) {
      final zCode = (z['code'] as String? ?? '').toUpperCase().trim();
      final zName = (z['name'] as String? ?? '').toUpperCase().trim();
      final zId = z['id'] as int?;
      if (zCode.isNotEmpty && zId != null) zoneCodeToId[zCode] = zId;
      if (zName.isNotEmpty && zId != null) {
        zoneNameToId[zName] = zId;
        zoneNameToId[zName.replaceAll(' ', '')] = zId;
        zoneNameToId[zName.replaceAll('_', '')] = zId;
      }
    }

    final defaultZoneId = zonesRes.isNotEmpty ? zonesRes.first['id'] as int : 1;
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

      final hasMgmtHeader =
          colMap.containsKey('MANAGEMENT_TYPE') ||
          colMap.containsKey('MANAGEMENT TYPE') ||
          colMap.containsKey('MANAGEMENT') ||
          colMap.containsKey('SCHOOL_MANAGEMENT_TYPE');

      final udiseIdx = getColIdx(['UDISE_CODE', 'UDISE CODE', 'UDISE'], 0);
      final nameIdx = getColIdx(['SCHOOL_NAME', 'SCHOOL NAME', 'NAME'], 1);
      final zCodeIdx = getColIdx(['ZONE_CODE', 'ZONE CODE', 'ZONE'], 2);

      final mgmtIdx = hasMgmtHeader
          ? getColIdx([
              'MANAGEMENT_TYPE',
              'MANAGEMENT TYPE',
              'MANAGEMENT',
              'SCHOOL_MANAGEMENT_TYPE',
            ], 3)
          : -1;

      final offset = (hasMgmtHeader || mgmtIdx == 3) ? 1 : 0;
      final hmNameIdx = getColIdx([
        'HEADMASTER_NAME',
        'HEADMASTER NAME',
        'HEADMASTER',
        'HM NAME',
      ], 3 + offset);
      final phoneIdx = getColIdx(['PHONE', 'MOBILE', 'CONTACT'], 4 + offset);
      final addressIdx = getColIdx([
        'PINCODE',
        'ADDRESS',
        'LOCATION',
      ], 5 + offset);

      final uEnableIdx = getColIdx([
        'UNIFORM_ENABLED',
        'UNIFORM ENABLED',
      ], 6 + offset);
      final uClassesIdx = getColIdx([
        'UNIFORM_CLASSES',
        'UNIFORM CLASSES',
      ], 7 + offset);

      final nEnableIdx = getColIdx([
        'NCERT_ENABLED',
        'NCERT ENABLED',
      ], 8 + offset);
      final nClassesIdx = getColIdx([
        'NCERT_CLASSES',
        'NCERT CLASSES',
      ], 9 + offset);

      final sEnableIdx = getColIdx([
        'SAMACHEER_ENABLED',
        'SAMACHEER ENABLED',
      ], 10 + offset);
      final sClassesIdx = getColIdx([
        'SAMACHEER_CLASSES',
        'SAMACHEER CLASSES',
      ], 11 + offset);

      final cursEnableIdx = getColIdx([
        'CURSIVE_NOTEBOOK_ENABLED',
        'CURSIVE NOTEBOOK ENABLED',
      ], 12 + offset);
      final cursClassesIdx = getColIdx([
        'CURSIVE_NOTEBOOK_CLASSES',
        'CURSIVE NOTEBOOK CLASSES',
      ], 13 + offset);

      final exeEnableIdx = getColIdx([
        'EXERCISE_NOTEBOOK_ENABLED',
        'EXERCISE NOTEBOOK ENABLED',
      ], 14 + offset);
      final exeClassesIdx = getColIdx([
        'EXERCISE_NOTEBOOK_CLASSES',
        'EXERCISE NOTEBOOK CLASSES',
      ], 15 + offset);

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        totalProcessed++;
        final udise = udiseIdx < row.length
            ? (row[udiseIdx]?.value?.toString().trim() ?? '')
            : '';
        final name = nameIdx < row.length
            ? (row[nameIdx]?.value?.toString().trim() ?? '')
            : '';
        final zCode = zCodeIdx < row.length
            ? (row[zCodeIdx]?.value?.toString().trim().toUpperCase() ?? '')
            : '';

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

        final hmName = hmNameIdx < row.length
            ? row[hmNameIdx]?.value?.toString().trim()
            : null;
        final phone = phoneIdx < row.length
            ? row[phoneIdx]?.value?.toString().trim()
            : null;
        final address = addressIdx < row.length
            ? row[addressIdx]?.value?.toString().trim()
            : null;

        final uEnable = uEnableIdx < row.length
            ? (int.tryParse(row[uEnableIdx]?.value?.toString() ?? '1') ?? 1)
            : 1;
        final uClasses = uClassesIdx < row.length
            ? row[uClassesIdx]?.value?.toString().trim()
            : null;

        final nEnable = nEnableIdx < row.length
            ? (int.tryParse(row[nEnableIdx]?.value?.toString() ?? '1') ?? 1)
            : 1;
        final nClasses = nClassesIdx < row.length
            ? row[nClassesIdx]?.value?.toString().trim()
            : null;

        final sEnable = sEnableIdx < row.length
            ? (int.tryParse(row[sEnableIdx]?.value?.toString() ?? '1') ?? 1)
            : 1;
        final sClasses = sClassesIdx < row.length
            ? row[sClassesIdx]?.value?.toString().trim()
            : null;

        final cursEnable = cursEnableIdx < row.length
            ? (int.tryParse(row[cursEnableIdx]?.value?.toString() ?? '1') ?? 1)
            : 1;
        final cursClasses = cursClassesIdx < row.length
            ? row[cursClassesIdx]?.value?.toString().trim()
            : null;

        final exeEnable = exeEnableIdx < row.length
            ? (int.tryParse(row[exeEnableIdx]?.value?.toString() ?? '1') ?? 1)
            : 1;
        final exeClasses = exeClassesIdx < row.length
            ? row[exeClassesIdx]?.value?.toString().trim()
            : null;

        if (udise.isEmpty || name.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: UDISE Code and School Name are mandatory.');
          continue;
        }

        final zoneId =
            zoneCodeToId[zCode] ??
            zoneNameToId[zCode] ??
            zoneNameToId[zCode.replaceAll(' ', '')] ??
            zoneNameToId[zCode.replaceAll('_', '')] ??
            defaultZoneId;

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
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows.first
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();
      final codeCol = findColumnIndex(
        headerRow,
        ['ITEM_CODE', 'ITEM CODE', 'CODE'],
        fallback: 0,
      );
      final nameCol = findColumnIndex(
        headerRow,
        ['ITEM_NAME', 'ITEM NAME', 'NAME', 'PRODUCT_NAME', 'PRODUCT NAME'],
        fallback: 1,
      );
      final typeCol = findColumnIndex(
        headerRow,
        ['CATEGORY', 'ITEM_TYPE', 'ITEM TYPE', 'TYPE'],
        fallback: 2,
      );
      final unitCol = findColumnIndex(
        headerRow,
        ['UNIT', 'MEASURE_UNIT', 'MEASUREMENT'],
        fallback: 3,
      );
      final rateCol = findColumnIndex(
        headerRow,
        [
          'PRICE_RATE',
          'PRICE RATE',
          'RATE_PER_METER',
          'RATE PER METER',
          'PRICE',
          'RATE',
          'UNIT RATE',
          'PRICE / RATE (₹)',
        ],
        fallback: 4,
      );
      final descCol = findColumnIndex(
        headerRow,
        ['DESCRIPTION', 'DESC', 'REMARKS'],
        fallback: 5,
      );

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        totalProcessed++;
        final code = row.length > codeCol
            ? row[codeCol]?.value?.toString().trim() ?? ''
            : '';
        final name = row.length > nameCol
            ? row[nameCol]?.value?.toString().trim() ?? ''
            : '';

        String itemType = row.length > typeCol
            ? row[typeCol]?.value?.toString().trim() ?? 'Garment'
            : 'Garment';
        String unit = row.length > unitCol
            ? row[unitCol]?.value?.toString().trim() ?? 'Meters'
            : 'Meters';
        double ratePerMeter = 0.0;
        if (row.length > rateCol) {
          final rateVal = row[rateCol]
              ?.value
              ?.toString()
              .replaceAll('₹', '')
              .replaceAll(',', '')
              .trim();
          ratePerMeter = double.tryParse(rateVal ?? '') ?? 0.0;
        }
        String? desc = (descCol != -1 && row.length > descCol)
            ? row[descCol]?.value?.toString().trim()
            : null;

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
    const _tbRegionKeys = [
      'class_11',
      'class_11_acc',
      'class_12',
      'class_12_acc',
    ];

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        final isCross = (r['cross_syllabus_allowed'] as int? ?? 0) == 1;
        final isElec = (r['is_elective'] as int? ?? 0) == 1;
        final appClasses =
            (r['applicable_classes'] as String?) ?? (r['class_name'] as String);
        // Parse region counts JSON
        Map<String, Map<String, int>> regionMap = {};
        if (isElec) {
          final jsonStr = r['elective_region_counts'] as String?;
          if (jsonStr != null && jsonStr.isNotEmpty) {
            try {
              final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
              decoded.forEach((reg, val) {
                if (val is Map<String, dynamic>) {
                  final stdReg = _tbRegions.firstWhere(
                    (r) =>
                        r.toLowerCase() == reg.toString().trim().toLowerCase(),
                    orElse: () => reg.toString().trim(),
                  );
                  regionMap[stdReg] = {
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
          IntCellValue(55),
          IntCellValue(35),
          IntCellValue(48),
          IntCellValue(30),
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
      if (cLower.contains('lkg') ||
          cLower.contains('pre-primary 1') ||
          cLower == 'pp1') {
        classNameToId['lkg'] = cId;
        classNameToId['pp1'] = cId;
        classNameToId['preprimary1'] = cId;
      }
      if (cLower.contains('ukg') ||
          cLower.contains('pre-primary 2') ||
          cLower == 'pp2') {
        classNameToId['ukg'] = cId;
        classNameToId['pp2'] = cId;
        classNameToId['preprimary2'] = cId;
      }
      if (cLower.contains('11') &&
          (cLower.contains('acc') || cLower.contains('account'))) {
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
      if (cLower.contains('12') &&
          (cLower.contains('acc') || cLower.contains('account'))) {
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
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows.first
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();

      final codeCol = findColumnIndex(
        headerRow,
        ['BOOK_CODE', 'BOOK CODE', 'CODE'],
        fallback: 0,
      );
      final nameCol = findColumnIndex(
        headerRow,
        [
          'TEXTBOOK_NAME',
          'TEXTBOOK NAME',
          'BOOK_NAME',
          'BOOK NAME',
          'NAME',
          'TITLE',
        ],
        fallback: 1,
      );
      final syllabusCol = findColumnIndex(
        headerRow,
        ['SYLLABUS', 'BOARD'],
        fallback: 2,
      );
      final classCol = findColumnIndex(
        headerRow,
        [
          'CLASS_LEVEL',
          'CLASS LEVEL',
          'CLASS LEVEL S',
          'APPLICABLE_CLASSES',
          'APPLICABLE CLASSES',
          'CLASS',
        ],
        fallback: 3,
      );
      final subjectCol = findColumnIndex(
        headerRow,
        ['SUBJECT'],
        fallback: 4,
      );
      final mediumCol = findColumnIndex(
        headerRow,
        ['MEDIUM'],
        fallback: 5,
      );
      final rateCol = findColumnIndex(
        headerRow,
        [
          'UNIT_PRICE',
          'UNIT PRICE',
          'UNIT PRICE ₹',
          'UNIT_RATE',
          'UNIT RATE',
          'PRICE',
          'RATE',
        ],
        fallback: 6,
      );
      final isElecCol = findColumnIndex(
        headerRow,
        ['IS_ELECTIVE', 'IS ELECTIVE', 'ELECTIVE'],
        fallback: 7,
      );
      final crossCol = findColumnIndex(
        headerRow,
        [
          'CROSS_SYLLABUS_ALLOWED',
          'CROSS SYLLABUS ALLOWED',
          'CROSS_SYLLABUS',
        ],
        fallback: 24,
      );

      // Per-region column indices
      final Map<String, Map<String, int>> tbRegionColMap = {
        'Puducherry': {
          'class_11': findColumnIndex(headerRow, [
            'PUDUCHERRY_11',
            'PUDUCHERRY 11',
          ], fallback: 8),
          'class_11_acc': findColumnIndex(headerRow, [
            'PUDUCHERRY_11ACC',
            'PUDUCHERRY 11ACC',
            'PUDUCHERRY_11_ACC',
          ], fallback: 9),
          'class_12': findColumnIndex(headerRow, [
            'PUDUCHERRY_12',
            'PUDUCHERRY 12',
          ], fallback: 10),
          'class_12_acc': findColumnIndex(headerRow, [
            'PUDUCHERRY_12ACC',
            'PUDUCHERRY 12ACC',
            'PUDUCHERRY_12_ACC',
          ], fallback: 11),
        },
        'Karaikal': {
          'class_11': findColumnIndex(headerRow, [
            'KARAIKAL_11',
            'KARAIKAL 11',
          ], fallback: 12),
          'class_11_acc': findColumnIndex(headerRow, [
            'KARAIKAL_11ACC',
            'KARAIKAL 11ACC',
            'KARAIKAL_11_ACC',
          ], fallback: 13),
          'class_12': findColumnIndex(headerRow, [
            'KARAIKAL_12',
            'KARAIKAL 12',
          ], fallback: 14),
          'class_12_acc': findColumnIndex(headerRow, [
            'KARAIKAL_12ACC',
            'KARAIKAL 12ACC',
            'KARAIKAL_12_ACC',
          ], fallback: 15),
        },
        'Mahe': {
          'class_11': findColumnIndex(headerRow, [
            'MAHE_11',
            'MAHE 11',
          ], fallback: 16),
          'class_11_acc': findColumnIndex(headerRow, [
            'MAHE_11ACC',
            'MAHE 11ACC',
            'MAHE_11_ACC',
          ], fallback: 17),
          'class_12': findColumnIndex(headerRow, [
            'MAHE_12',
            'MAHE 12',
          ], fallback: 18),
          'class_12_acc': findColumnIndex(headerRow, [
            'MAHE_12ACC',
            'MAHE 12ACC',
            'MAHE_12_ACC',
          ], fallback: 19),
        },
        'Yanam': {
          'class_11': findColumnIndex(headerRow, [
            'YANAM_11',
            'YANAM 11',
          ], fallback: 20),
          'class_11_acc': findColumnIndex(headerRow, [
            'YANAM_11ACC',
            'YANAM 11ACC',
            'YANAM_11_ACC',
          ], fallback: 21),
          'class_12': findColumnIndex(headerRow, [
            'YANAM_12',
            'YANAM 12',
          ], fallback: 22),
          'class_12_acc': findColumnIndex(headerRow, [
            'YANAM_12ACC',
            'YANAM 12ACC',
            'YANAM_12_ACC',
          ], fallback: 23),
        },
      };
      // Legacy total-count fallback
      int c11Col = -1, c11AccCol = -1, c12Col = -1, c12AccCol = -1;

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty ||
            row.every((cell) => cell == null || cell.value == null)) {
          continue;
        }

        totalProcessed++;
        final code = row.length > codeCol
            ? row[codeCol]?.value?.toString().trim().toUpperCase() ?? ''
            : '';
        final name = row.length > nameCol
            ? row[nameCol]?.value?.toString().trim() ?? ''
            : '';
        final syllabus = row.length > syllabusCol
            ? row[syllabusCol]?.value?.toString().trim() ?? 'NCERT'
            : 'NCERT';
        final classNameStr = row.length > classCol
            ? row[classCol]?.value?.toString().trim() ?? ''
            : '';
        final subject = row.length > subjectCol
            ? row[subjectCol]?.value?.toString().trim() ?? ''
            : '';
        final medium = row.length > mediumCol
            ? row[mediumCol]?.value?.toString().trim() ?? 'English'
            : 'English';
        final rate = row.length > rateCol
            ? double.tryParse(row[rateCol]?.value?.toString() ?? '0') ?? 0.0
            : 0.0;

        final isElecInput = row.length > isElecCol
            ? (row[isElecCol]?.value?.toString().trim().toUpperCase() ?? '')
            : '';

        // Read per-region counts and build elective_region_counts JSON
        Map<String, Map<String, int>> electiveRegionCountsMap = {};
        int c11 = 0, c11Acc = 0, c12 = 0, c12Acc = 0;
        bool hasTbRegionCols = tbRegionColMap.values.any(
          (m) => m.values.any((v) => v != -1),
        );

        if (hasTbRegionCols) {
          for (var region in tbRegionColMap.keys) {
            final colMap = tbRegionColMap[region]!;
            int r11 =
                colMap['class_11'] != -1 && row.length > colMap['class_11']!
                ? (int.tryParse(
                        row[colMap['class_11']!]?.value?.toString().trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            int r11a =
                colMap['class_11_acc'] != -1 &&
                    row.length > colMap['class_11_acc']!
                ? (int.tryParse(
                        row[colMap['class_11_acc']!]?.value
                                ?.toString()
                                .trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            int r12 =
                colMap['class_12'] != -1 && row.length > colMap['class_12']!
                ? (int.tryParse(
                        row[colMap['class_12']!]?.value?.toString().trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            int r12a =
                colMap['class_12_acc'] != -1 &&
                    row.length > colMap['class_12_acc']!
                ? (int.tryParse(
                        row[colMap['class_12_acc']!]?.value
                                ?.toString()
                                .trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            if (r11 > 0 || r11a > 0 || r12 > 0 || r12a > 0) {
              electiveRegionCountsMap[region] = {
                'class_11': r11,
                'class_11_acc': r11a,
                'class_12': r12,
                'class_12_acc': r12a,
              };
              c11 += r11;
              c11Acc += r11a;
              c12 += r12;
              c12Acc += r12a;
            }
          }
        } else {
          // Backwards compat: legacy total-count columns
          c11 = c11Col != -1 && row.length > c11Col
              ? int.tryParse(row[c11Col]?.value?.toString().trim() ?? '0') ?? 0
              : 0;
          c11Acc = c11AccCol != -1 && row.length > c11AccCol
              ? int.tryParse(row[c11AccCol]?.value?.toString().trim() ?? '0') ??
                    0
              : 0;
          c12 = c12Col != -1 && row.length > c12Col
              ? int.tryParse(row[c12Col]?.value?.toString().trim() ?? '0') ?? 0
              : 0;
          c12Acc = c12AccCol != -1 && row.length > c12AccCol
              ? int.tryParse(row[c12AccCol]?.value?.toString().trim() ?? '0') ??
                    0
              : 0;
          if (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0) {
            electiveRegionCountsMap['Puducherry'] = {
              'class_11': c11,
              'class_11_acc': c11Acc,
              'class_12': c12,
              'class_12_acc': c12Acc,
            };
          }
        }
        final electiveRegionCountsJson = electiveRegionCountsMap.isNotEmpty
            ? jsonEncode(electiveRegionCountsMap)
            : null;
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

        if (code.isEmpty ||
            name.isEmpty ||
            (validClassIds.isEmpty &&
                !classNameStr.contains('11') &&
                !classNameStr.contains('12'))) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Code, Name, and at least one valid Class Level are mandatory.',
          );
          continue;
        }

        final primaryClassId = validClassIds.isNotEmpty
            ? validClassIds.first
            : (classRes.isNotEmpty ? classRes.first['id'] as int : 0);
        final applicableClassesText = validClassNames.isNotEmpty
            ? validClassNames.join(', ')
            : classNameStr;

        final isLang =
            subject.toLowerCase().contains('tamil') ||
            name.toLowerCase().contains('tamil') ||
            subject.toLowerCase().contains('language');

        final isTbElecLower = isElecInput.toLowerCase().trim();
        final bool isTbExplicitlyNo =
            isTbElecLower == 'no' ||
            isTbElecLower == 'n' ||
            isTbElecLower == '0' ||
            isTbElecLower == 'false';
        bool isElec = false;
        if (!isTbExplicitlyNo) {
          final isHsClass =
              classNameStr.contains('11') || classNameStr.contains('12');
          isElec =
              isTbElecLower == 'yes' ||
              isTbElecLower == 'y' ||
              isTbElecLower == '1' ||
              isTbElecLower == 'true' ||
              isTbElecLower == 'elective' ||
              isTbElecLower == 'stream' ||
              (isHsClass && (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0));
        }
        if (!isElec) {
          c11 = 0;
          c11Acc = 0;
          c12 = 0;
          c12Acc = 0;
          electiveRegionCountsMap.clear();
        }
        final finalTbElectiveJson = isElec && electiveRegionCountsMap.isNotEmpty
            ? jsonEncode(electiveRegionCountsMap)
            : null;

        bool isCross =
            crossInput == 'YES' ||
            crossInput == 'Y' ||
            crossInput == '1' ||
            crossInput == 'TRUE';
        if (crossInput.isEmpty &&
            syllabus.toLowerCase().contains('samacheer') &&
            isLang) {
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
                'cross_syllabus_allowed':
                    (syllabus.toLowerCase().contains('samacheer') && isCross)
                    ? 1
                    : 0,
                'applicable_classes': applicableClassesText,
                'is_elective': isElec ? 1 : 0,
                'class_11_count': c11,
                'class_11_acc_count': c11Acc,
                'class_12_count': c12,
                'class_12_acc_count': c12Acc,
                'elective_region_counts': finalTbElectiveJson,
                if (electiveRegionCountsMap.isNotEmpty)
                  'elective_regions': electiveRegionCountsMap.keys.join(', '),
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
              'cross_syllabus_allowed':
                  (syllabus.toLowerCase().contains('samacheer') && isCross)
                  ? 1
                  : 0,
              'applicable_classes': applicableClassesText,
              'is_elective': isElec ? 1 : 0,
              'class_11_count': c11,
              'class_11_acc_count': c11Acc,
              'class_12_count': c12,
              'class_12_acc_count': c12Acc,
              'elective_region_counts': finalTbElectiveJson,
              'elective_regions': electiveRegionCountsMap.isNotEmpty
                  ? electiveRegionCountsMap.keys.join(', ')
                  : 'All Regions',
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
      TextCellValue('KARAIKAL_11'), TextCellValue('KARAIKAL_11ACC'),
      TextCellValue('KARAIKAL_12'), TextCellValue('KARAIKAL_12ACC'),
      TextCellValue('MAHE_11'), TextCellValue('MAHE_11ACC'),
      TextCellValue('MAHE_12'), TextCellValue('MAHE_12ACC'),
      TextCellValue('YANAM_11'), TextCellValue('YANAM_11ACC'),
      TextCellValue('YANAM_12'), TextCellValue('YANAM_12ACC'),
      TextCellValue('Cross-Syllabus Allowed'),
    ]);

    const _exRegions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    const _exKeys = ['class_11', 'class_11_acc', 'class_12', 'class_12_acc'];

    for (var r in res) {
      final isCross = (r['cross_syllabus_allowed'] as int? ?? 0) == 1;
      final isElec = (r['is_elective'] as int? ?? 0) == 1;
      final appClasses =
          (r['applicable_classes'] as String?) ?? (r['class_name'] as String);
      // Parse region JSON
      Map<String, Map<String, int>> regionMap = {};
      if (isElec) {
        final jsonStr = r['elective_region_counts'] as String?;
        if (jsonStr != null && jsonStr.isNotEmpty) {
          try {
            final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
            decoded.forEach((reg, val) {
              if (val is Map<String, dynamic>) {
                final stdReg = _exRegions.firstWhere(
                  (r) => r.toLowerCase() == reg.toString().trim().toLowerCase(),
                  orElse: () => reg.toString().trim(),
                );
                regionMap[stdReg] = {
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
  Future<String> generateTextbookConfigsTemplate({
    String? syllabusFilter,
  }) async {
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
          TextCellValue(
            r['book_code'] as String? ?? r['book_name'] as String? ?? '',
          ),
          TextCellValue(
            r['syllabus'] as String? ?? (syllabusFilter ?? 'NCERT'),
          ),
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

  Future<ExcelImportResult> importTextbookConfigsFromExcel(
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
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows.first
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();

      final classCol = findColumnIndex(
        headerRow,
        ['CLASS_LEVEL', 'CLASS LEVEL', 'CLASS', 'STANDARD'],
        fallback: 0,
      );
      final codeCol = findColumnIndex(
        headerRow,
        ['TEXTBOOK_CODE', 'TEXTBOOK CODE', 'BOOK_CODE', 'BOOK CODE', 'CODE'],
        fallback: 1,
      );
      final qtyCol = findColumnIndex(
        headerRow,
        [
          'COPIES_PER_STUDENT',
          'COPIES PER STUDENT',
          'QUANTITY_PER_STUDENT',
          'QUANTITY PER STUDENT',
          'QUANTITY',
          'QTY',
        ],
        fallback: headerRow.length > 4 ? 4 : 3,
      );

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;

        totalProcessed++;
        final cName = row.length > classCol
            ? getCellValueString(row[classCol]).toLowerCase()
            : '';
        final bCode = row.length > codeCol
            ? getCellValueString(row[codeCol]).toUpperCase()
            : '';
        final qPerStudent = row.length > qtyCol
            ? int.tryParse(getCellValueString(row[qtyCol])) ?? 1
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

  bool _isRegionEligibleForElective(String? elecRegs, String rName) {
    final r = (elecRegs ?? 'All Regions').trim();
    if (r.isEmpty || r.toLowerCase().contains('all')) return true;
    final rLower = rName.toLowerCase().trim();
    final norm = r.toLowerCase();
    if (rLower.contains('puducherry') || rLower.contains('pondicherry')) {
      return norm.contains('puducherry') || norm.contains('pondicherry') || norm.contains('pdy');
    }
    if (rLower.contains('karaikal')) return norm.contains('karaikal') || norm.contains('kkl');
    if (rLower.contains('mahe')) return norm.contains('mahe') || norm.contains('mah');
    if (rLower.contains('yanam')) return norm.contains('yanam') || norm.contains('ynm');
    return norm.contains(rLower);
  }

  Map<String, int> _parseElectiveRegionCounts(
    String? rawJson,
    String rName,
    int c11,
    int c11Acc,
    int c12,
    int c12Acc,
  ) {
    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map) {
          final rLower = rName.toLowerCase().trim();
          for (var entry in decoded.entries) {
            final kLower = entry.key.toString().toLowerCase().trim();
            final matches = (rLower.contains('puducherry') &&
                    (kLower.contains('puducherry') || kLower.contains('pondicherry'))) ||
                (rLower.contains('karaikal') && kLower.contains('karaikal')) ||
                (rLower.contains('mahe') && kLower.contains('mahe')) ||
                (rLower.contains('yanam') && kLower.contains('yanam')) ||
                kLower == rLower;
            if (matches && entry.value is Map) {
              final v = entry.value as Map;
              return {
                'class_11': (v['class_11'] as num? ?? v['11'] as num? ?? 0).toInt(),
                'class_11_acc': (v['class_11_acc'] as num? ?? v['11_acc'] as num? ?? 0).toInt(),
                'class_12': (v['class_12'] as num? ?? v['12'] as num? ?? 0).toInt(),
                'class_12_acc': (v['class_12_acc'] as num? ?? v['12_acc'] as num? ?? 0).toInt(),
              };
            }
          }
        }
      } catch (_) {}
    }
    return {
      'class_11': c11,
      'class_11_acc': c11Acc,
      'class_12': c12,
      'class_12_acc': c12Acc,
    };
  }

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
    final ayRes = await db.query(
      'academic_years',
      where: 'is_active = 1',
      limit: 1,
    );
    final anyAy = ayRes.isNotEmpty
        ? ayRes
        : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    final activeAyName = anyAy.isNotEmpty
        ? (anyAy.first['name'] as String? ?? '').trim()
        : '';
    final activeAyId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;
    List<Map<String, dynamic>> schools;
    if (syllabusFilter != null && syllabusFilter.isNotEmpty) {
      final isNcert = syllabusFilter == 'NCERT';
      final col = isNcert ? 'ncert_enabled' : 'samacheer_enabled';
      schools = await db.rawQuery('''
        SELECT s.*, sbs.ncert_classes, sbs.samacheer_classes, r.name as region_name 
        FROM schools s 
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND COALESCE(sbs.$col, 1) = 1 
        ORDER BY s.name ASC
      ''');
    } else {
      schools = await db.rawQuery('''
        SELECT s.*, sbs.ncert_classes, sbs.samacheer_classes, r.name as region_name 
        FROM schools s 
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND (COALESCE(sbs.ncert_enabled, 1) = 1 OR COALESCE(sbs.samacheer_enabled, 1) = 1) 
        ORDER BY s.name ASC
      ''');
    }
    String bookSql =
        'SELECT tb.*, cl.name as class_name FROM textbooks tb LEFT JOIN class_levels cl ON tb.class_level_id = cl.id';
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
        final tClasses = syllabusFilter == 'NCERT'
            ? s['ncert_classes'] as String?
            : s['samacheer_classes'] as String?;

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

        int totalCensus = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(tClasses, cName)) {
            totalCensus +=
                ((cr['boys_count'] as num? ?? 0) +
                        (cr['girls_count'] as num? ?? 0))
                    .toInt();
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
        final tClasses = syllabusFilter == 'NCERT'
            ? s['ncert_classes'] as String?
            : s['samacheer_classes'] as String?;

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

        int schoolTotal = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(tClasses, cName)) {
            schoolTotal +=
                ((cr['boys_count'] as num? ?? 0) +
                        (cr['girls_count'] as num? ?? 0))
                    .toInt();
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
          final classAllowed = isClassEnabled(tClasses, bClass);
          final rName = s['region_name'] as String? ?? 'Puducherry';
          final elecRegs = b['elective_regions'] as String?;
          final elecCountsJson = b['elective_region_counts'] as String?;
          final c11 = (b['class_11_count'] as num? ?? 0).toInt();
          final c11Acc = (b['class_11_acc_count'] as num? ?? 0).toInt();
          final c12 = (b['class_12_count'] as num? ?? 0).toInt();
          final c12Acc = (b['class_12_acc_count'] as num? ?? 0).toInt();

          int bookDemand = 0;
          if (classAllowed) {
            if (isElec && !_isRegionEligibleForElective(elecRegs, rName)) {
              bookDemand = 0;
            } else {
              int matchingCount = 0;
              for (var cr in countRows) {
                if (bClassId != null && cr['class_level_id'] == bClassId) {
                  matchingCount +=
                      ((cr['boys_count'] as num? ?? 0) +
                              (cr['girls_count'] as num? ?? 0))
                          .toInt();
                }
              }
              if (isElec && (bClass.contains('11') || bClass.contains('12'))) {
                final rCounts = _parseElectiveRegionCounts(
                  elecCountsJson,
                  rName,
                  c11,
                  c11Acc,
                  c12,
                  c12Acc,
                );
                final bool is11 = bClass.contains('11');
                final int gen = is11 ? (rCounts['class_11'] ?? 0) : (rCounts['class_12'] ?? 0);
                final int acc = is11 ? (rCounts['class_11_acc'] ?? 0) : (rCounts['class_12_acc'] ?? 0);
                final int streamTot = gen + acc;
                final bool isAccOnly = bClass.toLowerCase().contains('acc') || bName.toLowerCase().contains('accountancy');
                final bool isGenOnly = !isAccOnly && (gen > 0 || acc > 0);
                if (matchingCount > 0 && streamTot > 0) {
                  if (isAccOnly) {
                    bookDemand = (matchingCount * (acc / streamTot)).round();
                  } else if (isGenOnly) {
                    bookDemand = (matchingCount * (gen / streamTot)).round();
                  } else {
                    bookDemand = matchingCount;
                  }
                } else {
                  bookDemand = isAccOnly ? acc : (isGenOnly ? gen : matchingCount);
                }
              } else {
                bookDemand = matchingCount;
              }
            }
          }
          if (bookDemand == 0 && classAllowed && !isElec) {
            bookDemand = schoolTotal > 0 ? schoolTotal : 0;
          }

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
        final tClasses = syllabusFilter == 'NCERT'
            ? s['ncert_classes'] as String?
            : s['samacheer_classes'] as String?;

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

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
            final isSc =
                cat != null &&
                ((cat['code'] as String? ?? '').toUpperCase() == 'SC' ||
                    (cat['name'] as String? ?? '').toUpperCase().contains(
                      'SCHEDULED',
                    ));
            final sum =
                ((cRow['boys_count'] as num? ?? 0) +
                        (cRow['girls_count'] as num? ?? 0))
                    .toInt();
            if (isSc)
              totalSc += sum;
            else
              totalOebc += sum;
          }
        }

        for (var b in books) {
          final bClassId = b['class_level_id'] as int?;
          final bCode = b['code'] as String? ?? '';
          final bName = b['name'] as String? ?? '';
          final bClass = b['class_name'] as String? ?? '';
          final bStock = (b['total_stock'] as num? ?? 0).toInt();
          final isElec = (b['is_elective'] as int? ?? 0) == 1;
          final rName = s['region_name'] as String? ?? 'Puducherry';
          final elecRegs = b['elective_regions'] as String?;
          final elecCountsJson = b['elective_region_counts'] as String?;
          final c11 = (b['class_11_count'] as num? ?? 0).toInt();
          final c11Acc = (b['class_11_acc_count'] as num? ?? 0).toInt();
          final c12 = (b['class_12_count'] as num? ?? 0).toInt();
          final c12Acc = (b['class_12_acc_count'] as num? ?? 0).toInt();
          final classAllowed = isClassEnabled(tClasses, bClass);

          int itemSc = 0;
          int itemOebc = 0;

          if (classAllowed) {
            int classSc = 0;
            int classOebc = 0;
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
                  final cat = casteCats
                      .where((c) => c['id'] == catId)
                      .firstOrNull;
                  final isSc =
                      cat != null &&
                      ((cat['code'] as String? ?? '').toUpperCase() == 'SC' ||
                          (cat['name'] as String? ?? '')
                              .toUpperCase()
                              .contains('SCHEDULED'));
                  final sum =
                      ((cRow['boys_count'] as num? ?? 0) +
                              (cRow['girls_count'] as num? ?? 0))
                          .toInt();
                  if (isSc)
                    classSc += sum;
                  else
                    classOebc += sum;
                }
              }
            }

            if (isElec && !_isRegionEligibleForElective(elecRegs, rName)) {
              itemSc = 0;
              itemOebc = 0;
            } else if (isElec && (bClass.contains('11') || bClass.contains('12'))) {
              final rCounts = _parseElectiveRegionCounts(
                elecCountsJson,
                rName,
                c11,
                c11Acc,
                c12,
                c12Acc,
              );
              final bool is11 = bClass.contains('11');
              final int gen = is11 ? (rCounts['class_11'] ?? 0) : (rCounts['class_12'] ?? 0);
              final int acc = is11 ? (rCounts['class_11_acc'] ?? 0) : (rCounts['class_12_acc'] ?? 0);
              final int streamTot = gen + acc;
              final bool isAccOnly = bClass.toLowerCase().contains('acc') || bName.toLowerCase().contains('accountancy');
              final bool isGenOnly = !isAccOnly && (gen > 0 || acc > 0);

              if ((classSc + classOebc) > 0 && streamTot > 0) {
                final double ratio = isAccOnly ? (acc / streamTot) : (isGenOnly ? (gen / streamTot) : 1.0);
                itemSc = (classSc * ratio).round();
                itemOebc = (classOebc * ratio).round();
              } else {
                final int alloc = isAccOnly ? acc : (isGenOnly ? gen : 0);
                itemSc = (alloc * 0.3).round();
                itemOebc = alloc - itemSc;
              }
            } else {
              itemSc = classSc;
              itemOebc = classOebc;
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

    final modeSuffix = allocationMode == 0
        ? '_AllItems'
        : (allocationMode == 1 ? '_ItemSpecific' : '_CasteWise');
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
          schoolMap.putIfAbsent(
            sName.replaceAll(RegExp(r'[^a-z0-9]'), ''),
            () => sId,
          );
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

      final headerRow = sheet.rows[0]
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();
      final normHeaders = headerRow.map((c) => c.replaceAll(' ', '_')).toList();
      final isConsolidated =
          normHeaders.contains('TOTAL_CENSUS_DEMAND') ||
          (!normHeaders.contains('BOOK_CODE') &&
              !normHeaders.contains('BOOK_CODE_OR_NAME') &&
              !normHeaders.contains('TEXTBOOK_CODE') &&
              !normHeaders.contains('TEXTBOOK_TITLE'));
      final isCasteWise =
          normHeaders.contains('SC_DISPATCHED_QTY') ||
          normHeaders.contains('SC_TARGET_QTY') ||
          normHeaders.contains('SC_BENEFICIARIES');

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;

        final ayName = row.isNotEmpty ? getCellValueString(row[0]) : '';
        final schoolInput = row.length > 1
            ? getCellValueString(row[1]).toLowerCase()
            : '';
        final ayId =
            ayMap[ayName] ?? (ayMap.isNotEmpty ? ayMap.values.first : 1);

        int? schoolId = schoolMap[schoolInput];
        if (schoolId == null && row.length > 2) {
          final sNameAlt = getCellValueString(row[2]).toLowerCase();
          schoolId =
              schoolMap[sNameAlt] ??
              schoolMap[sNameAlt.replaceAll(RegExp(r'[^a-z0-9]'), '')];
        }
        if (schoolId == null && schoolInput.isNotEmpty) {
          final cleanKey = schoolInput.replaceAll(RegExp(r'[^a-z0-9]'), '');
          schoolId = schoolMap[cleanKey];
          if (schoolId == null) {
            for (var entry in schoolMap.entries) {
              if (entry.key.contains(schoolInput) ||
                  schoolInput.contains(entry.key)) {
                schoolId = entry.value;
                break;
              }
            }
          }
        }

        if (schoolId == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: School "$schoolInput" not resolved in database.',
          );
          continue;
        }

        final schoolDisplayName = schoolNameMap[schoolId] ?? schoolInput;

        try {
          if (isConsolidated) {
            // Mode 0: Consolidated
            final distQty = row.length > 4
                ? int.tryParse(
                        getCellValueString(row[4]).replaceAll(',', ''),
                      ) ??
                      0
                : (row.length > 3
                      ? int.tryParse(
                              getCellValueString(row[3]).replaceAll(',', ''),
                            ) ??
                            0
                      : 0);
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            for (var bId in allBookIds) {
              final bStock = bookStockMap[bId] ?? 0;
              final bName = bookNameMap[bId] ?? 'Book #$bId';

              if (bStock == 0 && distQty > 0) {
                errors.add(
                  '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$bName" - Requested $distQty copies, but Central Warehouse Stock is 0!',
                );
              } else if (distQty > bStock) {
                errors.add(
                  '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$bName" - Requested $distQty copies, but Warehouse Stock only has $bStock copies (Deficit: ${distQty - bStock})!',
                );
              }

              final exist = await db.query(
                'textbook_distributions',
                where:
                    'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
                whereArgs: [ayId, schoolId, bId],
              );
              if (exist.isNotEmpty) {
                await db.update(
                  'textbook_distributions',
                  {
                    'sc_beneficiaries': sc,
                    'oebc_beneficiaries': oebc,
                    'old_stock': 0,
                    'distributed_quantity': distQty,
                  },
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
            final bCode = row.length > 3
                ? getCellValueString(row[3]).toUpperCase()
                : (row.length > 2
                      ? getCellValueString(row[2]).toUpperCase()
                      : '');
            final bookId = bookMap[bCode];
            if (bookId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Book Code "$bCode" not found.');
              continue;
            }

            final bStock = bookStockMap[bookId] ?? 0;
            final bName = bookNameMap[bookId] ?? bCode;

            // Find index of SC_DISPATCHED_QTY & OEBC_DISPATCHED_QTY
            int scDistIdx = findColumnIndex(headerRow, [
              'SC_DISPATCHED_QTY',
              'SC DISPATCHED QTY',
              'SC_BENEFICIARIES',
              'SC BENEFICIARIES',
              'SC_QTY',
              'SC QTY',
            ], fallback: row.length > 8 ? 7 : 7);

            int oebcDistIdx = findColumnIndex(headerRow, [
              'OEBC_DISPATCHED_QTY',
              'OEBC DISPATCHED QTY',
              'OEBC_BENEFICIARIES',
              'OEBC BENEFICIARIES',
              'OEBC_QTY',
              'OEBC QTY',
            ], fallback: row.length > 8 ? 8 : 8);

            int distIdx = findColumnIndex(headerRow, [
              'TOTAL_DISTRIBUTED_QTY',
              'TOTAL DISTRIBUTED QTY',
              'DISTRIBUTED_COPIES',
              'DISTRIBUTED COPIES',
              'DISTRIBUTED_QTY',
              'DISTRIBUTED QTY',
            ], fallback: -1);

            final scDist = row.length > scDistIdx
                ? int.tryParse(
                        getCellValueString(row[scDistIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final oebcDist = row.length > oebcDistIdx
                ? int.tryParse(
                        getCellValueString(
                          row[oebcDistIdx],
                        ).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final totalDist = distIdx != -1 && row.length > distIdx
                ? int.tryParse(
                        getCellValueString(row[distIdx]).replaceAll(',', ''),
                      ) ??
                      (scDist + oebcDist)
                : (scDist + oebcDist);

            if (bStock == 0 && totalDist > 0) {
              errors.add(
                '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $totalDist copies, but Central Warehouse Stock is 0!',
              );
            } else if (totalDist > bStock) {
              errors.add(
                '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $totalDist copies, but Warehouse Stock only has $bStock copies (Deficit: ${totalDist - bStock})!',
              );
            }

            final exist = await db.query(
              'textbook_distributions',
              where:
                  'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
              whereArgs: [ayId, schoolId, bookId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'textbook_distributions',
                {
                  'sc_beneficiaries': scDist,
                  'oebc_beneficiaries': oebcDist,
                  'old_stock': 0,
                  'distributed_quantity': totalDist,
                },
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
            final bCode = row.length > 3
                ? getCellValueString(row[3]).toUpperCase()
                : (row.length > 2
                      ? getCellValueString(row[2]).toUpperCase()
                      : '');
            final bookId = bookMap[bCode];
            if (bookId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Book Code "$bCode" not found.');
              continue;
            }

            final bStock = bookStockMap[bookId] ?? 0;
            final bName = bookNameMap[bookId] ?? bCode;

            int distIdx = findColumnIndex(headerRow, [
              'TOTAL_DISTRIBUTED_QTY',
              'TOTAL DISTRIBUTED QTY',
              'DISTRIBUTED_COPIES',
              'DISTRIBUTED COPIES',
              'DISTRIBUTED_QTY',
              'DISTRIBUTED QTY',
            ], fallback: row.length > 10 ? 10 : (row.length > 8 ? 8 : (row.length > 7 ? 7 : 4)));

            final distQty = row.length > distIdx
                ? int.tryParse(
                        getCellValueString(row[distIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            if (bStock == 0 && distQty > 0) {
              errors.add(
                '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $distQty copies, but Central Warehouse Stock is 0!',
              );
            } else if (distQty > bStock) {
              errors.add(
                '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$bName" ($bCode) - Requested $distQty copies, but Warehouse Stock only has $bStock copies (Deficit: ${distQty - bStock})!',
              );
            }

            final exist = await db.query(
              'textbook_distributions',
              where:
                  'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
              whereArgs: [ayId, schoolId, bookId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'textbook_distributions',
                {
                  'sc_beneficiaries': sc,
                  'oebc_beneficiaries': oebc,
                  'old_stock': 0,
                  'distributed_quantity': distQty,
                },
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
      final isCross =
          (r['cross_syllabus_allowed'] as int? ?? 0) == 1 ||
          (r['cross_syllabus'] as int? ?? 0) == 1;

      sheet.appendRow([
        TextCellValue(r['ay_name'] as String),
        TextCellValue(r['udise_code'] as String),
        TextCellValue(r['school_name'] as String),
        TextCellValue(r['book_code'] as String),
        TextCellValue(r['book_name'] as String),
        TextCellValue(bookSyllabus),
        TextCellValue(
          isCross
              ? 'CROSS-SYLLABUS (NCERT RECIPIENT)'
              : 'STANDARD DISTRIBUTION',
        ),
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
    const _nbRegionKeys = [
      'class_11',
      'class_11_acc',
      'class_12',
      'class_12_acc',
    ];

    if (existingData.isNotEmpty) {
      for (var r in existingData) {
        final isElec = (r['is_elective'] as int? ?? 0) == 1;
        final appClasses =
            (r['applicable_classes'] as String?) ?? (r['class_name'] as String);
        // Parse region counts JSON
        Map<String, Map<String, int>> regionMap = {};
        if (isElec) {
          final jsonStr = r['elective_region_counts'] as String?;
          if (jsonStr != null && jsonStr.isNotEmpty) {
            try {
              final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
              decoded.forEach((reg, val) {
                if (val is Map<String, dynamic>) {
                  final stdReg = _nbRegions.firstWhere(
                    (r) =>
                        r.toLowerCase() == reg.toString().trim().toLowerCase(),
                    orElse: () => reg.toString().trim(),
                  );
                  regionMap[stdReg] = {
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
      return input.trim()[0].toUpperCase() +
          input.trim().substring(1).toLowerCase();
    }
    return 'Exercise';
  }

  static String normalizeRulingType(String? input) {
    if (input == null) return 'Single Line';
    final s = input.trim().toLowerCase();
    if (s.contains('four') || s.contains('4')) return 'Four Line';
    if (s.contains('two') || s.contains('2')) return 'Two Line';
    if (s.contains('single') || s.contains('1')) return 'Single Line';
    if (s.contains('unruled') || s.contains('blank') || s.contains('plain'))
      return 'Unruled';
    if (s.contains('square') || s.contains('grid') || s.contains('check'))
      return 'Square Grid';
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
    final classRes = await db.query(
      'class_levels',
      orderBy: 'display_order ASC',
    );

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
      if (cLower.contains('lkg') ||
          cLower.contains('pre-primary 1') ||
          cLower == 'pp1') {
        classMap['lkg'] = cId;
        classMap['pp1'] = cId;
        classMap['pre-primary 1'] = cId;
      }
      if (cLower.contains('ukg') ||
          cLower.contains('pre-primary 2') ||
          cLower == 'pp2') {
        classMap['ukg'] = cId;
        classMap['pp2'] = cId;
        classMap['pre-primary 2'] = cId;
      }
      if (cLower.contains('11') &&
          (cLower.contains('acc') || cLower.contains('account'))) {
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
      if (cLower.contains('12') &&
          (cLower.contains('acc') || cLower.contains('account'))) {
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
        '1': 'i',
        '2': 'ii',
        '3': 'iii',
        '4': 'iv',
        '5': 'v',
        '6': 'vi',
        '7': 'vii',
        '8': 'viii',
        '9': 'ix',
        '10': 'x',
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

      if (clean == 'all' ||
          clean == 'all classes' ||
          clean == '1-12' ||
          clean == '1 to 12') {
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
        'Puducherry': {
          'class_11': -1,
          'class_11_acc': -1,
          'class_12': -1,
          'class_12_acc': -1,
        },
        'Karaikal': {
          'class_11': -1,
          'class_11_acc': -1,
          'class_12': -1,
          'class_12_acc': -1,
        },
        'Mahe': {
          'class_11': -1,
          'class_11_acc': -1,
          'class_12': -1,
          'class_12_acc': -1,
        },
        'Yanam': {
          'class_11': -1,
          'class_11_acc': -1,
          'class_12': -1,
          'class_12_acc': -1,
        },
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
          final val =
              headerRow[c]?.value
                  ?.toString()
                  .trim()
                  .toUpperCase()
                  .replaceAll(' ', '_')
                  .replaceAll('(', '')
                  .replaceAll(')', '') ??
              '';
          if (val.contains('CODE')) {
            codeCol = c;
            foundHeader = true;
          } else if (val.contains('NAME') ||
              val.contains('TITLE') ||
              val.contains('DESC')) {
            nameCol = c;
            foundHeader = true;
          } else if (val == 'TYPE' ||
              val.contains('NOTEBOOK_TYPE') ||
              val.contains('CATEGORY')) {
            typeCol = c;
            foundHeader = true;
          } else if (val.contains('CLASS') ||
              val.contains('STANDARD') ||
              val.contains('STD')) {
            classCol = c;
            foundHeader = true;
          } else if (val.contains('RULING') || val.contains('LINE')) {
            rulingCol = c;
            foundHeader = true;
          } else if (val.contains('PAGE') || val.contains('PGS')) {
            pagesCol = c;
            foundHeader = true;
          } else if (val.contains('RATE') ||
              val.contains('PRICE') ||
              val.contains('COST') ||
              val.contains('UNIT')) {
            rateCol = c;
            foundHeader = true;
          } else if (val.contains('ELECTIVE') || val.contains('STREAM')) {
            isElecCol = c;
            foundHeader = true;
          }
          // Per-region detection
          else if (val.startsWith('PUDUCHERRY') ||
              val.startsWith('PDY') ||
              val.startsWith('PUDU')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC'))
              regionColMap['Puducherry']!['class_11_acc'] = c;
            else if (val.contains('11'))
              regionColMap['Puducherry']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC'))
              regionColMap['Puducherry']!['class_12_acc'] = c;
            else if (val.contains('12'))
              regionColMap['Puducherry']!['class_12'] = c;
          } else if (val.startsWith('KARAIKAL') ||
              val.startsWith('KKL') ||
              val.startsWith('KRL')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC'))
              regionColMap['Karaikal']!['class_11_acc'] = c;
            else if (val.contains('11'))
              regionColMap['Karaikal']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC'))
              regionColMap['Karaikal']!['class_12_acc'] = c;
            else if (val.contains('12'))
              regionColMap['Karaikal']!['class_12'] = c;
          } else if (val.startsWith('MAHE') || val.startsWith('MAH')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC'))
              regionColMap['Mahe']!['class_11_acc'] = c;
            else if (val.contains('11'))
              regionColMap['Mahe']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC'))
              regionColMap['Mahe']!['class_12_acc'] = c;
            else if (val.contains('12'))
              regionColMap['Mahe']!['class_12'] = c;
          } else if (val.startsWith('YANAM') || val.startsWith('YNM')) {
            foundHeader = true;
            if (val.contains('11ACC') || val.contains('11_ACC'))
              regionColMap['Yanam']!['class_11_acc'] = c;
            else if (val.contains('11'))
              regionColMap['Yanam']!['class_11'] = c;
            else if (val.contains('12ACC') || val.contains('12_ACC'))
              regionColMap['Yanam']!['class_12_acc'] = c;
            else if (val.contains('12'))
              regionColMap['Yanam']!['class_12'] = c;
          }
          // Legacy total-count columns
          else if (val == 'CLASS_11_COUNT' || val == 'CLASS_11') {
            c11Col = c;
            foundHeader = true;
          } else if (val == 'CLASS_11_ACC_COUNT' || val == 'CLASS_11_ACC') {
            c11AccCol = c;
            foundHeader = true;
          } else if (val == 'CLASS_12_COUNT' || val == 'CLASS_12') {
            c12Col = c;
            foundHeader = true;
          } else if (val == 'CLASS_12_ACC_COUNT' || val == 'CLASS_12_ACC') {
            c12AccCol = c;
            foundHeader = true;
          }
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

        final rawCode =
            (row.length > codeCol ? row[codeCol]?.value?.toString() : '') ?? '';
        final rawName =
            (row.length > nameCol ? row[nameCol]?.value?.toString() : '') ?? '';

        if (rawCode.toUpperCase().contains('NOTEBOOK_CODE') ||
            rawCode.toUpperCase().contains('CODE') &&
                rawName.toUpperCase().contains('NAME')) {
          continue;
        }

        totalProcessed++;
        final code = rawCode.trim().toUpperCase();
        final name = rawName.trim();
        final rawType =
            (row.length > typeCol ? row[typeCol]?.value?.toString() : '') ??
            'Exercise';
        final type = normalizeNotebookType(rawType);

        final classNameStr =
            (row.length > classCol
                ? row[classCol]?.value?.toString().trim()
                : '') ??
            '';
        final rawRuling =
            (row.length > rulingCol ? row[rulingCol]?.value?.toString() : '') ??
            'Single Line';
        final rulingType = normalizeRulingType(rawRuling);

        final pageCount = row.length > pagesCol
            ? int.tryParse(row[pagesCol]?.value?.toString() ?? '80') ?? 80
            : 80;
        final rate = row.length > rateCol
            ? double.tryParse(row[rateCol]?.value?.toString() ?? '0') ?? 0.0
            : 0.0;

        final isElecInput =
            (row.length > isElecCol
                ? row[isElecCol]?.value?.toString().trim().toUpperCase()
                : '') ??
            '';

        // Read per-region counts and build elective_region_counts JSON
        bool hasRegionCols = regionColMap.values.any(
          (m) => m.values.any((v) => v != -1),
        );
        Map<String, Map<String, int>> electiveRegionCountsMap = {};
        int c11 = 0, c11Acc = 0, c12 = 0, c12Acc = 0;

        if (hasRegionCols) {
          for (var region in regionColMap.keys) {
            final colMap = regionColMap[region]!;
            int r11 =
                colMap['class_11'] != -1 && row.length > colMap['class_11']!
                ? (int.tryParse(
                        row[colMap['class_11']!]?.value?.toString().trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            int r11a =
                colMap['class_11_acc'] != -1 &&
                    row.length > colMap['class_11_acc']!
                ? (int.tryParse(
                        row[colMap['class_11_acc']!]?.value
                                ?.toString()
                                .trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            int r12 =
                colMap['class_12'] != -1 && row.length > colMap['class_12']!
                ? (int.tryParse(
                        row[colMap['class_12']!]?.value?.toString().trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            int r12a =
                colMap['class_12_acc'] != -1 &&
                    row.length > colMap['class_12_acc']!
                ? (int.tryParse(
                        row[colMap['class_12_acc']!]?.value
                                ?.toString()
                                .trim() ??
                            '0',
                      ) ??
                      0)
                : 0;
            if (r11 > 0 || r11a > 0 || r12 > 0 || r12a > 0) {
              electiveRegionCountsMap[region] = {
                'class_11': r11,
                'class_11_acc': r11a,
                'class_12': r12,
                'class_12_acc': r12a,
              };
              c11 += r11;
              c11Acc += r11a;
              c12 += r12;
              c12Acc += r12a;
            }
          }
        } else {
          // Backwards compat: legacy total-count columns → treat as Puducherry
          c11 = c11Col != -1 && row.length > c11Col
              ? (int.tryParse(row[c11Col]?.value?.toString().trim() ?? '0') ??
                    0)
              : 0;
          c11Acc = c11AccCol != -1 && row.length > c11AccCol
              ? (int.tryParse(
                      row[c11AccCol]?.value?.toString().trim() ?? '0',
                    ) ??
                    0)
              : 0;
          c12 = c12Col != -1 && row.length > c12Col
              ? (int.tryParse(row[c12Col]?.value?.toString().trim() ?? '0') ??
                    0)
              : 0;
          c12Acc = c12AccCol != -1 && row.length > c12AccCol
              ? (int.tryParse(
                      row[c12AccCol]?.value?.toString().trim() ?? '0',
                    ) ??
                    0)
              : 0;
          if (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0) {
            electiveRegionCountsMap['Puducherry'] = {
              'class_11': c11,
              'class_11_acc': c11Acc,
              'class_12': c12,
              'class_12_acc': c12Acc,
            };
          }
        }
        final electiveRegionCountsJson = electiveRegionCountsMap.isNotEmpty
            ? jsonEncode(electiveRegionCountsMap)
            : null;

        if (code.isEmpty || name.isEmpty) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Notebook Code and Notebook Name are mandatory.',
          );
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
        String applicableClassesText = validClassNames.isNotEmpty
            ? validClassNames.join(', ')
            : (classNameStr.isNotEmpty ? classNameStr : 'Class 1');

        final isElecLower = isElecInput.toLowerCase().trim();
        final bool isExplicitlyNo =
            isElecLower == 'no' ||
            isElecLower == 'n' ||
            isElecLower == '0' ||
            isElecLower == 'false';
        bool isElec = false;
        if (!isExplicitlyNo) {
          final isHsClass =
              classNameStr.toLowerCase().contains('11') ||
              classNameStr.toLowerCase().contains('12');
          isElec =
              isElecLower == 'yes' ||
              isElecLower == 'y' ||
              isElecLower == '1' ||
              isElecLower == 'true' ||
              isElecLower == 'elective' ||
              isElecLower == 'stream' ||
              (isHsClass && (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0));
        }
        if (!isElec) {
          c11 = 0;
          c11Acc = 0;
          c12 = 0;
          c12Acc = 0;
          electiveRegionCountsMap.clear();
        } else {
          final List<String> hsClasses = [];
          if (c11 > 0) hsClasses.add('Class 11');
          if (c11Acc > 0) hsClasses.add('Class 11 (Acc)');
          if (c12 > 0) hsClasses.add('Class 12');
          if (c12Acc > 0) hsClasses.add('Class 12 (Acc)');
          if (hsClasses.isNotEmpty) {
            final nonHs = applicableClassesText
                .split(',')
                .map((c) => c.trim())
                .where(
                  (c) => c.isNotEmpty && !c.contains('11') && !c.contains('12'),
                )
                .toList();
            applicableClassesText = [...nonHs, ...hsClasses].join(', ');
          }
        }
        final finalElectiveJson = isElec && electiveRegionCountsMap.isNotEmpty
            ? jsonEncode(electiveRegionCountsMap)
            : null;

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
                'elective_region_counts': finalElectiveJson,
                if (electiveRegionCountsMap.isNotEmpty)
                  'elective_regions': electiveRegionCountsMap.keys.join(', '),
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
              'elective_region_counts': finalElectiveJson,
              'elective_regions': electiveRegionCountsMap.isNotEmpty
                  ? electiveRegionCountsMap.keys.join(', ')
                  : 'All Regions',
            });
          }

          final int targetNbId = exist.isNotEmpty
              ? (exist.first['id'] as int)
              : ((await db.rawQuery(
                      'SELECT last_insert_rowid() as id',
                    )).first['id']
                    as int);

          final Set<int> targetConfigClasses = Set.from(validClassIds);
          if (targetConfigClasses.isEmpty && primaryClassId > 0) {
            targetConfigClasses.add(primaryClassId);
          }
          for (var cId in targetConfigClasses) {
            final existCfg = await db.query(
              'notebook_configurations',
              where: 'class_level_id = ? AND notebook_item_id = ?',
              whereArgs: [cId, targetNbId],
            );
            if (existCfg.isEmpty) {
              await db.insert('notebook_configurations', {
                'class_level_id': cId,
                'notebook_item_id': targetNbId,
                'quantity_per_student': 1,
              });
            }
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
    if (typeFilter != null &&
        typeFilter.isNotEmpty &&
        typeFilter != 'All Types') {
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
      TextCellValue('KARAIKAL_11'), TextCellValue('KARAIKAL_11ACC'),
      TextCellValue('KARAIKAL_12'), TextCellValue('KARAIKAL_12ACC'),
      TextCellValue('MAHE_11'), TextCellValue('MAHE_11ACC'),
      TextCellValue('MAHE_12'), TextCellValue('MAHE_12ACC'),
      TextCellValue('YANAM_11'), TextCellValue('YANAM_11ACC'),
      TextCellValue('YANAM_12'), TextCellValue('YANAM_12ACC'),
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
                final stdReg = _expRegions.firstWhere(
                  (r) => r.toLowerCase() == reg.toString().trim().toLowerCase(),
                  orElse: () => reg.toString().trim(),
                );
                regionMap[stdReg] = {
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
        TextCellValue(
          (r['applicable_classes'] as String?) ??
              (r['class_name'] as String? ?? ''),
        ),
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

  Future<ExcelImportResult> importNotebookConfigsFromExcel(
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
      final numOnly = name.replaceAll(RegExp(r'[^0-9]'), '');
      if (numOnly.isNotEmpty) {
        classMap[numOnly] = id;
        classMap['class $numOnly'] = id;
        classMap['class$numOnly'] = id;
        classMap['std $numOnly'] = id;
      }
      if (name.contains('lkg') || name.contains('pp1')) classMap['lkg'] = id;
      if (name.contains('ukg') || name.contains('pp2')) classMap['ukg'] = id;
      if (name.contains('11') && name.contains('acc')) {
        classMap['11 acc'] = id;
        classMap['11 (acc)'] = id;
        classMap['class 11 acc'] = id;
        classMap['class 11 (acc)'] = id;
        classMap['xi acc'] = id;
        classMap['xi (acc)'] = id;
        classMap['class xi acc'] = id;
        classMap['class xi (acc)'] = id;
      }
      if (name.contains('12') && name.contains('acc')) {
        classMap['12 acc'] = id;
        classMap['12 (acc)'] = id;
        classMap['class 12 acc'] = id;
        classMap['class 12 (acc)'] = id;
        classMap['xii acc'] = id;
        classMap['xii (acc)'] = id;
        classMap['class xii acc'] = id;
        classMap['class xii (acc)'] = id;
      }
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
          final val =
              headerRow[c]?.value?.toString().trim().toUpperCase().replaceAll(
                ' ',
                '_',
              ) ??
              '';
          if (val.contains('CLASS') || val.contains('STD')) {
            classCol = c;
            foundHeader = true;
          } else if (val.contains('CODE') || val.contains('ITEM_CODE')) {
            codeCol = c;
            foundHeader = true;
          } else if (val.contains('NAME') || val.contains('ITEM')) {
            nameCol = c;
            foundHeader = true;
          } else if (val.contains('QTY') ||
              val.contains('QUANTITY') ||
              val.contains('MULTIPLIER')) {
            qtyCol = c;
            foundHeader = true;
          }
        }
        if (foundHeader) startRow = 1;
      }

      for (int i = startRow; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;

        final rawClass =
            (row.length > classCol ? row[classCol]?.value?.toString() : '') ??
            '';
        final rawCode =
            (row.length > codeCol ? row[codeCol]?.value?.toString() : '') ?? '';
        final rawName =
            (row.length > nameCol ? row[nameCol]?.value?.toString() : '') ?? '';

        if (rawClass.toUpperCase().contains('CLASS_NAME') ||
            rawCode.toUpperCase().contains('NOTEBOOK_CODE')) {
          continue;
        }

        totalProcessed++;
        final cName = rawClass.trim();
        final nCode = rawCode.trim().toUpperCase();
        final nName = rawName.trim().toUpperCase();
        final qtyStr = row.length > qtyCol
            ? row[qtyCol]?.value?.toString() ?? '1'
            : '1';
        final qty = int.tryParse(qtyStr) ?? 1;

        final List<int> resolvedClassIds = [];
        final parts = cName.contains(',')
            ? cName.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
            : [cName];

        for (var part in parts) {
          int? cId = classMap[part.toLowerCase()];
          if (cId == null) {
            final stripped = part
                .toLowerCase()
                .replaceAll('class', '')
                .replaceAll('std', '')
                .trim();
            cId = classMap[stripped];
          }
          if (cId != null && !resolvedClassIds.contains(cId)) {
            resolvedClassIds.add(cId);
          }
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

        if (resolvedClassIds.isEmpty || itemId == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Class "$cName" or Notebook "$nCode" not matched in catalog.',
          );
          continue;
        }

        try {
          for (var classId in resolvedClassIds) {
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

    return await saveExcelWithPicker(
      excel,
      'Notebook_Configurations_Export.xlsx',
    );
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
    final Map<String, int> regionNameToId = {};
    for (var r in regionsRes) {
      final rCode = (r['code'] as String).toUpperCase().trim();
      final rName = (r['name'] as String).toUpperCase().trim();
      final rId = r['id'] as int;
      regionCodeToId[rCode] = rId;
      regionNameToId[rName] = rId;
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

        final regionId =
            regionCodeToId[regCode] ??
            regionNameToId[regCode] ??
            defaultRegionId;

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
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
          TextCellValue(''),
        ]);
      }
    }
    return await saveExcelWithPicker(
      excel,
      'Global_Budget_Import_Template.xlsx',
    );
  }

  Future<ExcelImportResult> importBudgetsFromExcel(String filePath) async {
    await _dbHelper.ensureBudgetSchemaPublic();
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0,
        insertedCount = 0,
        updatedCount = 0,
        failedCount = 0;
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
          errors.add(
            'Row ${i + 1}: Academic Year "$ayName" not found in system.',
          );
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
      if (name == 'class 1' || name == 'class i') {
        classMap['class 1'] = id;
        classMap['class i'] = id;
      }
      if (name == 'class 2' || name == 'class ii') {
        classMap['class 2'] = id;
        classMap['class ii'] = id;
      }
      if (name == 'class 3' || name == 'class iii') {
        classMap['class 3'] = id;
        classMap['class iii'] = id;
      }
      if (name == 'class 4' || name == 'class iv') {
        classMap['class 4'] = id;
        classMap['class iv'] = id;
      }
      if (name == 'class 5' || name == 'class v') {
        classMap['class 5'] = id;
        classMap['class v'] = id;
      }
      if (name == 'class 6' || name == 'class vi') {
        classMap['class 6'] = id;
        classMap['class vi'] = id;
      }
      if (name == 'class 7' || name == 'class vii') {
        classMap['class 7'] = id;
        classMap['class vii'] = id;
      }
      if (name == 'class 8' || name == 'class viii') {
        classMap['class 8'] = id;
        classMap['class viii'] = id;
      }
      if (name == 'class 9' || name == 'class ix') {
        classMap['class 9'] = id;
        classMap['class ix'] = id;
      }
      if (name == 'class 10' || name == 'class x') {
        classMap['class 10'] = id;
        classMap['class x'] = id;
      }
      if (name == 'class 11' || name == 'class xi') {
        classMap['class 11'] = id;
        classMap['class xi'] = id;
      }
      if (name == 'class 12' || name == 'class xii') {
        classMap['class 12'] = id;
        classMap['class xii'] = id;
      }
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
        final isFiveCol =
            row.length >= 5 ||
            (sheet.rows.isNotEmpty && sheet.rows.first.length >= 5);
        final cName = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final gender = row.length > 1
            ? row[1]?.value?.toString().trim() ?? 'Boys'
            : 'Boys';
        final iCode = row.length > 2
            ? row[2]?.value?.toString().trim().toUpperCase() ?? ''
            : '';
        final meterIdx = isFiveCol ? 4 : 3;
        final meter = row.length > meterIdx
            ? double.tryParse(
                    row[meterIdx]?.value
                            ?.toString()
                            .replaceAll(',', '')
                            .trim() ??
                        '1.0',
                  ) ??
                  1.0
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
      if (name == 'class 1' || name == 'class i') {
        classMap['class 1'] = id;
        classMap['class i'] = id;
      }
      if (name == 'class 2' || name == 'class ii') {
        classMap['class 2'] = id;
        classMap['class ii'] = id;
      }
      if (name == 'class 3' || name == 'class iii') {
        classMap['class 3'] = id;
        classMap['class iii'] = id;
      }
      if (name == 'class 4' || name == 'class iv') {
        classMap['class 4'] = id;
        classMap['class iv'] = id;
      }
      if (name == 'class 5' || name == 'class v') {
        classMap['class 5'] = id;
        classMap['class v'] = id;
      }
      if (name == 'class 6' || name == 'class vi') {
        classMap['class 6'] = id;
        classMap['class vi'] = id;
      }
      if (name == 'class 7' || name == 'class vii') {
        classMap['class 7'] = id;
        classMap['class vii'] = id;
      }
      if (name == 'class 8' || name == 'class viii') {
        classMap['class 8'] = id;
        classMap['class viii'] = id;
      }
      if (name == 'class 9' || name == 'class ix') {
        classMap['class 9'] = id;
        classMap['class ix'] = id;
      }
      if (name == 'class 10' || name == 'class x') {
        classMap['class 10'] = id;
        classMap['class x'] = id;
      }
      if (name == 'class 11' || name == 'class xi') {
        classMap['class 11'] = id;
        classMap['class xi'] = id;
      }
      if (name == 'class 12' || name == 'class xii') {
        classMap['class 12'] = id;
        classMap['class xii'] = id;
      }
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
        final isFiveCol =
            row.length >= 5 ||
            (sheet.rows.isNotEmpty && sheet.rows.first.length >= 5);
        final cName = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final gender = row.length > 1
            ? row[1]?.value?.toString().trim() ?? 'Boys'
            : 'Boys';
        final iCode = row.length > 2
            ? row[2]?.value?.toString().trim().toUpperCase() ?? ''
            : '';
        final costIdx = isFiveCol ? 4 : 3;
        final cost = row.length > costIdx
            ? double.tryParse(
                    row[costIdx]?.value
                            ?.toString()
                            .replaceAll('₹', '')
                            .replaceAll(',', '')
                            .trim() ??
                        '75.0',
                  ) ??
                  75.0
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
    final ayRes = await db.query(
      'academic_years',
      where: 'is_active = 1',
      limit: 1,
    );
    final anyAy = ayRes.isNotEmpty
        ? ayRes
        : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    final activeAyName = anyAy.isNotEmpty
        ? (anyAy.first['name'] as String? ?? '').trim()
        : '';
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

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

        int totalCensus = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(uClasses, cName)) {
            totalCensus +=
                ((cr['boys_count'] as num? ?? 0) +
                        (cr['girls_count'] as num? ?? 0))
                    .toInt();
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

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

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
          final genderApp = (item['gender_applicability'] as String? ?? 'All')
              .toLowerCase();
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

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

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
            final isSc =
                cat != null &&
                ((cat['code'] as String? ?? '').toUpperCase() == 'SC' ||
                    (cat['name'] as String? ?? '').toUpperCase().contains(
                      'SCHEDULED',
                    ));
            final sum =
                ((cRow['boys_count'] as num? ?? 0) +
                        (cRow['girls_count'] as num? ?? 0))
                    .toInt();
            if (isSc)
              totalSc += sum;
            else
              totalOebc += sum;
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

    final modeSuffix = allocationMode == 0
        ? '_AllItems'
        : (allocationMode == 1 ? '_ItemSpecific' : '_CasteWise');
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
          schoolMap.putIfAbsent(
            sName.replaceAll(RegExp(r'[^a-z0-9]'), ''),
            () => sId,
          );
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

      final headerRow = sheet.rows[0]
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();
      final normHeaders = headerRow.map((c) => c.replaceAll(' ', '_')).toList();
      final isConsolidated =
          normHeaders.contains('TOTAL_CENSUS_DEMAND') ||
          (!normHeaders.contains('GARMENT_CODE') &&
              !normHeaders.contains('ITEM_CODE') &&
              !normHeaders.contains('ITEM_CODE_OR_NAME'));
      final isCasteWise =
          normHeaders.contains('SC_DISPATCHED_SETS') ||
          normHeaders.contains('SC_TARGET_SETS') ||
          normHeaders.contains('SC_DISPATCHED_QTY') ||
          normHeaders.contains('SC_BENEFICIARIES');

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;

        final ayName = row.isNotEmpty ? getCellValueString(row[0]) : '';
        final schoolInput = row.length > 1
            ? getCellValueString(row[1]).toLowerCase()
            : '';
        final ayId =
            ayMap[ayName] ?? (ayMap.isNotEmpty ? ayMap.values.first : 1);

        int? schoolId = schoolMap[schoolInput];
        if (schoolId == null && row.length > 2) {
          final sNameAlt = getCellValueString(row[2]).toLowerCase();
          schoolId =
              schoolMap[sNameAlt] ??
              schoolMap[sNameAlt.replaceAll(RegExp(r'[^a-z0-9]'), '')];
        }
        if (schoolId == null && schoolInput.isNotEmpty) {
          final cleanKey = schoolInput.replaceAll(RegExp(r'[^a-z0-9]'), '');
          schoolId = schoolMap[cleanKey];
          if (schoolId == null) {
            for (var entry in schoolMap.entries) {
              if (entry.key.contains(schoolInput) ||
                  schoolInput.contains(entry.key)) {
                schoolId = entry.value;
                break;
              }
            }
          }
        }

        if (schoolId == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: School "$schoolInput" not resolved in database.',
          );
          continue;
        }

        final schoolDisplayName = schoolNameMap[schoolId] ?? schoolInput;

        try {
          if (isConsolidated) {
            // Mode 0: Consolidated
            final distSets = row.length > 4
                ? int.tryParse(
                        getCellValueString(row[4]).replaceAll(',', ''),
                      ) ??
                      0
                : (row.length > 3
                      ? int.tryParse(
                              getCellValueString(row[3]).replaceAll(',', ''),
                            ) ??
                            0
                      : 0);

            for (var itemId in allItemIds) {
              final iStock = itemStockMap[itemId] ?? 0;
              final iName = itemNameMap[itemId] ?? 'Garment #$itemId';

              if (iStock == 0 && distSets > 0) {
                errors.add(
                  '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$iName" - Requested $distSets sets, but Central Warehouse Stock is 0!',
                );
              } else if (distSets > iStock) {
                errors.add(
                  '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$iName" - Requested $distSets sets, but Warehouse Stock only has $iStock sets (Deficit: ${distSets - iStock})!',
                );
              }

              final exist = await db.query(
                'uniform_distributions',
                where:
                    'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
                whereArgs: [ayId, schoolId, itemId],
              );
              if (exist.isNotEmpty) {
                await db.update(
                  'uniform_distributions',
                  {
                    'target_qty': distSets,
                    'old_stock': 0,
                    'distributed_qty': distSets,
                  },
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
            final iCode = row.length > 3
                ? getCellValueString(row[3]).toUpperCase()
                : (row.length > 2
                      ? getCellValueString(row[2]).toUpperCase()
                      : '');
            final itemId = itemMap[iCode];
            if (itemId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Garment Code "$iCode" not found.');
              continue;
            }

            final iStock = itemStockMap[itemId] ?? 0;
            final iName = itemNameMap[itemId] ?? iCode;

            int scDistIdx = findColumnIndex(headerRow, [
              'SC_DISPATCHED_SETS',
              'SC DISPATCHED SETS',
              'SC_DISPATCHED_QTY',
              'SC DISPATCHED QTY',
              'SC_BENEFICIARIES',
              'SC BENEFICIARIES',
            ], fallback: row.length > 7 ? 7 : 6);
            int oebcDistIdx = findColumnIndex(headerRow, [
              'OEBC_DISPATCHED_SETS',
              'OEBC DISPATCHED SETS',
              'OEBC_DISPATCHED_QTY',
              'OEBC DISPATCHED QTY',
              'OEBC_BENEFICIARIES',
              'OEBC BENEFICIARIES',
            ], fallback: row.length > 9 ? 9 : 8);
            int distIdx = findColumnIndex(headerRow, [
              'TOTAL_DISTRIBUTED_SETS',
              'TOTAL DISTRIBUTED SETS',
              'DISTRIBUTED_SETS',
              'DISTRIBUTED SETS',
              'TOTAL_DISTRIBUTED_QTY',
              'TOTAL DISTRIBUTED QTY',
              'DISTRIBUTED_QTY',
              'DISTRIBUTED QTY',
            ], fallback: -1);

            final scDist = row.length > scDistIdx
                ? int.tryParse(
                        getCellValueString(row[scDistIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final oebcDist = row.length > oebcDistIdx
                ? int.tryParse(
                        getCellValueString(
                          row[oebcDistIdx],
                        ).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final totalDist = scDist + oebcDist;

            if (iStock == 0 && totalDist > 0) {
              errors.add(
                '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $totalDist sets, but Central Warehouse Stock is 0!',
              );
            } else if (totalDist > iStock) {
              errors.add(
                '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $totalDist sets, but Warehouse Stock only has $iStock sets (Deficit: ${totalDist - iStock})!',
              );
            }

            final exist = await db.query(
              'uniform_distributions',
              where:
                  'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
              whereArgs: [ayId, schoolId, itemId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'uniform_distributions',
                {
                  'target_qty': totalDist,
                  'old_stock': 0,
                  'distributed_qty': totalDist,
                },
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
            final iCode = row.length > 3
                ? getCellValueString(row[3]).toUpperCase()
                : (row.length > 2
                      ? getCellValueString(row[2]).toUpperCase()
                      : '');
            final itemId = itemMap[iCode];
            if (itemId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Garment Code "$iCode" not found.');
              continue;
            }

            final iStock = itemStockMap[itemId] ?? 0;
            final iName = itemNameMap[itemId] ?? iCode;

            int oStockIdx = findColumnIndex(headerRow, [
              'OLD_SCHOOL_STOCK',
              'OLD SCHOOL STOCK',
              'OLD_STOCK_SETS',
              'OLD STOCK SETS',
              'OLD_STOCK',
              'OLD STOCK',
            ], fallback: -1);
            final oStock = (oStockIdx != -1 && row.length > oStockIdx)
                ? int.tryParse(
                        getCellValueString(row[oStockIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;

            int distIdx = findColumnIndex(headerRow, [
              'TOTAL_DISTRIBUTED_SETS',
              'TOTAL DISTRIBUTED SETS',
              'DISTRIBUTED_SETS',
              'DISTRIBUTED SETS',
              'TOTAL_DISTRIBUTED_QTY',
              'TOTAL DISTRIBUTED QTY',
              'DISTRIBUTED_QTY',
              'DISTRIBUTED QTY',
            ], fallback: row.length > 7 ? 7 : (row.isNotEmpty ? (row.length - 1) : 0));

            final targetQty = row.length > 6
                ? int.tryParse(
                        getCellValueString(row[6]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final distQty = row.length > distIdx
                ? int.tryParse(
                        getCellValueString(row[distIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;

            if (iStock == 0 && distQty > 0) {
              errors.add(
                '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $distQty sets, but Central Warehouse Stock is 0!',
              );
            } else if (distQty > iStock) {
              errors.add(
                '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$iName" ($iCode) - Requested $distQty sets, but Warehouse Stock only has $iStock sets (Deficit: ${distQty - iStock})!',
              );
            }

            final exist = await db.query(
              'uniform_distributions',
              where:
                  'academic_year_id = ? AND school_id = ? AND uniform_item_id = ?',
              whereArgs: [ayId, schoolId, itemId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'uniform_distributions',
                {
                  'target_qty': targetQty > 0 ? targetQty : distQty,
                  'old_stock': oStock,
                  'distributed_qty': distQty,
                },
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
    final ayRes = await db.query(
      'academic_years',
      where: 'is_active = 1',
      limit: 1,
    );
    final anyAy = ayRes.isNotEmpty
        ? ayRes
        : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    final activeAyName = anyAy.isNotEmpty
        ? (anyAy.first['name'] as String? ?? '').trim()
        : '';
    final activeAyId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;

    List<Map<String, dynamic>> schools;
    if (typeFilter != null && typeFilter.isNotEmpty) {
      final isCur = typeFilter == 'Cursive';
      final col = isCur
          ? 'cursive_notebook_enabled'
          : 'exercise_notebook_enabled';
      schools = await db.rawQuery('''
        SELECT s.*, sbs.cursive_notebook_classes, sbs.exercise_notebook_classes, r.name as region_name 
        FROM schools s 
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND COALESCE(sbs.$col, 1) = 1 
        ORDER BY s.name ASC
      ''');
    } else {
      schools = await db.rawQuery('''
        SELECT s.*, sbs.cursive_notebook_classes, sbs.exercise_notebook_classes, r.name as region_name 
        FROM schools s 
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        LEFT JOIN school_benefit_settings sbs ON s.id = sbs.school_id 
        WHERE s.status = 'Active' AND (COALESCE(sbs.cursive_notebook_enabled, 1) = 1 OR COALESCE(sbs.exercise_notebook_enabled, 1) = 1) 
        ORDER BY s.name ASC
      ''');
    }
    String noteSql =
        'SELECT ni.*, cl.name as class_name FROM notebook_items ni LEFT JOIN class_levels cl ON ni.class_level_id = cl.id';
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
            : (typeFilter == 'Exercise'
                  ? s['exercise_notebook_classes'] as String?
                  : '${s['cursive_notebook_classes'] ?? ''}, ${s['exercise_notebook_classes'] ?? ''}');

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

        int totalCensus = 0;
        for (var cr in countRows) {
          final cName = cr['class_name'] as String? ?? '';
          if (isClassEnabled(nClasses, cName)) {
            totalCensus +=
                ((cr['boys_count'] as num? ?? 0) +
                        (cr['girls_count'] as num? ?? 0))
                    .toInt();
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

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

        for (var n in notes) {
          final nClassId = n['class_level_id'] as int?;
          final nCode = n['code'] as String? ?? '';
          final nName = n['name'] as String? ?? '';
          final nType = n['type'] as String? ?? 'Exercise';
          final nClass = n['class_name'] as String? ?? '';
          final nStock = (n['total_stock'] as num? ?? 0).toInt();
          final isElec = (n['is_elective'] as int? ?? 0) == 1;
          final rName = s['region_name'] as String? ?? 'Puducherry';
          final elecRegs = n['elective_regions'] as String?;
          final elecCountsJson = n['elective_region_counts'] as String?;
          final c11 = (n['class_11_count'] as num? ?? 0).toInt();
          final c11Acc = (n['class_11_acc_count'] as num? ?? 0).toInt();
          final c12 = (n['class_12_count'] as num? ?? 0).toInt();
          final c12Acc = (n['class_12_acc_count'] as num? ?? 0).toInt();

          final isCur = nType.toLowerCase().contains('cursive');
          final nClasses = isCur
              ? s['cursive_notebook_classes'] as String?
              : s['exercise_notebook_classes'] as String?;
          final classAllowed = isClassEnabled(nClasses, nClass);

          int itemDemand = 0;
          if (classAllowed) {
            if (isElec && !_isRegionEligibleForElective(elecRegs, rName)) {
              itemDemand = 0;
            } else {
              int matchingCount = 0;
              for (var cr in countRows) {
                if (nClassId != null && cr['class_level_id'] == nClassId) {
                  matchingCount +=
                      ((cr['boys_count'] as num? ?? 0) +
                              (cr['girls_count'] as num? ?? 0))
                          .toInt();
                }
              }
              if (isElec && (nClass.contains('11') || nClass.contains('12'))) {
                final rCounts = _parseElectiveRegionCounts(
                  elecCountsJson,
                  rName,
                  c11,
                  c11Acc,
                  c12,
                  c12Acc,
                );
                final bool is11 = nClass.contains('11');
                final int gen = is11 ? (rCounts['class_11'] ?? 0) : (rCounts['class_12'] ?? 0);
                final int acc = is11 ? (rCounts['class_11_acc'] ?? 0) : (rCounts['class_12_acc'] ?? 0);
                final int streamTot = gen + acc;
                final bool isDiary = nName.toLowerCase().contains('diary') ||
                    (n['ruling_type'] as String? ?? '').toLowerCase().contains('diary');
                final bool isAccOnly = !isDiary &&
                    (nClass.toLowerCase().contains('acc') ||
                        nName.toLowerCase().contains('account') ||
                        (n['ruling_type'] as String? ?? '').toLowerCase().contains('account'));
                final bool isGenOnly = !isDiary && !isAccOnly && (gen > 0 || acc > 0);

                if (matchingCount > 0 && streamTot > 0) {
                  if (isAccOnly) {
                    itemDemand = (matchingCount * (acc / streamTot)).round();
                  } else if (isGenOnly) {
                    itemDemand = (matchingCount * (gen / streamTot)).round();
                  } else {
                    itemDemand = matchingCount;
                  }
                } else {
                  itemDemand = isAccOnly ? acc : (isGenOnly ? gen : matchingCount);
                }
              } else {
                itemDemand = matchingCount;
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

        final countRows = await db.rawQuery(
          '''
          SELECT sc.*, cl.name as class_name 
          FROM student_counts sc 
          JOIN class_levels cl ON sc.class_level_id = cl.id 
          WHERE sc.school_id = ? AND sc.academic_year_id = ?
        ''',
          [schoolId, activeAyId],
        );

        for (var n in notes) {
          final nClassId = n['class_level_id'] as int?;
          final nCode = n['code'] as String? ?? '';
          final nName = n['name'] as String? ?? '';
          final nType = n['type'] as String? ?? 'Exercise';
          final nClass = n['class_name'] as String? ?? '';
          final nStock = (n['total_stock'] as num? ?? 0).toInt();
          final isElec = (n['is_elective'] as int? ?? 0) == 1;
          final rName = s['region_name'] as String? ?? 'Puducherry';
          final elecRegs = n['elective_regions'] as String?;
          final elecCountsJson = n['elective_region_counts'] as String?;
          final c11 = (n['class_11_count'] as num? ?? 0).toInt();
          final c11Acc = (n['class_11_acc_count'] as num? ?? 0).toInt();
          final c12 = (n['class_12_count'] as num? ?? 0).toInt();
          final c12Acc = (n['class_12_acc_count'] as num? ?? 0).toInt();

          final isCur = nType.toLowerCase().contains('cursive');
          final nClasses = isCur
              ? s['cursive_notebook_classes'] as String?
              : s['exercise_notebook_classes'] as String?;
          final classAllowed = isClassEnabled(nClasses, nClass);

          int itemSc = 0;
          int itemOebc = 0;

          if (classAllowed) {
            int classSc = 0;
            int classOebc = 0;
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
                  final cat = casteCats
                      .where((c) => c['id'] == catId)
                      .firstOrNull;
                  final isSc =
                      cat != null &&
                      ((cat['code'] as String? ?? '').toUpperCase() == 'SC' ||
                          (cat['name'] as String? ?? '').toUpperCase().contains(
                            'SCHEDULED',
                          ));
                  final sum =
                      ((cRow['boys_count'] as num? ?? 0) +
                              (cRow['girls_count'] as num? ?? 0))
                          .toInt();
                  if (isSc)
                    classSc += sum;
                  else
                    classOebc += sum;
                }
              }
            }

            if (isElec && !_isRegionEligibleForElective(elecRegs, rName)) {
              itemSc = 0;
              itemOebc = 0;
            } else if (isElec && (nClass.contains('11') || nClass.contains('12'))) {
              final rCounts = _parseElectiveRegionCounts(
                elecCountsJson,
                rName,
                c11,
                c11Acc,
                c12,
                c12Acc,
              );
              final bool is11 = nClass.contains('11');
              final int gen = is11 ? (rCounts['class_11'] ?? 0) : (rCounts['class_12'] ?? 0);
              final int acc = is11 ? (rCounts['class_11_acc'] ?? 0) : (rCounts['class_12_acc'] ?? 0);
              final int streamTot = gen + acc;
              final bool isDiary = nName.toLowerCase().contains('diary') ||
                  (n['ruling_type'] as String? ?? '').toLowerCase().contains('diary');
              final bool isAccOnly = !isDiary &&
                  (nClass.toLowerCase().contains('acc') ||
                      nName.toLowerCase().contains('account') ||
                      (n['ruling_type'] as String? ?? '').toLowerCase().contains('account'));
              final bool isGenOnly = !isDiary && !isAccOnly && (gen > 0 || acc > 0);

              if ((classSc + classOebc) > 0 && streamTot > 0) {
                final double ratio = isAccOnly ? (acc / streamTot) : (isGenOnly ? (gen / streamTot) : 1.0);
                itemSc = (classSc * ratio).round();
                itemOebc = (classOebc * ratio).round();
              } else {
                final int alloc = isAccOnly ? acc : (isGenOnly ? gen : 0);
                itemSc = (alloc * 0.3).round();
                itemOebc = alloc - itemSc;
              }
            } else {
              itemSc = classSc;
              itemOebc = classOebc;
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

    final modeSuffix = allocationMode == 0
        ? '_AllItems'
        : (allocationMode == 1 ? '_ItemSpecific' : '_CasteWise');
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
          schoolMap.putIfAbsent(
            sName.replaceAll(RegExp(r'[^a-z0-9]'), ''),
            () => sId,
          );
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

      final headerRow = sheet.rows[0]
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();
      final normHeaders = headerRow.map((c) => c.replaceAll(' ', '_')).toList();
      final isConsolidated =
          normHeaders.contains('TOTAL_CENSUS_DEMAND') ||
          (!normHeaders.contains('NOTEBOOK_CODE') &&
              !normHeaders.contains('ITEM_CODE') &&
              !normHeaders.contains('NOTEBOOK_CODE_OR_NAME'));
      final isCasteWise =
          normHeaders.contains('SC_DISPATCHED_QTY') ||
          normHeaders.contains('SC_TARGET_QTY') ||
          normHeaders.contains('SC_BENEFICIARIES');

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;

        final ayName = row.isNotEmpty ? getCellValueString(row[0]) : '';
        final schoolInput = row.length > 1
            ? getCellValueString(row[1]).toLowerCase()
            : '';
        final ayId =
            ayMap[ayName] ?? (ayMap.isNotEmpty ? ayMap.values.first : 1);

        int? schoolId = schoolMap[schoolInput];
        if (schoolId == null && row.length > 2) {
          final sNameAlt = getCellValueString(row[2]).toLowerCase();
          schoolId =
              schoolMap[sNameAlt] ??
              schoolMap[sNameAlt.replaceAll(RegExp(r'[^a-z0-9]'), '')];
        }
        if (schoolId == null && schoolInput.isNotEmpty) {
          final cleanKey = schoolInput.replaceAll(RegExp(r'[^a-z0-9]'), '');
          schoolId = schoolMap[cleanKey];
          if (schoolId == null) {
            for (var entry in schoolMap.entries) {
              if (entry.key.contains(schoolInput) ||
                  schoolInput.contains(entry.key)) {
                schoolId = entry.value;
                break;
              }
            }
          }
        }

        if (schoolId == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: School "$schoolInput" not resolved in database.',
          );
          continue;
        }

        final schoolDisplayName = schoolNameMap[schoolId] ?? schoolInput;

        try {
          if (isConsolidated) {
            // Mode 0: Consolidated
            final distQty = row.length > 4
                ? int.tryParse(
                        getCellValueString(row[4]).replaceAll(',', ''),
                      ) ??
                      0
                : (row.length > 3
                      ? int.tryParse(
                              getCellValueString(row[3]).replaceAll(',', ''),
                            ) ??
                            0
                      : 0);
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            for (var nId in allNoteIds) {
              final nStock = noteStockMap[nId] ?? 0;
              final nName = noteNameMap[nId] ?? 'Notebook #$nId';

              if (nStock == 0 && distQty > 0) {
                errors.add(
                  '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$nName" - Requested $distQty copies, but Central Warehouse Stock is 0!',
                );
              } else if (distQty > nStock) {
                errors.add(
                  '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$nName" - Requested $distQty copies, but Warehouse Stock only has $nStock copies (Deficit: ${distQty - nStock})!',
                );
              }

              final exist = await db.query(
                'notebook_distributions',
                where:
                    'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
                whereArgs: [ayId, schoolId, nId],
              );
              if (exist.isNotEmpty) {
                await db.update(
                  'notebook_distributions',
                  {
                    'sc_beneficiaries': sc,
                    'oebc_beneficiaries': oebc,
                    'old_stock': 0,
                    'distributed_quantity': distQty,
                  },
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
            final nCode = row.length > 3
                ? getCellValueString(row[3]).toUpperCase()
                : (row.length > 2
                      ? getCellValueString(row[2]).toUpperCase()
                      : '');
            final noteId = noteMap[nCode];
            if (noteId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Notebook Code "$nCode" not found.');
              continue;
            }

            final nStock = noteStockMap[noteId] ?? 0;
            final nName = noteNameMap[noteId] ?? nCode;

            int scDistIdx = findColumnIndex(headerRow, [
              'SC_DISPATCHED_QTY',
              'SC DISPATCHED QTY',
              'SC_BENEFICIARIES',
              'SC BENEFICIARIES',
              'SC_QTY',
              'SC QTY',
            ], fallback: row.length > 8 ? 8 : 7);

            int oebcDistIdx = findColumnIndex(headerRow, [
              'OEBC_DISPATCHED_QTY',
              'OEBC DISPATCHED QTY',
              'OEBC_BENEFICIARIES',
              'OEBC BENEFICIARIES',
              'OEBC_QTY',
              'OEBC QTY',
            ], fallback: row.length > 10 ? 10 : 9);

            int distIdx = findColumnIndex(headerRow, [
              'TOTAL_DISTRIBUTED_QTY',
              'TOTAL DISTRIBUTED QTY',
              'DISTRIBUTED_NOTEBOOKS',
              'DISTRIBUTED NOTEBOOKS',
              'DISTRIBUTED_COPIES',
              'DISTRIBUTED COPIES',
              'DISTRIBUTED_QTY',
              'DISTRIBUTED QTY',
            ], fallback: -1);

            final scDist = row.length > scDistIdx
                ? int.tryParse(
                        getCellValueString(row[scDistIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final oebcDist = row.length > oebcDistIdx
                ? int.tryParse(
                        getCellValueString(
                          row[oebcDistIdx],
                        ).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final totalDist = distIdx != -1 && row.length > distIdx
                ? int.tryParse(
                        getCellValueString(row[distIdx]).replaceAll(',', ''),
                      ) ??
                      (scDist + oebcDist)
                : (scDist + oebcDist);

            if (nStock == 0 && totalDist > 0) {
              errors.add(
                '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $totalDist copies, but Central Warehouse Stock is 0!',
              );
            } else if (totalDist > nStock) {
              errors.add(
                '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $totalDist copies, but Warehouse Stock only has $nStock copies (Deficit: ${totalDist - nStock})!',
              );
            }

            final exist = await db.query(
              'notebook_distributions',
              where:
                  'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
              whereArgs: [ayId, schoolId, noteId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'notebook_distributions',
                {
                  'sc_beneficiaries': scDist,
                  'oebc_beneficiaries': oebcDist,
                  'old_stock': 0,
                  'distributed_quantity': totalDist,
                },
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
            final nCode = row.length > 3
                ? getCellValueString(row[3]).toUpperCase()
                : (row.length > 2
                      ? getCellValueString(row[2]).toUpperCase()
                      : '');
            final noteId = noteMap[nCode];
            if (noteId == null) {
              failedCount++;
              errors.add('Row ${i + 1}: Notebook Code "$nCode" not found.');
              continue;
            }

            final nStock = noteStockMap[noteId] ?? 0;
            final nName = noteNameMap[noteId] ?? nCode;

            int oStockIdx = findColumnIndex(headerRow, [
              'OLD_SCHOOL_STOCK',
              'OLD SCHOOL STOCK',
              'OLD_STOCK_NOTEBOOKS',
              'OLD STOCK NOTEBOOKS',
              'OLD_STOCK',
              'OLD STOCK',
            ], fallback: -1);
            final oStock = (oStockIdx != -1 && row.length > oStockIdx)
                ? int.tryParse(
                        getCellValueString(row[oStockIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;

            int distIdx = findColumnIndex(headerRow, [
              'TOTAL_DISTRIBUTED_QTY',
              'TOTAL DISTRIBUTED QTY',
              'DISTRIBUTED_NOTEBOOKS',
              'DISTRIBUTED NOTEBOOKS',
              'TOTAL_DISTRIBUTED_SETS',
              'TOTAL DISTRIBUTED SETS',
              'DISTRIBUTED_COPIES',
              'DISTRIBUTED COPIES',
              'DISTRIBUTED_QTY',
              'DISTRIBUTED QTY',
            ], fallback: row.length > 7 ? 7 : (row.isNotEmpty ? (row.length - 1) : 0));

            final distQty = row.length > distIdx
                ? int.tryParse(
                        getCellValueString(row[distIdx]).replaceAll(',', ''),
                      ) ??
                      0
                : 0;
            final sc = (distQty * 0.3).round();
            final oebc = distQty - sc;

            if (nStock == 0 && distQty > 0) {
              errors.add(
                '🔴 OUT OF STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $distQty copies, but Central Warehouse Stock is 0!',
              );
            } else if (distQty > nStock) {
              errors.add(
                '⚠️ INSUFFICIENT STOCK: School "$schoolDisplayName", Material "$nName" ($nCode) - Requested $distQty copies, but Warehouse Stock only has $nStock copies (Deficit: ${distQty - nStock})!',
              );
            }

            final exist = await db.query(
              'notebook_distributions',
              where:
                  'academic_year_id = ? AND school_id = ? AND notebook_item_id = ?',
              whereArgs: [ayId, schoolId, noteId],
            );
            if (exist.isNotEmpty) {
              await db.update(
                'notebook_distributions',
                {
                  'sc_beneficiaries': sc,
                  'oebc_beneficiaries': oebc,
                  'old_stock': oStock,
                  'distributed_quantity': distQty,
                },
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

  Future<String> exportNotebookDistributionsToExcel({
    String? typeFilter,
  }) async {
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

  Future<ExcelImportResult> importMasterDropdownsFromExcel(
    String filePath,
  ) async {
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
        final category = row.isNotEmpty
            ? row[0]?.value?.toString().trim() ?? ''
            : '';
        final value = row.length > 1
            ? row[1]?.value?.toString().trim() ?? ''
            : '';
        final orderStr = row.length > 2
            ? row[2]?.value?.toString().trim() ?? '0'
            : '0';
        final activeStr = row.length > 3
            ? row[3]?.value?.toString().trim() ?? '1'
            : '1';

        final displayOrder = int.tryParse(orderStr) ?? 0;
        final isActive =
            activeStr == '1' ||
                activeStr.toLowerCase() == 'true' ||
                activeStr.toLowerCase() == 'active'
            ? 1
            : 0;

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
              {'display_order': displayOrder, 'is_active': isActive},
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

    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 12,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final noteBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      italic: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final headerBaseStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final headerSummaryStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final dataLabelStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataNumStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final grandTotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandTotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );

    // 1. Column Widths
    sheet.setColumnWidth(0, 30.0); // Material Description
    sheet.setColumnWidth(1, 16.0); // Rate per Metre
    sheet.setColumnWidth(2, 15.0); // Puducherry Req
    sheet.setColumnWidth(3, 16.0); // Puducherry Cost
    sheet.setColumnWidth(4, 15.0); // Karaikal Req
    sheet.setColumnWidth(5, 16.0); // Karaikal Cost
    sheet.setColumnWidth(6, 15.0); // Mahe Req
    sheet.setColumnWidth(7, 16.0); // Mahe Cost
    sheet.setColumnWidth(8, 15.0); // Yanam Req
    sheet.setColumnWidth(9, 16.0); // Yanam Cost
    sheet.setColumnWidth(10, 18.0); // Total Requirement
    sheet.setColumnWidth(11, 18.0); // Total Cost

    // 2. Titles Block
    sheet.appendRow([
      TextCellValue(
        'GOVERNMENT OF PUDUCHERRY - DIRECTORATE OF SCHOOL EDUCATION',
      ),
      TextCellValue(
        'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
      ),
      for (int i = 1; i < 12; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 26.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: 0),
    );
    for (int c = 0; c < 12; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
              .cellStyle =
          titleBg;
    }

    sheet.appendRow([
      TextCellValue(
        'REQUIREMENT OF CLOTH MATERIALS IN RESPECT OF PUDUCHERRY / KARAIKAL / MAHE / YANAM REGIONS',
      ),
      for (int i = 1; i < 12; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 22.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: 1),
    );
    for (int c = 0; c < 12; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
              .cellStyle =
          subTitleBg;
    }

    sheet.appendRow([
      TextCellValue('Academic Session: $academicYearName'),
      TextCellValue(
        'Academic Session: $academicYearName • Scheme of Free Supply of Uniforms (Statutory Regional Summary)',
      ),
      for (int i = 1; i < 12; i++) TextCellValue(''),
    ]);
    sheet.appendRow([]);
    sheet.setRowHeight(2, 18.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: 2),
    );
    for (int c = 0; c < 12; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
              .cellStyle =
          noteBg;
    }

    sheet.appendRow([TextCellValue('')]); // Spacer
    sheet.setRowHeight(3, 8.0);

    // 3. Header Row (Row 4)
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
    sheet.setRowHeight(4, 26.0);
    for (int c = 0; c < 12; c++) {
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
          .cellStyle = (c >= 10)
          ? headerSummaryStyle
          : headerBaseStyle;
    }

    final db = await _dbHelper.database;
    final uniformItems = await db.query('uniform_items');
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    double grandTotalMeters = 0;
    double grandTotalCost = 0;
    int curRowIdx = 5;

    for (var u in uniformItems) {
      final name = u['name'] as String;
      final ratePerMeter = (u['rate_per_meter'] as num?)?.toDouble() ?? 0.0;
      final itemId = u['id'] as int;

      final List<CellValue> rowCells = [
        TextCellValue(name),
        DoubleCellValue(double.parse(ratePerMeter.toStringAsFixed(2))),
      ];

      double itemTotalMeters = 0;
      double itemTotalCost = 0;

      for (var regName in regions) {
        // Query total meters for this region dynamically
        final metersRes = await db.rawQuery(
          '''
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
        ''',
          [itemId, academicYearId, regName],
        );

        double regMeters =
            (metersRes.first['total_meters'] as num?)?.toDouble() ?? 0.0;
        double regCost = regMeters * ratePerMeter;

        itemTotalMeters += regMeters;
        itemTotalCost += regCost;

        rowCells.add(
          DoubleCellValue(double.parse(regMeters.toStringAsFixed(1))),
        );
        rowCells.add(DoubleCellValue(double.parse(regCost.toStringAsFixed(2))));
      }

      rowCells.add(
        DoubleCellValue(double.parse(itemTotalMeters.toStringAsFixed(1))),
      );
      rowCells.add(
        DoubleCellValue(double.parse(itemTotalCost.toStringAsFixed(2))),
      );

      grandTotalMeters += itemTotalMeters;
      grandTotalCost += itemTotalCost;

      sheet.appendRow(rowCells);
      sheet.setRowHeight(curRowIdx, 20.0);
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
              )
              .cellStyle =
          dataLabelStyle;
      for (int c = 1; c < 12; c++) {
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataNumStyle;
      }
      curRowIdx++;
    }

    sheet.appendRow([]);
    // 4. Grand Total Row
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
      DoubleCellValue(double.parse(grandTotalMeters.toStringAsFixed(1))),
      DoubleCellValue(double.parse(grandTotalCost.toStringAsFixed(2))),
    ]);
    sheet.setRowHeight(curRowIdx, 24.0);
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandTotalLabelStyle;
    for (int c = 1; c < 12; c++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle =
          grandTotalNumStyle;
    }
    curRowIdx++;

    sheet.appendRow([TextCellValue('')]); // Spacer
    sheet.setRowHeight(curRowIdx, 10.0);
    curRowIdx++;

    // 5. Official Endorsements
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Inspected by: Inspecting Officer'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Verified by: Superintendent (Uniforms)'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Director of School Education, Puducherry'),
      TextCellValue(''),
      TextCellValue(''),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);

    return await saveExcelWithPicker(
      excel,
      'Statutory_Cloth_Material_Requirement_${academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Official Cloth Material Requirement Excel Workbook Generator (Exact Standard Layout)
  /// Official Cloth Material Requirement Excel Generator (17-Column Table per Region matching the UI Preview)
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
      'LKG',
      'UKG',
      'Total LKG & UKG',
      'IX',
      'X',
      'XI',
      'XII',
      'Total IX to XII',
      'Grand Total',
    ];

    // Theme Cell Styles matching Executive UI Preview
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 12,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final noteBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      italic: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final headerBaseStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final headerSummaryStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final sectionBannerStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final dataLabelStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataNumStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataSummaryNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F8FAFC'),
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      bold: true,
      fontSize: 10,
    );
    final subtotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandTotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandTotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );

    final cleanRegion = regionFilter?.trim() ?? '';
    final isCombined =
        cleanRegion.toLowerCase().contains('combined') ||
        cleanRegion.toLowerCase().contains('consolidation');

    final isSeparateAll =
        cleanRegion.toLowerCase().contains('separate') ||
        cleanRegion.toLowerCase() == 'all 4 regions (separate sheets)' ||
        cleanRegion.toLowerCase() == 'all 4 regions (separate)';

    final isAll =
        !isCombined &&
        (cleanRegion.isEmpty ||
            cleanRegion.toUpperCase() == 'ALL' ||
            isSeparateAll ||
            cleanRegion.toLowerCase().contains('all'));

    List<MapEntry<String, RegionalClothRequirementStatement>> targetEntries;

    if (isCombined) {
      targetEntries = [
        MapEntry('All 4 Regions (Combined)', reportResult.combinedStatement),
      ];
    } else if (isAll) {
      targetEntries = reportResult.regionalStatements.entries.toList();
    } else {
      targetEntries = reportResult.regionalStatements.entries
          .where(
            (e) =>
                e.key.toLowerCase() == cleanRegion.toLowerCase() ||
                cleanRegion.toLowerCase().contains(e.key.toLowerCase()) ||
                e.key.toLowerCase().contains(cleanRegion.toLowerCase()),
          )
          .toList();
    }

    if (targetEntries.isEmpty) {
      targetEntries = isCombined
          ? [
              MapEntry(
                'All 4 Regions (Combined)',
                reportResult.combinedStatement,
              ),
            ]
          : reportResult.regionalStatements.entries.toList();
    }

    for (var entry in targetEntries) {
      final regName = entry.key;
      final stmt = entry.value;
      final sheet = excel[regName];

      // 1. Column Widths
      sheet.setColumnWidth(0, 32.0); // Standard / Category Label
      for (int i = 1; i <= 8; i++) {
        sheet.setColumnWidth(i, 10.5); // I to VIII
      }
      sheet.setColumnWidth(9, 14.0); // Total I to VIII
      sheet.setColumnWidth(10, 10.5); // LKG
      sheet.setColumnWidth(11, 10.5); // UKG
      sheet.setColumnWidth(12, 14.0); // Total LKG & UKG
      for (int i = 13; i <= 16; i++) {
        sheet.setColumnWidth(i, 10.5); // IX to XII
      }
      sheet.setColumnWidth(17, 14.0); // Total IX to XII
      sheet.setColumnWidth(18, 16.0); // Grand Total

      // 2. Titles Block
      sheet.appendRow([
        TextCellValue(stmt.heading.toUpperCase()),
        for (int i = 1; i < 19; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(0, 26.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
        CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: 0),
      );
      for (int c = 0; c < 19; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
                .cellStyle =
            titleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
        ),
        for (int i = 1; i < 19; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(1, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
        CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: 1),
      );
      for (int c = 0; c < 19; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
                .cellStyle =
            subTitleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'SCHEME OF FREE SUPPLY OF UNIFORM CLOTH MATERIALS TO STUDENTS [ACADEMIC YEAR: ${reportResult.academicYearName}]',
        ),
        for (int i = 1; i < 19; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(2, 18.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
        CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: 2),
      );
      for (int c = 0; c < 19; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
                .cellStyle =
            noteBg;
      }

      sheet.appendRow([TextCellValue('')]); // Spacer
      sheet.setRowHeight(3, 8.0);

      // 3. Header Row (Row 4)
      sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());
      sheet.setRowHeight(4, 26.0);
      for (int c = 0; c < 19; c++) {
        final isSummary = c == 9 || c == 12 || c == 17 || c == 18;
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
            .cellStyle = isSummary
            ? headerSummaryStyle
            : headerBaseStyle;
      }

      int curRowIdx = 5;

      // 4. Section Helper
      void appendSection(
        String sectionTitle,
        List<ClothMaterialRequirementRow> rows,
      ) {
        if (rows.isEmpty) return;

        // Section Banner Row
        sheet.appendRow([
          TextCellValue('  $sectionTitle'),
          for (int i = 1; i < 19; i++) TextCellValue(''),
        ]);
        sheet.setRowHeight(curRowIdx, 22.0);
        sheet.merge(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
          CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: curRowIdx),
        );
        for (int c = 0; c < 19; c++) {
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              sectionBannerStyle;
        }
        curRowIdx++;

        for (var r in rows) {
          final isCurrency = r.label.contains('Cost');
          final isMeter =
              !isCurrency &&
              (r.label.contains('material') ||
                  r.label.contains('Skirt') ||
                  r.label.contains('Chudi') ||
                  r.label.contains('Overcoat') ||
                  r.label.contains('Mtrs') ||
                  r.label.contains('Stock') ||
                  r.label.contains('Procurement'));

          final List<CellValue> rowCells = [TextCellValue(r.label)];

          final vals = [
            r.std1,
            r.std2,
            r.std3,
            r.std4,
            r.std5,
            r.std6,
            r.std7,
            r.std8,
            r.total1To8,
            r.lkg,
            r.ukg,
            r.totalLkgUkg,
            r.std9,
            r.std10,
            r.std11,
            r.std12,
            r.total9To12,
            r.grandTotal,
          ];

          for (int vi = 0; vi < vals.length; vi++) {
            final v = vals[vi];
            final isGrandTotalCol = vi == vals.length - 1;
            if (isCurrency) {
              final d = v.toDouble();
              rowCells.add(DoubleCellValue(double.parse(d.toStringAsFixed(2))));
            } else if (isMeter) {
              if (r.roundUpGrandTotal && isGrandTotalCol) {
                rowCells.add(IntCellValue(v.toInt()));
              } else {
                final d = v.toDouble();
                rowCells.add(
                  DoubleCellValue(double.parse(d.toStringAsFixed(1))),
                );
              }
            } else {
              rowCells.add(IntCellValue(v.toInt()));
            }
          }

          sheet.appendRow(rowCells);
          final isTotalOrBeneficiary =
              r.isSubtotal ||
              r.isGrandTotal ||
              r.label.contains('Total Beneficiaries') ||
              r.label.contains('Buffer Allowance');
          sheet.setRowHeight(curRowIdx, isTotalOrBeneficiary ? 22.0 : 20.0);

          if (r.isGrandTotal) {
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: 0,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                grandTotalLabelStyle;
            for (int c = 1; c < 19; c++) {
              sheet
                      .cell(
                        CellIndex.indexByColumnRow(
                          columnIndex: c,
                          rowIndex: curRowIdx,
                        ),
                      )
                      .cellStyle =
                  grandTotalNumStyle;
            }
          } else if (isTotalOrBeneficiary) {
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: 0,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                subtotalLabelStyle;
            for (int c = 1; c < 19; c++) {
              sheet
                      .cell(
                        CellIndex.indexByColumnRow(
                          columnIndex: c,
                          rowIndex: curRowIdx,
                        ),
                      )
                      .cellStyle =
                  subtotalNumStyle;
            }
          } else {
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: 0,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                dataLabelStyle;
            for (int c = 1; c < 19; c++) {
              final isSummaryCol = c == 9 || c == 12 || c == 17 || c == 18;
              sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle = isSummaryCol
                  ? dataSummaryNumStyle
                  : dataNumStyle;
            }
          }

          curRowIdx++;
        }

        // Section bottom spacer
        sheet.appendRow([TextCellValue('')]);
        sheet.setRowHeight(curRowIdx, 8.0);
        curRowIdx++;
      }

      appendSection('BOYS (OEBC)', stmt.boysOebcRows);
      appendSection('GIRLS (OEBC)', stmt.girlsOebcRows);
      appendSection('BOYS (SC)', stmt.boysScRows);
      appendSection('Girls (SC)', stmt.girlsScRows);
      appendSection('Standard wise Student Strength', stmt.studentStrengthRows);
      if (stmt.stockReconciliationRows.isNotEmpty) {
        appendSection(
          'Stock on Hand Reconciliation & Net Requirement',
          stmt.stockReconciliationRows,
        );
      }

      // 5. Official Endorsements
      sheet.appendRow([
        TextCellValue('Prepared by: Data Processing Officer'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Inspected by: Inspecting Officer'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Verified by: Superintendent (Uniform Schemes)'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Director of School Education, Puducherry'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      sheet.setRowHeight(curRowIdx, 22.0);
    }

    if (excel.tables.keys.length > 1) {
      excel.delete('Sheet1');
    }

    final regSuffix = isCombined
        ? '_All_4_Regions_Combined'
        : (cleanRegion.isNotEmpty && !isAll)
        ? '_${cleanRegion.replaceAll(" ", "_")}'
        : '';

    return await saveExcelWithPicker(
      excel,
      'Requirement_of_Cloth_Materials${regSuffix}_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  int _resolveClassOrder(String name, int defaultOrder) {
    final lower = name.toLowerCase().trim();
    if (lower == 'lkg' || lower == 'pre-kg' || lower == 'prekg') return 0;
    if (lower == 'ukg' || lower == 'kg') return 1;
    final digits = RegExp(r'\d+').firstMatch(lower)?.group(0);
    if (digits != null) {
      final n = int.tryParse(digits);
      if (n != null) return n + 1; // 1 -> 2, 2 -> 3, ..., 12 -> 13
    }
    final romanMap = {
      'i': 2,
      'ii': 3,
      'iii': 4,
      'iv': 5,
      'v': 6,
      'vi': 7,
      'vii': 8,
      'viii': 9,
      'ix': 10,
      'x': 11,
      'xi': 12,
      'xii': 13,
    };
    final stripped = lower
        .replaceAll('class', '')
        .replaceAll('standard', '')
        .replaceAll('std', '')
        .replaceAll('(acc)', '')
        .replaceAll('acc', '')
        .trim();
    if (romanMap.containsKey(stripped)) {
      return romanMap[stripped]!;
    }
    return defaultOrder;
  }

  /// School-wise, Standard-wise, Caste-wise Comprehensive Master Uniform & Cloth Indent Excel Generator
  /// 100% dynamically driven from database models:
  /// - Tier 0: Statutory rates per set
  /// - Tier 1: Category Super-Headers (OEBC Students, SC Students, Cloth Requirement in Meters, Grand Total)
  /// - Tier 2: Standards (LKG, UKG, I to XII, Total OEBC, Total SC, Grand Total)
  /// - Tier 3: Garment Items (Boys, Girls, Shirt, Pant, Skirt, Chudi, Overcoat)
  Future<String> generateSchoolWiseClothRequirementExcel(
    SchoolWiseClothRequirementReportResult reportResult, {
    String? regionFilter,
    String? zoneFilter,
    bool includeCounts = true,
    bool includeMeters = true,
    bool hideDisabledSchools = true,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['School_Wise_Material_Req'];

    final dynCols = reportResult.buildDynamicColumns(
      includeCounts: includeCounts,
      includeMeters: includeMeters,
    );
    final int totalCols = 4 + dynCols.length;

    // 1. Column Widths
    sheet.setColumnWidth(0, 6.0); // S.No
    sheet.setColumnWidth(1, 24.0); // INSPE (Zone & Head)
    sheet.setColumnWidth(2, 17.0); // School Type
    sheet.setColumnWidth(3, 36.0); // Name of the School

    for (int i = 0; i < dynCols.length; i++) {
      sheet.setColumnWidth(
        4 + i,
        (dynCols[i].columnWidth / 6.0).clamp(7.0, 16.0),
      );
    }

    // 2. Cell Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 13,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final noteBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      italic: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final baseHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final rateRowStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#334155'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    // Dynamic Category Header Styles
    final oebcSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1D4ED8'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#2563EB'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final scSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#B45309'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#D97706'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#78350F'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final gtSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#047857'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#059669'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#065F46'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final bannerStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final dataCenterStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      fontSize: 9,
    );
    final dataRightStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      fontSize: 9,
    );
    final dataLeftStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      fontSize: 9,
    );
    final aidedTypeStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F3E8FF'),
      fontColorHex: ExcelColor.fromHexString('#6B21A8'),
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final govtTypeStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0F2FE'),
      fontColorHex: ExcelColor.fromHexString('#0369A1'),
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    // 3. Titles Block (Rows 0, 1, 2)
    sheet.appendRow([
      TextCellValue(
        'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 26.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0))
              .cellStyle =
          titleBg;
    }

    sheet.appendRow([
      TextCellValue(
        'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE UNIFORM & CLOTH REQUIREMENT INDENT STATEMENT [ACADEMIC YEAR: ${reportResult.academicYearName}]',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 22.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 1))
              .cellStyle =
          subTitleBg;
    }

    sheet.appendRow([
      TextCellValue(
        'Requirement calculated for ${reportResult.uniformSetCount} Sets of Uniform (${reportResult.isActual ? "Actual Mode" : "Budget/Estimated Mode"})',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(2, 18.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2))
              .cellStyle =
          noteBg;
    }

    // 4. Multi-tier Dynamic Headers
    // Row 3: Statutory Rate per Set Header (Tier 0)
    final List<CellValue> tier0Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      for (var col in dynCols) TextCellValue(col.tier0Rate),
    ];
    sheet.appendRow(tier0Row);
    sheet.setRowHeight(3, 18.0);

    // Row 4: Tier 1 Super Headers
    final List<CellValue> tier1Row = [
      TextCellValue('S.No'),
      TextCellValue('INSPE (Zone & Head Name)'),
      TextCellValue('School Type'),
      TextCellValue('Name of the School'),
      for (var col in dynCols) TextCellValue(col.tier1Header),
    ];
    sheet.appendRow(tier1Row);
    sheet.setRowHeight(4, 24.0);

    // Row 5: Tier 2 Standard Headers
    final List<CellValue> tier2Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      for (var col in dynCols) TextCellValue(col.tier2Header),
    ];
    sheet.appendRow(tier2Row);
    sheet.setRowHeight(5, 22.0);

    // Row 6: Tier 3 Item Headers
    final List<CellValue> tier3Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      for (var col in dynCols) TextCellValue(col.tier3Header),
    ];
    sheet.appendRow(tier3Row);
    sheet.setRowHeight(6, 22.0);

    // Merge base headers vertically across Rows 3 to 6
    for (int c = 0; c < 4; c++) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3),
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 6),
      );
      for (int r = 3; r <= 6; r++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
                .cellStyle =
            baseHeaderStyle;
      }
    }

    // Calculate Tier 1 horizontal spans
    int curColIdx = 4;
    String? curTier1;
    int tier1StartCol = 4;

    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      final colIndex = 4 + i;
      final isSc = col.tier1Header.toUpperCase().contains('SC');
      final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
      final sStyle = isGt
          ? gtSuperStyle
          : (isSc ? scSuperStyle : oebcSuperStyle);
      final subStyle = isGt ? gtSubStyle : (isSc ? scSubStyle : oebcSubStyle);
      final itemStyle = isGt
          ? gtItemStyle
          : (isSc ? scItemStyle : oebcItemStyle);

      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 3),
              )
              .cellStyle =
          rateRowStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 4),
              )
              .cellStyle =
          sStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 5),
              )
              .cellStyle =
          subStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 6),
              )
              .cellStyle =
          itemStyle;

      if (col.tier1Header != curTier1) {
        if (curTier1 != null && (colIndex - 1) > tier1StartCol) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: tier1StartCol, rowIndex: 4),
            CellIndex.indexByColumnRow(columnIndex: colIndex - 1, rowIndex: 4),
          );
        }
        curTier1 = col.tier1Header;
        tier1StartCol = colIndex;
      }
    }
    if (curTier1 != null && (totalCols - 1) > tier1StartCol) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: tier1StartCol, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 4),
      );
    }

    // Calculate Tier 2 horizontal spans
    String? curTier2Key;
    int tier2StartCol = 4;

    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      final colIndex = 4 + i;
      final key = '${col.tier1Header}_${col.tier2Header}';

      if (key != curTier2Key) {
        if (curTier2Key != null && (colIndex - 1) > tier2StartCol) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: tier2StartCol, rowIndex: 5),
            CellIndex.indexByColumnRow(columnIndex: colIndex - 1, rowIndex: 5),
          );
        }
        curTier2Key = key;
        tier2StartCol = colIndex;
      }
    }
    if (curTier2Key != null && (totalCols - 1) > tier2StartCol) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: tier2StartCol, rowIndex: 5),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 5),
      );
    }

    // 5. Populate Rows Grouped by Zone
    int curRowIdx = 7;
    int globalIndex = 1;
    int totalExportedSchools = 0;

    for (var group in reportResult.zoneGroups) {
      if (zoneFilter != null &&
          zoneFilter.isNotEmpty &&
          zoneFilter != 'All Zones' &&
          group.zoneName.toUpperCase().trim() !=
              zoneFilter.toUpperCase().trim()) {
        continue;
      }
      if (regionFilter != null &&
          regionFilter.isNotEmpty &&
          regionFilter != 'All Regions' &&
          group.regionName.toUpperCase().trim() !=
              regionFilter.toUpperCase().trim()) {
        continue;
      }

      // Filter out fully disabled / zero-demand schools if hideDisabledSchools is true
      final activeSchools = hideDisabledSchools
          ? group.schools.where((school) {
              if (school.totalStudents <= 0) return false;
              final hasDemand = dynCols.any((col) {
                final rawVal = col.getSchoolRawValue(school);
                return rawVal is num && rawVal > 0;
              });
              return hasDemand;
            }).toList()
          : group.schools;

      if (activeSchools.isEmpty) {
        continue;
      }

      totalExportedSchools += activeSchools.length;

      // Zone Banner Row
      final headInfo = group.zoneHeadName.isNotEmpty
          ? ' | Inspecting Officer / Head: ${group.zoneHeadName} (${group.zoneHeadDesignation})'
          : '';
      final bannerTitle =
          '>>> ZONE: ${group.zoneName.toUpperCase()}$headInfo — [${activeSchools.length} Schools] <<<';

      sheet.appendRow([
        TextCellValue(bannerTitle),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(curRowIdx, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
        CellIndex.indexByColumnRow(
          columnIndex: totalCols - 1,
          rowIndex: curRowIdx,
        ),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            bannerStyle;
      }
      curRowIdx++;

      // School Rows
      for (var school in activeSchools) {
        final isAided = school.managementType.toUpperCase().contains('AIDED');
        final mgmtType = isAided ? 'Government-Aided' : 'Government';

        final List<CellValue> rowCells = [
          IntCellValue(globalIndex++),
          TextCellValue(
            group.zoneHeadName.isNotEmpty
                ? '${group.zoneName} (${group.zoneHeadName})'
                : group.zoneName,
          ),
          TextCellValue(mgmtType),
          TextCellValue('${school.schoolName} [${school.udiseCode}]'),
        ];

        for (var col in dynCols) {
          final rawVal = col.getSchoolRawValue(school);
          if (rawVal is int) {
            rowCells.add(
              rawVal > 0 ? IntCellValue(rawVal) : TextCellValue('-'),
            );
          } else if (rawVal is double) {
            rowCells.add(
              rawVal > 0
                  ? DoubleCellValue(double.parse(rawVal.toStringAsFixed(1)))
                  : TextCellValue('-'),
            );
          } else {
            rowCells.add(TextCellValue('-'));
          }
        }

        sheet.appendRow(rowCells);
        sheet.setRowHeight(curRowIdx, 20.0);

        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 0,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataCenterStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 1,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataLeftStyle;
        sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx),
            )
            .cellStyle = isAided
            ? aidedTypeStyle
            : govtTypeStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 3,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataLeftStyle;

        for (int c = 4; c < totalCols; c++) {
          final cellVal = rowCells[c];
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              (cellVal is DoubleCellValue || cellVal is IntCellValue)
              ? dataRightStyle
              : dataCenterStyle;
        }
        curRowIdx++;
      }

      // Zone Subtotal Row
      final List<CellValue> zoneSubRow = [
        TextCellValue(
          'SUBTOTAL: ${group.zoneName.toUpperCase()} (${activeSchools.length} Schools)',
        ),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ];

      for (var col in dynCols) {
        final rawVal = col.getZoneRawValue(group);
        if (rawVal is int) {
          zoneSubRow.add(
            rawVal > 0 ? IntCellValue(rawVal) : TextCellValue('-'),
          );
        } else if (rawVal is double) {
          zoneSubRow.add(
            rawVal > 0
                ? DoubleCellValue(double.parse(rawVal.toStringAsFixed(1)))
                : TextCellValue('-'),
          );
        } else {
          zoneSubRow.add(TextCellValue('-'));
        }
      }

      sheet.appendRow(zoneSubRow);
      sheet.setRowHeight(curRowIdx, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
      );
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;

      for (int c = 4; c < totalCols; c++) {
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            subtotalNumStyle;
      }
      curRowIdx++;

      // Blank separator between zones
      sheet.appendRow([TextCellValue('')]);
      sheet.setRowHeight(curRowIdx, 8.0);
      curRowIdx++;
    }

    // 6. Overall State Grand Total Row
    final totalSchoolCount = hideDisabledSchools
        ? totalExportedSchools
        : reportResult.totalSchools;
    final List<CellValue> grandTotalRow = [
      TextCellValue(
        'STATE GRAND TOTAL ($totalSchoolCount Schools | ${reportResult.totalBeneficiaries} Beneficiaries)',
      ),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
    ];

    for (var col in dynCols) {
      final rawVal = col.getOverallRawValue(reportResult);
      if (rawVal is int) {
        grandTotalRow.add(
          rawVal > 0 ? IntCellValue(rawVal) : TextCellValue('-'),
        );
      } else if (rawVal is double) {
        grandTotalRow.add(
          rawVal > 0
              ? DoubleCellValue(double.parse(rawVal.toStringAsFixed(1)))
              : TextCellValue('-'),
        );
      } else {
        grandTotalRow.add(TextCellValue('-'));
      }
    }

    sheet.appendRow(grandTotalRow);
    sheet.setRowHeight(curRowIdx, 24.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
      CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
    );
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;

    for (int c = 4; c < totalCols; c++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle =
          grandNumStyle;
    }
    curRowIdx++;

    sheet.appendRow([TextCellValue('')]); // Spacer
    sheet.setRowHeight(curRowIdx, 12.0);
    curRowIdx++;

    // 7. Official Endorsement & Signatures Block
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer'),
      TextCellValue(''),
      TextCellValue('Inspected by: Inspecting Officer / Zone Head'),
      TextCellValue(''),
      TextCellValue('Verified by: Superintendent (Uniform Schemes)'),
      TextCellValue(''),
      TextCellValue('Director of School Education, Puducherry'),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);

    if (excel.tables.keys.length > 1) {
      excel.delete('Sheet1');
    }

    final zSuffix =
        (zoneFilter != null &&
            zoneFilter.isNotEmpty &&
            zoneFilter != 'All Zones')
        ? '_${zoneFilter.replaceAll(" ", "_")}'
        : '';

    return await saveExcelWithPicker(
      excel,
      'School_Wise_Cloth_Requirement${zSuffix}_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Official School-wise Standard-wise & Caste-wise Pieces Requirement Excel Workbook Generator
  /// Supports: Samacheer Textbooks, NCERT Textbooks, and Notebooks
  /// Fully preserves Class 11 vs Class 11 (Acc) and Class 12 vs Class 12 (Acc)
  Future<String> generateSchoolWisePiecesRequirementExcel(
    SchoolWisePiecesRequirementReportResult reportResult, {
    String? regionFilter,
    String? zoneFilter,
    bool includeCounts = true,
    bool includePieces = true,
    bool hideDisabledSchools = true,
    bool includeZoneRegionSummary = true,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['School_Wise_Pieces_Requirement'];

    final dynCols = reportResult.buildDynamicColumns(
      includeCounts: includeCounts,
      includePieces: includePieces,
    );

    final int totalCols = 4 + dynCols.length;

    // 1. Column Widths
    sheet.setColumnWidth(0, 7.0); // S.No
    sheet.setColumnWidth(1, 26.0); // INSPE (Zone & Head)
    sheet.setColumnWidth(2, 18.0); // School Type
    sheet.setColumnWidth(3, 38.0); // Name of the School

    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      sheet.setColumnWidth(4 + i, (col.columnWidth / 7.0).clamp(10.0, 18.0));
    }

    // 2. Define Theme Cell Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 13,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final noteBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      italic: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final baseHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      textWrapping: TextWrapping.WrapText,
    );
    final scSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#B45309'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#D97706'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#78350F'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1D4ED8'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#2563EB'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#047857'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#059669'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#065F46'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final indentSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#7C3AED'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final indentSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#8B5CF6'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final indentItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#6D28D9'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final indentDataNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FAF5FF'),
      fontColorHex: ExcelColor.fromHexString('#6B21A8'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final indentSubtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#EDE9FE'),
      fontColorHex: ExcelColor.fromHexString('#581C87'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final bannerStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final dataCenterStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataRightStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataLeftStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final aidedTypeStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F3E8FF'),
      fontColorHex: ExcelColor.fromHexString('#6B21A8'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final govtTypeStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0F2FE'),
      fontColorHex: ExcelColor.fromHexString('#0369A1'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    // 3. Main Titles & Report Heading Block (Rows 0, 1, 2)
    sheet.appendRow([
      TextCellValue(
        'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 26.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0))
              .cellStyle =
          titleBg;
    }

    sheet.appendRow([
      TextCellValue(
        '${reportResult.title} [ACADEMIC YEAR: ${reportResult.academicYearName}]',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 22.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 1))
              .cellStyle =
          subTitleBg;
    }

    sheet.appendRow([
      TextCellValue(
        'Requirement calculated in Pieces (${reportResult.isActual ? "Actual Mode" : "Budget/Estimated Mode"}) - Dynamic Database Rates',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(2, 18.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2))
              .cellStyle =
          noteBg;
    }

    // 4. Multi-tier Headers
    // Row 3: Tier 1 Super Headers
    final List<CellValue> tier1Row = [
      TextCellValue('S.No'),
      TextCellValue('INSPE (Zone & Head Name)'),
      TextCellValue('School Type'),
      TextCellValue('Name of the School'),
      for (var col in dynCols) TextCellValue(col.tier1Header),
    ];
    sheet.appendRow(tier1Row);
    sheet.setRowHeight(3, 26.0);

    // Row 4: Tier 2 Standard Headers
    final List<CellValue> tier2Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      for (var col in dynCols) TextCellValue(col.tier2Header),
    ];
    sheet.appendRow(tier2Row);
    sheet.setRowHeight(4, 24.0);

    // Row 5: Tier 3 Item Headers
    final List<CellValue> tier3Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      for (var col in dynCols)
        TextCellValue(
          col.tier0Rate.isNotEmpty && col.tier0Rate != '0'
              ? '${col.tier3Header}\n[Rate: ${col.tier0Rate}]'
              : col.tier3Header,
        ),
    ];
    sheet.appendRow(tier3Row);
    sheet.setRowHeight(5, 24.0);

    // Merge base headers vertically across Rows 3 to 5
    for (int c = 0; c < 4; c++) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3),
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5),
      );
      for (int r = 3; r <= 5; r++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
                .cellStyle =
            baseHeaderStyle;
      }
    }

    // Calculate Tier 1 horizontal spans
    String? curTier1;
    int tier1StartCol = 4;

    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      final colIndex = 4 + i;
      final isSc = col.tier1Header.toUpperCase().contains('SC');
      final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
      final isIndent = col.tier1Header.toUpperCase().contains('INDENT');
      final sStyle = isGt
          ? gtSuperStyle
          : (isIndent
              ? indentSuperStyle
              : (isSc ? scSuperStyle : oebcSuperStyle));
      final subStyle = isGt
          ? gtSubStyle
          : (isIndent
              ? indentSubStyle
              : (isSc ? scSubStyle : oebcSubStyle));
      final itemStyle = isGt
          ? gtItemStyle
          : (isIndent
              ? indentItemStyle
              : (isSc ? scItemStyle : oebcItemStyle));

      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 3),
              )
              .cellStyle =
          sStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 4),
              )
              .cellStyle =
          subStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 5),
              )
              .cellStyle =
          itemStyle;

      if (col.tier1Header != curTier1) {
        if (curTier1 != null && (colIndex - 1) > tier1StartCol) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: tier1StartCol, rowIndex: 3),
            CellIndex.indexByColumnRow(columnIndex: colIndex - 1, rowIndex: 3),
          );
        }
        curTier1 = col.tier1Header;
        tier1StartCol = colIndex;
      }
    }
    if (curTier1 != null && (totalCols - 1) > tier1StartCol) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: tier1StartCol, rowIndex: 3),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 3),
      );
    }

    // Calculate Tier 2 horizontal spans
    String? curTier2Key;
    int tier2StartCol = 4;

    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      final colIndex = 4 + i;
      final key = '${col.tier1Header}_${col.tier2Header}';

      if (key != curTier2Key) {
        if (curTier2Key != null && (colIndex - 1) > tier2StartCol) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: tier2StartCol, rowIndex: 4),
            CellIndex.indexByColumnRow(columnIndex: colIndex - 1, rowIndex: 4),
          );
        }
        curTier2Key = key;
        tier2StartCol = colIndex;
      }
    }
    if (curTier2Key != null && (totalCols - 1) > tier2StartCol) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: tier2StartCol, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 4),
      );
    }

    // 5. Populate Rows Grouped by Zone
    int curRowIdx = 6;
    int globalIndex = 1;
    int totalExportedSchools = 0;

    String resolveRegion(String zoneName, String regName) {
      final reg = regName.trim().toLowerCase();
      if (reg.contains('karaikal') || reg.contains('kkl')) return 'Karaikal';
      if (reg.contains('mahe')) return 'Mahe';
      if (reg.contains('yanam')) return 'Yanam';
      if (reg.contains('puducherry') || reg.contains('pdy') || reg.contains('pondy')) {
        return 'Puducherry';
      }

      final zLower = zoneName.toLowerCase();
      if (zLower.contains('karaikal') || zLower.contains('kkl')) return 'Karaikal';
      if (zLower.contains('mahe')) return 'Mahe';
      if (zLower.contains('yanam')) return 'Yanam';
      return 'Puducherry';
    }

    final filteredGroups = reportResult.zoneGroups.where((group) {
      if (zoneFilter != null &&
          zoneFilter.isNotEmpty &&
          zoneFilter != 'All Zones' &&
          group.zoneName.toUpperCase().trim() !=
              zoneFilter.toUpperCase().trim()) {
        return false;
      }
      if (regionFilter != null &&
          regionFilter.isNotEmpty &&
          regionFilter != 'All Regions' &&
          group.regionName.toUpperCase().trim() !=
              regionFilter.toUpperCase().trim()) {
        return false;
      }
      final activeSchools = hideDisabledSchools
          ? group.schools.where((school) {
              if (school.totalStudents <= 0) return false;
              final hasDemand = dynCols.any((col) {
                final rawVal = col.getSchoolRawValue(school);
                return rawVal is num && rawVal > 0;
              });
              return hasDemand;
            }).toList()
          : group.schools;
      return activeSchools.isNotEmpty;
    }).toList();

    for (int gIdx = 0; gIdx < filteredGroups.length; gIdx++) {
      final group = filteredGroups[gIdx];

      // Filter out fully disabled / zero-demand schools if hideDisabledSchools is true
      final activeSchools = hideDisabledSchools
          ? group.schools.where((school) {
              if (school.totalStudents <= 0) return false;
              final hasDemand = dynCols.any((col) {
                final rawVal = col.getSchoolRawValue(school);
                return rawVal is num && rawVal > 0;
              });
              return hasDemand;
            }).toList()
          : group.schools;

      if (activeSchools.isEmpty) {
        continue;
      }

      totalExportedSchools += activeSchools.length;

      // Zone Banner Row
      final headInfo = group.zoneHeadName.isNotEmpty
          ? ' | Inspecting Officer / Head: ${group.zoneHeadName} (${group.zoneHeadDesignation})'
          : '';
      final bannerTitle =
          '>>> ZONE: ${group.zoneName.toUpperCase()}$headInfo — [${activeSchools.length} Schools] <<<';

      sheet.appendRow([
        TextCellValue(bannerTitle),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(curRowIdx, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
        CellIndex.indexByColumnRow(
          columnIndex: totalCols - 1,
          rowIndex: curRowIdx,
        ),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            bannerStyle;
      }
      curRowIdx++;

      // School Rows
      for (var school in activeSchools) {
        final isAided = school.managementType.toUpperCase().contains('AIDED');
        final mgmtType = isAided ? 'Government-Aided' : 'Government';

        final List<CellValue> rowCells = [
          IntCellValue(globalIndex++),
          TextCellValue(
            group.zoneHeadName.isNotEmpty
                ? '${group.zoneName} (${group.zoneHeadName})'
                : group.zoneName,
          ),
          TextCellValue(mgmtType),
          TextCellValue('${school.schoolName} [${school.udiseCode}]'),
        ];

        for (var col in dynCols) {
          final rawVal = col.getSchoolRawValue(school);
          if (rawVal is int) {
            rowCells.add(
              rawVal > 0 ? IntCellValue(rawVal) : TextCellValue('-'),
            );
          } else if (rawVal is double) {
            rowCells.add(
              rawVal > 0
                  ? DoubleCellValue(double.parse(rawVal.toStringAsFixed(1)))
                  : TextCellValue('-'),
            );
          } else {
            rowCells.add(TextCellValue('-'));
          }
        }

        sheet.appendRow(rowCells);
        sheet.setRowHeight(curRowIdx, 20.0);

        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 0,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataCenterStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 1,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataLeftStyle;
        sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx),
            )
            .cellStyle = isAided
            ? aidedTypeStyle
            : govtTypeStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 3,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataLeftStyle;

        for (int c = 4; c < totalCols; c++) {
          final cellVal = rowCells[c];
          final colDef = dynCols[c - 4];
          final isIndent = colDef.type == DynamicPieceColumnType.indentSummary;
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              (cellVal is IntCellValue || cellVal is DoubleCellValue)
                  ? (isIndent ? indentDataNumStyle : dataRightStyle)
                  : dataCenterStyle;
        }
        curRowIdx++;
      }

      // Zone Subtotal Row
      final List<CellValue> zoneSubRow = [
        TextCellValue(
          'SUBTOTAL: ${group.zoneName.toUpperCase()} (${activeSchools.length} Schools)',
        ),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ];

      for (var col in dynCols) {
        final rawVal = col.getZoneRawValue(group);
        if (rawVal is int) {
          zoneSubRow.add(
            rawVal > 0 ? IntCellValue(rawVal) : TextCellValue('-'),
          );
        } else if (rawVal is double) {
          zoneSubRow.add(
            rawVal > 0
                ? DoubleCellValue(double.parse(rawVal.toStringAsFixed(1)))
                : TextCellValue('-'),
          );
        } else {
          zoneSubRow.add(TextCellValue('-'));
        }
      }

      sheet.appendRow(zoneSubRow);
      sheet.setRowHeight(curRowIdx, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
      );
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
              )
              .cellStyle =
          subtotalLabelStyle;

      for (int c = 4; c < totalCols; c++) {
        final colDef = dynCols[c - 4];
        final isIndent = colDef.type == DynamicPieceColumnType.indentSummary;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            isIndent ? indentSubtotalNumStyle : subtotalNumStyle;
      }
      curRowIdx++;

      // Region Directorate Godown Row (inserted right after the last zone of the region!)
      final currentRegion = resolveRegion(group.zoneName, group.regionName);
      final isLastZoneOfRegion = (gIdx == filteredGroups.length - 1) ||
          (resolveRegion(filteredGroups[gIdx + 1].zoneName, filteredGroups[gIdx + 1].regionName) != currentRegion);

      if (isLastZoneOfRegion &&
          (regionFilter == null || regionFilter.isEmpty || regionFilter == 'All Regions' || regionFilter == currentRegion)) {
        final godownStockMap = reportResult.getRegionalStockMap(currentRegion);
        final totalGodownPieces = godownStockMap.values.fold<double>(0.0, (sum, val) => sum + val);

        final godownLabelStyle = CellStyle(
          backgroundColorHex: ExcelColor.fromHexString('#FAF5FF'),
          fontColorHex: ExcelColor.fromHexString('#6B21A8'),
          bold: true,
          fontSize: 10,
          horizontalAlign: HorizontalAlign.Left,
          verticalAlign: VerticalAlign.Center,
        );
        final godownNumStyle = CellStyle(
          backgroundColorHex: ExcelColor.fromHexString('#FAF5FF'),
          fontColorHex: ExcelColor.fromHexString('#581C87'),
          bold: true,
          fontSize: 10,
          horizontalAlign: HorizontalAlign.Right,
          verticalAlign: VerticalAlign.Center,
        );

        final List<CellValue> godownRow = [
          TextCellValue('🏛️'),
          TextCellValue('CENTRAL GODOWN ($currentRegion Region)'),
          TextCellValue('Godown Reserve'),
          TextCellValue('DIRECTORATE OF ${currentRegion.toUpperCase()}'),
        ];

        for (var col in dynCols) {
          final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
          final isIndent = col.type == DynamicPieceColumnType.indentSummary;
          if (isGt) {
            godownRow.add(totalGodownPieces > 0 ? IntCellValue(totalGodownPieces.round()) : TextCellValue('-'));
          } else if (isIndent && col.itemId != null) {
            final pcs = godownStockMap[col.itemId] ?? 0.0;
            godownRow.add(pcs > 0 ? IntCellValue(pcs.round()) : TextCellValue('-'));
          } else {
            godownRow.add(TextCellValue('-'));
          }
        }

        sheet.appendRow(godownRow);
        sheet.setRowHeight(curRowIdx, 22.0);
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx)).cellStyle = dataCenterStyle;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx)).cellStyle = godownLabelStyle;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx)).cellStyle = godownLabelStyle;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx)).cellStyle = godownLabelStyle;

        for (int c = 4; c < totalCols; c++) {
          final cellVal = godownRow[c];
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx)).cellStyle =
              (cellVal is IntCellValue || cellVal is DoubleCellValue) ? godownNumStyle : dataCenterStyle;
        }
        curRowIdx++;
      }

      // Blank separator between zones
      sheet.appendRow([TextCellValue('')]);
      sheet.setRowHeight(curRowIdx, 8.0);
      curRowIdx++;
    }

    // 6. Overall State Grand Total Row
    final totalSchoolCount = hideDisabledSchools
        ? totalExportedSchools
        : reportResult.totalSchools;
    final List<CellValue> grandTotalRow = [
      TextCellValue(
        'STATE GRAND TOTAL ($totalSchoolCount Schools | ${reportResult.totalBeneficiaries} Beneficiaries)',
      ),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
    ];

    for (var col in dynCols) {
      final rawVal = col.getOverallRawValue(reportResult);
      if (rawVal is int) {
        grandTotalRow.add(
          rawVal > 0 ? IntCellValue(rawVal) : TextCellValue('-'),
        );
      } else if (rawVal is double) {
        grandTotalRow.add(
          rawVal > 0
              ? DoubleCellValue(double.parse(rawVal.toStringAsFixed(1)))
              : TextCellValue('-'),
        );
      } else {
        grandTotalRow.add(TextCellValue('-'));
      }
    }

    sheet.appendRow(grandTotalRow);
    sheet.setRowHeight(curRowIdx, 24.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
      CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
    );
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;

    for (int c = 4; c < totalCols; c++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle =
          grandNumStyle;
    }
    curRowIdx++;

    sheet.appendRow([TextCellValue('')]); // Spacer
    sheet.setRowHeight(curRowIdx, 12.0);
    curRowIdx++;

    // 7. Official Endorsement & Signatures Block
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer'),
      TextCellValue(''),
      TextCellValue('Inspected by: Inspecting Officer / Zone Head'),
      TextCellValue(''),
      TextCellValue('Verified by: Superintendent (Book Schemes)'),
      TextCellValue(''),
      TextCellValue('Director of School Education, Puducherry'),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);

    // 8. Build Dedicated Tab for Zone & Regional Abstract Summary Matrix
    if (includeZoneRegionSummary) {
      _buildZoneRegionAbstractSheet(
        excel,
        reportResult,
        dynCols,
        zoneFilter: zoneFilter,
      );
    }

    if (excel.tables.keys.length > 1 && excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final zSuffix =
        (zoneFilter != null &&
            zoneFilter.isNotEmpty &&
            zoneFilter != 'All Zones')
        ? '_${zoneFilter.replaceAll(" ", "_")}'
        : '';
    final code = reportResult.reportType.shortCode;

    return await saveExcelWithPicker(
      excel,
      'School_Wise_${code}_Requirement${zSuffix}_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Builds a dedicated secondary tab for Zone & Region Abstract Summary Matrix
  void _buildZoneRegionAbstractSheet(
    Excel excel,
    SchoolWisePiecesRequirementReportResult reportResult,
    List<DynamicPieceColumnDefinition> dynCols, {
    String? zoneFilter,
  }) {
    final sheet = excel['Zone_Region_Abstract'];
    final int totalCols = 4 + dynCols.length;

    // 1. Column Widths
    sheet.setColumnWidth(0, 7.0); // S.No
    sheet.setColumnWidth(1, 26.0); // Inspection Zone
    sheet.setColumnWidth(2, 18.0); // Region
    sheet.setColumnWidth(3, 38.0); // Coverage (Schools & Students)

    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      sheet.setColumnWidth(4 + i, (col.columnWidth / 7.0).clamp(10.0, 18.0));
    }

    // 2. Define Theme Cell Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 13,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final noteBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      italic: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final baseHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      textWrapping: TextWrapping.WrapText,
    );
    final scSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#B45309'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#D97706'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#78350F'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1D4ED8'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#2563EB'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#047857'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#059669'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtItemStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#065F46'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final dataCenterStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataRightStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataLeftStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );

    // 3. Main Titles & Report Heading Block (Rows 0, 1, 2)
    sheet.appendRow([
      TextCellValue(
        'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 26.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0)).cellStyle = titleBg;
    }

    sheet.appendRow([
      TextCellValue(
        'STATUTORY ZONE-WISE & REGION-WISE ABSTRACT SUMMARY MATRIX (${reportResult.reportType.label.toUpperCase()}) [ACADEMIC YEAR: ${reportResult.academicYearName}]',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 22.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 1)).cellStyle = subTitleBg;
    }

    sheet.appendRow([
      TextCellValue(
        'Official Consolidated Abstract Summary • Standard-wise & Caste-wise Pieces Requirement (${reportResult.isActual ? "Actual Mode" : "Budget/Estimated Mode"})',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(2, 18.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2)).cellStyle = noteBg;
    }

    // 4. Multi-tier Headers
    final List<CellValue> tier1Row = [
      TextCellValue('S.No'),
      TextCellValue('INSPE (Zone Name)'),
      TextCellValue('Region'),
      TextCellValue('Coverage (Schools & Students)'),
      for (var col in dynCols) TextCellValue(col.tier1Header),
    ];
    sheet.appendRow(tier1Row);
    sheet.setRowHeight(3, 26.0);

    final List<CellValue> tier2Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      for (var col in dynCols) TextCellValue(col.tier2Header),
    ];
    sheet.appendRow(tier2Row);
    sheet.setRowHeight(4, 24.0);

    final List<CellValue> tier3Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      for (var col in dynCols)
        TextCellValue(
          col.tier0Rate.isNotEmpty && col.tier0Rate != '0'
              ? '${col.tier3Header}\n[Rate: ${col.tier0Rate}]'
              : col.tier3Header,
        ),
    ];
    sheet.appendRow(tier3Row);
    sheet.setRowHeight(5, 24.0);

    // Merge base headers vertically across Rows 3 to 5
    for (int c = 0; c < 4; c++) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3),
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5),
      );
      for (int r = 3; r <= 5; r++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r)).cellStyle = baseHeaderStyle;
      }
    }

    // Calculate Tier 1 horizontal spans
    String? curTier1;
    int tier1StartCol = 4;
    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      final colIndex = 4 + i;
      final isSc = col.tier1Header.toUpperCase().contains('SC');
      final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
      final sStyle = isGt ? gtSuperStyle : (isSc ? scSuperStyle : oebcSuperStyle);
      final subStyle = isGt ? gtSubStyle : (isSc ? scSubStyle : oebcSubStyle);
      final itemStyle = isGt ? gtItemStyle : (isSc ? scItemStyle : oebcItemStyle);

      sheet.cell(CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 3)).cellStyle = sStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 4)).cellStyle = subStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: 5)).cellStyle = itemStyle;

      if (col.tier1Header != curTier1) {
        if (curTier1 != null && (colIndex - 1) > tier1StartCol) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: tier1StartCol, rowIndex: 3),
            CellIndex.indexByColumnRow(columnIndex: colIndex - 1, rowIndex: 3),
          );
        }
        curTier1 = col.tier1Header;
        tier1StartCol = colIndex;
      }
    }
    if (curTier1 != null && (totalCols - 1) > tier1StartCol) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: tier1StartCol, rowIndex: 3),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 3),
      );
    }

    // Calculate Tier 2 horizontal spans
    String? curTier2;
    int tier2StartCol = 4;
    for (int i = 0; i < dynCols.length; i++) {
      final col = dynCols[i];
      final colIndex = 4 + i;
      final key = '${col.tier1Header}___${col.tier2Header}';
      if (key != curTier2) {
        if (curTier2 != null && (colIndex - 1) > tier2StartCol) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: tier2StartCol, rowIndex: 4),
            CellIndex.indexByColumnRow(columnIndex: colIndex - 1, rowIndex: 4),
          );
        }
        curTier2 = key;
        tier2StartCol = colIndex;
      }
    }
    if (curTier2 != null && (totalCols - 1) > tier2StartCol) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: tier2StartCol, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 4),
      );
    }

    // 5. Data Rows
    int curRowIdx = 6;
    final Map<String, List<DynamicZonePieceGroup>> zonesByRegion = {};
    for (var group in reportResult.zoneGroups) {
      if (zoneFilter != null &&
          zoneFilter.isNotEmpty &&
          zoneFilter != 'All Zones' &&
          group.zoneName.toUpperCase().trim() != zoneFilter.toUpperCase().trim()) {
        continue;
      }
      String reg = group.regionName.trim();
      if (reg.isEmpty) {
        final zLower = group.zoneName.toLowerCase();
        if (zLower.contains('karaikal') || zLower.contains('kkl')) {
          reg = 'Karaikal';
        } else if (zLower.contains('mahe')) {
          reg = 'Mahe';
        } else if (zLower.contains('yanam')) {
          reg = 'Yanam';
        } else {
          reg = 'Puducherry';
        }
      }
      zonesByRegion.putIfAbsent(reg, () => []).add(group);
    }

    int zoneIndex = 1;
    for (var entry in zonesByRegion.entries) {
      final regionName = entry.key;
      final regionZones = entry.value;

      for (var z in regionZones) {
        final List<CellValue> zRow = [
          IntCellValue(zoneIndex++),
          TextCellValue(z.zoneName),
          TextCellValue(regionName),
          TextCellValue('${z.schools.length} Schools • ${z.zoneGrandTotalStudents} Students'),
        ];

        for (var col in dynCols) {
          final raw = col.getZoneRawValue(z);
          if (raw is int) {
            zRow.add(raw > 0 ? IntCellValue(raw) : TextCellValue('-'));
          } else if (raw is double) {
            zRow.add(raw > 0 ? DoubleCellValue(double.parse(raw.toStringAsFixed(1))) : TextCellValue('-'));
          } else {
            zRow.add(TextCellValue('-'));
          }
        }

        sheet.appendRow(zRow);
        sheet.setRowHeight(curRowIdx, 20.0);
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx)).cellStyle = dataCenterStyle;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx)).cellStyle = dataLeftStyle;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx)).cellStyle = dataCenterStyle;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx)).cellStyle = dataLeftStyle;
        for (int c = 4; c < totalCols; c++) {
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx)).cellStyle = dataRightStyle;
        }
        curRowIdx++;
      }

      // Regional Summary Subtotal Row
      final totalSchools = regionZones.fold<int>(0, (a, b) => a + b.schools.length);
      final totalStudents = regionZones.fold<int>(0, (a, b) => a + b.zoneGrandTotalStudents);

      final List<CellValue> regRow = [
        TextCellValue('★'),
        TextCellValue('REGION TOTAL: ${regionName.toUpperCase()}'),
        TextCellValue('${regionZones.length} Zones'),
        TextCellValue('$totalSchools Schools • $totalStudents Students ($regionName Total)'),
      ];

      for (var col in dynCols) {
        int sum = 0;
        for (var z in regionZones) {
          final raw = col.getZoneRawValue(z);
          if (raw is num) sum += raw.toInt();
        }
        regRow.add(sum > 0 ? IntCellValue(sum) : TextCellValue('-'));
      }

      sheet.appendRow(regRow);
      sheet.setRowHeight(curRowIdx, 22.0);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx)).cellStyle = subtotalLabelStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx)).cellStyle = subtotalLabelStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx)).cellStyle = subtotalLabelStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx)).cellStyle = subtotalLabelStyle;
      for (int c = 4; c < totalCols; c++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx)).cellStyle = subtotalNumStyle;
      }
      curRowIdx++;

      // Spacer between regions
      sheet.appendRow([TextCellValue('')]);
      sheet.setRowHeight(curRowIdx, 6.0);
      curRowIdx++;
    }

    // 6. Overall State Abstract Total Row
    final List<CellValue> stateRow = [
      TextCellValue('##'),
      TextCellValue('ALL REGIONS ABSTRACT TOTAL'),
      TextCellValue('${reportResult.zoneGroups.length} Zones'),
      TextCellValue('${reportResult.totalSchools} Schools • ${reportResult.totalBeneficiaries} Beneficiaries'),
    ];

    for (var col in dynCols) {
      final raw = col.getOverallRawValue(reportResult);
      if (raw is int) {
        stateRow.add(raw > 0 ? IntCellValue(raw) : TextCellValue('-'));
      } else if (raw is double) {
        stateRow.add(raw > 0 ? DoubleCellValue(double.parse(raw.toStringAsFixed(1))) : TextCellValue('-'));
      } else {
        stateRow.add(TextCellValue('-'));
      }
    }

    sheet.appendRow(stateRow);
    sheet.setRowHeight(curRowIdx, 24.0);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx)).cellStyle = grandLabelStyle;
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx)).cellStyle = grandLabelStyle;
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx)).cellStyle = grandLabelStyle;
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: curRowIdx)).cellStyle = grandLabelStyle;
    for (int c = 4; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx)).cellStyle = grandNumStyle;
    }
    curRowIdx++;

    sheet.appendRow([TextCellValue('')]);
    sheet.setRowHeight(curRowIdx, 12.0);
    curRowIdx++;

    // 7. Official Endorsement & Signatures Block
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer'),
      TextCellValue(''),
      TextCellValue('Inspected by: Inspecting Officer / Zone Head'),
      TextCellValue(''),
      TextCellValue('Verified by: Superintendent (Book Schemes)'),
      TextCellValue(''),
      TextCellValue('Director of School Education, Puducherry'),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);
  }

  /// Official Stitching Charges Statements Excel Workbook Generator (Exact Two-Statement Layout)
  Future<String> generateOfficialStitchingCostExcel(
    StitchingCostReportResult reportResult, {
    String? categoryTab,
  }) async {
    final excel = Excel.createExcel();

    void buildStatementSheet(
      String sheetName,
      StitchingCostStatementData stmt,
    ) {
      final sheet = excel[sheetName];

      final titleBg = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 12,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final subTitleBg = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final noteBg = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
        fontColorHex: ExcelColor.fromHexString('#475569'),
        italic: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final headerBaseStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final headerSummaryStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final sectionBannerStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
        fontColorHex: ExcelColor.fromHexString('#0F172A'),
        bold: true,
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final dataLabelStyle = CellStyle(
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
        fontSize: 10,
      );
      final dataNumStyle = CellStyle(
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
        fontSize: 10,
      );
      final subtotalLabelStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
        fontColorHex: ExcelColor.fromHexString('#0F172A'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final subtotalNumStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
        fontColorHex: ExcelColor.fromHexString('#0F172A'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
      );
      final grandTotalLabelStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
        fontColorHex: ExcelColor.fromHexString('#78350F'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final grandTotalNumStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
        fontColorHex: ExcelColor.fromHexString('#78350F'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
      );

      // 1. Column Widths
      sheet.setColumnWidth(0, 30.0); // Item
      sheet.setColumnWidth(1, 16.0); // Rate for two sets
      sheet.setColumnWidth(2, 14.0); // Puducherry Students
      sheet.setColumnWidth(3, 16.0); // Puducherry Cost
      sheet.setColumnWidth(4, 14.0); // Karaikal Students
      sheet.setColumnWidth(5, 16.0); // Karaikal Cost
      sheet.setColumnWidth(6, 14.0); // Mahe Students
      sheet.setColumnWidth(7, 16.0); // Mahe Cost
      sheet.setColumnWidth(8, 14.0); // Yanam Students
      sheet.setColumnWidth(9, 16.0); // Yanam Cost
      sheet.setColumnWidth(10, 18.0); // Grand Total Cost

      // 2. Titles Block
      sheet.appendRow([
        TextCellValue(stmt.title.toUpperCase()),
        for (int i = 1; i < 11; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(0, 26.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
        CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 0),
      );
      for (int c = 0; c < 11; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
                .cellStyle =
            titleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'Directorate of School Education, Puducherry - Academic Year ${stmt.academicYearName}',
        ),
        TextCellValue(
          'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
        ),
        for (int i = 1; i < 11; i++) TextCellValue(''),
      ]);
      sheet.appendRow([]);
      sheet.setRowHeight(1, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
        CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 1),
      );
      for (int c = 0; c < 11; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
                .cellStyle =
            subTitleBg;
      }

      // Multi-level Header
      sheet.appendRow([
        TextCellValue(
          'Academic Session: ${stmt.academicYearName} • Scheme of Free Supply of Uniforms (Stitching Charges Statement)',
        ),
        for (int i = 1; i < 11; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(2, 18.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
        CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 2),
      );
      for (int c = 0; c < 11; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
                .cellStyle =
            noteBg;
      }

      sheet.appendRow([TextCellValue('')]); // Spacer
      sheet.setRowHeight(3, 8.0);

      // 3. Multi-level Header (Row 4 & Row 5)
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
      sheet.setRowHeight(4, 26.0);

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
      sheet.setRowHeight(5, 24.0);

      // Vertical merges for base & total columns
      for (var col in [0, 1, 10]) {
        sheet.merge(
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 4),
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 5),
        );
      }
      // Horizontal merges in Row 4 for regions
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 4),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 4),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: 4),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: 4),
      );

      // Style Header Cells
      for (int c = 0; c < 11; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
            .cellStyle = (c == 10)
            ? headerSummaryStyle
            : headerBaseStyle;
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5))
            .cellStyle = (c == 10)
            ? headerSummaryStyle
            : headerBaseStyle;
      }

      int curRowIdx = 6;

      for (var r in stmt.rows) {
        if (r.isSectionHeader) {
          sheet.appendRow([
            TextCellValue('  ${r.item}'),
            for (int i = 1; i < 11; i++) TextCellValue(''),
          ]);
          sheet.setRowHeight(curRowIdx, 22.0);
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
            CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: curRowIdx),
          );
          for (int c = 0; c < 11; c++) {
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: c,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                sectionBannerStyle;
          }
          curRowIdx++;
        } else {
          sheet.appendRow([
            TextCellValue(r.item),
            r.isSubtotal || r.isGrandTotal
                ? TextCellValue('—')
                : DoubleCellValue(
                    double.parse(r.rateForTwoSets.toStringAsFixed(2)),
                  ),
            IntCellValue(r.puducherryStudents),
            DoubleCellValue(double.parse(r.puducherryCost.toStringAsFixed(2))),
            IntCellValue(r.karaikalStudents),
            DoubleCellValue(double.parse(r.karaikalCost.toStringAsFixed(2))),
            IntCellValue(r.maheStudents),
            DoubleCellValue(double.parse(r.maheCost.toStringAsFixed(2))),
            IntCellValue(r.yanamStudents),
            DoubleCellValue(double.parse(r.yanamCost.toStringAsFixed(2))),
            DoubleCellValue(double.parse(r.grandTotalCost.toStringAsFixed(2))),
          ]);

          sheet.setRowHeight(
            curRowIdx,
            (r.isSubtotal || r.isGrandTotal) ? 22.0 : 20.0,
          );

          if (r.isGrandTotal) {
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: 0,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                grandTotalLabelStyle;
            for (int c = 1; c < 11; c++) {
              sheet
                      .cell(
                        CellIndex.indexByColumnRow(
                          columnIndex: c,
                          rowIndex: curRowIdx,
                        ),
                      )
                      .cellStyle =
                  grandTotalNumStyle;
            }
          } else if (r.isSubtotal) {
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: 0,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                subtotalLabelStyle;
            for (int c = 1; c < 11; c++) {
              sheet
                      .cell(
                        CellIndex.indexByColumnRow(
                          columnIndex: c,
                          rowIndex: curRowIdx,
                        ),
                      )
                      .cellStyle =
                  subtotalNumStyle;
            }
          } else {
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: 0,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                dataLabelStyle;
            for (int c = 1; c < 10; c++) {
              sheet
                      .cell(
                        CellIndex.indexByColumnRow(
                          columnIndex: c,
                          rowIndex: curRowIdx,
                        ),
                      )
                      .cellStyle =
                  dataNumStyle;
            }
            sheet
                    .cell(
                      CellIndex.indexByColumnRow(
                        columnIndex: 10,
                        rowIndex: curRowIdx,
                      ),
                    )
                    .cellStyle =
                subtotalNumStyle;
          }
          curRowIdx++;
        }
      }

      sheet.appendRow([TextCellValue('')]); // Spacer
      sheet.setRowHeight(curRowIdx, 10.0);
      curRowIdx++;

      // Endorsements
      sheet.appendRow([
        TextCellValue('Prepared by: Data Processing Officer'),
        TextCellValue(''),
        TextCellValue('Inspected by: Inspecting Officer'),
        TextCellValue(''),
        TextCellValue('Verified by: Superintendent (Tailoring Schemes)'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Director of School Education, Puducherry'),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      sheet.setRowHeight(curRowIdx, 22.0);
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

    final catSuffix = (categoryTab != null && categoryTab != 'ALL')
        ? '_$categoryTab'
        : '';

    return await saveExcelWithPicker(
      excel,
      'Stitching_Charges_Expenditure_Statement${catSuffix}_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Official Statutory Expenditure Sanction Statement Excel Generator (Separated OEBC & SC Worksheets)
  Future<String> generateOfficialSanctionReportExcel(
    SanctionReportResult reportResult, {
    String? categoryTab,
  }) async {
    final excel = Excel.createExcel();

    void buildStatementSheet(
      String sheetName,
      List<SanctionStatementData> statements, {
      SanctionItemRow? grandTotal,
    }) {
      final Sheet sheet = excel[sheetName];

      final titleBg = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 12,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final subTitleBg = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final noteBg = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
        fontColorHex: ExcelColor.fromHexString('#475569'),
        italic: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final headerBaseStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final headerSummaryStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
        fontColorHex: ExcelColor.white,
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final sectionBannerStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
        fontColorHex: ExcelColor.fromHexString('#0F172A'),
        bold: true,
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final dataLabelStyle = CellStyle(
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
        fontSize: 10,
      );
      final dataNumStyle = CellStyle(
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
        fontSize: 10,
      );
      final subtotalLabelStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
        fontColorHex: ExcelColor.fromHexString('#0F172A'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final subtotalNumStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
        fontColorHex: ExcelColor.fromHexString('#0F172A'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
      );
      final grandTotalLabelStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
        fontColorHex: ExcelColor.fromHexString('#78350F'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final grandTotalNumStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
        fontColorHex: ExcelColor.fromHexString('#78350F'),
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
      );

      // 1. Column Widths (22 Columns)
      sheet.setColumnWidth(0, 32.0); // Item
      sheet.setColumnWidth(1, 14.0); // Rate per metre

      sheet.setColumnWidth(2, 14.0); // Puducherry Req
      sheet.setColumnWidth(3, 14.0); // Puducherry Stock
      sheet.setColumnWidth(4, 14.0); // Puducherry Net Req
      sheet.setColumnWidth(5, 16.0); // Puducherry Cost

      sheet.setColumnWidth(6, 14.0); // Karaikal Req
      sheet.setColumnWidth(7, 14.0); // Karaikal Stock
      sheet.setColumnWidth(8, 14.0); // Karaikal Net Req
      sheet.setColumnWidth(9, 16.0); // Karaikal Cost

      sheet.setColumnWidth(10, 14.0); // Mahe Req
      sheet.setColumnWidth(11, 14.0); // Mahe Stock
      sheet.setColumnWidth(12, 14.0); // Mahe Net Req
      sheet.setColumnWidth(13, 16.0); // Mahe Cost

      sheet.setColumnWidth(14, 14.0); // Yanam Req
      sheet.setColumnWidth(15, 14.0); // Yanam Stock
      sheet.setColumnWidth(16, 14.0); // Yanam Net Req
      sheet.setColumnWidth(17, 16.0); // Yanam Cost

      sheet.setColumnWidth(18, 15.0); // Total Req
      sheet.setColumnWidth(19, 14.0); // Total Stock
      sheet.setColumnWidth(20, 15.0); // Total Net Req
      sheet.setColumnWidth(21, 18.0); // Total Cost

      // 2. Titles Block
      sheet.appendRow([
        TextCellValue('DIRECTORATE OF SCHOOL EDUCATION, PUDUCHERRY'),
        for (int i = 1; i < 22; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(0, 26.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
        CellIndex.indexByColumnRow(columnIndex: 21, rowIndex: 0),
      );
      for (int c = 0; c < 22; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
                .cellStyle =
            titleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'SCHEME OF FREE SUPPLY OF UNIFORMS • STATUTORY EXPENDITURE SANCTION',
        ),
        for (int i = 1; i < 22; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(1, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
        CellIndex.indexByColumnRow(columnIndex: 21, rowIndex: 1),
      );
      for (int c = 0; c < 22; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
                .cellStyle =
            subTitleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'ACADEMIC SESSION: ${reportResult.academicYearName} • MODE: ${reportResult.isActualMode ? "ACTUAL SANCTION" : "EXPECTED ESTIMATION"}',
        ),
        for (int i = 1; i < 22; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(2, 18.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
        CellIndex.indexByColumnRow(columnIndex: 21, rowIndex: 2),
      );
      for (int c = 0; c < 22; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
                .cellStyle =
            noteBg;
      }

      // Multi-level Header
      sheet.appendRow([TextCellValue('')]); // Spacer
      sheet.setRowHeight(3, 8.0);

      // 3. Multi-level Header (Row 4 & Row 5)
      sheet.appendRow([
        TextCellValue('Item'),
        TextCellValue('Rate per metre (Rs.)'),
        TextCellValue('Puducherry Region'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Karaikal Region'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Mahe Region'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Yanam Region'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Total Requirement & Cost'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      sheet.setRowHeight(4, 26.0);

      sheet.appendRow([
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock on hand'),
        TextCellValue('Net requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock on hand'),
        TextCellValue('Net requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock on hand'),
        TextCellValue('Net requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock on hand'),
        TextCellValue('Net requirement'),
        TextCellValue('Cost (Rs.)'),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock on hand'),
        TextCellValue('Net requirement'),
        TextCellValue('Total cost (Rs.)'),
      ]);
      sheet.setRowHeight(5, 24.0);

      // Vertical merges for base columns
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 5),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 5),
      );

      // Horizontal merges in Row 4 for regions & total
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 4),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: 4),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 13, rowIndex: 4),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 14, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 17, rowIndex: 4),
      );
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: 21, rowIndex: 4),
      );

      // Style Header Cells
      for (int c = 0; c < 22; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
            .cellStyle = (c >= 18)
            ? headerSummaryStyle
            : headerBaseStyle;
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5))
            .cellStyle = (c >= 18)
            ? headerSummaryStyle
            : headerBaseStyle;
      }

      int curRowIdx = 6;

      for (var stmt in statements) {
        sheet.appendRow([
          TextCellValue('  ${stmt.heading.toUpperCase()}'),
          for (int i = 1; i < 22; i++) TextCellValue(''),
        ]);
        sheet.setRowHeight(curRowIdx, 22.0);
        sheet.merge(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
          CellIndex.indexByColumnRow(columnIndex: 21, rowIndex: curRowIdx),
        );
        for (int c = 0; c < 22; c++) {
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              sectionBannerStyle;
        }
        curRowIdx++;

        for (var r in stmt.rows) {
          sheet.appendRow([
            TextCellValue(r.item),
            DoubleCellValue(double.parse(r.ratePerUnit.toStringAsFixed(2))),

            DoubleCellValue(double.parse(r.puducherryReq.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.puducherryStock.toStringAsFixed(1))),
            DoubleCellValue(
              double.parse(r.puducherryNetReq.toStringAsFixed(1)),
            ),
            DoubleCellValue(double.parse(r.puducherryCost.toStringAsFixed(2))),

            DoubleCellValue(double.parse(r.karaikalReq.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.karaikalStock.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.karaikalNetReq.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.karaikalCost.toStringAsFixed(2))),

            DoubleCellValue(double.parse(r.maheReq.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.maheStock.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.maheNetReq.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.maheCost.toStringAsFixed(2))),

            DoubleCellValue(double.parse(r.yanamReq.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.yanamStock.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.yanamNetReq.toStringAsFixed(1))),
            DoubleCellValue(double.parse(r.yanamCost.toStringAsFixed(2))),

            DoubleCellValue(
              double.parse(r.totalRequirement.toStringAsFixed(1)),
            ),
            DoubleCellValue(double.parse(r.totalStock.toStringAsFixed(1))),
            DoubleCellValue(
              double.parse(r.totalNetRequirement.toStringAsFixed(1)),
            ),
            DoubleCellValue(double.parse(r.totalCost.toStringAsFixed(2))),
          ]);
          sheet.setRowHeight(curRowIdx, 20.0);
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: 0,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              dataLabelStyle;
          for (int c = 1; c < 22; c++) {
            sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle = (c >= 18)
                ? subtotalNumStyle
                : dataNumStyle;
          }
          curRowIdx++;
        }

        // Subtotal Row
        final tot = stmt.totalRow;
        sheet.appendRow([
          TextCellValue(tot.item),
          TextCellValue('—'),

          DoubleCellValue(double.parse(tot.puducherryReq.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.puducherryStock.toStringAsFixed(1))),
          DoubleCellValue(
            double.parse(tot.puducherryNetReq.toStringAsFixed(1)),
          ),
          DoubleCellValue(double.parse(tot.puducherryCost.toStringAsFixed(2))),

          DoubleCellValue(double.parse(tot.karaikalReq.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.karaikalStock.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.karaikalNetReq.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.karaikalCost.toStringAsFixed(2))),

          DoubleCellValue(double.parse(tot.maheReq.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.maheStock.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.maheNetReq.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.maheCost.toStringAsFixed(2))),

          DoubleCellValue(double.parse(tot.yanamReq.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.yanamStock.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.yanamNetReq.toStringAsFixed(1))),
          DoubleCellValue(double.parse(tot.yanamCost.toStringAsFixed(2))),

          DoubleCellValue(
            double.parse(tot.totalRequirement.toStringAsFixed(1)),
          ),
          DoubleCellValue(double.parse(tot.totalStock.toStringAsFixed(1))),
          DoubleCellValue(
            double.parse(tot.totalNetRequirement.toStringAsFixed(1)),
          ),
          DoubleCellValue(double.parse(tot.totalCost.toStringAsFixed(2))),
        ]);
        sheet.setRowHeight(curRowIdx, 22.0);
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 0,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            subtotalLabelStyle;
        for (int c = 1; c < 22; c++) {
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              subtotalNumStyle;
        }
        curRowIdx++;

        sheet.appendRow([TextCellValue('')]); // Spacer
        sheet.setRowHeight(curRowIdx, 8.0);
        curRowIdx++;
      }

      if (grandTotal != null) {
        sheet.appendRow([
          TextCellValue(grandTotal.item.toUpperCase()),
          TextCellValue('—'),

          DoubleCellValue(
            double.parse(grandTotal.puducherryReq.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.puducherryStock.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.puducherryNetReq.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.puducherryCost.toStringAsFixed(2)),
          ),

          DoubleCellValue(
            double.parse(grandTotal.karaikalReq.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.karaikalStock.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.karaikalNetReq.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.karaikalCost.toStringAsFixed(2)),
          ),

          DoubleCellValue(double.parse(grandTotal.maheReq.toStringAsFixed(1))),
          DoubleCellValue(
            double.parse(grandTotal.maheStock.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.maheNetReq.toStringAsFixed(1)),
          ),
          DoubleCellValue(double.parse(grandTotal.maheCost.toStringAsFixed(2))),

          DoubleCellValue(double.parse(grandTotal.yanamReq.toStringAsFixed(1))),
          DoubleCellValue(
            double.parse(grandTotal.yanamStock.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.yanamNetReq.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.yanamCost.toStringAsFixed(2)),
          ),

          DoubleCellValue(
            double.parse(grandTotal.totalRequirement.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.totalStock.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.totalNetRequirement.toStringAsFixed(1)),
          ),
          DoubleCellValue(
            double.parse(grandTotal.totalCost.toStringAsFixed(2)),
          ),
        ]);
        sheet.setRowHeight(curRowIdx, 24.0);
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 0,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            grandTotalLabelStyle;
        for (int c = 1; c < 22; c++) {
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              grandTotalNumStyle;
        }
        curRowIdx++;
      }

      sheet.appendRow([TextCellValue('')]); // Spacer
      sheet.setRowHeight(curRowIdx, 10.0);
      curRowIdx++;

      // Official Endorsements
      sheet.appendRow([
        TextCellValue('Prepared by: Data Processing Officer'),
        TextCellValue(''),
        TextCellValue('Inspected by: Inspecting Officer'),
        TextCellValue(''),
        TextCellValue('Verified by: Superintendent (Uniform Schemes)'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Director of School Education, Puducherry'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      sheet.setRowHeight(curRowIdx, 22.0);
    }

    if (categoryTab == 'OEBC') {
      buildStatementSheet(
        'OEBC_Uniform_Sanction',
        [reportResult.oebcStatement1, reportResult.oebcStatement2],
        grandTotal: reportResult.oebcCombinedGrandTotalRow,
      );
    } else if (categoryTab == 'SC') {
      buildStatementSheet('SC_Uniform_Sanction', [
        reportResult.statement1,
        reportResult.statement2,
      ], grandTotal: reportResult.scCombinedGrandTotalRow);
    } else {
      buildStatementSheet(
        'OEBC_Uniform_Sanction',
        [reportResult.oebcStatement1, reportResult.oebcStatement2],
        grandTotal: reportResult.oebcCombinedGrandTotalRow,
      );
      buildStatementSheet('SC_Uniform_Sanction', [
        reportResult.statement1,
        reportResult.statement2,
      ], grandTotal: reportResult.scCombinedGrandTotalRow);
      buildStatementSheet(
        'Consolidated_Sanction',
        [
          reportResult.oebcStatement1,
          reportResult.oebcStatement2,
          reportResult.statement1,
          reportResult.statement2,
        ],
        grandTotal: reportResult.allCategoriesCombinedGrandTotalRow,
      );
    }

    if (excel.tables.keys.length > 1) {
      excel.delete('Sheet1');
    }

    final catSuffix = (categoryTab != null && categoryTab != 'ALL')
        ? '_$categoryTab'
        : '';

    return await saveExcelWithPicker(
      excel,
      'Uniform_Sanction_Expenditure_Statement${catSuffix}_${reportResult.academicYearName.replaceAll("-", "_")}.xlsx',
    );
  }

  // ---------------------------------------------------------------------------
  // 17. WAREHOUSE STOCK MANAGEMENT (TEMPLATE / IMPORT / EXPORT)
  // ---------------------------------------------------------------------------
  Future<String> generateWarehouseStockTemplate({
    required String schemeType, // 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'
    int? academicYearId,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = '${schemeType}_Warehouse_Stock_Template';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    List<Map<String, dynamic>> anyAy = [];
    if (academicYearId != null) {
      anyAy = await db.query(
        'academic_years',
        where: 'id = ?',
        whereArgs: [academicYearId],
        limit: 1,
      );
    }
    if (anyAy.isEmpty) {
      anyAy = await db.query(
        'academic_years',
        where: 'is_active = 1',
        limit: 1,
      );
    }
    if (anyAy.isEmpty) {
      anyAy = await db.query('academic_years', orderBy: 'id DESC', limit: 1);
    }
    final activeAyName = anyAy.isNotEmpty
        ? (anyAy.first['name'] as String? ?? '').trim()
        : '';
    final activeAyId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;

    final repo = WarehouseStockRepository();
    final items = await repo.getWarehouseStockSummary(
      academicYearId: activeAyId,
      schemeType: schemeType,
    );

    // Fetch existing entries to populate existing values per region if present
    final existingEntries = await db.query(
      'warehouse_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ?',
      whereArgs: [activeAyId, schemeType],
    );
    final Map<String, Map<String, dynamic>> stockMap = {};
    for (var entry in existingEntries) {
      final itId = entry['item_id'];
      final reg = (entry['region_name'] as String? ?? 'Puducherry')
          .toLowerCase()
          .trim();
      stockMap['${itId}_$reg'] = entry;
    }

    sheet.appendRow([
      TextCellValue('ACADEMIC_YEAR'),
      TextCellValue('REGION'),
      TextCellValue('ITEM_CODE'),
      TextCellValue('ITEM_NAME'),
      TextCellValue('CATEGORY_OR_CLASS'),
      TextCellValue('UNIT'),
      TextCellValue('OPENING_OLD_STOCK'),
      TextCellValue('NEW_INWARD_STOCK_RECEIVED'),
      TextCellValue('REMARKS'),
    ]);

    const regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    for (var item in items) {
      for (var reg in regions) {
        final key = '${item.itemId}_${reg.toLowerCase()}';
        final stock = stockMap[key];
        double opening = 0.0;
        double received = 0.0;
        String remarks = '';
        if (stock != null) {
          opening = (stock['opening_stock'] as num? ?? 0.0).toDouble();
          received = (stock['received_stock'] as num? ?? 0.0).toDouble();
          remarks = (stock['remarks'] as String?) ?? '';
        } else if (reg == 'Puducherry' &&
            item.openingStock > 0 &&
            existingEntries.isEmpty) {
          // Default initial stock to Puducherry if no regional records exist yet
          opening = item.openingStock;
          received = item.receivedStock;
          remarks = item.remarks ?? '';
        }

        sheet.appendRow([
          TextCellValue(activeAyName),
          TextCellValue(reg),
          TextCellValue(item.itemCode),
          TextCellValue(item.itemName),
          TextCellValue(item.itemCategoryOrClass),
          TextCellValue(item.specification),
          opening > 0 ? DoubleCellValue(opening) : TextCellValue(''),
          received > 0 ? DoubleCellValue(received) : TextCellValue(''),
          TextCellValue(remarks),
        ]);
      }
    }

    return await saveExcelWithPicker(
      excel,
      '${schemeType}_Warehouse_Stock_Template_${activeAyName.replaceAll("-", "_")}.xlsx',
    );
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
    final db = await _dbHelper.database;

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

      final headerRow = sheet.rows[0]
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();

      int regIdx = findColumnIndex(headerRow, [
        'REGION',
        'REGION_NAME',
        'REGION NAME',
        'ZONE',
        'ZONE_NAME',
        'ZONE NAME',
      ], fallback: -1);

      int codeIdx = findColumnIndex(headerRow, [
        'ITEM_CODE',
        'ITEM CODE',
        'NOTEBOOK_CODE',
        'NOTEBOOK CODE',
        'BOOK_CODE',
        'BOOK CODE',
        'GARMENT_CODE',
        'GARMENT CODE',
        'CODE',
      ], fallback: -1);

      int nameIdx = findColumnIndex(headerRow, [
        'ITEM_NAME',
        'ITEM NAME',
        'PRODUCT_NAME',
        'PRODUCT NAME',
        'NOTEBOOK_NAME',
        'NOTEBOOK NAME',
        'TEXTBOOK_TITLE',
        'TEXTBOOK TITLE',
        'GARMENT_NAME',
        'GARMENT NAME',
        'ITEMS',
        'NAME',
      ], fallback: -1);

      int openIdx = findColumnIndex(headerRow, [
        'OPENING_OLD_STOCK',
        'OPENING OLD STOCK',
        'OPENING OLD STOCK PREV YEAR',
        'OPENING_STOCK',
        'OPENING STOCK',
        'INITIAL_INHAND_STOCK',
        'INITIAL INHAND STOCK',
        'INHAND_STOCK',
        'INHAND STOCK',
        'OLD_STOCK',
        'OLD STOCK',
      ], fallback: -1);

      int inwardIdx = findColumnIndex(headerRow, [
        'NEW_INWARD_STOCK_RECEIVED',
        'NEW INWARD STOCK RECEIVED',
        'NEW_INWARD_RECEIVED',
        'NEW INWARD RECEIVED',
        'NEW_INWARD_STOCK',
        'NEW INWARD STOCK',
        'NEW INWARD RECEIVED STOCK',
        'NEW INWARD / RECEIVED STOCK',
        'RECEIVED_STOCK',
        'RECEIVED STOCK',
        'INWARD_QUANTITY',
        'INWARD QUANTITY',
        'QUANTITY',
      ], fallback: -1);

      int remarksIdx = findColumnIndex(headerRow, [
        'REMARKS',
        'REMARK',
        'NOTES',
        'NOTE',
      ], fallback: -1);

      // Safe fallbacks if headers were missing or custom
      if (codeIdx == -1) {
        codeIdx = (regIdx == 1) ? 2 : 1;
      }
      if (nameIdx == -1) {
        nameIdx = (codeIdx == 2) ? 3 : (codeIdx == 1 ? 2 : 3);
      }
      if (inwardIdx == -1) {
        inwardIdx = (openIdx == 6) ? 7 : 6;
      }

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;

        final code = row.length > codeIdx
            ? getCellValueString(row[codeIdx]).toUpperCase().trim()
            : '';
        final name = row.length > nameIdx
            ? getCellValueString(row[nameIdx]).toUpperCase().trim()
            : '';

        WarehouseStockItemModel? matchedItem =
            codeToItemMap[code] ?? nameToItemMap[name];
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
          errors.add(
            'Row ${i + 1}: Item Code "$code" / Name "$name" not found in $schemeType Catalog.',
          );
          continue;
        }

        try {
          final regionRaw = (regIdx != -1 && row.length > regIdx)
              ? getCellValueString(row[regIdx]).trim()
              : '';
          String resolvedRegion = 'Puducherry';
          int resolvedRegionId = 1;
          final lowerReg = regionRaw.toLowerCase();
          if (lowerReg.contains('karai')) {
            resolvedRegion = 'Karaikal';
            resolvedRegionId = 2;
          } else if (lowerReg.contains('mah')) {
            resolvedRegion = 'Mahe';
            resolvedRegionId = 3;
          } else if (lowerReg.contains('yan')) {
            resolvedRegion = 'Yanam';
            resolvedRegionId = 4;
          } else {
            resolvedRegion = 'Puducherry';
            resolvedRegionId = 1;
          }

          final inwardStockStr = (inwardIdx != -1 && row.length > inwardIdx)
              ? getCellValueString(row[inwardIdx]).replaceAll(',', '').trim()
              : '0';

          final inwardStock = double.tryParse(inwardStockStr) ?? 0.0;
          final remarks = (remarksIdx != -1 && row.length > remarksIdx)
              ? getCellValueString(row[remarksIdx]).trim()
              : null;

          // Check if custom opening stock was supplied in Excel
          double? excelOpening;
          if (openIdx != -1 && row.length > openIdx) {
            final openStr = getCellValueString(
              row[openIdx],
            ).replaceAll(',', '').trim();
            if (openStr.isNotEmpty) {
              excelOpening = double.tryParse(openStr);
            }
          }

          final existingStockRes = await db.query(
            'warehouse_stock_entries',
            where:
                'academic_year_id = ? AND scheme_type = ? AND item_id = ? AND LOWER(TRIM(region_name)) = LOWER(TRIM(?))',
            whereArgs: [
              academicYearId,
              schemeType,
              matchedItem.itemId,
              resolvedRegion,
            ],
          );
          final openingStock =
              excelOpening ??
              (existingStockRes.isNotEmpty
                  ? (existingStockRes.first['opening_stock'] as num? ?? 0.0)
                        .toDouble()
                  : (resolvedRegion == 'Puducherry'
                        ? matchedItem.openingStock
                        : 0.0));

          await repo.saveStockEntry(
            academicYearId: academicYearId,
            schemeType: schemeType,
            itemId: matchedItem.itemId,
            openingStock: openingStock,
            receivedStock: inwardStock,
            stockUnit: matchedItem.specification,
            regionName: resolvedRegion,
            regionId: resolvedRegionId,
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
    final ayRes = await db.query(
      'academic_years',
      where: 'id = ?',
      whereArgs: [academicYearId],
    );
    final ayName = ayRes.isNotEmpty
        ? (ayRes.first['name'] as String? ?? '').trim()
        : '';

    final repo = WarehouseStockRepository();
    final items = await repo.getWarehouseStockSummary(
      academicYearId: academicYearId,
      schemeType: schemeType,
    );

    // Fetch existing regional stock entries
    final existingEntries = await db.query(
      'warehouse_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ?',
      whereArgs: [academicYearId, schemeType],
    );
    final Map<String, Map<String, dynamic>> stockMap = {};
    for (var entry in existingEntries) {
      final itId = entry['item_id'];
      final reg = (entry['region_name'] as String? ?? 'Puducherry')
          .toLowerCase()
          .trim();
      stockMap['${itId}_$reg'] = entry;
    }

    final excel = Excel.createExcel();
    final sheetName = '${schemeType}_Stock_Ledger';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    const regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    if (schemeType == 'UNIFORM') {
      sheet.appendRow([
        TextCellValue('Academic Session'),
        TextCellValue('Region'),
        TextCellValue('Item Code'),
        TextCellValue('Product Name'),
        TextCellValue('Category / Type'),
        TextCellValue('Unit'),
        TextCellValue('Opening Old Stock'),
        TextCellValue('New Inward Received'),
        TextCellValue('Total Warehouse Available'),
        TextCellValue('School Demand (Units/Mtrs)'),
        TextCellValue('Distributed to Schools'),
        TextCellValue('Closing Stock Balance'),
        TextCellValue('Stock Status'),
        TextCellValue('Remarks'),
      ]);

      int rowNum = 1;
      for (var item in items) {
        for (var reg in regions) {
          rowNum++;
          final key = '${item.itemId}_${reg.toLowerCase()}';
          final stock = stockMap[key];
          double op = 0.0;
          double rec = 0.0;
          String rem = '';
          if (stock != null) {
            op = (stock['opening_stock'] as num? ?? 0.0).toDouble();
            rec = (stock['received_stock'] as num? ?? 0.0).toDouble();
            rem = (stock['remarks'] as String?) ?? '';
          } else if (reg == 'Puducherry' && existingEntries.isEmpty) {
            op = item.openingStock;
            rec = item.receivedStock;
            rem = item.remarks ?? '';
          }

          sheet.appendRow([
            TextCellValue(ayName),
            TextCellValue(reg),
            TextCellValue(item.itemCode),
            TextCellValue(item.itemName),
            TextCellValue(item.itemCategoryOrClass),
            TextCellValue(item.specification),
            DoubleCellValue(op),
            DoubleCellValue(rec),
            FormulaCellValue('G$rowNum+H$rowNum'),
            DoubleCellValue(
              item.isGarment ? item.neededMeters : item.neededStock.toDouble(),
            ),
            DoubleCellValue(item.distributedStock),
            FormulaCellValue('IF(I$rowNum-K$rowNum>0, I$rowNum-K$rowNum, 0)'),
            FormulaCellValue('IF(I$rowNum>0, "IN STOCK", "NO STOCK")'),
            TextCellValue(rem),
          ]);
        }
      }
    } else {
      sheet.appendRow([
        TextCellValue('Academic Session'),
        TextCellValue('Region'),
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

      int rowNum = 1;
      for (var item in items) {
        for (var reg in regions) {
          rowNum++;
          final key = '${item.itemId}_${reg.toLowerCase()}';
          final stock = stockMap[key];
          double op = 0.0;
          double rec = 0.0;
          String rem = '';
          if (stock != null) {
            op = (stock['opening_stock'] as num? ?? 0.0).toDouble();
            rec = (stock['received_stock'] as num? ?? 0.0).toDouble();
            rem = (stock['remarks'] as String?) ?? '';
          } else if (reg == 'Puducherry' && existingEntries.isEmpty) {
            op = item.openingStock;
            rec = item.receivedStock;
            rem = item.remarks ?? '';
          }

          sheet.appendRow([
            TextCellValue(ayName),
            TextCellValue(reg),
            TextCellValue(item.itemCode),
            TextCellValue(item.itemName),
            TextCellValue(item.itemCategoryOrClass),
            TextCellValue(item.specification),
            DoubleCellValue(op),
            DoubleCellValue(rec),
            FormulaCellValue('G$rowNum+H$rowNum'),
            DoubleCellValue(item.distributedStock),
            FormulaCellValue('IF(I$rowNum-J$rowNum>0, I$rowNum-J$rowNum, 0)'),
            FormulaCellValue('IF(I$rowNum>0, "IN STOCK", "NO STOCK")'),
            TextCellValue(rem),
          ]);
        }
      }
    }

    return await saveExcelWithPicker(
      excel,
      '${schemeType}_Warehouse_Stock_Ledger_${ayName.replaceAll("-", "_")}.xlsx',
    );
  }

  // ---------------------------------------------------------------------------
  // 18. ZONE HEAD STOCK & SCHOOL ALLOCATION EXCEL OPERATIONS
  // ---------------------------------------------------------------------------

  /// Generates template for allocating stock to Zone Heads
  Future<String> generateZoneHeadStockTemplate({
    required String schemeType,
    required int academicYearId,
    int? zoneId,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = '${schemeType}_Zone_Head_Allocation';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    final ayRes = await db.query(
      'academic_years',
      where: 'id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    final ayName = ayRes.isNotEmpty
        ? (ayRes.first['name'] as String? ?? '').trim()
        : '';

    final repo = ZoneHeadStockRepository();
    final allZones = await repo.getZoneHeads();
    List<ZoneHeadInfo> targetZones = [];
    if (zoneId != null) {
      targetZones = allZones.where((z) => z.zoneId == zoneId).toList();
    }
    if (targetZones.isEmpty) {
      targetZones = allZones;
    }

    sheet.appendRow([
      TextCellValue('ACADEMIC_YEAR'),
      TextCellValue('REGION'),
      TextCellValue('INSPECTING_OFFICER_STORE'),
      TextCellValue('S_NO'),
      TextCellValue('ITEM_CODE'),
      TextCellValue('ITEMS'),
      TextCellValue('UNIT'),
      TextCellValue('CURRENT_CUMULATIVE_RECEIVED'),
      TextCellValue('NEW_QUANTITY_ARRIVED'),
      TextCellValue('PREV_CARRYFORWARD_STOCK_ON_HAND'),
      TextCellValue('REMARKS'),
    ]);

    for (var z in targetZones) {
      final items = await repo.getZoneHeadStockSummary(
        academicYearId: academicYearId,
        schemeType: schemeType,
        zoneId: z.zoneId,
      );

      final storeOfficerDisplay = z.headName.isNotEmpty
          ? '${z.headName} (${z.headDesignation.isNotEmpty ? z.headDesignation : z.zoneName})'
          : z.zoneName;

      int sNo = 1;
      for (var item in items) {
        sheet.appendRow([
          TextCellValue(ayName),
          TextCellValue(z.regionName),
          TextCellValue(storeOfficerDisplay),
          IntCellValue(sNo++),
          TextCellValue(item.itemCode),
          TextCellValue(item.itemName),
          TextCellValue(item.unit),
          item.headAllocatedStock > 0
              ? DoubleCellValue(item.headAllocatedStock)
              : TextCellValue(''),
          TextCellValue(''), // User enters new delivery arrival quantity here!
          item.headOpeningStock > 0
              ? DoubleCellValue(item.headOpeningStock)
              : TextCellValue(''),
          TextCellValue(item.remarks ?? ''),
        ]);
      }
    }

    return await saveExcelWithPicker(
      excel,
      '${schemeType}_Zone_Head_Stock_Template_${ayName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Imports stock allocations to Zone Heads
  Future<ExcelImportResult> importZoneHeadStockFromExcel({
    required String filePath,
    required String schemeType,
    required int academicYearId,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final repo = ZoneHeadStockRepository();
    final db = await _dbHelper.database;

    final zones = await repo.getZoneHeads();
    final Map<String, int> zoneLookup = {};
    for (var z in zones) {
      zoneLookup[z.zoneCode.toUpperCase().trim()] = z.zoneId;
      zoneLookup[z.zoneName.toUpperCase().trim()] = z.zoneId;
      if (z.headName.isNotEmpty) {
        zoneLookup[z.headName.toUpperCase().trim()] = z.zoneId;
        zoneLookup['${z.zoneName} (${z.headName})'.toUpperCase().trim()] =
            z.zoneId;
        zoneLookup['${z.headName} (${z.headDesignation})'
                .toUpperCase()
                .trim()] =
            z.zoneId;
      }
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows[0]
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();

      int zoneIdx = findColumnIndex(headerRow, [
        'INSPECTING_OFFICER_STORE',
        'INSPECTING OFFICER STORE',
        'INSPECTING OFFICER & STORE',
        'ZONE_HEAD',
        'ZONE HEAD',
        'ZONE_NAME',
        'ZONE NAME',
        'ZONE_CODE',
        'ZONE CODE',
        'STORE',
        'HEAD_NAME',
        'HEAD NAME',
      ], fallback: 2);

      int itemCodeIdx = findColumnIndex(headerRow, [
        'ITEM_CODE',
        'ITEM CODE',
        'NOTEBOOK_CODE',
        'NOTEBOOK CODE',
        'BOOK_CODE',
        'BOOK CODE',
        'CODE',
      ], fallback: -1);

      int itemNameIdx = findColumnIndex(headerRow, [
        'ITEMS',
        'ITEM',
        'ITEM_NAME',
        'ITEM NAME',
        'PRODUCT_NAME',
        'PRODUCT NAME',
        'NOTEBOOK_NAME',
        'NOTEBOOK NAME',
        'TEXTBOOK_TITLE',
        'TEXTBOOK TITLE',
        'NAME',
      ], fallback: -1);

      int newQtyIdx = findColumnIndex(headerRow, [
        'NEW_QUANTITY_ARRIVED',
        'NEW QUANTITY ARRIVED',
        'NEW_QUANTITY',
        'NEW QUANTITY',
        'NEW_QTY',
        'NEW QTY',
      ], fallback: -1);

      int allocIdx = findColumnIndex(headerRow, [
        'QUANTITY_RECEIVED_DURING_SESSION_INWARD',
        'QUANTITY RECEIVED DURING SESSION INWARD',
        'QUANTITY_RECEIVED_DURING_SESSION',
        'QUANTITY RECEIVED DURING SESSION',
        'CURRENT_CUMULATIVE_RECEIVED',
        'CURRENT CUMULATIVE RECEIVED',
        'QUANTITY_RECEIVED',
        'QUANTITY RECEIVED',
        'ALLOCATED_STOCK_TO_HEAD',
        'ALLOCATED STOCK TO HEAD',
        'ALLOCATED_STOCK',
        'ALLOCATED STOCK',
        'QUANTITY',
      ], fallback: -1);

      int openIdx = findColumnIndex(headerRow, [
        'PREV_CARRYFORWARD_STOCK_ON_HAND',
        'PREV YEAR CARRYFORWARD STOCK ON HAND',
        'PREV_YEAR_CARRYFORWARD_STOCK_ON_HAND',
        'PREVIOUS_YEAR_CARRYFORWARD',
        'PREV_YEAR_CARRYFORWARD',
        'PREV YEAR CARRYFORWARD',
        'CARRYFORWARD_OLD_STOCK',
        'STOCK_ON_HAND',
        'OPENING_STOCK',
        'OPENING STOCK',
        'INHAND_STOCK',
        'OLD_STOCK',
        'OLD STOCK',
      ], fallback: -1);

      int remarksIdx = findColumnIndex(headerRow, [
        'REMARKS',
        'REMARK',
        'NOTES',
      ], fallback: -1);

      if (itemCodeIdx == -1) {
        itemCodeIdx = (itemNameIdx == 4) ? 5 : 4;
      }
      if (itemNameIdx == -1) {
        itemNameIdx = (itemCodeIdx == 5) ? 4 : 5;
      }
      if (allocIdx == -1) {
        allocIdx = 7;
      }

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;

        final rawZone = row.length > zoneIdx
            ? getCellValueString(row[zoneIdx]).toUpperCase().trim()
            : '';
        final iCode = row.length > itemCodeIdx
            ? getCellValueString(row[itemCodeIdx]).toUpperCase().trim()
            : '';
        final iName = (itemNameIdx != -1 && row.length > itemNameIdx)
            ? getCellValueString(row[itemNameIdx]).toUpperCase().trim()
            : '';

        int? zoneId = zoneLookup[rawZone];
        if (zoneId == null) {
          for (var entry in zoneLookup.entries) {
            if (rawZone.contains(entry.key) || entry.key.contains(rawZone)) {
              zoneId = entry.value;
              break;
            }
          }
        }

        if (zoneId == null) {
          failedCount++;
          errors.add('Row ${i + 1}: Store / Zone "$rawZone" not found.');
          continue;
        }

        // Find item ID by code first, then name
        int? itemId;
        if (schemeType == 'UNIFORM') {
          final res = await db.query(
            'uniform_items',
            where: 'UPPER(code) = ?',
            whereArgs: [iCode],
          );
          if (res.isNotEmpty) {
            itemId = res.first['id'] as int;
          } else if (iName.isNotEmpty) {
            final resName = await db.query(
              'uniform_items',
              where: 'UPPER(name) = ?',
              whereArgs: [iName],
            );
            if (resName.isNotEmpty) itemId = resName.first['id'] as int;
          }
        } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
          final res = await db.query(
            'textbooks',
            where: 'UPPER(code) = ?',
            whereArgs: [iCode],
          );
          if (res.isNotEmpty) {
            itemId = res.first['id'] as int;
          } else if (iName.isNotEmpty) {
            final resName = await db.query(
              'textbooks',
              where: 'UPPER(name) = ?',
              whereArgs: [iName],
            );
            if (resName.isNotEmpty) itemId = resName.first['id'] as int;
          }
        } else if (schemeType == 'NOTEBOOK') {
          final res = await db.query(
            'notebook_items',
            where: 'UPPER(code) = ?',
            whereArgs: [iCode],
          );
          if (res.isNotEmpty) {
            itemId = res.first['id'] as int;
          } else if (iName.isNotEmpty) {
            final resName = await db.query(
              'notebook_items',
              where: 'UPPER(name) = ?',
              whereArgs: [iName],
            );
            if (resName.isNotEmpty) itemId = resName.first['id'] as int;
          }
        }

        if (itemId == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Item Code "$iCode" / Item "$iName" not found in $schemeType catalog.',
          );
          continue;
        }

        try {
          // Fetch current cumulative inward stock in DB
          final existZh = await db.query(
            'zone_head_stock_entries',
            where:
                'academic_year_id = ? AND scheme_type = ? AND zone_id = ? AND item_id = ?',
            whereArgs: [academicYearId, schemeType, zoneId, itemId],
          );
          final currentInDb = existZh.isNotEmpty
              ? (existZh.first['allocated_stock'] as num? ?? 0.0).toDouble()
              : 0.0;

          // Check if newly arrived delivery quantity was entered
          double? newArrived;
          if (newQtyIdx != -1 && row.length > newQtyIdx) {
            final nStr = getCellValueString(
              row[newQtyIdx],
            ).replaceAll(',', '').trim();
            if (nStr.isNotEmpty) {
              newArrived = double.tryParse(nStr);
            }
          }

          double finalAllocated = currentInDb;
          if (newArrived != null && newArrived > 0) {
            // Auto add to DB: current cumulative + newly arrived lot
            finalAllocated = currentInDb + newArrived;
          } else if (allocIdx != -1 && row.length > allocIdx) {
            final allocStr = getCellValueString(row[allocIdx]).trim();
            if (allocStr.isNotEmpty) {
              finalAllocated =
                  double.tryParse(allocStr.replaceAll(',', '')) ?? currentInDb;
            }
          }

          final remarks = (remarksIdx != -1 && row.length > remarksIdx)
              ? getCellValueString(row[remarksIdx]).trim()
              : null;

          double? opening;
          if (openIdx != -1 && row.length > openIdx) {
            final openStr = getCellValueString(
              row[openIdx],
            ).replaceAll(',', '').trim();
            if (openStr.isNotEmpty) {
              opening = double.tryParse(openStr);
            }
          }

          await repo.saveHeadStockAllocation(
            academicYearId: academicYearId,
            schemeType: schemeType,
            zoneId: zoneId,
            itemId: itemId,
            allocatedStock: finalAllocated,
            openingStock: opening,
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

  /// Exports Zone Head stock summary to Excel
  Future<String> exportZoneHeadStockToExcel({
    required String schemeType,
    required int academicYearId,
    int? zoneId,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = '${schemeType}_Head_Stock_Ledger';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final db = await _dbHelper.database;
    final ayRes = await db.query(
      'academic_years',
      where: 'id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    final ayName = ayRes.isNotEmpty
        ? (ayRes.first['name'] as String? ?? '').trim()
        : '';

    final repo = ZoneHeadStockRepository();
    final allZones = await repo.getZoneHeads();
    final targetZones = zoneId != null
        ? allZones.where((z) => z.zoneId == zoneId).toList()
        : allZones;

    sheet.appendRow([
      TextCellValue('Academic Session'),
      TextCellValue('Region'),
      TextCellValue('Inspecting Officer & Store'),
      TextCellValue('S.No'),
      TextCellValue('Items'),
      TextCellValue('Item Code'),
      TextCellValue('Unit'),
      TextCellValue('Quantity Received During Session (Inward)'),
      TextCellValue('Prev Year Carryforward Stock on Hand'),
      TextCellValue('Total Stock Available in Store'),
      TextCellValue('Dispatched to Area Schools'),
      TextCellValue('Live Stock on Hand (Store Balance)'),
      TextCellValue('Remarks'),
    ]);

    for (var z in targetZones) {
      final items = await repo.getZoneHeadStockSummary(
        academicYearId: academicYearId,
        schemeType: schemeType,
        zoneId: z.zoneId,
      );

      final storeOfficerDisplay = z.headName.isNotEmpty
          ? '${z.headName} (${z.headDesignation.isNotEmpty ? z.headDesignation : z.zoneName})'
          : z.zoneName;

      int sNo = 1;
      for (var i in items) {
        sheet.appendRow([
          TextCellValue(ayName),
          TextCellValue(z.regionName),
          TextCellValue(storeOfficerDisplay),
          IntCellValue(sNo++),
          TextCellValue(i.itemName),
          TextCellValue(i.itemCode),
          TextCellValue(i.unit),
          DoubleCellValue(i.headAllocatedStock),
          DoubleCellValue(i.headOpeningStock),
          DoubleCellValue(i.totalAvailable),
          DoubleCellValue(i.distributedToSchools),
          DoubleCellValue(i.remainingBalance),
          TextCellValue(i.remarks ?? ''),
        ]);
      }
    }

    return await saveExcelWithPicker(
      excel,
      '${schemeType}_Head_Stock_Ledger_${ayName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Helper to fetch item code & name across schemes if not directly supplied
  Future<Map<String, String>> _fetchCatalogItemDetails({
    required dynamic db,
    required String schemeType,
    required int itemId,
  }) async {
    String code = '';
    String name = '';
    if (schemeType == 'UNIFORM') {
      final res = await db.query(
        'uniform_items',
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (res.isNotEmpty) {
        code = (res.first['code'] as String? ?? '').trim();
        name = (res.first['name'] as String? ?? '').trim();
      }
    } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
      final res = await db.query(
        'textbooks',
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (res.isNotEmpty) {
        code = (res.first['code'] as String? ?? '').trim();
        name = (res.first['name'] as String? ?? '').trim();
      }
    } else if (schemeType == 'NOTEBOOK') {
      final res = await db.query(
        'notebook_items',
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (res.isNotEmpty) {
        code = (res.first['code'] as String? ?? '').trim();
        name = (res.first['name'] as String? ?? '').trim();
      }
    }
    return {'code': code, 'name': name};
  }

  /// Generates template for allocating stock to individual schools under a Zone Head (or All Zones / All Items)
  Future<String> generateSchoolStockAllocationTemplate({
    required String schemeType,
    required int academicYearId,
    int? zoneId,
    int? itemId,
    double headAvailableStock = 0.0,
    String? itemCode,
    String? itemName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'School_Stock_Allocation';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final repo = ZoneHeadStockRepository();
    final schools = await repo.getSchoolAllocationList(
      academicYearId: academicYearId,
      schemeType: schemeType,
      zoneId: zoneId,
      itemId: itemId,
    );

    final db = await _dbHelper.database;
    final ayRes = await db.query(
      'academic_years',
      where: 'id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    final ayName = ayRes.isNotEmpty
        ? (ayRes.first['name'] as String? ?? '').trim()
        : '';

    // Ensure item code and name are resolved if single item selected
    String resolvedCode = (itemCode ?? '').trim();
    String resolvedName = (itemName ?? '').trim();
    if (itemId != null && (resolvedCode.isEmpty || resolvedName.isEmpty)) {
      final details = await _fetchCatalogItemDetails(
        db: db,
        schemeType: schemeType,
        itemId: itemId,
      );
      if (resolvedCode.isEmpty) resolvedCode = details['code'] ?? '';
      if (resolvedName.isEmpty) resolvedName = details['name'] ?? '';
    }

    sheet.appendRow([
      TextCellValue('ACADEMIC_YEAR'),
      TextCellValue('ZONE_HEAD'),
      TextCellValue('ITEM_CODE'),
      TextCellValue('ITEM_NAME'),
      TextCellValue('HEAD_AVAILABLE_STOCK'),
      TextCellValue('UDISE_CODE'),
      TextCellValue('SCHOOL_NAME'),
      TextCellValue('STUDENT_COUNT'),
      TextCellValue('GROSS_DEMAND'),
      TextCellValue('PREVIOUS_YEAR_CARRYFORWARD'),
      TextCellValue('NET_REQUIREMENT'),
      TextCellValue('PREVIOUSLY_GIVEN'),
      TextCellValue('NEW_QUANTITY_TO_ISSUE'),
    ]);

    for (var s in schools) {
      final rowItemCode = s.itemCode.isNotEmpty ? s.itemCode : resolvedCode;
      final rowItemName = s.itemName.isNotEmpty ? s.itemName : resolvedName;

      sheet.appendRow([
        TextCellValue(ayName),
        TextCellValue(s.zoneName),
        TextCellValue(rowItemCode),
        TextCellValue(rowItemName),
        headAvailableStock > 0
            ? DoubleCellValue(headAvailableStock)
            : TextCellValue(''),
        TextCellValue(s.udiseCode),
        TextCellValue(s.schoolName),
        s.studentCount > 0 ? IntCellValue(s.studentCount) : TextCellValue(''),
        s.grossDemand > 0
            ? DoubleCellValue(s.grossDemand)
            : DoubleCellValue(0.0),
        s.carryforwardOldStock > 0
            ? DoubleCellValue(s.carryforwardOldStock)
            : DoubleCellValue(0.0),
        s.netRequirement > 0
            ? DoubleCellValue(s.netRequirement)
            : DoubleCellValue(0.0),
        s.previouslyGiven > 0
            ? DoubleCellValue(s.previouslyGiven)
            : DoubleCellValue(0.0),
        TextCellValue(''), // User types new issue quantity here!
      ]);
    }

    final safeItemName = resolvedName
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final itemPrefix = itemId == null
        ? 'All_Items_'
        : (safeItemName.isNotEmpty ? '${safeItemName}_' : '');
    final zonePrefix = zoneId == null ? 'All_Zones' : 'Zone_$zoneId';

    return await saveExcelWithPicker(
      excel,
      '${schemeType}_${itemPrefix}School_Stock_Template_${zonePrefix}_${ayName.replaceAll("-", "_")}.xlsx',
    );
  }

  /// Imports school stock allocations with validation against Head's available balance
  Future<ExcelImportResult> importSchoolStockAllocationFromExcel({
    required String filePath,
    required String schemeType,
    required int academicYearId,
    int? zoneId,
    int? itemId,
    double headAvailableStock = 0.0,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final repo = ZoneHeadStockRepository();
    final db = await _dbHelper.database;

    // Fetch expected item code & name for cross-check validation if single item
    String expectedCode = '';
    String expectedName = '';
    if (itemId != null) {
      final expectedItem = await _fetchCatalogItemDetails(
        db: db,
        schemeType: schemeType,
        itemId: itemId,
      );
      expectedCode = (expectedItem['code'] ?? '').trim().toUpperCase();
      expectedName = (expectedItem['name'] ?? '').trim();
    }

    // Catalog mapping for resolving item by code or name
    final Map<String, int> codeToItemId = {};
    final Map<String, int> nameToItemId = {};
    if (schemeType == 'UNIFORM') {
      final items = await db.query('uniform_items');
      for (var it in items) {
        codeToItemId[(it['code'] as String? ?? '').trim().toUpperCase()] =
            it['id'] as int;
        nameToItemId[(it['name'] as String? ?? '').trim().toUpperCase()] =
            it['id'] as int;
      }
    } else if (schemeType == 'NCERT' || schemeType == 'SAMACHEER') {
      final items = await db.query('textbooks');
      for (var it in items) {
        codeToItemId[(it['code'] as String? ?? '').trim().toUpperCase()] =
            it['id'] as int;
        nameToItemId[(it['name'] as String? ?? '').trim().toUpperCase()] =
            it['id'] as int;
      }
    } else if (schemeType == 'NOTEBOOK') {
      final items = await db.query('notebook_items');
      for (var it in items) {
        codeToItemId[(it['code'] as String? ?? '').trim().toUpperCase()] =
            it['id'] as int;
        nameToItemId[(it['name'] as String? ?? '').trim().toUpperCase()] =
            it['id'] as int;
      }
    }

    // Get school mapping (all schools or zone schools)
    final schoolsList = zoneId != null
        ? await db.query('schools', where: 'zone_id = ?', whereArgs: [zoneId])
        : await db.query('schools');
    final Map<String, Map<String, dynamic>> udiseToSchool = {
      for (var s in schoolsList)
        (s['udise_code'] as String? ?? '').trim().toUpperCase(): s,
    };

    // Group allocations by: '${zoneId}_${itemId}' -> Map<schoolId, quantity>
    final Map<String, Map<int, double>> groupedAllocations = {};
    // Group carryforward old stocks by: '${zoneId}_${itemId}' -> Map<schoolId, oldStock>
    final Map<String, Map<int, double>> groupedOldStocks = {};

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerRow = sheet.rows[0]
          .map((c) => getCellValueString(c).toUpperCase().trim())
          .toList();

      int udiseIdx = findColumnIndex(headerRow, [
        'UDISE_CODE',
        'UDISE CODE',
        'UDISE',
        'SCHOOL_UDISE',
        'SCHOOL UDISE',
      ], fallback: -1);
      if (udiseIdx == -1) {
        udiseIdx = 4;
      }

      int itemCodeIdx = findColumnIndex(headerRow, [
        'ITEM_CODE',
        'ITEM CODE',
        'NOTEBOOK_CODE',
        'NOTEBOOK CODE',
        'BOOK_CODE',
        'BOOK CODE',
        'CODE',
      ], fallback: -1);

      int itemNameIdx = findColumnIndex(headerRow, [
        'ITEM_NAME',
        'ITEM NAME',
        'PRODUCT_NAME',
        'PRODUCT NAME',
        'NOTEBOOK_NAME',
        'NOTEBOOK NAME',
        'TEXTBOOK_TITLE',
        'TEXTBOOK TITLE',
        'NAME',
      ], fallback: -1);

      int prevIdx = findColumnIndex(headerRow, [
        'PREVIOUSLY_GIVEN',
        'PREVIOUSLY GIVEN',
        'PREV_GIVEN',
        'PREV GIVEN',
        'PREVIOUS_ISSUE',
      ], fallback: -1);

      int newQtyIdx = findColumnIndex(headerRow, [
        'NEW_QUANTITY_TO_ISSUE',
        'NEW QUANTITY TO ISSUE',
        'DISTRIBUTED_STOCK_QTY',
        'DISTRIBUTED STOCK QTY',
        'DISTRIBUTED_QTY',
        'DISTRIBUTED QTY',
        'NEW_QUANTITY',
        'NEW QUANTITY',
        'NEW_QTY',
        'NEW QTY',
      ], fallback: -1);

      int carryforwardIdx = findColumnIndex(headerRow, [
        'PREVIOUS_YEAR_CARRYFORWARD',
        'PREVIOUS YEAR CARRYFORWARD',
        'PREV_YEAR_CARRYFORWARD',
        'PREV YEAR CARRYFORWARD',
        'CARRYFORWARD_OLD_STOCK',
        'OLD_STOCK_CARRYFORWARD',
        'CARRYFORWARD',
        'OLD_STOCK',
        'OLD STOCK',
      ], fallback: -1);

      // Item code validation safeguard if specific item was selected
      if (itemId != null && itemCodeIdx != -1 && expectedCode.isNotEmpty) {
        for (int i = 1; i < sheet.rows.length; i++) {
          final row = sheet.rows[i];
          if (row.isEmpty || row.every((c) => c == null || c.value == null))
            continue;
          if (row.length > itemCodeIdx) {
            final rowCode = getCellValueString(
              row[itemCodeIdx],
            ).trim().toUpperCase();
            if (rowCode.isNotEmpty && rowCode != expectedCode) {
              return ExcelImportResult(
                totalRowsProcessed: 0,
                rowsInsertedOrUpdated: 0,
                rowsFailed: 1,
                errorMessages: [
                  'MISMATCHED ITEM TEMPLATE: Uploaded sheet is for Item Code "$rowCode", but currently selected item is "$expectedName" ($expectedCode). Please select the correct item before importing.',
                ],
              );
            }
          }
          break; // Checking first valid row is sufficient
        }
      }

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null))
          continue;
        totalProcessed++;

        final udise = row.length > udiseIdx
            ? getCellValueString(row[udiseIdx]).trim().toUpperCase()
            : '';
        final school = udiseToSchool[udise];
        if (school == null) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: UDISE Code "$udise" not found in selected Zone/Region.',
          );
          continue;
        }

        final schoolId = school['id'] as int;
        final targetZoneId = (school['zone_id'] as int? ?? (zoneId ?? 0));

        // Resolve item for this row
        int targetItemId = itemId ?? 0;
        if (targetItemId == 0) {
          if (itemCodeIdx != -1 && row.length > itemCodeIdx) {
            final rowCode = getCellValueString(
              row[itemCodeIdx],
            ).trim().toUpperCase();
            targetItemId = codeToItemId[rowCode] ?? 0;
          }
          if (targetItemId == 0 &&
              itemNameIdx != -1 &&
              row.length > itemNameIdx) {
            final rowName = getCellValueString(
              row[itemNameIdx],
            ).trim().toUpperCase();
            targetItemId = nameToItemId[rowName] ?? 0;
          }
        }

        if (targetItemId == 0) {
          failedCount++;
          errors.add(
            'Row ${i + 1}: Could not determine Item for UDISE "$udise".',
          );
          continue;
        }

        double prevGiven = 0.0;
        if (prevIdx != -1 && row.length > prevIdx) {
          final pStr = getCellValueString(
            row[prevIdx],
          ).replaceAll(',', '').trim();
          prevGiven = double.tryParse(pStr) ?? 0.0;
        }

        final newQtyStr = (newQtyIdx != -1 && row.length > newQtyIdx)
            ? getCellValueString(row[newQtyIdx]).replaceAll(',', '').trim()
            : '';

        double effectiveQty = prevGiven;
        if (newQtyStr.isNotEmpty) {
          final parsedNew = double.tryParse(newQtyStr);
          if (parsedNew != null && parsedNew >= 0) {
            effectiveQty = prevGiven + parsedNew;
          }
        }

        final groupKey = '${targetZoneId}_$targetItemId';
        groupedAllocations.putIfAbsent(groupKey, () => {})[schoolId] =
            effectiveQty;

        // Carryforward Old Stock extraction
        if (carryforwardIdx != -1 && row.length > carryforwardIdx) {
          final cfStr = getCellValueString(
            row[carryforwardIdx],
          ).replaceAll(',', '').trim();
          final parsedCf = double.tryParse(cfStr);
          if (parsedCf != null && parsedCf >= 0) {
            groupedOldStocks.putIfAbsent(groupKey, () => {})[schoolId] =
                parsedCf;
          }
        }
      }
    }

    // Process each (zoneId, itemId) group
    for (var entry in groupedAllocations.entries) {
      final parts = entry.key.split('_');
      final grpZoneId = int.parse(parts[0]);
      final grpItemId = int.parse(parts[1]);
      final schoolQuantities = entry.value;
      final schoolOldStocks = groupedOldStocks[entry.key];

      // Calculate head available stock for this zone & item
      double availStock = headAvailableStock;
      if (availStock <= 0 || zoneId == null || itemId == null) {
        final zhRes = await db.query(
          'zone_head_stock_entries',
          where:
              'academic_year_id = ? AND scheme_type = ? AND zone_id = ? AND item_id = ?',
          whereArgs: [academicYearId, schemeType, grpZoneId, grpItemId],
        );
        if (zhRes.isNotEmpty) {
          final open = (zhRes.first['opening_stock'] as num? ?? 0.0).toDouble();
          final alloc = (zhRes.first['allocated_stock'] as num? ?? 0.0)
              .toDouble();
          availStock = open + alloc;
        }
      }

      double totalGroupEntered = 0.0;
      for (var q in schoolQuantities.values) {
        totalGroupEntered += q;
      }

      if (availStock > 0 && totalGroupEntered > (availStock + 0.01)) {
        errors.add(
          'Zone $grpZoneId Item $grpItemId: Total allocated ($totalGroupEntered) exceeds Head available ($availStock).',
        );
        failedCount += schoolQuantities.length;
        continue;
      }

      try {
        await repo.saveSchoolAllocationsBatch(
          academicYearId: academicYearId,
          schemeType: schemeType,
          zoneId: grpZoneId,
          itemId: grpItemId,
          schoolQuantities: schoolQuantities,
          schoolOldStocks: schoolOldStocks,
          headAvailableStock: availStock,
        );
        successCount += schoolQuantities.length;
      } catch (e) {
        failedCount += schoolQuantities.length;
        errors.add('Batch save failed for Zone $grpZoneId Item $grpItemId: $e');
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  /// Exports school allocation list for a specific Zone Head & Item to Excel (or All Zones / All Items)
  Future<String> exportSchoolStockAllocationToExcel({
    required String schemeType,
    required int academicYearId,
    int? zoneId,
    int? itemId,
    String? itemCode,
    String? itemName,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'School_Stock_Distribution';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    final repo = ZoneHeadStockRepository();
    final schools = await repo.getSchoolAllocationList(
      academicYearId: academicYearId,
      schemeType: schemeType,
      zoneId: zoneId,
      itemId: itemId,
    );

    final db = await _dbHelper.database;
    final ayRes = await db.query(
      'academic_years',
      where: 'id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    final ayName = ayRes.isNotEmpty
        ? (ayRes.first['name'] as String? ?? '').trim()
        : '';

    // Ensure item code and name are resolved if single item
    String resolvedCode = (itemCode ?? '').trim();
    String resolvedName = (itemName ?? '').trim();
    if (itemId != null && (resolvedCode.isEmpty || resolvedName.isEmpty)) {
      final details = await _fetchCatalogItemDetails(
        db: db,
        schemeType: schemeType,
        itemId: itemId,
      );
      if (resolvedCode.isEmpty) resolvedCode = details['code'] ?? '';
      if (resolvedName.isEmpty) resolvedName = details['name'] ?? '';
    }

    sheet.appendRow([
      TextCellValue('Academic Session'),
      TextCellValue('Zone Name'),
      TextCellValue('Item Code'),
      TextCellValue('Item Name'),
      TextCellValue('UDISE Code'),
      TextCellValue('School Name'),
      TextCellValue('Student Census'),
      TextCellValue('Gross Demand'),
      TextCellValue('Previous Year Carryforward'),
      TextCellValue('Net Requirement'),
      TextCellValue('Distributed Stock Qty'),
      TextCellValue('Status'),
    ]);

    for (var s in schools) {
      final rowItemCode = s.itemCode.isNotEmpty ? s.itemCode : resolvedCode;
      final rowItemName = s.itemName.isNotEmpty ? s.itemName : resolvedName;

      sheet.appendRow([
        TextCellValue(ayName),
        TextCellValue(s.zoneName),
        TextCellValue(rowItemCode),
        TextCellValue(rowItemName),
        TextCellValue(s.udiseCode),
        TextCellValue(s.schoolName),
        IntCellValue(s.studentCount),
        DoubleCellValue(s.grossDemand),
        DoubleCellValue(s.carryforwardOldStock),
        DoubleCellValue(s.netRequirement),
        DoubleCellValue(s.previouslyGiven),
        TextCellValue(s.status),
      ]);
    }

    final safeItemName = resolvedName
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final itemPrefix = itemId == null
        ? 'All_Items_'
        : (safeItemName.isNotEmpty ? '${safeItemName}_' : '');
    final zonePrefix = zoneId == null ? 'All_Zones' : 'Zone_$zoneId';

    return await saveExcelWithPicker(
      excel,
      '${schemeType}_${itemPrefix}School_Stock_Report_$zonePrefix.xlsx',
    );
  }

  /// Official School-wise Student Population & Demographic Census Excel Generator
  /// Supports granular filtering by Academic Year, Class, Region, Zone, School, Management Type, and Scheme
  /// Includes multi-tier headers, Zonal groupings with Inspecting Officer details, Zonal Subtotals, and State Grand Total
  Future<String> generateStudentDemographicCensusExcel({
    required int academicYearId,
    required String academicYearName,
    String selectedClass = 'All Classes',
    String selectedRegion = 'All Regions',
    String selectedZone = 'All Zones',
    String selectedSchool = 'All Schools',
    String selectedMgmtType = 'All Management Types',
    String selectedGender = 'All Genders',
    String selectedCaste = 'All Castes',
    String selectedScheme = 'All Schemes',
  }) async {
    final db = await DatabaseHelper.instance.database;

    // 1. Build Class Filter SQL
    String classWhere = '';
    final List<dynamic> classArgs = [];
    if (selectedClass != 'All Classes' && selectedClass.isNotEmpty) {
      final cfLower = selectedClass.toLowerCase();
      if (cfLower.contains('pre-primary') ||
          (cfLower.contains('lkg') && cfLower.contains('ukg'))) {
        classWhere =
            " AND (LOWER(cl.name) LIKE '%lkg%' OR LOWER(cl.name) LIKE '%ukg%')";
      } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
        classWhere = " AND (cl.display_order BETWEEN 3 AND 7)";
      } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
        classWhere = " AND (cl.display_order BETWEEN 8 AND 10)";
      } else if (cfLower.contains('elementary') ||
          cfLower.contains('i to viii')) {
        classWhere = " AND (cl.display_order BETWEEN 3 AND 10)";
      } else if (cfLower.contains('secondary (ix & x)') ||
          cfLower == 'secondary') {
        classWhere = " AND (cl.display_order BETWEEN 11 AND 12)";
      } else if (cfLower.contains('higher sec') ||
          cfLower.contains('xi & xii')) {
        classWhere = " AND (cl.display_order BETWEEN 13 AND 16)";
      } else {
        classWhere = ' AND LOWER(cl.name) = ?';
        classArgs.add(selectedClass.toLowerCase());
      }
    }

    // 2. Build School & Region/Zone Filters SQL
    String schoolWhere = '';
    final List<dynamic> schoolArgs = [];
    if (selectedRegion != 'All Regions' && selectedRegion.isNotEmpty) {
      schoolWhere += ' AND r.name = ?';
      schoolArgs.add(selectedRegion);
    }
    if (selectedZone != 'All Zones' && selectedZone.isNotEmpty) {
      schoolWhere += ' AND z.name = ?';
      schoolArgs.add(selectedZone);
    }
    if (selectedSchool != 'All Schools' && selectedSchool.isNotEmpty) {
      schoolWhere += ' AND s.name = ?';
      schoolArgs.add(selectedSchool);
    }
    if (selectedMgmtType != 'All Management Types' &&
        selectedMgmtType.isNotEmpty) {
      if (selectedMgmtType.contains('Aided')) {
        schoolWhere +=
            " AND (s.management_type = 'Government-Aided' OR s.management_type = 'Govt Aided')";
      } else {
        schoolWhere += ' AND s.management_type = ?';
        schoolArgs.add(selectedMgmtType);
      }
    }

    // 3. Build Scheme Filter SQL
    String schemeWhere = '';
    if (selectedScheme != 'All Schemes' && selectedScheme.isNotEmpty) {
      final sfLower = selectedScheme.toLowerCase();
      if (sfLower.contains('uniform')) {
        schemeWhere = ''' AND COALESCE(sbs.uniform_enabled, 1) = 1 
          AND (sbs.uniform_classes IS NULL OR sbs.uniform_classes = '' OR LOWER(sbs.uniform_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.uniform_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('ncert')) {
        schemeWhere = ''' AND COALESCE(sbs.ncert_enabled, 1) = 1 
          AND (r.name IN ('MAHE', 'YANAM', 'PY002', 'PY003') OR cl.display_order >= 13)
          AND (sbs.ncert_classes IS NULL OR sbs.ncert_classes = '' OR LOWER(sbs.ncert_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.ncert_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('samacheer')) {
        schemeWhere = ''' AND COALESCE(sbs.samacheer_enabled, 1) = 1 
          AND r.name NOT IN ('MAHE', 'YANAM', 'PY002', 'PY003') AND cl.display_order BETWEEN 3 AND 12
          AND (sbs.samacheer_classes IS NULL OR sbs.samacheer_classes = '' OR LOWER(sbs.samacheer_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.samacheer_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('shoe') || sfLower.contains('bag')) {
        schemeWhere = ''' AND COALESCE(sbs.uniform_enabled, 1) = 1 
          AND (sbs.uniform_classes IS NULL OR sbs.uniform_classes = '' OR LOWER(sbs.uniform_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.uniform_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('exercise')) {
        schemeWhere =
            ''' AND (COALESCE(sbs.exercise_notebook_enabled, 1) = 1 OR COALESCE(sbs.notebook_enabled, 1) = 1) 
          AND cl.display_order BETWEEN 3 AND 16
          AND (sbs.exercise_notebook_classes IS NULL OR sbs.exercise_notebook_classes = '' OR LOWER(sbs.exercise_notebook_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.exercise_notebook_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      } else if (sfLower.contains('cursive')) {
        schemeWhere = ''' AND COALESCE(sbs.cursive_notebook_enabled, 1) = 1 
          AND cl.display_order BETWEEN 3 AND 7
          AND (sbs.cursive_notebook_classes IS NULL OR sbs.cursive_notebook_classes = '' OR LOWER(sbs.cursive_notebook_classes) = 'all' 
               OR instr(',' || REPLACE(LOWER(sbs.cursive_notebook_classes), ', ', ',') || ',', ',' || LOWER(cl.name) || ',') > 0)''';
      }
    }

    // 4. Fetch Schools matching scope
    final schoolQuery =
        '''
      SELECT s.id as school_id, s.name as school_name, s.udise_code, s.management_type,
             z.id as zone_id, z.name as zone_name, COALESCE(z.head_name, '') as zone_head_name,
             COALESCE(z.head_designation, '') as zone_head_designation, r.name as region_name
      FROM schools s
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      WHERE 1=1 $schoolWhere
      ORDER BY z.id ASC, s.udise_code ASC, s.name ASC
    ''';
    final schoolRows = await db.rawQuery(schoolQuery, schoolArgs);

    // 5. Fetch Student Counts per School
    final censusQuery =
        '''
      SELECT sc.school_id,
             SUM(CASE WHEN cc.code = 'SC' THEN csc.boys_count ELSE 0 END) as sc_boys,
             SUM(CASE WHEN cc.code = 'SC' THEN csc.girls_count ELSE 0 END) as sc_girls,
             SUM(CASE WHEN cc.code = 'OEBC' THEN csc.boys_count ELSE 0 END) as oebc_boys,
             SUM(CASE WHEN cc.code = 'OEBC' THEN csc.girls_count ELSE 0 END) as oebc_girls,
             SUM(csc.boys_count) as total_boys,
             SUM(csc.girls_count) as total_girls
      FROM student_counts sc
      JOIN schools s ON sc.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      JOIN class_levels cl ON sc.class_level_id = cl.id
      LEFT JOIN caste_student_counts csc ON csc.student_count_id = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      WHERE sc.academic_year_id = ? $classWhere $schoolWhere $schemeWhere
      GROUP BY sc.school_id
    ''';
    final List<dynamic> censusArgs = [
      academicYearId,
      ...classArgs,
      ...schoolArgs,
    ];
    final censusRows = await db.rawQuery(censusQuery, censusArgs);

    final Map<int, Map<String, int>> countBySchool = {};
    for (var row in censusRows) {
      final sId = row['school_id'] as int;
      countBySchool[sId] = {
        'sc_boys': (row['sc_boys'] as num?)?.toInt() ?? 0,
        'sc_girls': (row['sc_girls'] as num?)?.toInt() ?? 0,
        'oebc_boys': (row['oebc_boys'] as num?)?.toInt() ?? 0,
        'oebc_girls': (row['oebc_girls'] as num?)?.toInt() ?? 0,
        'total_boys': (row['total_boys'] as num?)?.toInt() ?? 0,
        'total_girls': (row['total_girls'] as num?)?.toInt() ?? 0,
      };
    }

    // 6. Group Schools by Zone
    final Map<int, List<Map<String, dynamic>>> schoolsByZone = {};
    for (var s in schoolRows) {
      final zId = s['zone_id'] as int;
      schoolsByZone.putIfAbsent(zId, () => []).add(s);
    }

    // 7. Initialize Excel Workbook
    final excel = Excel.createExcel();
    final sheet = excel['Student_Census_Statement'];

    // Determine included columns
    final bool incSC =
        selectedCaste == 'All Castes' || selectedCaste.toUpperCase() == 'SC';
    final bool incOEBC =
        selectedCaste == 'All Castes' ||
        selectedCaste.toUpperCase().contains('OEBC') ||
        selectedCaste.toUpperCase().contains('OBC');
    final bool incBoys =
        selectedGender == 'All Genders' ||
        selectedGender.toLowerCase() == 'boys';
    final bool incGirls =
        selectedGender == 'All Genders' ||
        selectedGender.toLowerCase() == 'girls';

    final int baseColCount = 5;
    sheet.setColumnWidth(0, 6.0);
    sheet.setColumnWidth(1, 24.0);
    sheet.setColumnWidth(2, 18.0);
    sheet.setColumnWidth(3, 16.0);
    sheet.setColumnWidth(4, 38.0);

    int colCursor = baseColCount;

    // SC columns
    int scStartCol = colCursor;
    int scColCount = 0;
    if (incSC) {
      if (incBoys) {
        sheet.setColumnWidth(colCursor++, 10.0);
        scColCount++;
      }
      if (incGirls) {
        sheet.setColumnWidth(colCursor++, 10.0);
        scColCount++;
      }
      sheet.setColumnWidth(colCursor++, 11.0);
      scColCount++;
    }

    // OEBC columns
    int oebcStartCol = colCursor;
    int oebcColCount = 0;
    if (incOEBC) {
      if (incBoys) {
        sheet.setColumnWidth(colCursor++, 10.0);
        oebcColCount++;
      }
      if (incGirls) {
        sheet.setColumnWidth(colCursor++, 10.0);
        oebcColCount++;
      }
      sheet.setColumnWidth(colCursor++, 11.0);
      oebcColCount++;
    }

    // Total Student Strength columns
    int totStartCol = colCursor;
    int totColCount = 0;
    if (incBoys) {
      sheet.setColumnWidth(colCursor++, 11.0);
      totColCount++;
    }
    if (incGirls) {
      sheet.setColumnWidth(colCursor++, 11.0);
      totColCount++;
    }
    sheet.setColumnWidth(colCursor++, 14.0);
    totColCount++;

    final int totalCols = colCursor;

    // Cell Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 13,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final noteBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      italic: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final baseHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#B45309'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final scSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#D97706'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1D4ED8'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final oebcSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#2563EB'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtSuperStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#047857'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final gtSubStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#059669'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final bannerStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E0E7FF'),
      fontColorHex: ExcelColor.fromHexString('#1E1B4B'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final dataCenterStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      fontSize: 9,
    );
    final dataRightStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      fontSize: 9,
    );
    final dataLeftStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      fontSize: 9,
    );

    // Row 0: Title Banner
    sheet.appendRow([
      TextCellValue(
        'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 26.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0))
              .cellStyle =
          titleBg;
    }

    // Row 1: Subtitle
    final classLabel = selectedClass != 'All Classes'
        ? selectedClass
        : 'All Standards';
    sheet.appendRow([
      TextCellValue(
        'ANNEXURE - SCHOOL-WISE STUDENT POPULATION & DEMOGRAPHIC CENSUS STATEMENT [$classLabel • ACADEMIC SESSION: $academicYearName]',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 22.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 1))
              .cellStyle =
          subTitleBg;
    }

    // Row 2: Scope Context
    sheet.appendRow([
      TextCellValue(
        'Scope: Standard: $selectedClass • Region: $selectedRegion • Zone: $selectedZone • Management: $selectedMgmtType • Caste: $selectedCaste • Gender: $selectedGender${selectedScheme != "All Schemes" ? " • Scheme: $selectedScheme" : ""}',
      ),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(2, 18.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
    );
    for (int col = 0; col < totalCols; col++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 2))
              .cellStyle =
          noteBg;
    }

    // Row 3: Tier 1 Super Headers
    final List<CellValue> tier1Row = [
      TextCellValue('S.No'),
      TextCellValue('INSPE (Zone & Head Name)'),
      TextCellValue('School Type'),
      TextCellValue('UDISE Code'),
      TextCellValue('Name of the School'),
    ];
    if (incSC) {
      for (int i = 0; i < scColCount; i++)
        tier1Row.add(TextCellValue('Scheduled Caste (SC)'));
    }
    if (incOEBC) {
      for (int i = 0; i < oebcColCount; i++)
        tier1Row.add(TextCellValue('Other Backward Classes (OEBC)'));
    }
    final totHeaderTitle = '$classLabel Total Student Strength';
    for (int i = 0; i < totColCount; i++)
      tier1Row.add(TextCellValue(totHeaderTitle));

    sheet.appendRow(tier1Row);
    sheet.setRowHeight(3, 24.0);

    // Row 4: Tier 2 Column Headers
    final List<CellValue> tier2Row = [
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
    ];
    if (incSC) {
      if (incBoys) tier2Row.add(TextCellValue('Boys'));
      if (incGirls) tier2Row.add(TextCellValue('Girls'));
      tier2Row.add(TextCellValue('SC Total'));
    }
    if (incOEBC) {
      if (incBoys) tier2Row.add(TextCellValue('Boys'));
      if (incGirls) tier2Row.add(TextCellValue('Girls'));
      tier2Row.add(TextCellValue('OEBC Total'));
    }
    if (incBoys) tier2Row.add(TextCellValue('Boys'));
    if (incGirls) tier2Row.add(TextCellValue('Girls'));
    tier2Row.add(TextCellValue('Total Students'));

    sheet.appendRow(tier2Row);
    sheet.setRowHeight(4, 22.0);

    // Merge base headers vertically across Row 3 and Row 4
    for (int c = 0; c < baseColCount; c++) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3),
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4),
      );
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3))
              .cellStyle =
          baseHeaderStyle;
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
              .cellStyle =
          baseHeaderStyle;
    }

    // Merge Super Headers horizontally and apply styles
    if (incSC && scColCount > 1) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: scStartCol, rowIndex: 3),
        CellIndex.indexByColumnRow(
          columnIndex: scStartCol + scColCount - 1,
          rowIndex: 3,
        ),
      );
    }
    if (incSC) {
      for (int c = scStartCol; c < scStartCol + scColCount; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3))
                .cellStyle =
            scSuperStyle;
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
                .cellStyle =
            scSubStyle;
      }
    }

    if (incOEBC && oebcColCount > 1) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: oebcStartCol, rowIndex: 3),
        CellIndex.indexByColumnRow(
          columnIndex: oebcStartCol + oebcColCount - 1,
          rowIndex: 3,
        ),
      );
    }
    if (incOEBC) {
      for (int c = oebcStartCol; c < oebcStartCol + oebcColCount; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3))
                .cellStyle =
            oebcSuperStyle;
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
                .cellStyle =
            oebcSubStyle;
      }
    }

    if (totColCount > 1) {
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: totStartCol, rowIndex: 3),
        CellIndex.indexByColumnRow(
          columnIndex: totStartCol + totColCount - 1,
          rowIndex: 3,
        ),
      );
    }
    for (int c = totStartCol; c < totStartCol + totColCount; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3))
              .cellStyle =
          gtSuperStyle;
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
              .cellStyle =
          gtSubStyle;
    }

    int curRowIdx = 5;
    int sIndex = 1;

    // Overall accumulators
    int overallSCB = 0, overallSCG = 0, overallSCTot = 0;
    int overallOEBCB = 0, overallOEBCG = 0, overallOEBCTot = 0;
    int overallTotB = 0, overallTotG = 0, overallGrandTot = 0;

    for (var entry in schoolsByZone.entries) {
      final zSchools = entry.value;
      if (zSchools.isEmpty) continue;

      final zName =
          zSchools.first['zone_name'] as String? ?? 'Zone ${entry.key}';
      final zHead = zSchools.first['zone_head_name'] as String? ?? '';
      final zDesig = zSchools.first['zone_head_designation'] as String? ?? '';
      final officerInfo = zHead.isNotEmpty
          ? '  •  Inspecting Officer: $zHead ($zDesig)'
          : '';

      // Zone Banner
      final bannerTitle = 'ZONE: ${zName.toUpperCase()}$officerInfo';
      sheet.appendRow([
        TextCellValue(bannerTitle),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(curRowIdx, 20.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
        CellIndex.indexByColumnRow(
          columnIndex: totalCols - 1,
          rowIndex: curRowIdx,
        ),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            bannerStyle;
      }
      curRowIdx++;

      // Zone accumulators
      int zSCB = 0, zSCG = 0, zSCTot = 0;
      int zOEBCB = 0, zOEBCG = 0, zOEBCTot = 0;
      int zTotB = 0, zTotG = 0, zGrandTot = 0;

      for (var s in zSchools) {
        final sId = s['school_id'] as int;
        final counts =
            countBySchool[sId] ??
            {
              'sc_boys': 0,
              'sc_girls': 0,
              'oebc_boys': 0,
              'oebc_girls': 0,
              'total_boys': 0,
              'total_girls': 0,
            };

        final scB = counts['sc_boys'] ?? 0;
        final scG = counts['sc_girls'] ?? 0;
        final scTot = scB + scG;

        final oebcB = counts['oebc_boys'] ?? 0;
        final oebcG = counts['oebc_girls'] ?? 0;
        final oebcTot = oebcB + oebcG;

        final totB = counts['total_boys'] ?? 0;
        final totG = counts['total_girls'] ?? 0;
        final grandTot = totB + totG;

        // Accumulate Zonal
        zSCB += scB;
        zSCG += scG;
        zSCTot += scTot;
        zOEBCB += oebcB;
        zOEBCG += oebcG;
        zOEBCTot += oebcTot;
        zTotB += totB;
        zTotG += totG;
        zGrandTot += grandTot;

        final List<CellValue> rowValues = [
          IntCellValue(sIndex++),
          TextCellValue(zHead.isNotEmpty ? '$zName ($zHead)' : zName),
          TextCellValue(s['management_type'] as String? ?? ''),
          TextCellValue(s['udise_code'] as String? ?? ''),
          TextCellValue(s['school_name'] as String? ?? ''),
        ];

        if (incSC) {
          if (incBoys)
            rowValues.add(scB > 0 ? IntCellValue(scB) : TextCellValue('-'));
          if (incGirls)
            rowValues.add(scG > 0 ? IntCellValue(scG) : TextCellValue('-'));
          rowValues.add(scTot > 0 ? IntCellValue(scTot) : TextCellValue('-'));
        }
        if (incOEBC) {
          if (incBoys)
            rowValues.add(oebcB > 0 ? IntCellValue(oebcB) : TextCellValue('-'));
          if (incGirls)
            rowValues.add(oebcG > 0 ? IntCellValue(oebcG) : TextCellValue('-'));
          rowValues.add(
            oebcTot > 0 ? IntCellValue(oebcTot) : TextCellValue('-'),
          );
        }
        if (incBoys)
          rowValues.add(totB > 0 ? IntCellValue(totB) : TextCellValue('-'));
        if (incGirls)
          rowValues.add(totG > 0 ? IntCellValue(totG) : TextCellValue('-'));
        rowValues.add(
          grandTot > 0 ? IntCellValue(grandTot) : TextCellValue('-'),
        );

        sheet.appendRow(rowValues);
        sheet.setRowHeight(curRowIdx, 18.0);

        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 0,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataCenterStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 1,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataLeftStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 2,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataCenterStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 3,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataCenterStyle;
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: 4,
                    rowIndex: curRowIdx,
                  ),
                )
                .cellStyle =
            dataLeftStyle;

        for (int c = baseColCount; c < totalCols; c++) {
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              dataRightStyle;
        }
        curRowIdx++;
      }

      // Zonal Subtotal Row
      final List<CellValue> subtotalRow = [
        TextCellValue(''),
        TextCellValue('SUBTOTAL ${zName.toUpperCase()}'),
        TextCellValue('${zSchools.length} Schools'),
        TextCellValue('-'),
        TextCellValue(''),
      ];
      if (incSC) {
        if (incBoys)
          subtotalRow.add(zSCB > 0 ? IntCellValue(zSCB) : TextCellValue('-'));
        if (incGirls)
          subtotalRow.add(zSCG > 0 ? IntCellValue(zSCG) : TextCellValue('-'));
        subtotalRow.add(zSCTot > 0 ? IntCellValue(zSCTot) : TextCellValue('-'));
      }
      if (incOEBC) {
        if (incBoys)
          subtotalRow.add(
            zOEBCB > 0 ? IntCellValue(zOEBCB) : TextCellValue('-'),
          );
        if (incGirls)
          subtotalRow.add(
            zOEBCG > 0 ? IntCellValue(zOEBCG) : TextCellValue('-'),
          );
        subtotalRow.add(
          zOEBCTot > 0 ? IntCellValue(zOEBCTot) : TextCellValue('-'),
        );
      }
      if (incBoys)
        subtotalRow.add(zTotB > 0 ? IntCellValue(zTotB) : TextCellValue('-'));
      if (incGirls)
        subtotalRow.add(zTotG > 0 ? IntCellValue(zTotG) : TextCellValue('-'));
      subtotalRow.add(
        zGrandTot > 0 ? IntCellValue(zGrandTot) : TextCellValue('-'),
      );

      sheet.appendRow(subtotalRow);
      sheet.setRowHeight(curRowIdx, 20.0);
      for (int c = 0; c < totalCols; c++) {
        sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
            )
            .cellStyle = c < baseColCount
            ? subtotalLabelStyle
            : subtotalNumStyle;
      }
      curRowIdx++;

      // Accumulate Overall
      overallSCB += zSCB;
      overallSCG += zSCG;
      overallSCTot += zSCTot;
      overallOEBCB += zOEBCB;
      overallOEBCG += zOEBCG;
      overallOEBCTot += zOEBCTot;
      overallTotB += zTotB;
      overallTotG += zTotG;
      overallGrandTot += zGrandTot;
    }

    // Overall State Total Row
    final List<CellValue> grandTotalRow = [
      TextCellValue(''),
      TextCellValue('OVERALL STATE TOTAL'),
      TextCellValue('${schoolRows.length} Institutions'),
      TextCellValue('-'),
      TextCellValue('All Participating Schools'),
    ];
    if (incSC) {
      if (incBoys)
        grandTotalRow.add(
          overallSCB > 0 ? IntCellValue(overallSCB) : TextCellValue('-'),
        );
      if (incGirls)
        grandTotalRow.add(
          overallSCG > 0 ? IntCellValue(overallSCG) : TextCellValue('-'),
        );
      grandTotalRow.add(
        overallSCTot > 0 ? IntCellValue(overallSCTot) : TextCellValue('-'),
      );
    }
    if (incOEBC) {
      if (incBoys)
        grandTotalRow.add(
          overallOEBCB > 0 ? IntCellValue(overallOEBCB) : TextCellValue('-'),
        );
      if (incGirls)
        grandTotalRow.add(
          overallOEBCG > 0 ? IntCellValue(overallOEBCG) : TextCellValue('-'),
        );
      grandTotalRow.add(
        overallOEBCTot > 0 ? IntCellValue(overallOEBCTot) : TextCellValue('-'),
      );
    }
    if (incBoys)
      grandTotalRow.add(
        overallTotB > 0 ? IntCellValue(overallTotB) : TextCellValue('-'),
      );
    if (incGirls)
      grandTotalRow.add(
        overallTotG > 0 ? IntCellValue(overallTotG) : TextCellValue('-'),
      );
    grandTotalRow.add(
      overallGrandTot > 0 ? IntCellValue(overallGrandTot) : TextCellValue('-'),
    );

    sheet.appendRow(grandTotalRow);
    sheet.setRowHeight(curRowIdx, 22.0);
    for (int c = 0; c < totalCols; c++) {
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx))
          .cellStyle = c < baseColCount
          ? grandLabelStyle
          : grandNumStyle;
    }
    curRowIdx += 2;

    // Signatures Block
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer'),
      TextCellValue(''),
      TextCellValue('Inspected by: Inspecting Officer / Zone Head'),
      TextCellValue(''),
      TextCellValue('Director of School Education, Puducherry'),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);

    if (excel.tables.keys.length > 1) {
      excel.delete('Sheet1');
    }

    final safeClass = selectedClass
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final safeZone = selectedZone
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final fileName =
        'Student_Census_${safeClass}_${safeZone}_${academicYearName.replaceAll("-", "_")}.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  // ---------------------------------------------------------------------------
  // 18. REGIONAL SCHEME FINANCIAL ABSTRACT STATEMENT (TABLE 1 + TABLE 2)
  // ---------------------------------------------------------------------------

  void _buildAbstractStatementSheet(
    Excel excel,
    String sheetName,
    SchemeFinancialAbstractStatement stmt,
  ) {
    final sheet = excel[sheetName];

    // Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 12,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final superHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final dataLabelStyle = CellStyle(
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final dataNumStyle = CellStyle(
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final dataTotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F8FAFC'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );

    // Column widths
    sheet.setColumnWidth(0, 36.0); // Description
    for (int c = 1; c <= 12; c++) {
      sheet.setColumnWidth(c, 13.0);
    }
    sheet.setColumnWidth(13, 16.0); // Grand Total

    // Row 0: Title Banner
    sheet.appendRow([
      TextCellValue(
        'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
      ),
      for (int i = 1; i < 14; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 24.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: 13, rowIndex: 0),
    );
    for (int c = 0; c < 14; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
              .cellStyle =
          titleBg;
    }

    // Row 1: Subtitle
    sheet.appendRow([
      TextCellValue(
        '${stmt.category.title.toUpperCase()} - FINANCIAL ABSTRACT STATEMENT [ACADEMIC YEAR: ${stmt.academicYearName}]',
      ),
      for (int i = 1; i < 14; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 20.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: 13, rowIndex: 1),
    );
    for (int c = 0; c < 14; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
              .cellStyle =
          subTitleBg;
    }

    // Row 2: Spacer
    sheet.appendRow([TextCellValue('')]);
    sheet.setRowHeight(2, 6.0);

    // Row 3: Super-headers
    sheet.appendRow([
      TextCellValue('Description'),
      TextCellValue('Puducherry'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Karaikal'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Mahe'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Yanam'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Grand Total'),
    ]);
    sheet.setRowHeight(3, 22.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 3),
      CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 3),
    );
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 3),
      CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: 3),
    );
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: 3),
      CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: 3),
    );
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 3),
      CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: 3),
    );
    for (int c = 0; c < 14; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3))
              .cellStyle =
          superHeaderStyle;
    }

    // Row 4: Sub-headers
    sheet.appendRow([
      TextCellValue(''),
      TextCellValue('OEBC'),
      TextCellValue('SC'),
      TextCellValue('Total'),
      TextCellValue('OEBC'),
      TextCellValue('SC'),
      TextCellValue('Total'),
      TextCellValue('OEBC'),
      TextCellValue('SC'),
      TextCellValue('Total'),
      TextCellValue('OEBC'),
      TextCellValue('SC'),
      TextCellValue('Total'),
      TextCellValue('State Total (Rs.)'),
    ]);
    sheet.setRowHeight(4, 20.0);
    for (int c = 0; c < 14; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
              .cellStyle =
          subHeaderStyle;
    }

    int curRowIdx = 5;

    // Helper to write Table 1 rows
    void writeTierRow(AbstractCostTierRow r) {
      final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
      final List<CellValue> cells = [TextCellValue(r.label)];

      for (var reg in regions) {
        final c = r.regionalCosts[reg] ?? const RegionalCasteCost();
        cells.add(DoubleCellValue(double.parse(c.oebcCost.toStringAsFixed(2))));
        cells.add(DoubleCellValue(double.parse(c.scCost.toStringAsFixed(2))));
        cells.add(DoubleCellValue(double.parse(c.total.toStringAsFixed(2))));
      }
      cells.add(DoubleCellValue(double.parse(r.grandTotal.toStringAsFixed(2))));

      sheet.appendRow(cells);
      sheet.setRowHeight(curRowIdx, r.isGrandTotalRow ? 22.0 : 20.0);

      final isGrand = r.isGrandTotalRow;
      for (int c = 0; c < 14; c++) {
        if (isGrand) {
          sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle = c == 0
              ? grandLabelStyle
              : grandNumStyle;
        } else {
          final isTot = c == 3 || c == 6 || c == 9 || c == 12 || c == 13;
          sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle = c == 0
              ? dataLabelStyle
              : (isTot ? dataTotalNumStyle : dataNumStyle);
        }
      }
      curRowIdx++;
    }

    for (var r in stmt.tierRows) {
      writeTierRow(r);
    }
    writeTierRow(stmt.discountRow);
    writeTierRow(stmt.grandTotalRow);

    // Spacers between Table 1 and Table 2
    sheet.appendRow([TextCellValue('')]);
    sheet.setRowHeight(curRowIdx, 14.0);
    curRowIdx++;

    // -------------------------------------------------------------------------
    // TABLE 2: Inspecting Officer Abstract & Budget Round-off
    // -------------------------------------------------------------------------
    final t2SuperHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    // Row t2Super
    sheet.appendRow([
      TextCellValue('Sl.No'),
      TextCellValue('Inspecting Officer (Regional Jurisdiction)'),
      TextCellValue('Actual Computed Cost (Rs.)'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('Rounded to (Rs.)'),
      TextCellValue(''),
      TextCellValue(''),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: curRowIdx),
      CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: curRowIdx),
    );
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: curRowIdx),
      CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: curRowIdx),
    );
    for (int c = 0; c < 8; c++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle =
          t2SuperHeaderStyle;
    }
    curRowIdx++;

    // Row t2Sub
    sheet.appendRow([
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue('OEBC'),
      TextCellValue('SC'),
      TextCellValue('Total'),
      TextCellValue('OEBC'),
      TextCellValue('SC'),
      TextCellValue('Total'),
    ]);
    sheet.setRowHeight(curRowIdx, 20.0);
    for (int c = 0; c < 8; c++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle =
          subHeaderStyle;
    }
    curRowIdx++;

    // Officer Rows
    for (var off in stmt.officerRows) {
      final List<CellValue> cells = [
        IntCellValue(off.slNo),
        TextCellValue(off.designation),
        DoubleCellValue(double.parse(off.actualOebc.toStringAsFixed(2))),
        DoubleCellValue(double.parse(off.actualSc.toStringAsFixed(2))),
        DoubleCellValue(double.parse(off.actualTotal.toStringAsFixed(2))),
        DoubleCellValue(double.parse(off.roundedOebc.toStringAsFixed(2))),
        DoubleCellValue(double.parse(off.roundedSc.toStringAsFixed(2))),
        DoubleCellValue(double.parse(off.roundedTotal.toStringAsFixed(2))),
      ];
      sheet.appendRow(cells);
      sheet.setRowHeight(curRowIdx, 20.0);

      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
              )
              .cellStyle =
          dataNumStyle;
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx),
              )
              .cellStyle =
          dataLabelStyle;
      for (int c = 2; c < 8; c++) {
        final isTot = c == 4 || c == 7;
        sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
            )
            .cellStyle = isTot
            ? dataTotalNumStyle
            : dataNumStyle;
      }
      curRowIdx++;
    }

    // Officer Grand Total Row
    final gt = stmt.officerGrandTotalRow;
    final List<CellValue> gtCells = [
      TextCellValue(''),
      TextCellValue(gt.designation),
      DoubleCellValue(double.parse(gt.actualOebc.toStringAsFixed(2))),
      DoubleCellValue(double.parse(gt.actualSc.toStringAsFixed(2))),
      DoubleCellValue(double.parse(gt.actualTotal.toStringAsFixed(2))),
      DoubleCellValue(double.parse(gt.roundedOebc.toStringAsFixed(2))),
      DoubleCellValue(double.parse(gt.roundedSc.toStringAsFixed(2))),
      DoubleCellValue(double.parse(gt.roundedTotal.toStringAsFixed(2))),
    ];
    sheet.appendRow(gtCells);
    sheet.setRowHeight(curRowIdx, 22.0);
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: curRowIdx),
            )
            .cellStyle =
        grandLabelStyle;
    for (int c = 2; c < 8; c++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx),
              )
              .cellStyle =
          grandNumStyle;
    }
    curRowIdx += 2;

    // Official Endorsement Signatures
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer'),
      TextCellValue(''),
      TextCellValue('Inspected by: Inspecting Officer'),
      TextCellValue(''),
      TextCellValue('Verified by: Superintendent (Schemes)'),
      TextCellValue(''),
      TextCellValue('Director of School Education, Puducherry'),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);
  }

  /// Exports a single Scheme Financial Abstract Statement to Excel
  Future<String> generateSchemeFinancialAbstractExcel(
    SchemeFinancialAbstractStatement statement,
  ) async {
    final excel = Excel.createExcel();
    final sheetName = '${statement.category.shortCode}_Abstract';
    _buildAbstractStatementSheet(excel, sheetName, statement);

    if (excel.tables.keys.length > 1 && excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final catSlug = statement.category.title.replaceAll(' ', '_');
    final fileName =
        '${catSlug}_Financial_Abstract_Statement_${statement.academicYearName.replaceAll("-", "_")}.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  /// Exports all 4 categories in a single comprehensive master workbook
  Future<String> generateAllSchemeFinancialAbstractsExcel(
    Map<SchemeAbstractCategory, SchemeFinancialAbstractStatement> statements,
    String academicYearName,
  ) async {
    final excel = Excel.createExcel();

    for (var entry in statements.entries) {
      final sheetName = '${entry.key.shortCode}_Abstract';
      _buildAbstractStatementSheet(excel, sheetName, entry.value);
    }

    if (excel.tables.keys.length > 1 && excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final fileName =
        'All_Schemes_Financial_Abstract_Statement_${academicYearName.replaceAll("-", "_")}.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  // ---------------------------------------------------------------------------
  // 19. MASTER ITEM-WISE INDENT STATEMENT (MATRIX & LEDGER DUAL VIEW)
  // ---------------------------------------------------------------------------

  void _buildItemWiseMatrixSheet(
    Excel excel,
    String sheetName,
    ItemWiseIndentReportData data,
  ) {
    final sheet = excel[sheetName];
    final totalCols = data.columns.length + 2;

    // Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 12,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final metaBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#334155'),
      italic: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final colHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final sectionHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0284C7'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final labelStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final numStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#DCFCE7'),
      fontColorHex: ExcelColor.fromHexString('#14532D'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#DCFCE7'),
      fontColorHex: ExcelColor.fromHexString('#14532D'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );

    // Set column widths
    sheet.setColumnWidth(0, 36.0); // STANDARD / CATEGORY
    for (int i = 0; i < data.columns.length; i++) {
      sheet.setColumnWidth(i + 1, 18.0);
    }
    sheet.setColumnWidth(totalCols - 1, 20.0); // TOTAL

    // Row 0: Title Banner
    sheet.appendRow([
      TextCellValue('DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY'),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 24.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
    );
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).cellStyle = titleBg;
    }

    // Row 1: Subtitle
    sheet.appendRow([
      TextCellValue('MASTER ITEM-WISE INDENT STATEMENT: ${data.category.title.toUpperCase()}'),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 20.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
    );
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1)).cellStyle = subTitleBg;
    }

    // Row 2: Metadata
    sheet.appendRow([
      TextCellValue('Academic Session: ${data.academicYearName} | Region: ${data.regionFilter} | School Type: ${data.schoolTypeFilter} | Buffer Allowance: ${data.bufferPct}%'),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(2, 18.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
    );
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2)).cellStyle = metaBg;
    }

    // Row 3: Spacer
    sheet.appendRow([TextCellValue('')]);
    sheet.setRowHeight(3, 6.0);

    // Row 4: Column Headers
    final List<CellValue> headerCells = [
      TextCellValue('STANDARD / CATEGORY'),
    ];
    for (var col in data.columns) {
      headerCells.add(TextCellValue(col.fullDisplayName));
    }
    headerCells.add(TextCellValue('TOTAL'));
    sheet.appendRow(headerCells);
    sheet.setRowHeight(4, 26.0);
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4)).cellStyle = colHeaderStyle;
    }

    // Matrix Rows
    int currentRowIndex = 5;
    for (var mRow in data.matrixRows) {
      if (mRow.isCategoryHeader) {
        sheet.appendRow([
          TextCellValue('  ${mRow.rowLabel}'),
          for (int i = 1; i < totalCols; i++) TextCellValue(''),
        ]);
        sheet.setRowHeight(currentRowIndex, 20.0);
        sheet.merge(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: currentRowIndex),
          CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: currentRowIndex),
        );
        for (int c = 0; c < totalCols; c++) {
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: currentRowIndex)).cellStyle = sectionHeaderStyle;
        }
      } else {
        final isSub = mRow.isSubtotal;
        final isGrd = mRow.isGrandTotal;
        final isCostRow = mRow.rowLabel.contains('₹') || mRow.metricType.contains('FINANCIAL');

        final rowCells = <CellValue>[
          TextCellValue(isSub || isGrd ? '  ${mRow.rowLabel}' : '    ${mRow.rowLabel}'),
        ];

        for (var col in data.columns) {
          final val = mRow.values[col.key] ?? 0;
          if (val == 0) {
            rowCells.add(TextCellValue('-'));
          } else if (isCostRow) {
            rowCells.add(DoubleCellValue(val.toDouble()));
          } else {
            rowCells.add(val is int ? IntCellValue(val) : DoubleCellValue(val.toDouble()));
          }
        }

        // Total cell
        if (mRow.totalValue == 0) {
          rowCells.add(TextCellValue('-'));
        } else if (isCostRow) {
          rowCells.add(DoubleCellValue(mRow.totalValue.toDouble()));
        } else {
          rowCells.add(mRow.totalValue is int ? IntCellValue(mRow.totalValue.toInt()) : DoubleCellValue(mRow.totalValue.toDouble()));
        }

        sheet.appendRow(rowCells);
        sheet.setRowHeight(currentRowIndex, 18.0);

        // Apply styles
        final lStyle = isGrd ? grandLabelStyle : (isSub ? subtotalLabelStyle : labelStyle);
        final nStyle = isGrd ? grandNumStyle : (isSub ? subtotalNumStyle : numStyle);

        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: currentRowIndex)).cellStyle = lStyle;
        for (int c = 1; c < totalCols; c++) {
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: currentRowIndex)).cellStyle = nStyle;
        }
      }
      currentRowIndex++;
    }

    // Spacer & Footer Note
    sheet.appendRow([TextCellValue('')]);
    currentRowIndex++;
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer, Directorate of School Education, Puducherry'),
    ]);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: currentRowIndex)).cellStyle = metaBg;
  }

  void _buildItemWiseLedgerSheet(
    Excel excel,
    String sheetName,
    ItemWiseIndentReportData data,
  ) {
    final sheet = excel[sheetName];
    const totalCols = 22;

    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 12,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final metaBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#334155'),
      italic: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final colHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final labelStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final centerStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final numStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final totalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#DCFCE7'),
      fontColorHex: ExcelColor.fromHexString('#14532D'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final totalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#DCFCE7'),
      fontColorHex: ExcelColor.fromHexString('#14532D'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );

    // Set widths
    sheet.setColumnWidth(0, 6.0); // S.No
    sheet.setColumnWidth(1, 26.0); // Name
    sheet.setColumnWidth(2, 10.0); // Std
    sheet.setColumnWidth(3, 24.0); // Spec
    sheet.setColumnWidth(4, 10.0); // Unit
    sheet.setColumnWidth(5, 12.0); // Rate
    for (int c = 6; c < totalCols; c++) {
      sheet.setColumnWidth(c, 14.0);
    }

    // Row 0: Title Banner
    sheet.appendRow([
      TextCellValue('DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY'),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(0, 24.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
    );
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).cellStyle = titleBg;
    }

    // Row 1: Subtitle
    sheet.appendRow([
      TextCellValue('ITEMIZED PROCUREMENT LEDGER: '),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(1, 20.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
    );
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1)).cellStyle = subTitleBg;
    }

    // Row 2: Metadata
    sheet.appendRow([
      TextCellValue('Academic Session:  | Region:  | School Type:  | Buffer Allowance: %'),
      for (int i = 1; i < totalCols; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(2, 18.0);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
    );
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2)).cellStyle = metaBg;
    }

    // Row 3: Spacer
    sheet.appendRow([TextCellValue('')]);
    sheet.setRowHeight(3, 6.0);

    // Row 4: Column Headers
    sheet.appendRow([
      TextCellValue('S.No'),
      TextCellValue('Item Name'),
      TextCellValue('Standard'),
      TextCellValue('Specification'),
      TextCellValue('Unit'),
      TextCellValue('Rate (₹)'),
      TextCellValue('OEBC Boys'),
      TextCellValue('OEBC Girls'),
      TextCellValue('OEBC Total'),
      TextCellValue('SC Boys'),
      TextCellValue('SC Girls'),
      TextCellValue('SC Total'),
      TextCellValue('Govt Ben.'),
      TextCellValue('Aided Ben.'),
      TextCellValue('Total Ben.'),
      TextCellValue('Net Demand'),
      TextCellValue('Net Cost (₹)'),
      TextCellValue('Buffer Qty'),
      TextCellValue('Gross Demand'),
      TextCellValue('Gross Cost (₹)'),
      TextCellValue('Stock Available'),
      TextCellValue('Net Procurement'),
    ]);
    sheet.setRowHeight(4, 26.0);
    for (int c = 0; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4)).cellStyle = colHeaderStyle;
    }

    // Data rows
    int currentRowIndex = 5;
    for (var r in data.ledgerRows) {
      sheet.appendRow([
        IntCellValue(r.sNo),
        TextCellValue(r.itemName),
        TextCellValue(r.standard),
        TextCellValue(r.specification),
        TextCellValue(r.unit),
        DoubleCellValue(r.rate),
        IntCellValue(r.oebcBoys),
        IntCellValue(r.oebcGirls),
        IntCellValue(r.oebcTotal),
        IntCellValue(r.scBoys),
        IntCellValue(r.scGirls),
        IntCellValue(r.scTotal),
        IntCellValue(r.govtBeneficiaries),
        IntCellValue(r.aidedBeneficiaries),
        IntCellValue(r.totalBeneficiaries),
        DoubleCellValue(r.netDemand),
        DoubleCellValue(r.netCost),
        DoubleCellValue(r.bufferQty),
        DoubleCellValue(r.grossDemand),
        DoubleCellValue(r.grossCost),
        DoubleCellValue(r.stockAvailable),
        DoubleCellValue(r.netProcurement),
      ]);
      sheet.setRowHeight(currentRowIndex, 18.0);

      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: currentRowIndex)).cellStyle = centerStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: currentRowIndex)).cellStyle = labelStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: currentRowIndex)).cellStyle = centerStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: currentRowIndex)).cellStyle = labelStyle;
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: currentRowIndex)).cellStyle = centerStyle;
      for (int c = 5; c < totalCols; c++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: currentRowIndex)).cellStyle = numStyle;
      }
      currentRowIndex++;
    }

    // Grand Total Row
    final sumNetDem = data.ledgerRows.fold<double>(0, (a, b) => a + b.netDemand);
    final sumNetCost = data.ledgerRows.fold<double>(0, (a, b) => a + b.netCost);
    final sumBuff = data.ledgerRows.fold<double>(0, (a, b) => a + b.bufferQty);
    final sumGrossDem = data.ledgerRows.fold<double>(0, (a, b) => a + b.grossDemand);
    final sumGrossCost = data.ledgerRows.fold<double>(0, (a, b) => a + b.grossCost);
    final sumStock = data.ledgerRows.fold<double>(0, (a, b) => a + b.stockAvailable);
    final sumProc = data.ledgerRows.fold<double>(0, (a, b) => a + b.netProcurement);

    sheet.appendRow([
      TextCellValue(''),
      TextCellValue('TOTAL ( Items)'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      DoubleCellValue(sumNetDem),
      DoubleCellValue(sumNetCost),
      DoubleCellValue(sumBuff),
      DoubleCellValue(sumGrossDem),
      DoubleCellValue(sumGrossCost),
      DoubleCellValue(sumStock),
      DoubleCellValue(sumProc),
    ]);
    sheet.setRowHeight(currentRowIndex, 22.0);

    for (int c = 0; c < 15; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: currentRowIndex)).cellStyle = totalLabelStyle;
    }
    for (int c = 15; c < totalCols; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: currentRowIndex)).cellStyle = totalNumStyle;
    }
  }

  Future<String> exportItemWiseIndentToExcel({
    required ItemWiseIndentReportData data,
    required bool isMatrixView,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = isMatrixView
        ? '${data.category.shortCode}_Matrix_Indent'
        : '${data.category.shortCode}_Procurement_Ledger';

    if (isMatrixView) {
      _buildItemWiseMatrixSheet(excel, sheetName, data);
    } else {
      _buildItemWiseLedgerSheet(excel, sheetName, data);
    }

    if (excel.tables.keys.length > 1 && excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final viewSlug = isMatrixView ? 'Matrix_Indent' : 'Procurement_Ledger';
    final fileName =
        '${data.category.shortCode}_${viewSlug}_${data.academicYearName.replaceAll("-", "_")}.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  Future<String> exportMasterItemWiseIndentWorkbook(
    List<ItemWiseIndentReportData> allCategoryData,
  ) async {
    final excel = Excel.createExcel();

    for (var catData in allCategoryData) {
      final matrixSheetName = '${catData.category.shortCode}_Matrix';
      final ledgerSheetName = '${catData.category.shortCode}_Ledger';
      _buildItemWiseMatrixSheet(excel, matrixSheetName, catData);
      _buildItemWiseLedgerSheet(excel, ledgerSheetName, catData);
    }

    if (excel.tables.keys.length > 1 && excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final ay = allCategoryData.isNotEmpty ? allCategoryData.first.academicYearName : '2027-2028';
    final fileName = 'Master_Item_Wise_Indent_Statement_${ay.replaceAll("-", "_")}.xlsx';

    return await saveExcelWithPicker(excel, fileName);
  }

  Future<String> generateVocationalRequirementsTemplate() async {
    final excel = Excel.createExcel();
    final sheetName = 'Vocational_Requirement';
    final Sheet sheet = excel[sheetName];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('SL. NO'),
      TextCellValue('REGION'),
      TextCellValue('IO'),
      TextCellValue('NAME OF THE SCHOOL'),
      TextCellValue('STD'),
      TextCellValue('NAME OF THE VOCATIONAL TEXTBOOK'),
      TextCellValue('OEBC'),
      TextCellValue('SC'),
      TextCellValue('TOTAL'),
    ]);

    final db = await _dbHelper.database;
    final schools = await db.rawQuery('''
      SELECT s.name as school_name, r.name as region_name, z.name as zone_name
      FROM schools s
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      WHERE s.status = 'Active'
      ORDER BY r.name ASC, s.name ASC
    ''');

    int slNo = 1;
    for (var sc in schools) {
      final rName = (sc['region_name'] as String? ?? 'PUDUCHERRY').toUpperCase();
      final zName = (sc['zone_name'] as String? ?? 'CEO, PDY').toUpperCase();
      final sName = (sc['school_name'] as String? ?? '').toUpperCase();
      sheet.appendRow([
        IntCellValue(slNo++),
        TextCellValue(rName),
        TextCellValue(zName),
        TextCellValue(sName),
        TextCellValue('X'),
        TextCellValue(''),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(0),
      ]);
    }

    return await saveExcelWithPicker(excel, 'Vocational_Textbook_Requirement_Template.xlsx');
  }

  Future<ExcelImportResult> importVocationalRequirementsFromExcel(
    String filePath, {
    int? academicYearId,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    int totalProcessed = 0, successCount = 0, failedCount = 0;
    final List<String> errors = [];
    final db = await _dbHelper.database;

    // Academic Year
    int ayId;
    if (academicYearId != null) {
      ayId = academicYearId;
    } else {
      final ayRes = await db.query('academic_years', where: 'is_active = 1', limit: 1);
      final anyAy = ayRes.isNotEmpty ? ayRes : await db.query('academic_years', orderBy: 'id DESC', limit: 1);
      ayId = anyAy.isNotEmpty ? (anyAy.first['id'] as int) : 1;
    }

    // Schools lookup
    final schoolRes = await db.query('schools');
    final Map<String, int> schoolMap = {};
    for (var s in schoolRes) {
      final sId = s['id'] as int;
      final uCode = (s['udise_code'] as String? ?? '').trim().toLowerCase();
      final sName = (s['name'] as String? ?? '').trim().toLowerCase();
      if (uCode.isNotEmpty) schoolMap[uCode] = sId;
      if (sName.isNotEmpty) {
        schoolMap[sName] = sId;
        schoolMap[sName.replaceAll(RegExp(r'[^a-z0-9]'), '')] = sId;
      }
    }

    // Class levels lookup
    final classRes = await db.query('class_levels');
    final Map<String, int> classMap = {};
    for (var cl in classRes) {
      final cId = cl['id'] as int;
      final cName = (cl['name'] as String? ?? '').trim().toLowerCase();
      classMap[cName] = cId;
      classMap[cName.replaceAll('class ', '')] = cId;
      classMap[cName.replaceAll(RegExp(r'[^a-z0-9]'), '')] = cId;
    }
    classMap['x'] = classMap['10'] ?? 10;
    classMap['ix'] = classMap['9'] ?? 9;
    classMap['xi'] = classMap['11'] ?? 11;
    classMap['xii'] = classMap['12'] ?? 12;

    // Textbooks lookup
    final tbRes = await db.query('textbooks');
    final Map<String, int> bookMap = {};
    for (var tb in tbRes) {
      final bId = tb['id'] as int;
      final bName = (tb['name'] as String? ?? '').trim().toUpperCase();
      final bCode = (tb['code'] as String? ?? '').trim().toUpperCase();
      final bSub = (tb['subject'] as String? ?? '').trim().toUpperCase();
      if (bName.isNotEmpty) {
        bookMap[bName] = bId;
        bookMap[bName.replaceAll(RegExp(r'[^A-Z0-9]'), '')] = bId;
      }
      if (bCode.isNotEmpty) bookMap[bCode] = bId;
      if (bSub.isNotEmpty) {
        bookMap[bSub] = bId;
        bookMap[bSub.replaceAll(RegExp(r'[^A-Z0-9]'), '')] = bId;
      }
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null || sheet.rows.isEmpty) continue;

      int headerRowIdx = -1;
      List<String> headers = [];
      for (int r = 0; r < sheet.rows.length && r < 10; r++) {
        final rowTexts = sheet.rows[r].map((c) => getCellValueString(c).toUpperCase().trim()).toList();
        if (rowTexts.any((t) => t.contains('SCHOOL') || t.contains('VOCATIONAL') || t.contains('STD') || t.contains('OEBC'))) {
          headerRowIdx = r;
          headers = rowTexts;
          break;
        }
      }

      if (headerRowIdx == -1) continue;

      int schoolCol = findColumnIndex(headers, ['NAME OF THE SCHOOL', 'SCHOOL NAME', 'SCHOOL_NAME', 'SCHOOL', 'UDISE CODE', 'UDISE'], fallback: 3);
      int stdCol = findColumnIndex(headers, ['STD', 'STANDARD', 'CLASS', 'CLASS_LEVEL'], fallback: 4);
      int bookCol = findColumnIndex(headers, ['NAME OF THE VOCATIONAL TEXTBOOK', 'VOCATIONAL TEXTBOOK', 'TEXTBOOK', 'BOOK_NAME', 'SUBJECT', 'TRADE'], fallback: 5);
      int oebcCol = findColumnIndex(headers, ['OEBC', 'OEBC_QTY', 'OEBC BENEFICIARIES'], fallback: 6);
      int scCol = findColumnIndex(headers, ['SC', 'SC_QTY', 'SC BENEFICIARIES'], fallback: 7);
      int totalCol = findColumnIndex(headers, ['TOTAL', 'TOTAL_QTY', 'TOTAL REQUIRED', 'TOTAL BOOKS', 'QTY. OF BOOKS REQUIRED'], fallback: 8);

      for (int i = headerRowIdx + 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;

        final schoolNameStr = row.length > schoolCol ? getCellValueString(row[schoolCol]).trim() : '';
        if (schoolNameStr.isEmpty || schoolNameStr.toUpperCase().contains('TOTAL')) continue;

        totalProcessed++;

        final cleanSchool = schoolNameStr.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        int? sId = schoolMap[schoolNameStr.toLowerCase()] ?? schoolMap[cleanSchool];
        if (sId == null) {
          for (var entry in schoolMap.entries) {
            if (entry.key.length > 5 && (cleanSchool.contains(entry.key) || entry.key.contains(cleanSchool))) {
              sId = entry.value;
              break;
            }
          }
        }

        if (sId == null) {
          failedCount++;
          errors.add('Row ${i + 1}: School "$schoolNameStr" could not be matched.');
          continue;
        }

        final stdStr = row.length > stdCol ? getCellValueString(row[stdCol]).trim().toLowerCase() : 'x';
        final cleanStd = stdStr.replaceAll(RegExp(r'[^a-z0-9]'), '');
        final classId = classMap[stdStr] ?? classMap[cleanStd] ?? classMap['x'] ?? 10;

        final bookNameStr = row.length > bookCol ? getCellValueString(row[bookCol]).trim() : '';
        if (bookNameStr.isEmpty) {
          failedCount++;
          errors.add('Row ${i + 1}: Vocational book name is empty.');
          continue;
        }

        final cleanBook = bookNameStr.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
        int? tbId = bookMap[bookNameStr.toUpperCase()] ?? bookMap[cleanBook];

        if (tbId == null) {
          for (var entry in bookMap.entries) {
            if (entry.key.length > 4 && (cleanBook.contains(entry.key) || entry.key.contains(cleanBook))) {
              tbId = entry.value;
              break;
            }
          }
        }

        if (tbId == null) {
          final newCode = 'VOC-${stdStr.toUpperCase()}-${cleanBook.length > 10 ? cleanBook.substring(0, 10) : cleanBook}';
          tbId = await db.insert('textbooks', {
            'name': bookNameStr,
            'code': newCode,
            'syllabus': 'NCERT',
            'class_level_id': classId,
            'subject': bookNameStr,
            'medium': 'English',
            'rate': 100.0,
            'total_stock': 0,
            'book_type': 'GENERAL',
            'applicable_classes': 'Class ${stdStr.toUpperCase()}',
            'is_vocational': 1,
            'is_elective': 1,
          });
          bookMap[bookNameStr.toUpperCase()] = tbId;
          bookMap[cleanBook] = tbId;
        } else {
          await db.update('textbooks', {'is_vocational': 1}, where: 'id = ?', whereArgs: [tbId]);
        }

        final oebcQty = row.length > oebcCol ? (int.tryParse(getCellValueString(row[oebcCol]).replaceAll(RegExp(r'[^0-9]'), '')) ?? 0) : 0;
        final scQty = row.length > scCol ? (int.tryParse(getCellValueString(row[scCol]).replaceAll(RegExp(r'[^0-9]'), '')) ?? 0) : 0;
        int totalQty = row.length > totalCol ? (int.tryParse(getCellValueString(row[totalCol]).replaceAll(RegExp(r'[^0-9]'), '')) ?? (oebcQty + scQty)) : (oebcQty + scQty);
        if (totalQty == 0 && (oebcQty > 0 || scQty > 0)) {
          totalQty = oebcQty + scQty;
        }

        final exist = await db.query(
          'textbook_distributions',
          where: 'academic_year_id = ? AND school_id = ? AND textbook_id = ?',
          whereArgs: [ayId, sId, tbId],
        );

        if (exist.isNotEmpty) {
          await db.update(
            'textbook_distributions',
            {
              'sc_beneficiaries': scQty,
              'oebc_beneficiaries': oebcQty,
              'distributed_quantity': totalQty,
            },
            where: 'id = ?',
            whereArgs: [exist.first['id']],
          );
        } else {
          await db.insert('textbook_distributions', {
            'academic_year_id': ayId,
            'school_id': sId,
            'textbook_id': tbId,
            'sc_beneficiaries': scQty,
            'oebc_beneficiaries': oebcQty,
            'old_stock': 0,
            'distributed_quantity': totalQty,
          });
        }

        successCount++;
      }
    }

    return ExcelImportResult(
      totalRowsProcessed: totalProcessed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }
}
