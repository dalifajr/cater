import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/models/cater_models.dart';
import '../../presentation/providers/cater_providers.dart';
import '../../presentation/screens/cash_payment_screen.dart';
import '../../presentation/screens/cater_home_screen.dart';
import '../../presentation/screens/login_screen.dart';
import '../../presentation/screens/meter_reading_screen.dart';

/// Bridge Listenable agar GoRouter TIDAK pernah di-recreate saat authState berubah (Fix Bug #1).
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
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const CaterHomeScreen(),
      ),
      GoRoute(
        path: '/reading',
        builder: (context, state) {
          final customer = state.extra as CustomerItem;
          return MeterReadingScreen(customer: customer);
        },
      ),
      GoRoute(
        path: '/payment',
        builder: (context, state) {
          final customer = state.extra as CustomerItem;
          return CashPaymentScreen(customer: customer);
        },
      ),
    ],
  );
});
