import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/router/app_router.dart';
import 'core/theme/m3_theme.dart';
import 'data/services/local_cache_service.dart';
import 'presentation/providers/cater_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final localCache = LocalCacheService(prefs);
  await localCache.init();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        localCacheProvider.overrideWithValue(localCache),
      ],
      child: const CaterTirtaTamaApp(),
    ),
  );
}

class CaterTirtaTamaApp extends ConsumerWidget {
  const CaterTirtaTamaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'SiTirta - Sistem Informasi Tirta Tama',
      debugShowCheckedModeBanner: false,
      theme: M3Theme.light(),
      darkTheme: M3Theme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
