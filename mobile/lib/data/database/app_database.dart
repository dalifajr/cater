import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'tables.dart';
import '../../core/utils/hash_util.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Users,
  Roles,
  UserRoles,
  Areas,
  CustomerCategories,
  Customers,
  MeterReadings,
  Bills,
  Payments,
  MitraBalances,
  Settlements,
  SystemSettings,
  SyncQueues,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  // Constructor untuk testing
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
        // Seed data awal: roles & default users
        await _seedInitialData();
      },
      onUpgrade: (Migrator m, int from, int to) async {
        // Migrasi versi database di masa depan
      },
    );
  }

  /// Data awal (seed) saat database pertama kali dibuat
  Future<void> _seedInitialData() async {
    // Insert roles
    await into(roles).insert(RolesCompanion.insert(roleName: 'admin'));
    await into(roles).insert(RolesCompanion.insert(roleName: 'bendahara'));
    await into(roles).insert(RolesCompanion.insert(roleName: 'mitra_loket'));
    await into(roles).insert(RolesCompanion.insert(roleName: 'cater'));
    await into(roles).insert(RolesCompanion.insert(roleName: 'pelanggan'));

    // Insert default system settings
    await into(systemSettings).insert(
      SystemSettingsCompanion.insert(
        openPeriods: const Value('06-2026'),
      ),
    );

    // Seed default users
    final adminHash = HashUtil.hashPassword('admin123');
    final bendaharaHash = HashUtil.hashPassword('bendahara123');
    final caterHash = HashUtil.hashPassword('cater123');

    final adminId = await into(users).insert(UsersCompanion.insert(
      name: 'Administrator',
      username: 'admin',
      passwordHash: adminHash,
    ));

    final bendaharaId = await into(users).insert(UsersCompanion.insert(
      name: 'Bendahara KPSPAMS',
      username: 'bendahara',
      passwordHash: bendaharaHash,
    ));

    final caterId = await into(users).insert(UsersCompanion.insert(
      name: 'Pak Budi (Cater & Mitra)',
      username: 'cater',
      passwordHash: caterHash,
    ));

    // Assign roles:
    // admin -> admin (1)
    await into(userRoles).insert(UserRolesCompanion.insert(userId: adminId, roleId: 1));
    
    // bendahara -> bendahara (2)
    await into(userRoles).insert(UserRolesCompanion.insert(userId: bendaharaId, roleId: 2));
    
    // cater -> cater (4) and mitra_loket (3) (Multi-Role!)
    await into(userRoles).insert(UserRolesCompanion.insert(userId: caterId, roleId: 4));
    await into(userRoles).insert(UserRolesCompanion.insert(userId: caterId, roleId: 3));

    // Seed default mitra balance for Pak Budi (cater)
    await into(mitraBalances).insert(MitraBalancesCompanion.insert(
      userId: Value(caterId),
      balance: const Value(0.0),
      isLimitActive: const Value(true),
      maxDebtLimit: const Value(500000.0), // Batas limit minus Rp 500.000 (disimpan positif/negatif disesuaikan logika UI, simpan sebagai limit positif nominal)
    ));
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'tirta_tama.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
