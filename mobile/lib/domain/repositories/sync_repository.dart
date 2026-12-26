/// Kontrak repositori untuk sinkronisasi data offline-first
abstract class SyncRepository {
  /// Memasukkan data transaksi ke antrean sinkronisasi lokal
  Future<void> queueSync({
    required String tableName,
    required String recordId,
    required String action,
    required Map<String, dynamic> payload,
  });

  /// Mengunggah semua antrean lokal yang berstatus pending ke backend Supabase
  Future<void> processSyncQueue();

  /// Mendapatkan jumlah antrean yang belum disinkronkan
  Future<int> getPendingSyncCount();

  /// Mengamati (stream) jumlah antrean yang belum disinkronkan
  Stream<int> watchPendingSyncCount();
}
