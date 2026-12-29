import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tirta_tama/data/models/cater_models.dart';
import 'package:tirta_tama/data/services/cater_sqlite_database.dart';
import 'package:tirta_tama/data/services/local_cache_service.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('SQLite Offline Persistence & Retry Verification (Proposal Bab 3.8.1)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tirta_tama_sqlite_test_');
      SharedPreferences.setMockInitialValues({});
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Persisten pelanggan & antrean baca meter + foto bertahan saat database ditutup dan dibuka ulang (app restart)', () async {
      final dbPath = p.join(tempDir.path, 'cater_offline_restart.db');
      final db1 = CaterSqliteDatabase(customPath: dbPath);
      final prefs = await SharedPreferences.getInstance();
      final cache1 = LocalCacheService(prefs, sqlite: db1);
      await cache1.init();

      expect(cache1.isSqliteActive, isTrue);
      expect(cache1.storageEngineLabel, contains('SQLite'));

      const customer = CustomerItem(
        id: 1,
        nomorIdPelanggan: '010001',
        namaLengkap: 'Slamet Riyadi',
        alamat: 'Jl. Blok A No. 1',
        jalurId: 1,
        kodeJalur: '01',
        namaJalur: 'Kamboja',
        golonganId: 1,
        namaGolongan: 'Rumah Tangga',
        stanLalu: 110,
        sudahDicatatPeriodeIni: false,
        jumlahTunggakan: 0,
        totalTunggakan: 0,
      );

      final fakePhotoBase64 = base64Encode([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
      final pending = PendingReadingItem(
        clientSubmissionId: 'uuid-offline-001',
        pelangganId: 1,
        nomorIdPelanggan: '010001',
        namaPelanggan: 'Slamet Riyadi',
        periode: '2027-01',
        stanLalu: 110,
        stanKini: 125,
        tipePembacaan: 'normal',
        photoBase64: fakePhotoBase64,
        photoFilename: 'meter_010001.jpg',
        photoSyncStatus: 'pending',
      );

      await cache1.saveCustomers([customer]);
      await cache1.savePendingQueue([pending]);
      await cache1.appendSyncLog(
        eventType: 'offline_enqueue',
        syncedCount: 0,
        failedCount: 0,
        message: 'Catatan 010001 disimpan offline saat sinyal terputus.',
      );

      // Simulasikan tutup aplikasi sepenuhnya
      await db1.close();

      // Buka ulang database pada sesi baru (app restart)
      final db2 = CaterSqliteDatabase(customPath: dbPath);
      final cache2 = LocalCacheService(prefs, sqlite: db2);
      await cache2.init();

      final loadedCustomers = cache2.readCustomers();
      final loadedQueue = cache2.readPendingQueue();
      final loadedLogs = cache2.readSyncLogs();

      expect(loadedCustomers.length, 1);
      expect(loadedCustomers.first.namaLengkap, 'Slamet Riyadi');
      expect(loadedQueue.length, 1);
      expect(loadedQueue.first.clientSubmissionId, 'uuid-offline-001');
      expect(loadedQueue.first.stanKini, 125);
      expect(loadedQueue.first.photoBase64, fakePhotoBase64);
      expect(loadedLogs.length, 1);
      expect(loadedLogs.first.eventType, 'offline_enqueue');

      await db2.close();
    });

    test('PRIMARY KEY client_submission_id menjamin 0 duplikasi saat kirim ulang / upsert berulang', () async {
      final dbPath = p.join(tempDir.path, 'cater_offline_idempotent.db');
      final db = CaterSqliteDatabase(customPath: dbPath);
      await db.open();

      const item = PendingReadingItem(
        clientSubmissionId: 'uuid-dup-guard-001',
        pelangganId: 2,
        nomorIdPelanggan: '010002',
        namaPelanggan: 'Siti Aminah',
        periode: '2027-01',
        stanLalu: 100,
        stanKini: 115,
        tipePembacaan: 'normal',
      );

      // Upsert 3x dengan UUID identik -> tetap 1 baris di tabel SQLite
      await db.upsertPendingReading(item);
      await db.upsertPendingReading(item.copyWith(retryCount: 1));
      await db.upsertPendingReading(item.copyWith(retryCount: 2, lastError: 'Timeout'));

      final rows = await db.readPendingQueue();
      expect(rows.length, 1);
      expect(rows.first.retryCount, 2);
      expect(rows.first.lastError, 'Timeout');

      await db.close();
    });

    test('Simulasi gagal unggah foto 3x menyimpan retryCount=3 tanpa kehilangan data meter maupun payload foto', () async {
      final dbPath = p.join(tempDir.path, 'cater_offline_photo_retry.db');
      final db = CaterSqliteDatabase(customPath: dbPath);
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheService(prefs, sqlite: db);
      await cache.init();

      final photoB64 = base64Encode([10, 20, 30, 40, 50]);
      var item = PendingReadingItem(
        clientSubmissionId: 'uuid-photo-retry-003',
        pelangganId: 4,
        nomorIdPelanggan: '010004',
        namaPelanggan: 'Dzulfikri Alifajri',
        periode: '2027-01',
        stanLalu: 128,
        stanKini: 138,
        tipePembacaan: 'normal',
        photoBase64: photoB64,
        photoFilename: 'meter_010004.jpg',
        dataSyncStatus: 'synced',
        remoteReadingId: 404,
        photoSyncStatus: 'pending',
      );

      // Simulasi 3x percobaan unggah foto gagal berturut-turut
      for (var attempt = 1; attempt <= 3; attempt++) {
        item = item.copyWith(
          photoSyncStatus: 'failed',
          retryCount: attempt,
          lastError: 'Foto gagal diunggah ($attempt× percobaan): SocketException',
        );
        await cache.savePendingQueue([item]);
        await cache.appendSyncLog(
          eventType: 'photo_retry',
          syncedCount: 0,
          failedCount: 1,
          message: 'Percobaan $attempt/3 unggah foto 010004 gagal.',
        );
      }

      // Tutup dan buka ulang -> pastikan retryCount == 3, dataSyncStatus == synced, foto masih utuh
      await db.close();
      final dbReopened = CaterSqliteDatabase(customPath: dbPath);
      final cacheReopened = LocalCacheService(prefs, sqlite: dbReopened);
      await cacheReopened.init();

      final queueAfterRestart = cacheReopened.readPendingQueue();
      expect(queueAfterRestart.length, 1);
      expect(queueAfterRestart.first.dataSyncStatus, 'synced');
      expect(queueAfterRestart.first.remoteReadingId, 404);
      expect(queueAfterRestart.first.photoSyncStatus, 'failed');
      expect(queueAfterRestart.first.retryCount, 3);
      expect(queueAfterRestart.first.photoBase64, photoB64);
      expect(cacheReopened.readSyncLogs().length, 3);

      // Setelah sinyal stabil & foto berhasil diunggah -> antrean bersih 0 item
      await cacheReopened.savePendingQueue(const []);
      expect(cacheReopened.readPendingQueue(), isEmpty);

      await dbReopened.close();
    });
  });
}
