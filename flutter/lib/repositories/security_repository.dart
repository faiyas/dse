import '../core/crypto_utils.dart';
import '../database/database_helper.dart';

class SecurityConfig {
  final int id;
  final String securityType; // 'pin' or 'passcode'
  final String salt;
  final String passwordHash;
  final int failedAttempts;
  final DateTime? lockUntil;
  final bool isConfigured;

  SecurityConfig({
    required this.id,
    required this.securityType,
    required this.salt,
    required this.passwordHash,
    required this.failedAttempts,
    this.lockUntil,
    required this.isConfigured,
  });

  factory SecurityConfig.fromMap(Map<String, dynamic> map) {
    return SecurityConfig(
      id: map['id'] as int,
      securityType: map['security_type'] as String,
      salt: map['salt'] as String,
      passwordHash: map['password_hash'] as String,
      failedAttempts: map['failed_attempts'] as int,
      lockUntil: map['lock_until'] != null
          ? DateTime.tryParse(map['lock_until'] as String)
          : null,
      isConfigured: (map['is_configured'] as int) == 1,
    );
  }
}

class SecurityRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<SecurityConfig?> getSecurityConfig() async {
    final db = await _dbHelper.database;
    final res = await db.query('security_settings', limit: 1);
    if (res.isNotEmpty) {
      return SecurityConfig.fromMap(res.first);
    }
    return null;
  }

  Future<void> saveSecurityConfig({
    required String securityType,
    required String passcode,
  }) async {
    final db = await _dbHelper.database;
    final salt = CryptoUtils.generateSalt();
    final hash = CryptoUtils.hashPasscode(passcode, salt);

    final existing = await getSecurityConfig();
    if (existing == null) {
      await db.insert('security_settings', {
        'security_type': securityType,
        'salt': salt,
        'password_hash': hash,
        'failed_attempts': 0,
        'lock_until': null,
        'is_configured': 1,
      });
    } else {
      await db.update(
        'security_settings',
        {
          'security_type': securityType,
          'salt': salt,
          'password_hash': hash,
          'failed_attempts': 0,
          'lock_until': null,
          'is_configured': 1,
        },
        where: 'id = ?',
        whereArgs: [existing.id],
      );
    }
  }

  Future<bool> verifyAndAuthenticate(String inputPasscode) async {
    final config = await getSecurityConfig();
    if (config == null || !config.isConfigured) return false;

    // Check if locked out
    if (config.lockUntil != null &&
        DateTime.now().isBefore(config.lockUntil!)) {
      return false;
    }

    final isValid = CryptoUtils.verifyPasscode(
      inputPasscode,
      config.salt,
      config.passwordHash,
    );
    final db = await _dbHelper.database;

    if (isValid) {
      // Reset failed attempts on success
      await db.update(
        'security_settings',
        {'failed_attempts': 0, 'lock_until': null},
        where: 'id = ?',
        whereArgs: [config.id],
      );
      return true;
    } else {
      // Increment failed attempts and apply exponential lockout delay if >= 3
      final newFailed = config.failedAttempts + 1;
      DateTime? lockoutTime;
      if (newFailed >= 3) {
        final lockSeconds = (newFailed - 2) * 30; // 30s, 60s, 90s...
        lockoutTime = DateTime.now().add(Duration(seconds: lockSeconds));
      }

      await db.update(
        'security_settings',
        {
          'failed_attempts': newFailed,
          'lock_until': lockoutTime?.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [config.id],
      );
      return false;
    }
  }
}
