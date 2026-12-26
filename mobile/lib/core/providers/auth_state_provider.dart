import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/models.dart';
import 'database_provider.dart';

/// State kelas untuk otentikasi
class AuthState {
  final UserModel? user;
  final List<RoleModel> roles;
  final RoleModel? activeRole;
  final bool isLoading;
  final String? errorMessage;

  const AuthState({
    this.user,
    this.roles = const [],
    this.activeRole,
    this.isLoading = false,
    this.errorMessage,
  });

  AuthState copyWith({
    UserModel? user,
    List<RoleModel>? roles,
    RoleModel? activeRole,
    bool? isLoading,
    String? errorMessage,
  }) {
    return AuthState(
      user: user ?? this.user,
      roles: roles ?? this.roles,
      activeRole: activeRole ?? this.activeRole,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

/// Notifier untuk mengelola alur login, logout, dan ganti role
class AuthNotifier extends StateNotifier<AuthState> {
  final Ref _ref;

  AuthNotifier(this._ref) : super(const AuthState()) {
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    state = state.copyWith(isLoading: true);
    final authRepo = _ref.read(authRepositoryProvider);
    final user = await authRepo.getCurrentUser();
    if (user != null) {
      final roles = await authRepo.getUserRoles(user.id);
      final activeRole = roles.isNotEmpty ? roles.first : null;
      state = AuthState(user: user, roles: roles, activeRole: activeRole);
    } else {
      state = const AuthState();
    }
  }

  /// Melakukan verifikasi login
  Future<bool> login(String username, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final authRepo = _ref.read(authRepositoryProvider);
    try {
      final user = await authRepo.login(username, password);
      if (user != null) {
        final roles = await authRepo.getUserRoles(user.id);
        final activeRole = roles.isNotEmpty ? roles.first : null;
        state = AuthState(user: user, roles: roles, activeRole: activeRole);
        return true;
      } else {
        state = state.copyWith(
          isLoading: false, 
          errorMessage: 'Username atau password salah',
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false, 
        errorMessage: 'Gagal masuk: ${e.toString()}',
      );
      return false;
    }
  }

  /// Mengeluarkan user aktif
  Future<void> logout() async {
    state = state.copyWith(isLoading: true);
    final authRepo = _ref.read(authRepositoryProvider);
    await authRepo.logout();
    state = const AuthState();
  }

  /// Mengalihkan ke role lain (untuk role ganda)
  void switchActiveRole(RoleModel role) {
    if (state.roles.contains(role)) {
      state = state.copyWith(activeRole: role);
    }
  }

  /// Memperbarui informasi user dan roles secara dinamis
  Future<void> refreshUserRoles() async {
    if (state.user == null) return;
    final authRepo = _ref.read(authRepositoryProvider);
    final user = await authRepo.getCurrentUser();
    if (user != null) {
      final roles = await authRepo.getUserRoles(user.id);
      RoleModel? active = state.activeRole;
      if (active != null && !roles.any((r) => r.id == active!.id)) {
        active = roles.isNotEmpty ? roles.first : null;
      } else if (active == null && roles.isNotEmpty) {
        active = roles.first;
      }
      state = state.copyWith(user: user, roles: roles, activeRole: active);
    }
  }
}

/// Provider state notifier otentikasi global
final authStateProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
