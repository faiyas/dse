import 'package:flutter/foundation.dart';

enum DataMode {
  estimation,
  actual,
  comparison,
}

extension DataModeExtension on DataMode {
  String get label {
    switch (this) {
      case DataMode.estimation:
        return 'ESTIMATION';
      case DataMode.actual:
        return 'ACTUAL';
      case DataMode.comparison:
        return 'COMPARISON';
    }
  }

  String get description {
    switch (this) {
      case DataMode.estimation:
        return 'Planning & Predictive Allocation';
      case DataMode.actual:
        return 'Real-World Verified Transactions';
      case DataMode.comparison:
        return 'Estimation vs. Actual Variance Analysis';
    }
  }
}

class DataModeProvider extends ChangeNotifier {
  DataMode _currentMode = DataMode.estimation;

  DataMode get currentMode => _currentMode;

  bool get isEstimation => _currentMode == DataMode.estimation;
  bool get isActual => _currentMode == DataMode.actual;
  bool get isComparison => _currentMode == DataMode.comparison;

  void setDataMode(DataMode mode) {
    if (_currentMode != mode) {
      _currentMode = mode;
      notifyListeners();
    }
  }
}
