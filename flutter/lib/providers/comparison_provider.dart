import 'package:flutter/foundation.dart';

class ComparisonProvider extends ChangeNotifier {
  bool _isLoading = false;
  DateTime? _lastRefresh;

  bool get isLoading => _isLoading;
  DateTime? get lastRefresh => _lastRefresh;

  void refreshComparison() {
    _lastRefresh = DateTime.now();
    notifyListeners();
  }

  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }
}
