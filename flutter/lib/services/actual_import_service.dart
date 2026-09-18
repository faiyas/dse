import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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

    for (var table in excel.tables.keys) {
      final sheet = excel.tables[table]!;
      if (sheet.maxRows <= 1) continue;

      for (int rowIndex = 1; rowIndex < sheet.maxRows; rowIndex++) {
        final row = sheet.rows[rowIndex];
        if (row.isEmpty) continue;

        final udise = ExcelService.getCellValueString(row.elementAtOrNull(0)).toLowerCase();
        final className = ExcelService.getCellValueString(row.elementAtOrNull(1)).toLowerCase();
        if (udise.isEmpty || className.isEmpty) continue;

        processed++;

        final schoolId = udiseToSchoolId[udise];
        final classId = nameToClassId[className];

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

        final boys = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(2))) ?? 0;
        final girls = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(3))) ?? 0;
        final scBoys = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(4))) ?? 0;
        final scGirls = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(5))) ?? 0;
        final oebcBoys = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(6))) ?? 0;
        final oebcGirls = int.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(7))) ?? 0;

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

        processed++;
        try {
          final cloth = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(1))) ?? 0.0;
          final stitching = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(2))) ?? 0.0;
          final ncertB = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(3))) ?? 0.0;
          final samB = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(4))) ?? 0.0;
          final ncertN = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(5))) ?? 0.0;
          final samN = double.tryParse(ExcelService.getCellValueString(row.elementAtOrNull(6))) ?? 0.0;

          await _budgetRepo.saveBudgetAllocations(
            academicYearId: academicYearId,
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
