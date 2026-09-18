import 'package:flutter_test/flutter_test.dart';
import 'package:dse_procurement/core/crypto_utils.dart';

void main() {
  group('Security Crypto & Hashing Tests', () {
    test('Salt generation returns non-empty string', () {
      final salt1 = CryptoUtils.generateSalt();
      final salt2 = CryptoUtils.generateSalt();
      expect(salt1.isNotEmpty, true);
      expect(salt2.isNotEmpty, true);
      expect(salt1 != salt2, true);
    });

    test('Passcode hashing produces consistent SHA-256 hash for same salt', () {
      final salt = 'static_test_salt_12345';
      final hash1 = CryptoUtils.hashPasscode('123456', salt);
      final hash2 = CryptoUtils.hashPasscode('123456', salt);
      expect(hash1, hash2);
      expect(hash1.isNotEmpty, true);
    });

    test('Passcode verification returns true for correct passcode', () {
      final salt = CryptoUtils.generateSalt();
      final passcode = 'DSE2026';
      final hash = CryptoUtils.hashPasscode(passcode, salt);

      final isValid = CryptoUtils.verifyPasscode('DSE2026', salt, hash);
      expect(isValid, true);
    });

    test('Passcode verification returns false for incorrect passcode', () {
      final salt = CryptoUtils.generateSalt();
      final passcode = 'DSE2026';
      final hash = CryptoUtils.hashPasscode(passcode, salt);

      final isValid = CryptoUtils.verifyPasscode('WRONG_PIN', salt, hash);
      expect(isValid, false);
    });

    test('Plaintext passcode is never equal to hash', () {
      final salt = CryptoUtils.generateSalt();
      final passcode = '123456';
      final hash = CryptoUtils.hashPasscode(passcode, salt);
      expect(hash.contains('123456'), false);
    });
  });
}
