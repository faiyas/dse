import '../database/database_helper.dart';

class ActualBudgetModel {
  final int id;
  final int academicYearId;
  final double clothBudget;
  final double stitchingBudget;
  final double shoeBudget;
  final double bagBudget;
  final double ncertBooks;
  final double samacheerBooks;
  final double ncertNotes;
  final double samacheerNotes;
  final String createdAt;
  final String updatedAt;

  ActualBudgetModel({
    required this.id,
    required this.academicYearId,
    required this.clothBudget,
    required this.stitchingBudget,
    this.shoeBudget = 0.0,
    this.bagBudget = 0.0,
    required this.ncertBooks,
    required this.samacheerBooks,
    required this.ncertNotes,
    required this.samacheerNotes,
    required this.createdAt,
    required this.updatedAt,
  });

  double get totalActualBudget =>
      clothBudget +
      stitchingBudget +
      shoeBudget +
      bagBudget +
      ncertBooks +
      samacheerBooks +
      ncertNotes +
      samacheerNotes;

  factory ActualBudgetModel.fromMap(Map<String, dynamic> map) {
    return ActualBudgetModel(
      id: map['id'] as int,
      academicYearId: map['academic_year_id'] as int,
      clothBudget: (map['cloth_budget'] as num? ?? 0.0).toDouble(),
      stitchingBudget: (map['stitching_budget'] as num? ?? 0.0).toDouble(),
      shoeBudget: (map['shoe_budget'] as num? ?? 0.0).toDouble(),
      bagBudget: (map['bag_budget'] as num? ?? 0.0).toDouble(),
      ncertBooks: (map['ncert_books'] as num? ?? 0.0).toDouble(),
      samacheerBooks: (map['samacheer_books'] as num? ?? 0.0).toDouble(),
      ncertNotes: (map['ncert_notes'] as num? ?? 0.0).toDouble(),
      samacheerNotes: (map['samacheer_notes'] as num? ?? 0.0).toDouble(),
      createdAt: (map['created_at'] as String?) ?? '',
      updatedAt: (map['updated_at'] as String?) ?? '',
    );
  }
}

class ActualBudgetRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<ActualBudgetModel?> getBudgetForAcademicYear(int academicYearId) async {
    await _dbHelper.ensureActualSchemaPublic();
    final db = await _dbHelper.database;
    final res = await db.query(
      'actual_budgets',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    if (res.isNotEmpty) {
      return ActualBudgetModel.fromMap(res.first);
    }
    return null;
  }

  Future<void> saveBudgetAllocations({
    required int academicYearId,
    required double clothBudget,
    required double stitchingBudget,
    double shoeBudget = 0.0,
    double bagBudget = 0.0,
    required double ncertBooks,
    required double samacheerBooks,
    required double ncertNotes,
    required double samacheerNotes,
  }) async {
    await _dbHelper.ensureActualSchemaPublic();
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final existing = await db.query(
      'actual_budgets',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'actual_budgets',
        {
          'cloth_budget': clothBudget,
          'stitching_budget': stitchingBudget,
          'shoe_budget': shoeBudget,
          'bag_budget': bagBudget,
          'ncert_books': ncertBooks,
          'samacheer_books': samacheerBooks,
          'ncert_notes': ncertNotes,
          'samacheer_notes': samacheerNotes,
          'updated_at': now,
        },
        where: 'academic_year_id = ?',
        whereArgs: [academicYearId],
      );
    } else {
      await db.insert('actual_budgets', {
        'academic_year_id': academicYearId,
        'cloth_budget': clothBudget,
        'stitching_budget': stitchingBudget,
        'shoe_budget': shoeBudget,
        'bag_budget': bagBudget,
        'ncert_books': ncertBooks,
        'samacheer_books': samacheerBooks,
        'ncert_notes': ncertNotes,
        'samacheer_notes': samacheerNotes,
        'created_at': now,
        'updated_at': now,
      });
    }
  }
}
