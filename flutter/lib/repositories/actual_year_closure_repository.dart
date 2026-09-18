import '../database/database_helper.dart';

class ActualYearClosureModel {
  final int id;
  final int academicYearId;
  final String status; // 'DRAFT', 'VERIFIED', 'FINALIZED'
  final String? closedBy;
  final String? closedAt;
  final String? notes;

  ActualYearClosureModel({
    required this.id,
    required this.academicYearId,
    required this.status,
    this.closedBy,
    this.closedAt,
    this.notes,
  });

  bool get isFinalized => status.toUpperCase() == 'FINALIZED';
  bool get isVerified => status.toUpperCase() == 'VERIFIED';
  bool get isDraft => status.toUpperCase() == 'DRAFT';

  factory ActualYearClosureModel.fromMap(Map<String, dynamic> map) {
    return ActualYearClosureModel(
      id: map['id'] as int,
      academicYearId: map['academic_year_id'] as int,
      status: (map['status'] as String?) ?? 'DRAFT',
      closedBy: map['closed_by'] as String?,
      closedAt: map['closed_at'] as String?,
      notes: map['notes'] as String?,
    );
  }
}

class ActualYearClosureRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<ActualYearClosureModel> getClosureStatus(int academicYearId) async {
    final db = await _dbHelper.database;
    final res = await db.query(
      'actual_year_closures',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );

    if (res.isNotEmpty) {
      return ActualYearClosureModel.fromMap(res.first);
    }

    return ActualYearClosureModel(
      id: -1,
      academicYearId: academicYearId,
      status: 'DRAFT',
    );
  }

  Future<void> updateClosureStatus({
    required int academicYearId,
    required String status,
    String? closedBy,
    String? notes,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final existing = await db.query(
      'actual_year_closures',
      where: 'academic_year_id = ?',
      whereArgs: [academicYearId],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'actual_year_closures',
        {
          'status': status,
          'closed_by': closedBy,
          'closed_at': now,
          if (notes != null) 'notes': notes,
        },
        where: 'academic_year_id = ?',
        whereArgs: [academicYearId],
      );
    } else {
      await db.insert('actual_year_closures', {
        'academic_year_id': academicYearId,
        'status': status,
        'closed_by': closedBy,
        'closed_at': now,
        'notes': notes,
      });
    }
  }
}
