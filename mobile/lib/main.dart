import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_constants.dart';
import 'core/providers/database_provider.dart';
import 'core/router/app_router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Orientasi hanya portrait
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Status bar style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  // Inisialisasi sementara (tanpa kredensial hardcoded; akan diganti Laravel REST API di Iterasi 1)
  const legacyUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  const legacyKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
  if (legacyUrl.isNotEmpty && legacyKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: legacyUrl,
        anonKey: legacyKey,
      );
    } catch (e) {
      debugPrint('Init gagal. Berjalan dalam mode offline penuh. Error: $e');
    }
  }

  // Inisialisasi SharedPreferences
  final sharedPreferences = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
      ],
      child: const TirtaTamaApp(),
    ),
  );
}

class TirtaTamaApp extends ConsumerWidget {
  const TirtaTamaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
    );
  }
}
