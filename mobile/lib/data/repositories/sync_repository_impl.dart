import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';

/// Implementasi SyncRepository untuk pemrosesan antrean offline-first
class SyncRepositoryImpl implements SyncRepository {
  final AppDatabase _db;
  final sb.SupabaseClient _supabase;
  final Connectivity _connectivity;

  SyncRepositoryImpl(this._db, this._supabase, [Connectivity? connectivity])
      : _connectivity = connectivity ?? Connectivity();

  @override
  Future<void> queueSync({
    required String tableName,
    required String recordId,
    required String action,
    required Map<String, dynamic> payload,
  }) async {
    await _db.into(_db.syncQueues).insert(
          SyncQueuesCompanion.insert(
            targetTable: tableName,
            recordId: recordId,
            action: action,
            payload: jsonEncode(payload),
            status: const Value('pending'),
          ),
        );
  }

  @override
  Future<void> processSyncQueue() async {
    // 1. Cek apakah ada koneksi internet
    final connectivityResults = await _connectivity.checkConnectivity();
    final isConnected = connectivityResults.any((r) => r != ConnectivityResult.none);
    if (!isConnected) return; // Keluar jika offline

    // 2. Ambil antrean pending secara berurutan (FIFO)
    final pendingItems = await (_db.select(_db.syncQueues)
          ..where((q) => q.status.equals('pending'))
          ..orderBy([(q) => OrderingTerm.asc(q.id)]))
        .get();

    for (final item in pendingItems) {
      try {
        final Map<String, dynamic> payloadMap = jsonDecode(item.payload);
        
        // Lakukan UPSERT ke Supabase berdasarkan nama tabel
        await _supabase.from(item.targetTable).upsert(payloadMap);

        // Hapus dari antrean lokal jika berhasil disinkronkan
        await (_db.delete(_db.syncQueues)..where((q) => q.id.equals(item.id))).go();
      } catch (e) {
        // Tandai gagal jika ada error (misal token kedaluwarsa atau masalah data)
        await (_db.update(_db.syncQueues)..where((q) => q.id.equals(item.id))).write(
          const SyncQueuesCompanion(status: Value('failed')),
        );
      }
    }
  }

  @override
  Future<int> getPendingSyncCount() async {
    final query = _db.select(_db.syncQueues)..where((q) => q.status.equals('pending'));
    final items = await query.get();
    return items.length;
  }

  @override
  Stream<int> watchPendingSyncCount() {
    return (_db.select(_db.syncQueues)..where((q) => q.status.equals('pending')))
        .watch()
        .map((list) => list.length);
  }
}
