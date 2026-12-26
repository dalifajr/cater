import 'package:drift/drift.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi SystemSettingRepository untuk pengelolaan konfigurasi sistem global
class SystemSettingRepositoryImpl implements SystemSettingRepository {
  final AppDatabase _db;
  final SyncRepository _syncRepo;

  SystemSettingRepositoryImpl(this._db, this._syncRepo);

  @override
  Future<SystemSettingModel?> getSettings() async {
    // Cari record dengan ID 1 (karena pengaturan sistem global hanya berupa 1 record)
    final row = await (_db.select(_db.systemSettings)..where((s) => s.id.equals(1))).getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  @override
  Future<void> updateSettings(SystemSettingModel settings) async {
    await (_db.update(_db.systemSettings)..where((s) => s.id.equals(1))).write(
      SystemSettingsCompanion(
        enableOcr: Value(settings.enableOcr),
        requireMeterPhoto: Value(settings.requireMeterPhoto),
        enableAutoBilling: Value(settings.enableAutoBilling),
        openPeriods: Value(settings.openPeriods),
        updatedAt: Value(DateTime.now()),
      ),
    );

    final updated = await getSettings();
    if (updated != null) {
      await _syncRepo.queueSync(
        tableName: 'system_settings',
        recordId: '1',
        action: 'UPDATE',
        payload: updated.toJson(),
      );
    }
  }

  SystemSettingModel _mapToModel(SystemSetting row) {
    return SystemSettingModel(
      id: row.id,
      enableOcr: row.enableOcr,
      requireMeterPhoto: row.requireMeterPhoto,
      enableAutoBilling: row.enableAutoBilling,
      openPeriods: row.openPeriods,
      updatedAt: row.updatedAt,
    );
  }
}
