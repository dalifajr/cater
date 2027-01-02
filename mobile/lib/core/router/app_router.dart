import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/models/cater_models.dart';
import '../../presentation/providers/cater_providers.dart';
import '../../presentation/screens/cash_payment_screen.dart';
import '../../presentation/screens/cater_home_screen.dart';
import '../../presentation/screens/login_screen.dart';
import '../../presentation/screens/meter_reading_screen.dart';
import '../../presentation/screens/midtrans_qris_screen.dart';
import '../../presentation/screens/multi_role_home_screen.dart';
import '../../presentation/screens/printer_settings_screen.dart';
import '../../presentation/screens/roles/admin_form_screens.dart';
import '../../presentation/screens/roles/admin_org_profile_screen.dart';
import '../../presentation/screens/roles/admin_screens.dart';
import '../../presentation/screens/roles/bendahara_detail_screens.dart';
import '../../presentation/screens/roles/bendahara_screens.dart';
import '../../presentation/screens/roles/cater_pelanggan_screen.dart';
import '../../presentation/screens/roles/notifications_screen.dart';
import '../../presentation/screens/roles/pimpinan_screens.dart';
import '../../presentation/screens/setoran_detail_screen.dart';
import '../../presentation/screens/sync_sqlite_screen.dart';

/// Bridge Listenable agar GoRouter TIDAK pernah di-recreate saat authState berubah.
class _RouterRefreshListenable extends ChangeNotifier {
  _RouterRefreshListenable(Ref ref) {
    ref.listen<CaterAuthState>(caterAuthProvider, (previous, next) {
      if (previous?.isAuthenticated != next.isAuthenticated ||
          previous?.isInitialized != next.isInitialized) {
        notifyListeners();
      }
    });
  }
}

CustomTransitionPage<void> _fadeScalePage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

CustomTransitionPage<void> _sharedAxisPage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.08, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final auth = ref.read(caterAuthProvider);
      if (!auth.isInitialized) return null;

      final loggedIn = auth.isAuthenticated;
      final onLogin = state.matchedLocation == '/login';

      if (!loggedIn && !onLogin) return '/login';
      if (loggedIn && onLogin) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => _fadeScalePage(
          state: state,
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        path: '/home',
        pageBuilder: (context, state) => _fadeScalePage(
          state: state,
          child: const MultiRoleHomeScreen(),
        ),
      ),
      GoRoute(
        path: '/cater-workspace',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const CaterHomeScreen(embeddedInMultiRole: true),
        ),
      ),
      GoRoute(
        path: '/notifications',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const NotificationsScreen(),
        ),
      ),

      // ── Rute Operasional Cater ──
      GoRoute(
        path: '/reading',
        pageBuilder: (context, state) {
          if (state.extra is MeterReadingArgs) {
            final args = state.extra as MeterReadingArgs;
            return _sharedAxisPage(
              state: state,
              child: MeterReadingScreen(
                customer: args.customer,
                periodeOverride: args.periodeOverride,
                fromBendaharaSetoran: args.fromBendaharaSetoran,
              ),
            );
          }
          final customer = state.extra as CustomerItem;
          return _sharedAxisPage(
            state: state,
            child: MeterReadingScreen(customer: customer),
          );
        },
      ),
      GoRoute(
        path: '/payment',
        pageBuilder: (context, state) {
          final customer = state.extra as CustomerItem;
          return _sharedAxisPage(
            state: state,
            child: CashPaymentScreen(customer: customer),
          );
        },
      ),
      GoRoute(
        path: '/payment/qris',
        pageBuilder: (context, state) {
          final args = state.extra as MidtransQrisArgs;
          return _sharedAxisPage(
            state: state,
            child: MidtransQrisScreen(args: args),
          );
        },
      ),
      GoRoute(
        path: '/sync',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const SyncSqliteScreen(),
        ),
      ),
      GoRoute(
        path: '/printer',
        pageBuilder: (context, state) {
          final pendingReceipt = state.extra is String ? state.extra as String : null;
          return _sharedAxisPage(
            state: state,
            child: PrinterSettingsScreen(pendingReceiptText: pendingReceipt),
          );
        },
      ),
      GoRoute(
        path: '/setoran/period',
        pageBuilder: (context, state) {
          final args = state.extra as SetoranPeriodDetailArgs;
          return _sharedAxisPage(
            state: state,
            child: SetoranPeriodDetailScreen(args: args),
          );
        },
      ),
      GoRoute(
        path: '/setoran/history',
        pageBuilder: (context, state) {
          final history = state.extra as SetoranHistoryItem;
          return _sharedAxisPage(
            state: state,
            child: SetoranHistoryDetailScreen(history: history),
          );
        },
      ),

      // ── Rute Modul Pimpinan ──
      GoRoute(
        path: '/pimpinan/dashboard',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const PimpinanDashboardScreen(),
        ),
      ),
      GoRoute(
        path: '/pimpinan/tarif',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const PimpinanTarifScreen(),
        ),
      ),
      GoRoute(
        path: '/pimpinan/audit',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const PimpinanAuditScreen(),
        ),
      ),
      GoRoute(
        path: '/pimpinan/laporan',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const PimpinanLaporanScreen(),
        ),
      ),

      // ── Rute Modul Bendahara ──
      GoRoute(
        path: '/bendahara/setoran',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const BendaharaSetoranScreen(),
        ),
      ),
      GoRoute(
        path: '/bendahara/setoran/:caterId',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['caterId'] ?? '0') ?? 0;
          final initialName = state.extra is String ? state.extra as String : null;
          return _sharedAxisPage(
            state: state,
            child: BendaharaSetoranDetailScreen(
              caterId: id,
              initialName: initialName,
            ),
          );
        },
      ),
      GoRoute(
        path: '/bendahara/pelanggan',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const BendaharaPelangganScreen(),
        ),
      ),
      GoRoute(
        path: '/bendahara/pelanggan/:id/edit',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          final initial = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null;
          return _sharedAxisPage(
            state: state,
            child: CustomerFormScreen(
              pelangganId: id,
              initialData: initial,
              caterScope: false,
              bendaharaScope: true,
            ),
          );
        },
      ),
      GoRoute(
        path: '/bendahara/pelanggan/:id/delete',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return _sharedAxisPage(
            state: state,
            child: CustomerDeleteScreen(
              pelangganId: id,
              bendaharaScope: true,
            ),
          );
        },
      ),
      GoRoute(
        path: '/bendahara/pelanggan/:id',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return _sharedAxisPage(
            state: state,
            child: BendaharaPelangganDetailScreen(pelangganId: id),
          );
        },
      ),
      GoRoute(
        path: '/bendahara/tunggakan',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const BendaharaTunggakanScreen(),
        ),
      ),
      GoRoute(
        path: '/bendahara/tunggakan/detail',
        pageBuilder: (context, state) {
          final group = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : <String, dynamic>{};
          return _sharedAxisPage(
            state: state,
            child: BendaharaTunggakanDetailScreen(customerGroup: group),
          );
        },
      ),
      GoRoute(
        path: '/bendahara/midtrans',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const BendaharaCashlessScreen(),
        ),
      ),
      GoRoute(
        path: '/bendahara/midtrans/:id',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          final initial = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null;
          return _sharedAxisPage(
            state: state,
            child: BendaharaCashlessDetailScreen(
              txId: id,
              initialTx: initial,
            ),
          );
        },
      ),
      GoRoute(
        path: '/bendahara/rekap',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const BendaharaRekapScreen(),
        ),
      ),

      // ── Rute Modul Admin (Tata Usaha) ──
      GoRoute(
        path: '/admin/pelanggan',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminPelangganScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/pelanggan/create',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const CustomerFormScreen(caterScope: false),
        ),
      ),
      GoRoute(
        path: '/admin/pelanggan/:id/edit',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          final initial = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null;
          return _sharedAxisPage(
            state: state,
            child: CustomerFormScreen(
              pelangganId: id,
              initialData: initial,
              caterScope: false,
            ),
          );
        },
      ),
      GoRoute(
        path: '/admin/pelanggan/:id/delete',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return _sharedAxisPage(
            state: state,
            child: CustomerDeleteScreen(pelangganId: id),
          );
        },
      ),
      GoRoute(
        path: '/admin/pelanggan/:id',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return _sharedAxisPage(
            state: state,
            child: AdminPelangganDetailScreen(pelangganId: id),
          );
        },
      ),
      GoRoute(
        path: '/cater/pelanggan',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const CaterPelangganScreen(),
        ),
      ),
      GoRoute(
        path: '/cater/pelanggan/create',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const CustomerFormScreen(caterScope: true),
        ),
      ),
      GoRoute(
        path: '/cater/pelanggan/:id/edit',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          final initial = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null;
          return _sharedAxisPage(
            state: state,
            child: CustomerFormScreen(
              pelangganId: id,
              initialData: initial,
              caterScope: true,
            ),
          );
        },
      ),
      GoRoute(
        path: '/admin/users',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminUsersScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/users/create',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminUserFormScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/users/:id/edit',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          final existing = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null;
          return _sharedAxisPage(
            state: state,
            child: AdminUserFormScreen(userId: id, existingUser: existing),
          );
        },
      ),
      GoRoute(
        path: '/admin/settings',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminSettingsScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/settings/qris-listener',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminQrisListenerConfigScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/settings/org-profile',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminOrgProfileScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/periode',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminPeriodeScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/jalur',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminJalurScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/tarif',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminTarifScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/koreksi',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminKoreksiScreen(),
        ),
      ),
      GoRoute(
        path: '/admin/sistem',
        pageBuilder: (context, state) => _sharedAxisPage(
          state: state,
          child: const AdminSistemScreen(),
        ),
      ),
    ],
  );
});
