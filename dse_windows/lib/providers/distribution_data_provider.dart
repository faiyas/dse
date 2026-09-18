import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';

// Models
class SchoolContext {
  final int id;
  final String name;
  final String udiseCode;
  SchoolContext({required this.id, required this.name, required this.udiseCode});
  factory SchoolContext.fromMap(Map<String, dynamic> map) =>
      SchoolContext(id: map['id'], name: map['name'], udiseCode: map['udise_code']);
}

class CasteCategory {
  final int id;
  final String name;
  CasteCategory({required this.id, required this.name});
  factory CasteCategory.fromMap(Map<String, dynamic> m) =>
      CasteCategory(id: m['id'], name: m['name']);
}

class StudentCountEntry {
  int? id;
  final int schoolId;
  final int classLevelId;
  final int academicYearId;
  int boysCount;
  int girlsCount;
  // Caste breakdown: map of casteId -> {boys, girls}
  Map<int, Map<String, int>> casteBreakdown;

  StudentCountEntry({
    this.id,
    required this.schoolId,
    required this.classLevelId,
    required this.academicYearId,
    this.boysCount = 0,
    this.girlsCount = 0,
    Map<int, Map<String, int>>? casteBreakdown,
  }) : casteBreakdown = casteBreakdown ?? {};
}

class TextbookDistributionEntry {
  int? id;
  final int schoolId;
  final int classLevelId;
  final int textbookId;
  final int academicYearId;
  int boysCount;
  int girlsCount;
  int oldStock;

  TextbookDistributionEntry({
    this.id,
    required this.schoolId,
    required this.classLevelId,
    required this.textbookId,
    required this.academicYearId,
    this.boysCount = 0,
    this.girlsCount = 0,
    this.oldStock = 0,
  });

  factory TextbookDistributionEntry.fromMap(Map<String, dynamic> m) =>
      TextbookDistributionEntry(
        id: m['id'],
        schoolId: m['school_id'],
        classLevelId: m['class_level_id'],
        textbookId: m['textbook_id'],
        academicYearId: m['academic_year_id'],
        boysCount: m['boys_count'] ?? 0,
        girlsCount: m['girls_count'] ?? 0,
        oldStock: m['old_stock'] ?? 0,
      );
}

class NotebookDistributionEntry {
  int? id;
  final int schoolId;
  final int classLevelId;
  final int notebookItemId;
  final int academicYearId;
  int boysCount;
  int girlsCount;
  int oldStock;

  NotebookDistributionEntry({
    this.id,
    required this.schoolId,
    required this.classLevelId,
    required this.notebookItemId,
    required this.academicYearId,
    this.boysCount = 0,
    this.girlsCount = 0,
    this.oldStock = 0,
  });

  factory NotebookDistributionEntry.fromMap(Map<String, dynamic> m) =>
      NotebookDistributionEntry(
        id: m['id'],
        schoolId: m['school_id'],
        classLevelId: m['class_level_id'],
        notebookItemId: m['notebook_item_id'],
        academicYearId: m['academic_year_id'],
        boysCount: m['boys_count'] ?? 0,
        girlsCount: m['girls_count'] ?? 0,
        oldStock: m['old_stock'] ?? 0,
      );
}

class UniformDistributionEntry {
  int? id;
  final int schoolId;
  final int classLevelId;
  final int itemId;
  final int academicYearId;
  int boysCount;
  int girlsCount;
  int distributedQuantity;
  String distributionDate;

  UniformDistributionEntry({
    this.id,
    required this.schoolId,
    required this.classLevelId,
    required this.itemId,
    required this.academicYearId,
    this.boysCount = 0,
    this.girlsCount = 0,
    this.distributedQuantity = 0,
    this.distributionDate = '',
  });

  factory UniformDistributionEntry.fromMap(Map<String, dynamic> m) =>
      UniformDistributionEntry(
        id: m['id'],
        schoolId: m['school_id'],
        classLevelId: m['class_level_id'],
        itemId: m['item_id'],
        academicYearId: m['academic_year_id'],
        boysCount: m['boys_count'] ?? 0,
        girlsCount: m['girls_count'] ?? 0,
        distributedQuantity: m['distributed_quantity'] ?? 0,
        distributionDate: m['distribution_date'] ?? '',
      );
}

// Provider
class DistributionDataProvider with ChangeNotifier {
  List<SchoolContext> _schools = [];
  List<CasteCategory> _casteCategories = [];

  SchoolContext? _selectedSchool;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _saveMessage;

  List<SchoolContext> get schools => _schools;
  List<CasteCategory> get casteCategories => _casteCategories;
  SchoolContext? get selectedSchool => _selectedSchool;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get saveMessage => _saveMessage;

  void selectSchool(SchoolContext? school) {
    _selectedSchool = school;
    notifyListeners();
  }

  void clearSaveMessage() {
    _saveMessage = null;
    notifyListeners();
  }

  Future<void> loadSchools() async {
    _isLoading = true;
    notifyListeners();
    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('School', orderBy: 'name ASC');
      _schools = result.map((m) => SchoolContext.fromMap(m)).toList();
      final casteResult = await db.query('CasteCategory', orderBy: 'id ASC');
      _casteCategories = casteResult.map((m) => CasteCategory.fromMap(m)).toList();
    } catch (e) {
      debugPrint('Error loading schools: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ──── Student Count ────

  Future<List<StudentCountEntry>> loadStudentCounts(int schoolId, int academicYearId, List<int> classLevelIds) async {
    final db = await DatabaseHelper.instance.database;
    List<StudentCountEntry> entries = [];

    for (final classId in classLevelIds) {
      final scResult = await db.query(
        'StudentCount',
        where: 'school_id = ? AND class_level_id = ? AND academic_year_id = ?',
        whereArgs: [schoolId, classId, academicYearId],
      );

      final entry = StudentCountEntry(
        schoolId: schoolId,
        classLevelId: classId,
        academicYearId: academicYearId,
      );

      if (scResult.isNotEmpty) {
        final row = scResult.first;
        entry.id = row['id'] as int;
        entry.boysCount = row['boys_count'] as int;
        entry.girlsCount = row['girls_count'] as int;

        // Load caste breakdown
        final casteResult = await db.query(
          'CasteStudentCount',
          where: 'student_count_id = ?',
          whereArgs: [entry.id],
        );
        for (final cRow in casteResult) {
          final cId = cRow['caste_category_id'] as int;
          entry.casteBreakdown[cId] = {
            'boys': cRow['boys_count'] as int,
            'girls': cRow['girls_count'] as int,
          };
        }
      }

      entries.add(entry);
    }
    return entries;
  }

  Future<void> saveStudentCounts(List<StudentCountEntry> entries) async {
    _isSaving = true;
    notifyListeners();
    try {
      final db = await DatabaseHelper.instance.database;

      for (final entry in entries) {
        int studentCountId;
        if (entry.id != null) {
          await db.update(
            'StudentCount',
            {'boys_count': entry.boysCount, 'girls_count': entry.girlsCount},
            where: 'id = ?',
            whereArgs: [entry.id],
          );
          studentCountId = entry.id!;
        } else {
          studentCountId = await db.insert('StudentCount', {
            'school_id': entry.schoolId,
            'class_level_id': entry.classLevelId,
            'academic_year_id': entry.academicYearId,
            'boys_count': entry.boysCount,
            'girls_count': entry.girlsCount,
          });
          entry.id = studentCountId;
        }

        // Save caste breakdown
        await db.delete('CasteStudentCount', where: 'student_count_id = ?', whereArgs: [studentCountId]);
        for (final casteId in entry.casteBreakdown.keys) {
          final breakdown = entry.casteBreakdown[casteId]!;
          await db.insert('CasteStudentCount', {
            'student_count_id': studentCountId,
            'caste_category_id': casteId,
            'boys_count': breakdown['boys'] ?? 0,
            'girls_count': breakdown['girls'] ?? 0,
          });
        }
      }

      _saveMessage = 'Student counts saved successfully!';
    } catch (e) {
      _saveMessage = 'Error saving: \$e';
      debugPrint('Error saving student counts: \$e');
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  // ──── Textbook Distribution ────

  Future<List<TextbookDistributionEntry>> loadTextbookDistributions(int schoolId, int academicYearId) async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'TextbookDistribution',
      where: 'school_id = ? AND academic_year_id = ?',
      whereArgs: [schoolId, academicYearId],
    );
    return result.map((m) => TextbookDistributionEntry.fromMap(m)).toList();
  }

  Future<void> saveTextbookDistributions(List<TextbookDistributionEntry> entries) async {
    _isSaving = true;
    notifyListeners();
    try {
      final db = await DatabaseHelper.instance.database;
      for (final entry in entries) {
        final map = {
          'school_id': entry.schoolId,
          'class_level_id': entry.classLevelId,
          'textbook_id': entry.textbookId,
          'academic_year_id': entry.academicYearId,
          'boys_count': entry.boysCount,
          'girls_count': entry.girlsCount,
          'old_stock': entry.oldStock,
        };
        if (entry.id != null) {
          await db.update('TextbookDistribution', map, where: 'id = ?', whereArgs: [entry.id]);
        } else {
          await db.insert('TextbookDistribution', map);
        }
      }
      _saveMessage = 'Textbook distributions saved!';
    } catch (e) {
      _saveMessage = 'Error saving: \$e';
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  // ──── Notebook Distribution ────

  Future<List<NotebookDistributionEntry>> loadNotebookDistributions(int schoolId, int academicYearId) async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'NotebookDistribution',
      where: 'school_id = ? AND academic_year_id = ?',
      whereArgs: [schoolId, academicYearId],
    );
    return result.map((m) => NotebookDistributionEntry.fromMap(m)).toList();
  }

  Future<void> saveNotebookDistributions(List<NotebookDistributionEntry> entries) async {
    _isSaving = true;
    notifyListeners();
    try {
      final db = await DatabaseHelper.instance.database;
      for (final entry in entries) {
        final map = {
          'school_id': entry.schoolId,
          'class_level_id': entry.classLevelId,
          'notebook_item_id': entry.notebookItemId,
          'academic_year_id': entry.academicYearId,
          'boys_count': entry.boysCount,
          'girls_count': entry.girlsCount,
          'old_stock': entry.oldStock,
        };
        if (entry.id != null) {
          await db.update('NotebookDistribution', map, where: 'id = ?', whereArgs: [entry.id]);
        } else {
          await db.insert('NotebookDistribution', map);
        }
      }
      _saveMessage = 'Notebook distributions saved!';
    } catch (e) {
      _saveMessage = 'Error saving: \$e';
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  // ──── Uniform Distribution ────

  Future<List<UniformDistributionEntry>> loadUniformDistributions(int schoolId, int academicYearId) async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'UniformDistribution',
      where: 'school_id = ? AND academic_year_id = ?',
      whereArgs: [schoolId, academicYearId],
    );
    return result.map((m) => UniformDistributionEntry.fromMap(m)).toList();
  }

  Future<void> saveUniformDistributions(List<UniformDistributionEntry> entries) async {
    _isSaving = true;
    notifyListeners();
    try {
      final db = await DatabaseHelper.instance.database;
      for (final entry in entries) {
        final map = {
          'school_id': entry.schoolId,
          'class_level_id': entry.classLevelId,
          'item_id': entry.itemId,
          'academic_year_id': entry.academicYearId,
          'boys_count': entry.boysCount,
          'girls_count': entry.girlsCount,
          'distributed_quantity': entry.distributedQuantity,
          'distribution_date': entry.distributionDate,
        };
        if (entry.id != null) {
          await db.update('UniformDistribution', map, where: 'id = ?', whereArgs: [entry.id]);
        } else {
          await db.insert('UniformDistribution', map);
        }
      }
      _saveMessage = 'Uniform distributions saved!';
    } catch (e) {
      _saveMessage = 'Error saving: \$e';
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}
