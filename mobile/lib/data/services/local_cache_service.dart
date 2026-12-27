import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cater_models.dart';

/// Penyimpanan lokal terenkripsi untuk token Sanctum + cache jalur & antrean offline.
/// Kompatibel lintas Android & Flutter Web (Chrome preview cepat).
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

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  LocalCacheService(this._prefs);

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
      return CaterUser.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  String? readBaseUrl() => _prefs.getString(_kBaseUrl);

  Future<void> saveBaseUrl(String url) => _prefs.setString(_kBaseUrl, url);

  String readThemeMode() => _prefs.getString(_kTheme) ?? 'light';

  Future<void> saveThemeMode(String mode) => _prefs.setString(_kTheme, mode);

  Future<void> saveCustomers(List<CustomerItem> items) async {
    await _prefs.setString(_kCustomers, jsonEncode(items.map((e) => e.toJson()).toList()));
    await _prefs.setString(_kLastSync, DateTime.now().toIso8601String());
  }

  List<CustomerItem> readCustomers() {
    final raw = _prefs.getString(_kCustomers);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => CustomerItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveTarifs(List<TarifAktif> tarifs) async {
    await _prefs.setString(_kTarifs, jsonEncode(tarifs.map((e) => e.toJson()).toList()));
  }

  Future<void> savePeriodeAktif(PeriodeAktifInfo info) async {
    await _prefs.setString(_kPeriodeAktif, jsonEncode(info.toJson()));
  }

  PeriodeAktifInfo? readPeriodeAktif() {
    final raw = _prefs.getString(_kPeriodeAktif);
    if (raw == null || raw.isEmpty) return null;
    try {
      return PeriodeAktifInfo.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDaftarPeriode(List<PeriodeAktifInfo> list) async {
    await _prefs.setString(_kDaftarPeriode, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  List<PeriodeAktifInfo> readDaftarPeriode() {
    final raw = _prefs.getString(_kDaftarPeriode);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => PeriodeAktifInfo.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveJalurPenugasan(List<JalurPenugasan> list) async {
    await _prefs.setString(_kJalurPenugasan, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  List<JalurPenugasan> readJalurPenugasan() {
    final raw = _prefs.getString(_kJalurPenugasan);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => JalurPenugasan.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<TarifAktif> readTarifs() {
    final raw = _prefs.getString(_kTarifs);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => TarifAktif.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return const [];
    }
  }

  String? readLastSyncAt() => _prefs.getString(_kLastSync);

  Future<void> savePendingQueue(List<PendingReadingItem> items) async {
    await _prefs.setString(_kPendingQueue, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  List<PendingReadingItem> readPendingQueue() {
    final raw = _prefs.getString(_kPendingQueue);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => PendingReadingItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return const [];
    }
  }
}
