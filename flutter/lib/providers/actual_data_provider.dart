import 'package:flutter/foundation.dart';

class ActualDataProvider extends ChangeNotifier {
  bool _isLoading = false;
  DateTime? _lastUpdated;

  bool get isLoading => _isLoading;
  DateTime? get lastUpdated => _lastUpdated;

  void notifyActualDataChanged() {
    _lastUpdated = DateTime.now();
    notifyListeners();
  }

  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }
}
