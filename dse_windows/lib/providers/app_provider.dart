import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';

class AppProvider with ChangeNotifier {
  int? _activeAcademicYearId;
  String? _activeAcademicYearName;
  
  bool _isLoading = false;

  int? get activeAcademicYearId => _activeAcademicYearId;
  String? get activeAcademicYearName => _activeAcademicYearName;
  bool get isLoading => _isLoading;

  Future<void> loadInitialData() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query(
        'AcademicYear',
        where: 'is_active = ?',
        whereArgs: [1],
        limit: 1,
      );

      if (result.isNotEmpty) {
        _activeAcademicYearId = result.first['id'] as int;
        _activeAcademicYearName = result.first['name'] as String;
      }
    } catch (e) {
      debugPrint('Error loading initial data: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setActiveAcademicYear(int id, String name) {
    _activeAcademicYearId = id;
    _activeAcademicYearName = name;
    notifyListeners();
  }
}
