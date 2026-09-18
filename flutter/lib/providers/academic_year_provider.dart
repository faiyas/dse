import 'package:flutter/material.dart';
import '../repositories/academic_year_repository.dart';

class AcademicYearProvider with ChangeNotifier {
  final AcademicYearRepository _repo = AcademicYearRepository();

  List<AcademicYear> _years = [];
  AcademicYear? _activeYear;
  bool _isLoading = false;

  List<AcademicYear> get years => _years;
  AcademicYear? get activeYear => _activeYear;
  int? get activeYearId => _activeYear?.id;
  String get activeYearName => _activeYear?.name ?? (_years.isNotEmpty ? _years.first.name : '');
  bool get isLoading => _isLoading;

  Future<void> initAcademicYears() async {
    _isLoading = true;
    notifyListeners();

    _years = await _repo.getAllAcademicYears();
    _activeYear = await _repo.getActiveAcademicYear();

    if (_activeYear == null && _years.isNotEmpty) {
      _activeYear = _years.first;
      await _repo.setActiveAcademicYear(_activeYear!.id);
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> selectAcademicYear(int id) async {
    await _repo.setActiveAcademicYear(id);
    _years = await _repo.getAllAcademicYears();
    _activeYear = await _repo.getActiveAcademicYear();
    notifyListeners();
  }

  Future<void> createAndSelectAcademicYear(
    String name,
    String startDate,
    String endDate,
  ) async {
    final id = await _repo.addAcademicYear(name, startDate, endDate);
    await selectAcademicYear(id);
  }

  Future<void> updateAcademicYear(
    int id,
    String name,
    String startDate,
    String endDate,
  ) async {
    await _repo.updateAcademicYear(id, name, startDate, endDate);
    _years = await _repo.getAllAcademicYears();
    _activeYear = await _repo.getActiveAcademicYear();
    notifyListeners();
  }
}
