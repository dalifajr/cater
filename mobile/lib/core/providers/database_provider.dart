import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Database & Interface Imports
import '../../data/database/app_database.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../domain/repositories/meter_reading_repository.dart';
import '../../domain/repositories/bill_repository.dart';
import '../../domain/repositories/payment_repository.dart';
import '../../domain/repositories/mitra_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/area_repository.dart';

// Implementation Imports
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/sync_repository_impl.dart';
import '../../data/repositories/customer_repository_impl.dart';
import '../../data/repositories/meter_reading_repository_impl.dart';
import '../../data/repositories/bill_repository_impl.dart';
import '../../data/repositories/payment_repository_impl.dart';
import '../../data/repositories/mitra_repository_impl.dart';
import '../../data/repositories/settings_repository_impl.dart';
import '../../data/repositories/area_repository_impl.dart';

/// Provider untuk instance Drift database lokal
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

/// Provider untuk instance SupabaseClient
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

/// Provider untuk SharedPreferences (akan di-override di main.dart)
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences belum diinisialisasi');
});

/// Provider untuk AuthRepository
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final supabase = ref.watch(supabaseClientProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return AuthRepositoryImpl(db, supabase, prefs);
});

/// Provider untuk SyncRepository
final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final supabase = ref.watch(supabaseClientProvider);
  return SyncRepositoryImpl(db, supabase);
});

/// Provider untuk CustomerRepository
final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final sync = ref.watch(syncRepositoryProvider);
  return CustomerRepositoryImpl(db, sync);
});

/// Provider untuk MeterReadingRepository
final meterReadingRepositoryProvider = Provider<MeterReadingRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final sync = ref.watch(syncRepositoryProvider);
  return MeterReadingRepositoryImpl(db, sync);
});

/// Provider untuk BillRepository
final billRepositoryProvider = Provider<BillRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final sync = ref.watch(syncRepositoryProvider);
  return BillRepositoryImpl(db, sync);
});

/// Provider untuk PaymentRepository
final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final sync = ref.watch(syncRepositoryProvider);
  return PaymentRepositoryImpl(db, sync);
});

/// Provider untuk MitraRepository
final mitraRepositoryProvider = Provider<MitraRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final sync = ref.watch(syncRepositoryProvider);
  return MitraRepositoryImpl(db, sync);
});

/// Provider untuk SystemSettingRepository
final systemSettingRepositoryProvider = Provider<SystemSettingRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final sync = ref.watch(syncRepositoryProvider);
  return SystemSettingRepositoryImpl(db, sync);
});

/// Provider untuk AreaRepository
final areaRepositoryProvider = Provider<AreaRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final sync = ref.watch(syncRepositoryProvider);
  return AreaRepositoryImpl(db, sync);
});
