import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../database/database_helper.dart';
import '../models/procurement_budget_model.dart';

class ProcurementBudgetRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ProcurementBudgetAllocation>> getAllocationsForAcademicYear(
    int academicYearId,
  ) async {
    await _dbHelper.ensureBudgetSchemaPublic();
    final db = await _dbHelper.database;
    final res = await db.query(
      'procurement_budget_allocations',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
      orderBy: 'community ASC, region ASC',
    );
    return res.map((m) => ProcurementBudgetAllocation.fromMap(m)).toList();
  }

  Future<void> saveAllocation(ProcurementBudgetAllocation allocation) async {
    await _dbHelper.ensureBudgetSchemaPublic();
    final db = await _dbHelper.database;
    await db.insert(
      'procurement_budget_allocations',
      allocation.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveAllAllocations(
    List<ProcurementBudgetAllocation> allocations,
  ) async {
    await _dbHelper.ensureBudgetSchemaPublic();
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final alloc in allocations) {
        batch.insert(
          'procurement_budget_allocations',
          alloc.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> deleteAllocationsForAcademicYear(int academicYearId) async {
    final db = await _dbHelper.database;
    await db.delete(
      'procurement_budget_allocations',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );
  }
}
