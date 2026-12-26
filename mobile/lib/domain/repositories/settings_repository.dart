import '../../data/models/models.dart';

/// Kontrak repositori untuk konfigurasi sistem global
abstract class SystemSettingRepository {
  /// Mendapatkan konfigurasi sistem global saat ini
  Future<SystemSettingModel?> getSettings();

  /// Memperbarui konfigurasi sistem global (Eksklusif Admin)
  Future<void> updateSettings(SystemSettingModel settings);
}
