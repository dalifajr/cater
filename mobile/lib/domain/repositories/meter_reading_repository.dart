import '../../data/models/models.dart';

/// Kontrak repositori untuk pencatatan meter air
abstract class MeterReadingRepository {
  /// Mendapatkan semua data pencatatan meter untuk pelanggan tertentu
  Future<List<MeterReadingModel>> getReadingsForCustomer(int customerId);

  /// Mendapatkan pencatatan meter terakhir untuk pelanggan tertentu (guna memperoleh stan lalu)
  Future<MeterReadingModel?> getLastReadingForCustomer(int customerId);

  /// Mencatat stan meter air baru (offline-first)
  Future<int> recordReading(MeterReadingModel reading);

  /// Membatalkan pencatatan meter (Eksklusif Admin)
  Future<void> cancelReading(int readingId);
}
