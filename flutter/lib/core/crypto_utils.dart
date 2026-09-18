import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

class CryptoUtils {
  /// Generates a cryptographically random salt string
  static String generateSalt([int length = 32]) {
    final rand = Random.secure();
    final bytes = List<int>.generate(length, (_) => rand.nextInt(256));
    return base64Url.encode(bytes);
  }

  /// Hashes a passcode combined with a salt using SHA-256
  static String hashPasscode(String passcode, String salt) {
    final bytes = utf8.encode('$passcode:$salt');
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Verifies a passcode against a stored SHA-256 hash and salt
  static bool verifyPasscode(
    String passcode,
    String salt,
    String expectedHash,
  ) {
    final computedHash = hashPasscode(passcode, salt);
    return computedHash == expectedHash;
  }
}
