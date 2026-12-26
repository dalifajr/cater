import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:drift/drift.dart';
import '../../core/utils/hash_util.dart';
import '../../domain/repositories/auth_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi AuthRepository dengan strategi offline-first
class AuthRepositoryImpl implements AuthRepository {
  final AppDatabase _db;
  final sb.SupabaseClient _supabase;
  final SharedPreferences _prefs;

  static const String _keyUserId = 'logged_in_user_id';

  AuthRepositoryImpl(this._db, this._supabase, this._prefs);

  @override
  Future<UserModel?> login(String username, String password) async {
    // 1. Cek lokal terlebih dahulu (Offline-First)
    final localUser = await (_db.select(_db.users)
          ..where((u) => u.username.equals(username)))
        .getSingleOrNull();

    if (localUser != null) {
      final isCorrect = HashUtil.verify(password, localUser.passwordHash);
      if (isCorrect) {
        await _prefs.setInt(_keyUserId, localUser.id);
        return UserModel(
          id: localUser.id,
          name: localUser.name,
          username: localUser.username,
          passwordHash: localUser.passwordHash,
          areaId: localUser.areaId,
          createdAt: localUser.createdAt,
        );
      }
      return null; // Password salah
    }

    // 2. Jika user tidak ditemukan lokal, coba fetch dari remote Supabase jika online
    try {
      final response = await _supabase
          .from('users')
          .select()
          .eq('username', username)
          .maybeSingle();

      if (response != null) {
        final remotePasswordHash = response['password_hash'] as String;
        final isCorrect = HashUtil.verify(password, remotePasswordHash);

        if (isCorrect) {
          final userId = response['id'] as int;
          
          // Simpan user baru ke database lokal (caching)
          await _db.into(_db.users).insertOnConflictUpdate(
                UsersCompanion.insert(
                  id: Value(userId),
                  name: response['name'] as String,
                  username: response['username'] as String,
                  passwordHash: remotePasswordHash,
                  areaId: Value(response['area_id'] as int?),
                  createdAt: Value(DateTime.parse(response['created_at'] as String)),
                ),
              );

          // Ambil roles user dari remote dan simpan ke lokal
          final rolesResponse = await _supabase
              .from('user_roles')
              .select('role_id')
              .eq('user_id', userId);

          for (final ur in rolesResponse) {
            final roleId = ur['role_id'] as int;
            await _db.into(_db.userRoles).insertOnConflictUpdate(
                  UserRolesCompanion.insert(
                    userId: userId,
                    roleId: roleId,
                  ),
                );
          }

          await _prefs.setInt(_keyUserId, userId);
          
          return UserModel(
            id: userId,
            name: response['name'] as String,
            username: response['username'] as String,
            passwordHash: remotePasswordHash,
            areaId: response['area_id'] as int?,
            createdAt: DateTime.parse(response['created_at'] as String),
          );
        }
      }
    } catch (e) {
      // Abaikan error koneksi, login gagal karena offline dan user belum tercache
    }

    return null;
  }

  @override
  Future<void> logout() async {
    await _prefs.remove(_keyUserId);
  }

  @override
  Future<UserModel?> getCurrentUser() async {
    final userId = _prefs.getInt(_keyUserId);
    if (userId == null) return null;

    final user = await (_db.select(_db.users)..where((u) => u.id.equals(userId)))
        .getSingleOrNull();

    if (user == null) return null;

    return UserModel(
      id: user.id,
      name: user.name,
      username: user.username,
      passwordHash: user.passwordHash,
      areaId: user.areaId,
      createdAt: user.createdAt,
    );
  }

  @override
  Future<List<RoleModel>> getUserRoles(int userId) async {
    // Gabungkan tabel userRoles dengan roles lokal
    final query = _db.select(_db.userRoles).join([
      innerJoin(_db.roles, _db.roles.id.equalsExp(_db.userRoles.roleId)),
    ])..where(_db.userRoles.userId.equals(userId));

    final rows = await query.get();
    return rows.map((row) {
      final role = row.readTable(_db.roles);
      return RoleModel(
        id: role.id,
        roleName: role.roleName,
      );
    }).toList();
  }
}
