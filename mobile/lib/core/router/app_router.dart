import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_state_provider.dart';
import '../../data/models/models.dart';
import '../../presentation/screens/login_screen.dart';
import '../../presentation/screens/role_selection_screen.dart';
import '../../presentation/screens/admin_dashboard.dart';
import '../../presentation/screens/bendahara_dashboard.dart';
import '../../presentation/screens/cater_dashboard.dart';
import '../../presentation/screens/meter_reading_form_screen.dart';
import '../../presentation/screens/mitra_dashboard.dart';
import '../../presentation/screens/pelanggan_dashboard.dart';

/// Konfigurasi routing utama menggunakan GoRouter
final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      final loggedIn = authState.user != null;
      final isLoggingIn = state.matchedLocation == '/login';

      // 1. Jika belum login, paksa ke halaman login (kecuali sudah di login)
      if (!loggedIn) {
        return isLoggingIn ? null : '/login';
      }

      // 2. Jika sudah login dan mencoba mengakses /login, arahkan ke dashboard yang sesuai
      if (isLoggingIn) {
        // Jika memiliki lebih dari 1 role dan belum memilih role aktif, arahkan ke role selection
        if (authState.roles.length > 1 && authState.activeRole == null) {
          return '/role_selection';
        }
        
        final role = authState.activeRole?.roleName.toLowerCase();
        if (role == 'admin') return '/admin';
        if (role == 'bendahara') return '/bendahara';
        if (role == 'cater') return '/cater';
        if (role == 'mitra_loket') return '/mitra_loket';
        if (role == 'pelanggan') return '/pelanggan';
      }

      // 3. Batasi akses halaman dashboard berdasarkan role aktif saat ini
      final path = state.matchedLocation;
      final activeRoleName = authState.activeRole?.roleName.toLowerCase();

      if (path == '/admin' && activeRoleName != 'admin') return '/role_selection';
      if (path == '/bendahara' && activeRoleName != 'bendahara' && activeRoleName != 'admin') return '/role_selection';
      if (path == '/cater' && activeRoleName != 'cater' && activeRoleName != 'admin') return '/role_selection';
      if (path == '/cater/reading' && activeRoleName != 'cater' && activeRoleName != 'admin') return '/role_selection';
      if (path == '/mitra_loket' && activeRoleName != 'mitra_loket' && activeRoleName != 'admin') return '/role_selection';
      if (path == '/pelanggan' && activeRoleName != 'pelanggan') return '/role_selection';

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/role_selection',
        builder: (context, state) => const RoleSelectionScreen(),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminDashboard(),
      ),
      GoRoute(
        path: '/bendahara',
        builder: (context, state) => const BendaharaDashboard(),
      ),
      GoRoute(
        path: '/cater',
        builder: (context, state) => const CaterDashboard(),
      ),
      GoRoute(
        path: '/cater/reading',
        builder: (context, state) {
          final customer = state.extra as CustomerModel;
          return MeterReadingFormScreen(customer: customer);
        },
      ),
      GoRoute(
        path: '/mitra_loket',
        builder: (context, state) => const MitraDashboard(),
      ),
      GoRoute(
        path: '/pelanggan',
        builder: (context, state) => const PelangganDashboard(),
      ),
    ],
  );
});
