import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../database/database_helper.dart';
import 'excel_service.dart';
import 'report_service.dart';

class BackupResult {
  final bool success;
  final String backupFilePath;
  final String message;

  BackupResult({
    required this.success,
    required this.backupFilePath,
    required this.message,
  });
}

class RestoreResult {
  final bool success;
  final String message;

  RestoreResult({required this.success, required this.message});
}

class BackupService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Creates a local compressed `.dsebackup` database archive
  Future<BackupResult> createBackup() async {
    try {
      final db = await _dbHelper.database;
      await db.execute('PRAGMA wal_checkpoint(FULL);');
      final dbPath = await _dbHelper.getDatabasePath();
      final dbFile = File(dbPath);

      if (!await dbFile.exists()) {
        return BackupResult(
          success: false,
          backupFilePath: '',
          message: 'Database file not found at $dbPath.',
        );
      }

      final archive = Archive();

      // 1. Read SQLite file bytes
      final dbBytes = await dbFile.readAsBytes();
      archive.addFile(
        ArchiveFile('dse_procurement.sqlite', dbBytes.length, dbBytes),
      );

      // 2. Create manifest.json
      final manifest = {
        'application': 'DSE Procurement & Distribution System',
        'version': '1.0.0',
        'created_at': DateTime.now().toIso8601String(),
        'database_size_bytes': dbBytes.length,
      };
      final manifestBytes = utf8.encode(jsonEncode(manifest));
      archive.addFile(
        ArchiveFile(
          'backup_manifest.json',
          manifestBytes.length,
          manifestBytes,
        ),
      );

      // 3. Zip archive bytes
      final ZipEncoder encoder = ZipEncoder();
      final zipData = encoder.encode(archive);

      if (zipData == null) {
        return BackupResult(
          success: false,
          backupFilePath: '',
          message: 'Failed to compress database archive.',
        );
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final dir = await getApplicationSupportDirectory();
      final backupPath =
          '${dir.path}${Platform.pathSeparator}dse_backup_$timestamp.dsebackup';

      final backupFile = File(backupPath);
      await backupFile.writeAsBytes(zipData);

      return BackupResult(
        success: true,
        backupFilePath: backupPath,
        message: 'Local database backup successfully created (.dsebackup).',
      );
    } catch (e) {
      return BackupResult(
        success: false,
        backupFilePath: '',
        message: 'Backup failed: $e',
      );
    }
  }

  /// Restores SQLite database from a `.dsebackup` archive, raw `.sqlite`/`.db` file, or directory
  Future<RestoreResult> restoreBackup(String dseBackupFilePath) async {
    try {
      File file = File(dseBackupFilePath);

      // 1. If user selected a directory, search inside for sqlite or archive
      if (FileSystemEntity.isDirectorySync(dseBackupFilePath)) {
        final dir = Directory(dseBackupFilePath);
        final candidates = dir.listSync().whereType<File>().toList();
        final sqliteCandidate = candidates.where((f) {
          final lower = f.path.toLowerCase();
          return lower.endsWith('.sqlite') || lower.endsWith('.db');
        }).firstOrNull;

        if (sqliteCandidate != null) {
          file = sqliteCandidate;
        } else {
          final zipCandidate = candidates.where((f) {
            final lower = f.path.toLowerCase();
            return lower.endsWith('.dsebackup') || lower.endsWith('.zip');
          }).firstOrNull;
          if (zipCandidate != null) {
            file = zipCandidate;
          }
        }
      }

      // 2. If user picked backup_manifest.json inside an extracted folder, locate sibling SQLite
      if (file.path.toLowerCase().endsWith('.json')) {
        final parent = file.parent;
        final siblingSqlite = File(p.join(parent.path, 'dse_procurement.sqlite'));
        if (await siblingSqlite.exists()) {
          file = siblingSqlite;
        } else {
          final anySqlite = parent.listSync().whereType<File>().where((f) {
            final lower = f.path.toLowerCase();
            return lower.endsWith('.sqlite') || lower.endsWith('.db');
          }).firstOrNull;
          if (anySqlite != null) {
            file = anySqlite;
          }
        }
      }

      if (!await file.exists()) {
        return RestoreResult(
          success: false,
          message: 'Selected backup file does not exist: ${file.path}',
        );
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        return RestoreResult(
          success: false,
          message: 'The selected backup file is empty (0 bytes).',
        );
      }

      List<int>? sqliteContent;

      // Helper to check for standard SQLite header ("SQLite format 3\000")
      bool isSqliteHeader(List<int> b) {
        if (b.length < 16) return false;
        const magic = 'SQLite format 3\x00';
        for (int i = 0; i < 16; i++) {
          if (b[i] != magic.codeUnitAt(i)) return false;
        }
        return true;
      }

      // 3. Direct raw SQLite database file check
      if (isSqliteHeader(bytes)) {
        sqliteContent = bytes;
      } else {
        // 4. Decode compressed ZIP / .dsebackup archive
        try {
          final archive = ZipDecoder().decodeBytes(bytes);
          ArchiveFile? foundFile;

          // Check for exact dse_procurement.sqlite name
          for (var f in archive.files) {
            if (f.name.toLowerCase() == 'dse_procurement.sqlite') {
              foundFile = f;
              break;
            }
          }

          // Check for any .sqlite or .db file
          if (foundFile == null) {
            for (var f in archive.files) {
              final lower = f.name.toLowerCase();
              if (lower.endsWith('.sqlite') || lower.endsWith('.db')) {
                foundFile = f;
                break;
              }
            }
          }

          // Check for any file with SQLite header
          if (foundFile == null) {
            for (var f in archive.files) {
              if (f.content is List<int> && isSqliteHeader(f.content as List<int>)) {
                foundFile = f;
                break;
              }
            }
          }

          if (foundFile != null) {
            sqliteContent = foundFile.content as List<int>;
          }
        } catch (zipErr) {
          return RestoreResult(
            success: false,
            message: 'Unable to parse backup file. It is neither a valid SQLite database nor a valid .dsebackup archive: $zipErr',
          );
        }
      }

      if (sqliteContent == null || sqliteContent.isEmpty) {
        return RestoreResult(
          success: false,
          message: 'Invalid backup file: SQLite database stream could not be found.',
        );
      }

      // Close active database connections
      await _dbHelper.closeDatabase();

      final dbPath = await _dbHelper.getDatabasePath();
      final targetFile = File(dbPath);

      // Clean up WAL and SHM journal files to prevent SQLite stale state
      final walFile = File('$dbPath-wal');
      final shmFile = File('$dbPath-shm');
      if (await walFile.exists()) {
        try { await walFile.delete(); } catch (_) {}
      }
      if (await shmFile.exists()) {
        try { await shmFile.delete(); } catch (_) {}
      }

      await targetFile.writeAsBytes(sqliteContent);

      return RestoreResult(
        success: true,
        message: 'Database successfully restored from ${p.basename(file.path)}.',
      );
    } catch (e) {
      return RestoreResult(
        success: false,
        message: 'Restore operation failed: $e',
      );
    }
  }

  /// Exports full master application database to a multi-sheet Excel workbook (.xlsx)
  Future<BackupResult> exportMasterDatabaseToExcel() async {
    try {
      final db = await _dbHelper.database;
      final ayRes = await db.query('academic_years',
          where: 'is_active = 1', limit: 1);
      final activeAyId = ayRes.isNotEmpty ? (ayRes.first['id'] as int) : 1;

      final reportService = ReportService();
      final matrixReport = await reportService.generateSplittedMatrixReport(
        activeAyId,
        reportTitle: 'Uniform Distribution Management System | Admin DMS',
        code: 'Official_DMS_Matrix',
        includeUniformDetails: true,
        includeTextbookDetails: true,
        includeNotebookDetails: true,
      );

      final excel = Excel.createExcel();

      // -----------------------------------------------------------------------
      // Sheet 1: Official Statutory 18-Column DMS Matrix
      // -----------------------------------------------------------------------
      final Sheet matrixSheet = excel['Official_DMS_Matrix'];
      excel.delete('Sheet1');
      matrixSheet.appendRow([TextCellValue(matrixReport.title)]);
      matrixSheet.appendRow(
          matrixReport.headers.map((h) => TextCellValue(h)).toList());
      for (var r in matrixReport.rows) {
        final cellValues = <CellValue>[];
        for (var c in r.cells) {
          final str = c.trim();
          final iVal = int.tryParse(str);
          final dVal = double.tryParse(str);
          if (iVal != null) {
            cellValues.add(IntCellValue(iVal));
          } else if (dVal != null) {
            cellValues.add(DoubleCellValue(dVal));
          } else {
            cellValues.add(TextCellValue(str));
          }
        }
        matrixSheet.appendRow(cellValues);
      }

      // -----------------------------------------------------------------------
      // Sheet 2: Student Census Counts (Import Compatible Format)
      // -----------------------------------------------------------------------
      final Sheet censusSheet = excel['Student_Census_Counts'];
      censusSheet.appendRow([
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

      const censusSql = '''
        SELECT s.udise_code, s.name as school_name, z.name as zone_name, r.name as region_name,
               cl.name as class_name, sc.id as sc_id, sc.boys_count, sc.girls_count
        FROM student_counts sc
        JOIN schools s ON sc.school_id = s.id
        JOIN zones z ON s.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        JOIN class_levels cl ON sc.class_level_id = cl.id
        WHERE sc.academic_year_id = ?
        ORDER BY r.name ASC, z.name ASC, s.name ASC, cl.display_order ASC
      ''';
      final censusRes = await db.rawQuery(censusSql, [activeAyId]);
      final castes = await db.query('caste_categories');
      int? scCasteId;
      int? oebcCasteId;
      for (var c in castes) {
        final code = (c['code'] as String).toUpperCase().trim();
        if (code == 'SC') scCasteId = c['id'] as int;
        if (code == 'OEBC') oebcCasteId = c['id'] as int;
      }

      for (var r in censusRes) {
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

        censusSheet.appendRow([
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

      // -----------------------------------------------------------------------
      // Sheet 3: Schools Directory (Import Compatible Format)
      // -----------------------------------------------------------------------
      final Sheet schoolsSheet = excel['Schools_Directory'];
      schoolsSheet.appendRow([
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

      const schoolsSql = '''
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
      final schoolsRes = await db.rawQuery(schoolsSql);

      for (var s in schoolsRes) {
        schoolsSheet.appendRow([
          TextCellValue(s['udise_code'] as String? ?? ''),
          TextCellValue(s['name'] as String? ?? ''),
          TextCellValue(s['zone_code'] as String? ?? ''),
          TextCellValue(s['management_type'] as String? ?? 'Government'),
          TextCellValue(s['headmaster_name'] as String? ?? ''),
          TextCellValue(s['phone'] as String? ?? ''),
          TextCellValue(s['address'] as String? ?? ''),
          IntCellValue(s['uniform_enabled'] as int? ?? 1),
          TextCellValue(s['uniform_classes'] as String? ?? ''),
          IntCellValue(s['ncert_enabled'] as int? ?? 1),
          TextCellValue(s['ncert_classes'] as String? ?? ''),
          IntCellValue(s['samacheer_enabled'] as int? ?? 1),
          TextCellValue(s['samacheer_classes'] as String? ?? ''),
          IntCellValue(s['cursive_notebook_enabled'] as int? ?? 1),
          TextCellValue(s['cursive_notebook_classes'] as String? ?? ''),
          IntCellValue(s['exercise_notebook_enabled'] as int? ?? 1),
          TextCellValue(s['exercise_notebook_classes'] as String? ?? ''),
        ]);
      }

      // -----------------------------------------------------------------------
      // Sheet 4: Uniform Catalog
      // -----------------------------------------------------------------------
      try {
        final Sheet uniformSheet = excel['Uniform_Catalog'];
        uniformSheet.appendRow([
          TextCellValue('Item Code'),
          TextCellValue('Name'),
          TextCellValue('Category / Type'),
          TextCellValue('Unit'),
          TextCellValue('Rate / Price (₹)'),
          TextCellValue('Description'),
        ]);
        final uniforms = await db.query('uniform_items', orderBy: 'id ASC');
        for (var u in uniforms) {
          uniformSheet.appendRow([
            TextCellValue(u['code'] as String? ?? ''),
            TextCellValue(u['name'] as String? ?? ''),
            TextCellValue(u['item_type'] as String? ?? 'Garment'),
            TextCellValue(u['unit'] as String? ?? 'Meters'),
            DoubleCellValue((u['rate_per_meter'] as num?)?.toDouble() ?? 0.0),
            TextCellValue(u['description'] as String? ?? ''),
          ]);
        }
      } catch (_) {}

      // -----------------------------------------------------------------------
      // Sheet 5: Textbook Catalog
      // -----------------------------------------------------------------------
      try {
        final Sheet textbookSheet = excel['Textbook_Catalog'];
        textbookSheet.appendRow([
          TextCellValue('Book Code'),
          TextCellValue('Title'),
          TextCellValue('Class Level'),
          TextCellValue('Syllabus'),
          TextCellValue('Subject'),
          TextCellValue('Unit Price (₹)'),
        ]);
        final textbooks = await db.rawQuery('''
          SELECT tb.*, cl.name as class_name
          FROM textbooks tb
          LEFT JOIN class_levels cl ON tb.class_level_id = cl.id
          ORDER BY tb.id ASC
        ''');
        for (var tbItem in textbooks) {
          textbookSheet.appendRow([
            TextCellValue(tbItem['code'] as String? ?? ''),
            TextCellValue(tbItem['name'] as String? ?? ''),
            TextCellValue(tbItem['class_name'] as String? ?? ''),
            TextCellValue(tbItem['syllabus'] as String? ?? ''),
            TextCellValue(tbItem['subject'] as String? ?? ''),
            DoubleCellValue((tbItem['rate'] as num?)?.toDouble() ?? 0.0),
          ]);
        }
      } catch (_) {}

      // -----------------------------------------------------------------------
      // Sheet 6: Notebook Catalog
      // -----------------------------------------------------------------------
      try {
        final Sheet notebookSheet = excel['Notebook_Catalog'];
        notebookSheet.appendRow([
          TextCellValue('Notebook Code'),
          TextCellValue('Title'),
          TextCellValue('Class Level'),
          TextCellValue('Notebook Type'),
          TextCellValue('Page Count'),
          TextCellValue('Unit Price (₹)'),
        ]);
        final notebooks = await db.rawQuery('''
          SELECT nb.*, cl.name as class_name
          FROM notebook_items nb
          LEFT JOIN class_levels cl ON nb.class_level_id = cl.id
          ORDER BY nb.id ASC
        ''');
        for (var nbItem in notebooks) {
          notebookSheet.appendRow([
            TextCellValue(nbItem['code'] as String? ?? ''),
            TextCellValue(nbItem['name'] as String? ?? ''),
            TextCellValue(nbItem['class_name'] as String? ?? ''),
            TextCellValue(nbItem['type'] as String? ?? ''),
            IntCellValue(nbItem['page_count'] as int? ?? 80),
            DoubleCellValue((nbItem['rate'] as num?)?.toDouble() ?? 0.0),
          ]);
        }
      } catch (_) {}

      // Save workbook file
      final excelService = ExcelService();
      final savePath = await excelService.saveExcelWithPicker(
        excel,
        'DSE_Master_Database_Backup.xlsx',
      );

      if (savePath.isEmpty) {
        return BackupResult(
          success: false,
          backupFilePath: '',
          message: 'Export canceled by user.',
        );
      }

      return BackupResult(
        success: true,
        backupFilePath: savePath,
        message: 'Master Excel backup successfully created (.xlsx).',
      );
    } catch (e) {
      return BackupResult(
        success: false,
        backupFilePath: '',
        message: 'Excel Export failed: $e',
      );
    }
  }

  /// Imports application state from an Excel backup workbook (.xlsx)
  Future<RestoreResult> importMasterDatabaseFromExcel(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return RestoreResult(
          success: false,
          message: 'Selected Excel file does not exist.',
        );
      }

      final db = await _dbHelper.database;
      final ayRes = await db.query('academic_years',
          where: 'is_active = 1', limit: 1);
      final activeAyId = ayRes.isNotEmpty ? (ayRes.first['id'] as int) : 1;

      final excelService = ExcelService();

      // 1. Import Schools from Excel
      final schoolRes = await excelService.importSchoolsFromExcel(filePath);

      // 2. Import Student Counts from Excel
      final countRes = await excelService.importStudentCountsFromExcel(
        filePath: filePath,
        academicYearId: activeAyId,
      );

      final totalRows =
          schoolRes.totalRowsProcessed + countRes.totalRowsProcessed;

      if (totalRows == 0) {
        return RestoreResult(
          success: false,
          message: 'No readable data rows found in the selected Excel file.',
        );
      }

      return RestoreResult(
        success: true,
        message:
            'Multi-Sheet Excel Data Imported Successfully!\n• Schools Processed: ${schoolRes.totalRowsProcessed} (${schoolRes.rowsInsertedOrUpdated} updated/inserted)\n• Student Census Records Processed: ${countRes.totalRowsProcessed} (${countRes.rowsInsertedOrUpdated} updated)',
      );
    } catch (e) {
      return RestoreResult(
        success: false,
        message: 'Excel Import failed: $e',
      );
    }
  }
}
