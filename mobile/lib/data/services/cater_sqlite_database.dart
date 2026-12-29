import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/cater_models.dart';

/// Catatan riwayat sinkronisasi offline SQLite -> Server (disimpan di tabel `sync_audit_logs`).
class SyncAuditLogEntry {
  final int? id;
  final String eventType; // push_sync | pull_sync | photo_retry | offline_enqueue
  final int syncedCount;
  final int failedCount;
  final String message;
  final String createdAt;

  const SyncAuditLogEntry({
    this.id,
    required this.eventType,
    required this.syncedCount,
    required this.failedCount,
    required this.message,
    required this.createdAt,
  });

  factory SyncAuditLogEntry.fromRow(Map<String, Object?> row) =>
      SyncAuditLogEntry(
        id: (row['id'] as num?)?.toInt(),
        eventType: (row['event_type'] ?? 'sync').toString(),
        syncedCount: (row['synced_count'] as num? ?? 0).toInt(),
        failedCount: (row['failed_count'] as num? ?? 0).toInt(),
        message: (row['message'] ?? '').toString(),
        createdAt: (row['created_at'] ?? '').toString(),
      );

  Map<String, Object?> toRow() => {
        'event_type': eventType,
        'synced_count': syncedCount,
        'failed_count': failedCount,
        'message': message,
        'created_at': createdAt,
      };
}

/// Database SQLite lokal nyata (`cater_offline.db`) untuk penyimpanan sementara offline
/// aplikasi Android Cater KP-SPAMS Tirta Tama (Proposal Bab 2.8.2 & 3.8.1).
///
/// Skema 4 tabel relasional:
/// 1. `customers_cache`        — cache pelanggan jalur penugasan aktif
/// 2. `pending_readings_queue` — antrean bacaan meter & foto offline (PK: client_submission_id)
/// 3. `metadata_cache`         — tarif aktif, periode aktif, daftar periode, jalur, last_sync_at
/// 4. `sync_audit_logs`        — jejak riwayat sinkronisasi & retry unggah foto
class CaterSqliteDatabase {
  static const String dbFileName = 'cater_offline.db';
  static const int dbVersion = 1;

  static const String tableCustomers = 'customers_cache';
  static const String tablePendingQueue = 'pending_readings_queue';
  static const String tableMetadata = 'metadata_cache';
  static const String tableSyncLogs = 'sync_audit_logs';

  final String? customPath;
  Database? _db;

  CaterSqliteDatabase({this.customPath});

  bool get isOpen => _db != null && _db!.isOpen;

  Future<Database> open() async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }

    final dbPath = customPath ?? p.join(await getDatabasesPath(), dbFileName);
    _db = await openDatabase(
      dbPath,
      version: dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $tableCustomers (
            id INTEGER PRIMARY KEY,
            nomor_id_pelanggan TEXT NOT NULL,
            nama_lengkap TEXT NOT NULL,
            jalur_id INTEGER NOT NULL,
            payload_json TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_customers_nomor ON $tableCustomers (nomor_id_pelanggan)',
        );
        await db.execute(
          'CREATE INDEX idx_customers_jalur ON $tableCustomers (jalur_id)',
        );

        await db.execute('''
          CREATE TABLE $tablePendingQueue (
            client_submission_id TEXT PRIMARY KEY,
            pelanggan_id INTEGER NOT NULL,
            nomor_id_pelanggan TEXT NOT NULL,
            periode TEXT NOT NULL,
            stan_lalu INTEGER NOT NULL,
            stan_kini INTEGER NOT NULL,
            data_sync_status TEXT NOT NULL DEFAULT 'pending',
            photo_sync_status TEXT NOT NULL DEFAULT 'none',
            remote_reading_id INTEGER,
            retry_count INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            payload_json TEXT NOT NULL,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_pending_periode ON $tablePendingQueue (periode, pelanggan_id)',
        );

        await db.execute('''
          CREATE TABLE $tableMetadata (
            meta_key TEXT PRIMARY KEY,
            value_json TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE $tableSyncLogs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_type TEXT NOT NULL,
            synced_count INTEGER NOT NULL DEFAULT 0,
            failed_count INTEGER NOT NULL DEFAULT 0,
            message TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }

  Future<void> replaceCustomers(List<CustomerItem> items) async {
    final db = await open();
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.delete(tableCustomers);
      final batch = txn.batch();
      for (final item in items) {
        batch.insert(
          tableCustomers,
          {
            'id': item.id,
            'nomor_id_pelanggan': item.nomorIdPelanggan,
            'nama_lengkap': item.namaLengkap,
            'jalur_id': item.jalurId,
            'payload_json': jsonEncode(item.toJson()),
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<CustomerItem>> readCustomers() async {
    final db = await open();
    final rows = await db.query(
      tableCustomers,
      orderBy: 'nomor_id_pelanggan ASC',
    );
    return rows.map((row) {
      final map =
          Map<String, dynamic>.from(jsonDecode(row['payload_json'].toString()) as Map);
      return CustomerItem.fromJson(map);
    }).toList();
  }

  Future<void> replacePendingQueue(List<PendingReadingItem> items) async {
    final db = await open();
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.delete(tablePendingQueue);
      final batch = txn.batch();
      for (final item in items) {
        batch.insert(
          tablePendingQueue,
          {
            'client_submission_id': item.clientSubmissionId,
            'pelanggan_id': item.pelangganId,
            'nomor_id_pelanggan': item.nomorIdPelanggan,
            'periode': item.periode,
            'stan_lalu': item.stanLalu,
            'stan_kini': item.stanKini,
            'data_sync_status': item.dataSyncStatus,
            'photo_sync_status': item.photoSyncStatus,
            'remote_reading_id': item.remoteReadingId,
            'retry_count': item.retryCount,
            'last_error': item.lastError,
            'payload_json': jsonEncode(item.toJson()),
            'created_at': now,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Menyisipkan atau memperbarui 1 item antrean secara idempoten (PK: client_submission_id).
  Future<void> upsertPendingReading(PendingReadingItem item) async {
    final db = await open();
    final now = DateTime.now().toIso8601String();
    await db.insert(
      tablePendingQueue,
      {
        'client_submission_id': item.clientSubmissionId,
        'pelanggan_id': item.pelangganId,
        'nomor_id_pelanggan': item.nomorIdPelanggan,
        'periode': item.periode,
        'stan_lalu': item.stanLalu,
        'stan_kini': item.stanKini,
        'data_sync_status': item.dataSyncStatus,
        'photo_sync_status': item.photoSyncStatus,
        'remote_reading_id': item.remoteReadingId,
        'retry_count': item.retryCount,
        'last_error': item.lastError,
        'payload_json': jsonEncode(item.toJson()),
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<PendingReadingItem>> readPendingQueue() async {
    final db = await open();
    final rows = await db.query(tablePendingQueue, orderBy: 'created_at ASC');
    return rows.map((row) {
      final map =
          Map<String, dynamic>.from(jsonDecode(row['payload_json'].toString()) as Map);
      return PendingReadingItem.fromJson(map);
    }).toList();
  }

  Future<void> setMetadata(String key, String valueJson) async {
    final db = await open();
    await db.insert(
      tableMetadata,
      {
        'meta_key': key,
        'value_json': valueJson,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, String>> readAllMetadata() async {
    final db = await open();
    final rows = await db.query(tableMetadata);
    return {
      for (final row in rows)
        row['meta_key'].toString(): row['value_json'].toString(),
    };
  }

  Future<void> insertSyncLog(SyncAuditLogEntry entry) async {
    final db = await open();
    await db.insert(tableSyncLogs, entry.toRow());
    // Jaga agar tabel log tetap ramping (maksimal 30 entri terbaru)
    await db.rawDelete('''
      DELETE FROM $tableSyncLogs
      WHERE id NOT IN (
        SELECT id FROM $tableSyncLogs ORDER BY id DESC LIMIT 30
      )
    ''');
  }

  Future<List<SyncAuditLogEntry>> readRecentSyncLogs({int limit = 15}) async {
    final db = await open();
    final rows = await db.query(
      tableSyncLogs,
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(SyncAuditLogEntry.fromRow).toList();
  }
}
