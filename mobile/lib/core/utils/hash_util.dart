import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Utilitas enkripsi password untuk otentikasi lokal offline
class HashUtil {
  HashUtil._();

  /// Mengubah password teks biasa menjadi hash SHA-256
  static String hashPassword(String password) {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Memverifikasi kecocokan password dengan hash
  static bool verify(String password, String hash) {
    return hashPassword(password) == hash;
  }
}
