import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cater_models.dart';
import 'cater_sqlite_database.dart';

/// Penyimpanan lokal terenkripsi untuk token Sanctum + Database SQLite nyata (`cater_offline.db`)
/// di Android untuk cache jalur, pelanggan, tarif, periode, antrean offline, dan log sinkronisasi.
/// Pada Flutter Web (Chrome preview), otomatis menggunakan fallback SharedPreferences.
class LocalCacheService {
  static const _kToken = 'cater_sanctum_token';
  static const _kUser = 'cater_profile_json';
  static const _kBaseUrl = 'cater_api_base_url';
  static const _kTheme = 'cater_theme_mode';
  static const _kCustomers = 'cater_cached_customers';
  static const _kTarifs = 'cater_cached_tarifs';
  static const _kPeriodeAktif = 'cater_periode_aktif';
  static const _kDaftarPeriode = 'cater_daftar_periode';
  static const _kJalurPenugasan = 'cater_jalur_penugasan';
  static const _kPendingQueue = 'cater_pending_readings';
  static const _kLastSync = 'cater_last_sync_at';
  static const _kSyncLogs = 'cater_sync_logs';
  static const _kPrinterName = 'cater_bt_printer_name';
  static const _kPrinterMac = 'cater_bt_printer_mac';

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  final CaterSqliteDatabase? _sqlite;

  bool _sqliteReady = false;
  List<CustomerItem> _customersCache = const [];
  List<TarifAktif> _tarifsCache = const [];
  PeriodeAktifInfo? _periodeAktifCache;
  List<PeriodeAktifInfo> _daftarPeriodeCache = const [];
  List<JalurPenugasan> _jalurCache = const [];
  List<PendingReadingItem> _pendingQueueCache = const [];
  List<SyncAuditLogEntry> _syncLogsCache = const [];
  String? _lastSyncCache;

  LocalCacheService(this._prefs, {CaterSqliteDatabase? sqlite})
      : _sqlite = kIsWeb ? null : (sqlite ?? CaterSqliteDatabase()) {
    // Hydrate awal dari SharedPreferences untuk akses sinkron sebelum init() atau di Flutter Web
    _hydrateFromPrefs();
  }

  bool get isSqliteActive => _sqliteReady;

  String get storageEngineLabel => _sqliteReady
      ? 'SQLite (${CaterSqliteDatabase.dbFileName})'
      : 'Web Local Storage';

  /// Membuka database SQLite nyata pada Android & melakukan migrasi otomatis satu kali
  /// dari cache SharedPreferences lama bila ada agar tidak ada data yang hilang saat update APK.
  Future<void> init() async {
    if (kIsWeb || _sqlite == null) return;
    try {
      await _sqlite.open();
      _sqliteReady = true;

      var dbCustomers = await _sqlite.readCustomers();
      var dbQueue = await _sqlite.readPendingQueue();
      var dbMeta = await _sqlite.readAllMetadata();
      var dbLogs = await _sqlite.readRecentSyncLogs();

      // Migrasi satu kali dari cache SharedPreferences versi sebelumnya ke SQLite
      if (dbCustomers.isEmpty && _customersCache.isNotEmpty) {
        await _sqlite.replaceCustomers(_customersCache);
        dbCustomers = _customersCache;
      }
      if (dbQueue.isEmpty && _pendingQueueCache.isNotEmpty) {
        await _sqlite.replacePendingQueue(_pendingQueueCache);
        dbQueue = _pendingQueueCache;
      }
      if (!dbMeta.containsKey(_kTarifs) && _tarifsCache.isNotEmpty) {
        final raw = jsonEncode(_tarifsCache.map((e) => e.toJson()).toList());
        await _sqlite.setMetadata(_kTarifs, raw);
        dbMeta[_kTarifs] = raw;
      }
      if (!dbMeta.containsKey(_kPeriodeAktif) && _periodeAktifCache != null) {
        final raw = jsonEncode(_periodeAktifCache!.toJson());
        await _sqlite.setMetadata(_kPeriodeAktif, raw);
        dbMeta[_kPeriodeAktif] = raw;
      }
      if (!dbMeta.containsKey(_kDaftarPeriode) && _daftarPeriodeCache.isNotEmpty) {
        final raw = jsonEncode(_daftarPeriodeCache.map((e) => e.toJson()).toList());
        await _sqlite.setMetadata(_kDaftarPeriode, raw);
        dbMeta[_kDaftarPeriode] = raw;
      }
      if (!dbMeta.containsKey(_kJalurPenugasan) && _jalurCache.isNotEmpty) {
        final raw = jsonEncode(_jalurCache.map((e) => e.toJson()).toList());
        await _sqlite.setMetadata(_kJalurPenugasan, raw);
        dbMeta[_kJalurPenugasan] = raw;
      }
      if (!dbMeta.containsKey(_kLastSync) && _lastSyncCache != null) {
        await _sqlite.setMetadata(_kLastSync, _lastSyncCache!);
        dbMeta[_kLastSync] = _lastSyncCache!;
      }

      _customersCache = dbCustomers;
      _pendingQueueCache = dbQueue;
      _syncLogsCache = dbLogs;
      _hydrateMetadataFromMap(dbMeta);
    } catch (_) {
      // Fallback aman bila lingkungan test tidak menginisialisasi FFI SQLite
      _sqliteReady = false;
    }
  }

  void _hydrateFromPrefs() {
    _customersCache = _decodeList(_prefs.getString(_kCustomers), CustomerItem.fromJson);
    _tarifsCache = _decodeList(_prefs.getString(_kTarifs), TarifAktif.fromJson);
    _daftarPeriodeCache =
        _decodeList(_prefs.getString(_kDaftarPeriode), PeriodeAktifInfo.fromJson);
    _jalurCache =
        _decodeList(_prefs.getString(_kJalurPenugasan), JalurPenugasan.fromJson);
    _pendingQueueCache =
        _decodeList(_prefs.getString(_kPendingQueue), PendingReadingItem.fromJson);
    _lastSyncCache = _prefs.getString(_kLastSync);

    final rawPeriode = _prefs.getString(_kPeriodeAktif);
    if (rawPeriode != null && rawPeriode.isNotEmpty) {
      try {
        _periodeAktifCache = PeriodeAktifInfo.fromJson(
          Map<String, dynamic>.from(jsonDecode(rawPeriode) as Map),
        );
      } catch (_) {}
    }

    final rawLogs = _prefs.getString(_kSyncLogs);
    if (rawLogs != null && rawLogs.isNotEmpty) {
      try {
        final list = jsonDecode(rawLogs) as List;
        _syncLogsCache = list
            .map((e) => SyncAuditLogEntry.fromRow(Map<String, Object?>.from(e as Map)))
            .toList();
      } catch (_) {}
    }
  }

  void _hydrateMetadataFromMap(Map<String, String> meta) {
    if (meta[_kTarifs] != null) {
      _tarifsCache = _decodeList(meta[_kTarifs], TarifAktif.fromJson);
    }
    if (meta[_kDaftarPeriode] != null) {
      _daftarPeriodeCache =
          _decodeList(meta[_kDaftarPeriode], PeriodeAktifInfo.fromJson);
    }
    if (meta[_kJalurPenugasan] != null) {
      _jalurCache =
          _decodeList(meta[_kJalurPenugasan], JalurPenugasan.fromJson);
    }
    if (meta[_kLastSync] != null && meta[_kLastSync]!.isNotEmpty) {
      _lastSyncCache = meta[_kLastSync];
    }
    if (meta[_kPeriodeAktif] != null && meta[_kPeriodeAktif]!.isNotEmpty) {
      try {
        _periodeAktifCache = PeriodeAktifInfo.fromJson(
          Map<String, dynamic>.from(jsonDecode(meta[_kPeriodeAktif]!) as Map),
        );
      } catch (_) {}
    }
  }

  List<T> _decodeList<T>(
    String? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveToken(String token) async {
    if (kIsWeb) {
      await _prefs.setString(_kToken, token);
    } else {
      await _secure.write(key: _kToken, value: token);
    }
  }

  Future<String?> readToken() async {
    if (kIsWeb) {
      return _prefs.getString(_kToken);
    }
    return _secure.read(key: _kToken);
  }

  Future<void> clearAuth() async {
    if (kIsWeb) {
      await _prefs.remove(_kToken);
    } else {
      await _secure.delete(key: _kToken);
    }
    await _prefs.remove(_kUser);
  }

  Future<void> saveUser(CaterUser user) async {
    await _prefs.setString(_kUser, jsonEncode(user.toJson()));
  }

  CaterUser? readUser() {
    final raw = _prefs.getString(_kUser);
    if (raw == null || raw.isEmpty) return null;
    try {
      return CaterUser.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  String? readBaseUrl() => _prefs.getString(_kBaseUrl);

  Future<void> saveBaseUrl(String url) => _prefs.setString(_kBaseUrl, url);

  String readThemeMode() => _prefs.getString(_kTheme) ?? 'light';

  Future<void> saveThemeMode(String mode) => _prefs.setString(_kTheme, mode);

  String? readSavedPrinterName() => _prefs.getString(_kPrinterName);

  String? readSavedPrinterMac() => _prefs.getString(_kPrinterMac);

  Future<void> savePrinter({required String name, required String mac}) async {
    await _prefs.setString(_kPrinterName, name);
    await _prefs.setString(_kPrinterMac, mac);
  }

  Future<void> clearSavedPrinter() async {
    await _prefs.remove(_kPrinterName);
    await _prefs.remove(_kPrinterMac);
  }

  Future<void> saveCustomers(List<CustomerItem> items) async {
    _customersCache = items;
    final nowIso = DateTime.now().toIso8601String();
    _lastSyncCache = nowIso;

    if (_sqliteReady && _sqlite != null) {
      await _sqlite.replaceCustomers(items);
      await _sqlite.setMetadata(_kLastSync, nowIso);
    } else {
      await _prefs.setString(
          _kCustomers, jsonEncode(items.map((e) => e.toJson()).toList()));
      await _prefs.setString(_kLastSync, nowIso);
    }
  }

  List<CustomerItem> readCustomers() => _customersCache;

  Future<void> saveTarifs(List<TarifAktif> tarifs) async {
    _tarifsCache = tarifs;
    final encoded = jsonEncode(tarifs.map((e) => e.toJson()).toList());
    if (_sqliteReady && _sqlite != null) {
      await _sqlite.setMetadata(_kTarifs, encoded);
    } else {
      await _prefs.setString(_kTarifs, encoded);
    }
  }

  List<TarifAktif> readTarifs() => _tarifsCache;

  Future<void> savePeriodeAktif(PeriodeAktifInfo info) async {
    _periodeAktifCache = info;
    final encoded = jsonEncode(info.toJson());
    if (_sqliteReady && _sqlite != null) {
      await _sqlite.setMetadata(_kPeriodeAktif, encoded);
    } else {
      await _prefs.setString(_kPeriodeAktif, encoded);
    }
  }

  PeriodeAktifInfo? readPeriodeAktif() => _periodeAktifCache;

  Future<void> saveDaftarPeriode(List<PeriodeAktifInfo> list) async {
    _daftarPeriodeCache = list;
    final encoded = jsonEncode(list.map((e) => e.toJson()).toList());
    if (_sqliteReady && _sqlite != null) {
      await _sqlite.setMetadata(_kDaftarPeriode, encoded);
    } else {
      await _prefs.setString(_kDaftarPeriode, encoded);
    }
  }

  List<PeriodeAktifInfo> readDaftarPeriode() => _daftarPeriodeCache;

  Future<void> saveJalurPenugasan(List<JalurPenugasan> list) async {
    _jalurCache = list;
    final encoded = jsonEncode(list.map((e) => e.toJson()).toList());
    if (_sqliteReady && _sqlite != null) {
      await _sqlite.setMetadata(_kJalurPenugasan, encoded);
    } else {
      await _prefs.setString(_kJalurPenugasan, encoded);
    }
  }

  List<JalurPenugasan> readJalurPenugasan() => _jalurCache;

  String? readLastSyncAt() => _lastSyncCache;

  Future<void> savePendingQueue(List<PendingReadingItem> items) async {
    _pendingQueueCache = items;
    if (_sqliteReady && _sqlite != null) {
      await _sqlite.replacePendingQueue(items);
    } else {
      await _prefs.setString(
          _kPendingQueue, jsonEncode(items.map((e) => e.toJson()).toList()));
    }
  }

  List<PendingReadingItem> readPendingQueue() => _pendingQueueCache;

  Future<void> appendSyncLog({
    required String eventType,
    required int syncedCount,
    required int failedCount,
    required String message,
  }) async {
    final entry = SyncAuditLogEntry(
      eventType: eventType,
      syncedCount: syncedCount,
      failedCount: failedCount,
      message: message,
      createdAt: DateTime.now().toIso8601String(),
    );

    if (_sqliteReady && _sqlite != null) {
      await _sqlite.insertSyncLog(entry);
      _syncLogsCache = await _sqlite.readRecentSyncLogs();
    } else {
      _syncLogsCache = [entry, ..._syncLogsCache].take(20).toList();
      await _prefs.setString(
        _kSyncLogs,
        jsonEncode(_syncLogsCache.map((e) => e.toRow()).toList()),
      );
    }
  }

  List<SyncAuditLogEntry> readSyncLogs() => _syncLogsCache;
}
