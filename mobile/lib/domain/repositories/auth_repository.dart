import '../../data/models/models.dart';

/// Kontrak repositori untuk otentikasi dan otorisasi
abstract class AuthRepository {
  /// Melakukan login menggunakan username dan password (offline-first)
  Future<UserModel?> login(String username, String password);

  /// Melakukan logout dan membersihkan session
  Future<void> logout();

  /// Mendapatkan user yang sedang login saat ini (jika ada)
  Future<UserModel?> getCurrentUser();

  /// Mendapatkan seluruh role yang dimiliki oleh user tertentu
  Future<List<RoleModel>> getUserRoles(int userId);
}
