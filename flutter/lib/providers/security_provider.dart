import 'package:flutter/material.dart';
import '../repositories/security_repository.dart';

class SecurityProvider with ChangeNotifier {
  final SecurityRepository _repo = SecurityRepository();

  bool _isLoading = true;
  bool _isConfigured = false;
  bool _isLocked = true;
  String _securityType = 'pin'; // 'pin' or 'passcode'
  int _failedAttempts = 0;
  DateTime? _lockUntil;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  bool get isConfigured => _isConfigured;
  bool get isLocked => _isLocked;
  String get securityType => _securityType;
  int get failedAttempts => _failedAttempts;
  DateTime? get lockUntil => _lockUntil;
  String? get errorMessage => _errorMessage;

  bool get isCurrentlyLockedOut {
    if (_lockUntil == null) return false;
    return DateTime.now().isBefore(_lockUntil!);
  }

  int get remainingLockoutSeconds {
    if (_lockUntil == null) return 0;
    final diff = _lockUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  Future<void> initSecurity() async {
    _isLoading = true;
    notifyListeners();

    try {
      final config = await _repo.getSecurityConfig();
      if (config != null && config.isConfigured) {
        _isConfigured = true;
        _securityType = config.securityType;
        _failedAttempts = config.failedAttempts;
        _lockUntil = config.lockUntil;
        _isLocked = true;
      } else {
        _isConfigured = false;
        _isLocked = false;
      }
    } catch (e) {
      _errorMessage = 'Failed to load security config: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> setupSecurity(String type, String passcode) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _repo.saveSecurityConfig(securityType: type, passcode: passcode);
      _securityType = type;
      _isConfigured = true;
      _isLocked = false;
      _failedAttempts = 0;
      _lockUntil = null;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Failed to setup passcode: $e';
      notifyListeners();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> unlock(String passcode) async {
    _errorMessage = null;
    if (isCurrentlyLockedOut) {
      _errorMessage =
          'Too many failed attempts. Try again in $remainingLockoutSeconds seconds.';
      notifyListeners();
      return false;
    }

    final success = await _repo.verifyAndAuthenticate(passcode);
    final config = await _repo.getSecurityConfig();

    if (config != null) {
      _failedAttempts = config.failedAttempts;
      _lockUntil = config.lockUntil;
    }

    if (success) {
      _isLocked = false;
      _errorMessage = null;
    } else {
      _isLocked = true;
      if (isCurrentlyLockedOut) {
        _errorMessage =
            'Too many failed attempts. Please wait $remainingLockoutSeconds seconds.';
      } else {
        _errorMessage = 'Invalid passcode. Please try again.';
      }
    }

    notifyListeners();
    return success;
  }

  void lockApplication() {
    if (_isConfigured) {
      _isLocked = true;
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<bool> changePasscode(
    String currentPasscode,
    String newType,
    String newPasscode,
  ) async {
    final verified = await _repo.verifyAndAuthenticate(currentPasscode);
    if (!verified) {
      _errorMessage = 'Current passcode is incorrect.';
      notifyListeners();
      return false;
    }
    return await setupSecurity(newType, newPasscode);
  }
}
