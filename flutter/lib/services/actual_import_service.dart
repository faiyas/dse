import 'dart:io';
import 'package:excel/excel.dart';
import '../database/database_helper.dart';
import '../repositories/actual_student_repository.dart';
import '../repositories/actual_budget_repository.dart';
import '../repositories/actual_textbook_repository.dart';
import '../repositories/actual_uniform_repository.dart';
import '../repositories/actual_notebook_repository.dart';
import 'excel_service.dart';

class ActualImportResult {
  final int totalRowsProcessed;
  final int rowsInsertedOrUpdated;
  final int rowsFailed;
  final List<String> errorMessages;

  ActualImportResult({
    required this.totalRowsProcessed,
    required this.rowsInsertedOrUpdated,
    required this.rowsFailed,
    required this.errorMessages,
  });

  bool get isSuccess => rowsFailed == 0;
}

class ActualImportService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ActualStudentRepository _studentRepo = ActualStudentRepository();
  final ActualBudgetRepository _budgetRepo = ActualBudgetRepository();
  final ActualTextbookRepository _actTbRepo = ActualTextbookRepository();
  final ActualUniformRepository _actUniformRepo = ActualUniformRepository();
  final ActualNotebookRepository _actNotebookRepo = ActualNotebookRepository();

  /// 1. Imports verified Actual Student Counts from an Excel file (.xlsx)
  Future<ActualImportResult> importActualStudentCounts({
    required String filePath,
    required int academicYearId,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return ActualImportResult(
        totalRowsProcessed: 0,
        rowsInsertedOrUpdated: 0,
        rowsFailed: 1,
        errorMessages: ['File not found at $filePath'],
      );
    }

    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final db = await _dbHelper.database;

    final schools = await db.query('schools');
    final Map<String, int> udiseToSchoolId = {
      for (var s in schools)
        (s['udise_code'] as String).trim().toLowerCase(): (s['id'] as int),
    };

    final classLevels = await db.query('class_levels');
    final Map<String, int> nameToClassId = {
      for (var cl in classLevels)
        (cl['name'] as String).trim().toLowerCase(): (cl['id'] as int),
    };

    final casteCats = await db.query('caste_categories');
    final Map<String, int> codeToCasteId = {
      for (var c in casteCats)
        (c['code'] as String).trim().toUpperCase(): (c['id'] as int),
    };

    int processed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    // Class name normalizer
    String normClass(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final Map<String, int> normalizedClassMap = {};
    for (var cl in classLevels) {
      final cName = (cl['name'] as String).trim().toLowerCase();
      final cId = cl['id'] as int;
      normalizedClassMap[cName] = cId;
      normalizedClassMap[normClass(cName)] = cId;
      final numOnly = cName.replaceAll(RegExp(r'[^0-9]'), '');
      if (numOnly.isNotEmpty) {
        normalizedClassMap[numOnly] = cId;
        normalizedClassMap['class $numOnly'] = cId;
        normalizedClassMap['class$numOnly'] = cId;
        normalizedClassMap['std $numOnly'] = cId;
      }
    }

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table]!;
      if (sheet.maxRows <= 1) continue;

      // Check header row for dynamic column mapping
      final headerRow = sheet.rows.first;
      int udiseIdx = 0;
      int classIdx = -1;
      int boysIdx = -1;
      int girlsIdx = -1;
      int scBoysIdx = -1;
      int scGirlsIdx = -1;
      int oebcBoysIdx = -1;
      int oebcGirlsIdx = -1;

      for (int c = 0; c < headerRow.length; c++) {
        final h = ExcelService.getCellValueString(headerRow[c]).toUpperCase().replaceAll('_', ' ').trim();
        if (h.contains('UDISE')) udiseIdx = c;
        else if (h.contains('CLASS') || h == 'STD' || h == 'STANDARD') classIdx = c;
        else if (h == 'BOYS COUNT' || h == 'BOYS' || h == 'BOYS ENROLLED') boysIdx = c;
        else if (h == 'GIRLS COUNT' || h == 'GIRLS' || h == 'GIRLS ENROLLED') girlsIdx = c;
        else if (h == 'SC BOYS' || h == 'SC (BOYS)' || h == 'BOYS SC') scBoysIdx = c;
        else if (h == 'SC GIRLS' || h == 'SC (GIRLS)' || h == 'GIRLS SC') scGirlsIdx = c;
        else if (h == 'OEBC BOYS' || h == 'OBC BOYS' || h == 'OEBC (BOYS)') oebcBoysIdx = c;
        else if (h == 'OEBC GIRLS' || h == 'OBC GIRLS' || h == 'OEBC (GIRLS)') oebcGirlsIdx = c;
      }

      // Default fallbacks based on template: [UDISE, School Name, Class Level, Boys, Girls, SC Boys, SC Girls, OEBC Boys, OEBC Girls]
      if (classIdx == -1) {
        // If row length > 8, template has School Name at index 1 and Class at index 2
        final hasSchoolNameCol = headerRow.length >= 9;
        classIdx = hasSchoolNameCol ? 2 : 1;
        boysIdx = hasSchoolNameCol ? 3 : 2;
        girlsIdx = hasSchoolNameCol ? 4 : 3;
        scBoysIdx = hasSchoolNameCol ? 5 : 4;
        scGirlsIdx = hasSchoolNameCol ? 6 : 5;
        oebcBoysIdx = hasSchoolNameCol ? 7 : 6;
        oebcGirlsIdx = hasSchoolNameCol ? 8 : 7;
      }

      for (int rowIndex = 1; rowIndex < sheet.maxRows; rowIndex++) {
        final row = sheet.rows[rowIndex];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;

        final udise = ExcelService.getCellValueString(row.elementAtOrNull(udiseIdx)).toLowerCase().trim();
        final className = ExcelService.getCellValueString(row.elementAtOrNull(classIdx)).toLowerCase().trim();
        if (udise.isEmpty || className.isEmpty) continue;

        processed++;

        final schoolId = udiseToSchoolId[udise];
        final classId = nameToClassId[className] ??
            normalizedClassMap[className] ??
            normalizedClassMap[normClass(className)];

        if (schoolId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: UDISE "$udise" not found in master.');
          continue;
        }
        if (classId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Class "$className" not recognized.');
          continue;
        }

        final boys = (boysIdx != -1 && boysIdx < row.length) ? (int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(boysIdx)).replaceAll(',', '').trim()) ?? 0) : 0;
        final girls = (girlsIdx != -1 && girlsIdx < row.length) ? (int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(girlsIdx)).replaceAll(',', '').trim()) ?? 0) : 0;
        final scBoys = (scBoysIdx != -1 && scBoysIdx < row.length) ? (int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(scBoysIdx)).replaceAll(',', '').trim()) ?? 0) : 0;
        final scGirls = (scGirlsIdx != -1 && scGirlsIdx < row.length) ? (int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(scGirlsIdx)).replaceAll(',', '').trim()) ?? 0) : 0;
        final oebcBoys = (oebcBoysIdx != -1 && oebcBoysIdx < row.length) ? (int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(oebcBoysIdx)).replaceAll(',', '').trim()) ?? 0) : 0;
        final oebcGirls = (oebcGirlsIdx != -1 && oebcGirlsIdx < row.length) ? (int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(oebcGirlsIdx)).replaceAll(',', '').trim()) ?? 0) : 0;

        final casteCounts = <int, Map<String, int>>{};
        final scId = codeToCasteId['SC'];
        final oebcId = codeToCasteId['OEBC'];

        if (scId != null) casteCounts[scId] = {'boys': scBoys, 'girls': scGirls};
        if (oebcId != null) casteCounts[oebcId] = {'boys': oebcBoys, 'girls': oebcGirls};

        try {
          await _studentRepo.saveStudentCount(
            schoolId: schoolId,
            academicYearId: academicYearId,
            classLevelId: classId,
            boysCount: boys,
            girlsCount: girls,
            casteCounts: casteCounts,
          );
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Failed to save: ${e.toString()}');
        }
      }
    }

    return ActualImportResult(
      totalRowsProcessed: processed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  /// 2. Imports verified Actual Textbook Distributions from Excel
  Future<ActualImportResult> importActualTextbookDistributions({
    required String filePath,
    required int academicYearId,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return ActualImportResult(
        totalRowsProcessed: 0,
        rowsInsertedOrUpdated: 0,
        rowsFailed: 1,
        errorMessages: ['File not found at $filePath'],
      );
    }

    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final db = await _dbHelper.database;

    final schools = await db.query('schools');
    final Map<String, int> udiseToSchoolId = {
      for (var s in schools)
        (s['udise_code'] as String).trim().toLowerCase(): (s['id'] as int),
    };

    final books = await db.query('textbooks');
    final Map<String, int> codeToBookId = {
      for (var b in books)
        (b['code'] as String).trim().toLowerCase(): (b['id'] as int),
    };

    int processed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table]!;
      if (sheet.maxRows <= 1) continue;

      for (int rowIndex = 1; rowIndex < sheet.maxRows; rowIndex++) {
        final row = sheet.rows[rowIndex];
        if (row.isEmpty) continue;

        // Expect: [UDISE, Book Code, SC Beneficiaries, OEBC Beneficiaries, Old Stock, Received Qty, Distributed Qty, Actual Rate]
        final udise = ExcelService.getCellValueString(row.elementAtOrNull(0)).toLowerCase();
        final bookCode = ExcelService.getCellValueString(row.elementAtOrNull(1)).toLowerCase();
        if (udise.isEmpty || bookCode.isEmpty) continue;

        processed++;

        final schoolId = udiseToSchoolId[udise];
        final textbookId = codeToBookId[bookCode];

        if (schoolId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: School UDISE "$udise" not found.');
          continue;
        }
        if (textbookId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Book Code "$bookCode" not found.');
          continue;
        }

        final sc = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(2))) ?? 0;
        final oebc = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(3))) ?? 0;
        final oldS = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(4))) ?? 0;
        final recv = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(5))) ?? 0;
        final dist = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(6))) ?? 0;
        final rate = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(7))) ?? 0.0;

        try {
          await _actTbRepo.saveActualDistribution(
            academicYearId: academicYearId,
            schoolId: schoolId,
            textbookId: textbookId,
            scBeneficiaries: sc,
            oebcBeneficiaries: oebc,
            oldStock: oldS,
            receivedQuantity: recv,
            distributedQuantity: dist,
            actualRate: rate,
          );
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Failed to save: ${e.toString()}');
        }
      }
    }

    return ActualImportResult(
      totalRowsProcessed: processed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  /// 3. Imports verified Actual Uniform Distributions from Excel
  Future<ActualImportResult> importActualUniformDistributions({
    required String filePath,
    required int academicYearId,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return ActualImportResult(
        totalRowsProcessed: 0,
        rowsInsertedOrUpdated: 0,
        rowsFailed: 1,
        errorMessages: ['File not found at $filePath'],
      );
    }

    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final db = await _dbHelper.database;

    final schools = await db.query('schools');
    final Map<String, int> udiseToSchoolId = {
      for (var s in schools)
        (s['udise_code'] as String).trim().toLowerCase(): (s['id'] as int),
    };

    final items = await db.query('uniform_items');
    final Map<String, int> codeToItemId = {
      for (var i in items)
        (i['code'] as String).trim().toLowerCase(): (i['id'] as int),
    };

    int processed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table]!;
      if (sheet.maxRows <= 1) continue;

      for (int rowIndex = 1; rowIndex < sheet.maxRows; rowIndex++) {
        final row = sheet.rows[rowIndex];
        if (row.isEmpty) continue;

        // Expect: [UDISE, Uniform Item Code, Target Qty, Old Stock, Received Sets, Distributed Sets, Actual Cloth Cost, Actual Stitching Cost]
        final udise = ExcelService.getCellValueString(row.elementAtOrNull(0)).toLowerCase();
        final itemCode = ExcelService.getCellValueString(row.elementAtOrNull(1)).toLowerCase();
        if (udise.isEmpty || itemCode.isEmpty) continue;

        processed++;

        final schoolId = udiseToSchoolId[udise];
        final itemId = codeToItemId[itemCode];

        if (schoolId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: School UDISE "$udise" not found.');
          continue;
        }
        if (itemId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Uniform item "$itemCode" not found.');
          continue;
        }

        final target = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(2))) ?? 0;
        final oldS = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(3))) ?? 0;
        final recv = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(4))) ?? 0;
        final dist = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(5))) ?? 0;
        final cloth = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(6))) ?? 0.0;
        final stitch = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(7))) ?? 0.0;

        try {
          await _actUniformRepo.saveActualDistribution(
            academicYearId: academicYearId,
            schoolId: schoolId,
            uniformItemId: itemId,
            targetQty: target,
            oldStock: oldS,
            receivedQty: recv,
            distributedQty: dist,
            actualClothCost: cloth,
            actualStitchingCost: stitch,
          );
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Failed to save: ${e.toString()}');
        }
      }
    }

    return ActualImportResult(
      totalRowsProcessed: processed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  /// 4. Imports verified Actual Notebook Distributions from Excel
  Future<ActualImportResult> importActualNotebookDistributions({
    required String filePath,
    required int academicYearId,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return ActualImportResult(
        totalRowsProcessed: 0,
        rowsInsertedOrUpdated: 0,
        rowsFailed: 1,
        errorMessages: ['File not found at $filePath'],
      );
    }

    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final db = await _dbHelper.database;

    final schools = await db.query('schools');
    final Map<String, int> udiseToSchoolId = {
      for (var s in schools)
        (s['udise_code'] as String).trim().toLowerCase(): (s['id'] as int),
    };

    final items = await db.query('notebook_items');
    final Map<String, int> codeToItemId = {
      for (var i in items)
        (i['code'] as String).trim().toLowerCase(): (i['id'] as int),
    };

    int processed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table]!;
      if (sheet.maxRows <= 1) continue;

      for (int rowIndex = 1; rowIndex < sheet.maxRows; rowIndex++) {
        final row = sheet.rows[rowIndex];
        if (row.isEmpty) continue;

        final udise = ExcelService.getCellValueString(row.elementAtOrNull(0)).toLowerCase();
        final itemCode = ExcelService.getCellValueString(row.elementAtOrNull(1)).toLowerCase();
        if (udise.isEmpty || itemCode.isEmpty) continue;

        processed++;

        final schoolId = udiseToSchoolId[udise];
        final itemId = codeToItemId[itemCode];

        if (schoolId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: School UDISE "$udise" not found.');
          continue;
        }
        if (itemId == null) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Notebook item "$itemCode" not found.');
          continue;
        }

        final sc = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(2))) ?? 0;
        final oebc = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(3))) ?? 0;
        final oldS = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(4))) ?? 0;
        final recv = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(5))) ?? 0;
        final dist = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(6))) ?? 0;
        final rate = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(7))) ?? 0.0;

        try {
          await _actNotebookRepo.saveActualDistribution(
            academicYearId: academicYearId,
            schoolId: schoolId,
            notebookItemId: itemId,
            scBeneficiaries: sc,
            oebcBeneficiaries: oebc,
            oldStock: oldS,
            receivedQuantity: recv,
            distributedQuantity: dist,
            actualRate: rate,
          );
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Failed to save: ${e.toString()}');
        }
      }
    }

    return ActualImportResult(
      totalRowsProcessed: processed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }

  /// 5. Imports verified Actual Budget Allocations from Excel
  Future<ActualImportResult> importActualBudgetAllocations({
    required String filePath,
    required int academicYearId,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return ActualImportResult(
        totalRowsProcessed: 0,
        rowsInsertedOrUpdated: 0,
        rowsFailed: 1,
        errorMessages: ['File not found at $filePath'],
      );
    }

    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final db = await _dbHelper.database;
    final ayList = await db.query('academic_years');
    final Map<String, int> ayNameToId = {
      for (var ay in ayList)
        (ay['name'] as String).trim().toLowerCase(): (ay['id'] as int),
    };

    int processed = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table]!;
      if (sheet.maxRows <= 1) continue;

      for (int rowIndex = 1; rowIndex < sheet.maxRows; rowIndex++) {
        final row = sheet.rows[rowIndex];
        if (row.isEmpty || row.every((c) => c == null || c.value == null)) continue;

        processed++;
        try {
          final sessionName = ExcelService.getCellValueString(row.elementAtOrNull(0)).trim().toLowerCase();
          final targetAyId = (sessionName.isNotEmpty && ayNameToId.containsKey(sessionName))
              ? ayNameToId[sessionName]!
              : academicYearId;

          final cloth = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(1)).replaceAll(',', '').trim()) ?? 0.0;
          final stitching = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(2)).replaceAll(',', '').trim()) ?? 0.0;
          final ncertB = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(3)).replaceAll(',', '').trim()) ?? 0.0;
          final samB = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(4)).replaceAll(',', '').trim()) ?? 0.0;
          final ncertN = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(5)).replaceAll(',', '').trim()) ?? 0.0;
          final samN = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(6)).replaceAll(',', '').trim()) ?? 0.0;

          await _budgetRepo.saveBudgetAllocations(
            academicYearId: targetAyId,
            clothBudget: cloth,
            stitchingBudget: stitching,
            ncertBooks: ncertB,
            samacheerBooks: samB,
            ncertNotes: ncertN,
            samacheerNotes: samN,
          );
          successCount++;
        } catch (e) {
          failedCount++;
          errors.add('Row ${rowIndex + 1}: Failed to save budget allocation: ${e.toString()}');
        }
      }
    }

    return ActualImportResult(
      totalRowsProcessed: processed,
      rowsInsertedOrUpdated: successCount,
      rowsFailed: failedCount,
      errorMessages: errors,
    );
  }
}
