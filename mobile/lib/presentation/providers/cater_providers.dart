import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/photo_service.dart';
import '../../core/services/printer_service.dart';
import '../../data/models/cater_models.dart';
import '../../data/services/cater_sqlite_database.dart';
import '../../data/services/local_cache_service.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden in main()');
});

final localCacheProvider = Provider<LocalCacheService>((ref) {
  return LocalCacheService(ref.watch(sharedPreferencesProvider));
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final cache = ref.watch(localCacheProvider);
  return ApiClient(baseUrl: cache.readBaseUrl() ?? ApiConfig.defaultBaseUrl);
});

final photoServiceProvider = Provider<PhotoService>((ref) => PhotoService());
final printerServiceProvider = Provider<PrinterService>((ref) {
  return PrinterService(cache: ref.watch(localCacheProvider));
});
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) => AppUpdateService());

/// ThemeMode M3 (Light / Dark) tersimpan lokal
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  final LocalCacheService _cache;

  ThemeModeNotifier(this._cache)
      : super(_cache.readThemeMode() == 'dark' ? ThemeMode.dark : ThemeMode.light);

  Future<void> toggle() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    await _cache.saveThemeMode(next == ThemeMode.dark ? 'dark' : 'light');
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier(ref.watch(localCacheProvider));
});

/// State Autentikasi Peran Tunggal Cater
class CaterAuthState {
  final CaterUser? user;
  final String? token;
  final bool isLoading;
  final bool isInitialized;
  final String? errorMessage;

  const CaterAuthState({
    this.user,
    this.token,
    this.isLoading = false,
    this.isInitialized = false,
    this.errorMessage,
  });

  bool get isAuthenticated => user != null && token != null && token!.isNotEmpty;

  CaterAuthState copyWith({
    CaterUser? user,
    String? token,
    bool? isLoading,
    bool? isInitialized,
    String? errorMessage,
    bool clearUser = false,
    bool clearError = false,
  }) {
    return CaterAuthState(
      user: clearUser ? null : (user ?? this.user),
      token: clearUser ? null : (token ?? this.token),
      isLoading: isLoading ?? this.isLoading,
      isInitialized: isInitialized ?? this.isInitialized,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class CaterAuthNotifier extends StateNotifier<CaterAuthState> {
  final ApiClient _api;
  final LocalCacheService _cache;

  CaterAuthNotifier(this._api, this._cache) : super(const CaterAuthState()) {
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final savedToken = await _cache.readToken();
    final savedUser = _cache.readUser();
    if (savedToken != null && savedToken.isNotEmpty && savedUser != null) {
      _api.setToken(savedToken);
      state = CaterAuthState(
        user: savedUser,
        token: savedToken,
        isInitialized: true,
      );
    } else {
      state = const CaterAuthState(isInitialized: true);
    }
  }

  Future<bool> login({
    required String username,
    required String password,
    required String baseUrl,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final normalizedUrl = ApiConfig.normalizeBaseUrl(baseUrl);
      await _cache.saveBaseUrl(normalizedUrl);
      _api.setBaseUrl(normalizedUrl);

      final res = await _api.login(username: username.trim(), password: password);
      final data = Map<String, dynamic>.from(res['data'] as Map);
      final token = data['token'].toString();
      final user = CaterUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));

      _api.setToken(token);
      await _cache.saveToken(token);
      await _cache.saveUser(user);

      state = CaterAuthState(
        user: user,
        token: token,
        isLoading: false,
        isInitialized: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isInitialized: true,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<void> updateCachedUser(CaterUser user) async {
    await _cache.saveUser(user);
    if (mounted) {
      state = state.copyWith(user: user);
    }
  }

  Future<void> refreshUser() async {
    if (!state.isAuthenticated) return;
    try {
      final res = await _api.me();
      final data = res['data'];
      if (data is Map) {
        final rawUser = data['user'] is Map
            ? Map<String, dynamic>.from(data['user'] as Map)
            : Map<String, dynamic>.from(data);
        final refreshed = CaterUser.fromJson(rawUser);
        await _cache.saveUser(refreshed);
        if (mounted) {
          state = state.copyWith(user: refreshed);
        }
      }
    } catch (_) {
      // Abaikan jika offline saat menyegarkan profil
    }
  }

  Future<String> impersonateUser(int userId) async {
    final res = await _api.impersonateUser(userId);
    final data = Map<String, dynamic>.from(res['data'] as Map);
    final token = data['token'].toString();
    final user = CaterUser.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    _api.setToken(token);
    await _cache.saveToken(token);
    await _cache.saveUser(user);
    if (mounted) {
      state = CaterAuthState(
        user: user,
        token: token,
        isLoading: false,
        isInitialized: true,
      );
    }
    return (res['message'] ?? 'Masuk sebagai ${user.name}.').toString();
  }

  Future<String> stopImpersonate() async {
    final res = await _api.stopImpersonate();
    final data = Map<String, dynamic>.from(res['data'] as Map);
    final token = data['token'].toString();
    final user = CaterUser.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    _api.setToken(token);
    await _cache.saveToken(token);
    await _cache.saveUser(user);
    if (mounted) {
      state = CaterAuthState(
        user: user,
        token: token,
        isLoading: false,
        isInitialized: true,
      );
    }
    return (res['message'] ?? 'Kembali ke akun asli.').toString();
  }

  Future<void> logout() async {
    await _api.logout();
    _api.setToken(null);
    await _cache.clearAuth();
    state = const CaterAuthState(isInitialized: true);
  }
}

final caterAuthProvider = StateNotifierProvider<CaterAuthNotifier, CaterAuthState>((ref) {
  return CaterAuthNotifier(ref.watch(apiClientProvider), ref.watch(localCacheProvider));
});

/// State Daftar Pelanggan Jalur + Tarif + Multi-Periode Admin + Antrean Offline
class CaterDataState {
  final String periode;
  final PeriodeAktifInfo? periodeAktif;
  final List<PeriodeAktifInfo> availablePeriods;
  final List<JalurPenugasan> jalurPenugasan;
  final List<CustomerItem> customers;
  final List<TarifAktif> tarifs;
  final List<PendingReadingItem> pendingQueue;
  final List<SyncAuditLogEntry> syncLogs;
  final bool isSyncing;
  final bool isDeviceOffline;
  final String? lastSyncAt;
  final String? syncError;
  final int lastPushedCount;
  final bool caterCustomerWriteEnabled;
  final String meterUnit;
  final bool requireMeterPhoto;
  final int dueDateDay;
  final int dueDateMonthOffset;

  const CaterDataState({
    required this.periode,
    this.periodeAktif,
    this.availablePeriods = const [],
    this.jalurPenugasan = const [],
    this.customers = const [],
    this.tarifs = const [],
    this.pendingQueue = const [],
    this.syncLogs = const [],
    this.isSyncing = false,
    this.isDeviceOffline = false,
    this.lastSyncAt,
    this.syncError,
    this.lastPushedCount = 0,
    this.caterCustomerWriteEnabled = false,
    this.meterUnit = 'm3',
    this.requireMeterPhoto = true,
    this.dueDateDay = 25,
    this.dueDateMonthOffset = 0,
  });

  String get meterUnitLabel => meterUnit == 'liter' ? 'liter' : 'm³';

  bool get isPeriodeOpen => periodeAktif?.isOpen ?? true;
  bool get isOnline => !isDeviceOffline && syncError == null;
  int get recordedCount => customers.where((c) => c.sudahDicatatPeriodeIni).length;

  TarifAktif? tarifForGolongan(int golonganId) {
    for (final t in tarifs) {
      if (t.golonganId == golonganId) return t;
    }
    return null;
  }

  CaterDataState copyWith({
    String? periode,
    PeriodeAktifInfo? periodeAktif,
    List<PeriodeAktifInfo>? availablePeriods,
    List<JalurPenugasan>? jalurPenugasan,
    List<CustomerItem>? customers,
    List<TarifAktif>? tarifs,
    List<PendingReadingItem>? pendingQueue,
    List<SyncAuditLogEntry>? syncLogs,
    bool? isSyncing,
    bool? isDeviceOffline,
    String? lastSyncAt,
    String? syncError,
    int? lastPushedCount,
    bool? caterCustomerWriteEnabled,
    String? meterUnit,
    bool? requireMeterPhoto,
    int? dueDateDay,
    int? dueDateMonthOffset,
    bool clearError = false,
  }) {
    return CaterDataState(
      periode: periode ?? this.periode,
      periodeAktif: periodeAktif ?? this.periodeAktif,
      availablePeriods: availablePeriods ?? this.availablePeriods,
      jalurPenugasan: jalurPenugasan ?? this.jalurPenugasan,
      customers: customers ?? this.customers,
      tarifs: tarifs ?? this.tarifs,
      pendingQueue: pendingQueue ?? this.pendingQueue,
      syncLogs: syncLogs ?? this.syncLogs,
      isSyncing: isSyncing ?? this.isSyncing,
      isDeviceOffline: isDeviceOffline ?? this.isDeviceOffline,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      syncError: clearError ? null : (syncError ?? this.syncError),
      lastPushedCount: lastPushedCount ?? this.lastPushedCount,
      caterCustomerWriteEnabled:
          caterCustomerWriteEnabled ?? this.caterCustomerWriteEnabled,
      meterUnit: meterUnit ?? this.meterUnit,
      requireMeterPhoto: requireMeterPhoto ?? this.requireMeterPhoto,
      dueDateDay: dueDateDay ?? this.dueDateDay,
      dueDateMonthOffset: dueDateMonthOffset ?? this.dueDateMonthOffset,
    );
  }
}

class CaterDataNotifier extends StateNotifier<CaterDataState> {
  final ApiClient _api;
  final LocalCacheService _cache;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  CaterDataNotifier(this._api, this._cache)
      : super(
          CaterDataState(
            periode: _cache.readPeriodeAktif()?.periode ?? DateFormat('yyyy-MM').format(DateTime.now()),
            periodeAktif: _cache.readPeriodeAktif(),
            availablePeriods: _cache.readDaftarPeriode(),
            jalurPenugasan: _cache.readJalurPenugasan(),
            customers: _cache.readCustomers(),
            tarifs: _cache.readTarifs(),
            pendingQueue: _cache.readPendingQueue(),
            syncLogs: _cache.readSyncLogs(),
            lastSyncAt: _cache.readLastSyncAt(),
          ),
        ) {
    _initConnectivityWatcher();
  }

  void _initConnectivityWatcher() {
    final connectivity = Connectivity();
    connectivity.checkConnectivity().then(_handleConnectivityChange).catchError((_) {});
    _connSub = connectivity.onConnectivityChanged.listen(
      _handleConnectivityChange,
      onError: (_) {},
    );
  }

  void _handleConnectivityChange(List<ConnectivityResult> results) {
    if (!mounted) return;
    final hasNetwork = results.any((r) => r != ConnectivityResult.none);
    final wasOffline = state.isDeviceOffline || state.syncError != null;
    if (!hasNetwork) {
      state = state.copyWith(isDeviceOffline: true);
      return;
    }

    // Sinyal kembali tersedia: langsung perbarui status & auto-sync bila sebelumnya offline / ada antrean
    state = state.copyWith(isDeviceOffline: false, clearError: true);
    if ((wasOffline || state.pendingQueue.isNotEmpty) && !state.isSyncing) {
      pullFromServer(periode: state.periode);
    }
  }

  @override
  void dispose() {
    _connSub?.cancel();
    super.dispose();
  }

  /// Kirim seluruh antrean offline (angka meter + foto meter terpisah) ke server secara idempoten.
  /// Item yang berhasil dikirim atau sudah tercatat di server akan dihapus dari antrean.
  Future<({int syncedCount, bool hadNetworkError})> _flushPendingQueue() async {
    if (state.pendingQueue.isEmpty) {
      return (syncedCount: 0, hadNetworkError: false);
    }

    final remaining = <PendingReadingItem>[];
    int syncedCount = 0;
    bool hadNetworkError = false;

    for (final item in state.pendingQueue) {
      int? readingId = item.remoteReadingId;
      String dataStatus = item.dataSyncStatus;

      // Tahap 1: Kirim angka meter (idempotent via client_submission_id)
      if (dataStatus != 'synced' || readingId == null) {
        try {
          final res = await _api.submitReading(
            clientSubmissionId: item.clientSubmissionId,
            pelangganId: item.pelangganId,
            periode: item.periode,
            stanKini: item.stanKini,
            tipePembacaan: item.tipePembacaan,
            catatanPengecualian: item.catatanPengecualian,
          );
          final resData = Map<String, dynamic>.from(res['data'] as Map);
          readingId = (resData['reading']['id'] as num).toInt();
          dataStatus = 'synced';
        } on ApiException catch (e) {
          if (e.statusCode == null) {
            hadNetworkError = true;
            remaining.add(item.copyWith(
              retryCount: item.retryCount + 1,
              lastError: e.message,
            ));
            continue;
          }
          if (e.statusCode == 422) {
            final msgLower = e.message.toLowerCase();
            if (msgLower.contains('sudah') || msgLower.contains('tercatat') || msgLower.contains('terbaca')) {
              // Sudah tercatat sebelumnya di server -> bersihkan dari antrean agar tidak macet
              syncedCount++;
              continue;
            }
          }
          // Error bisnis permanen lainnya -> tampilkan pesan di item antrean
          remaining.add(item.copyWith(
            retryCount: item.retryCount + 1,
            lastError: e.message,
          ));
          continue;
        } catch (e) {
          hadNetworkError = true;
          remaining.add(item.copyWith(
            retryCount: item.retryCount + 1,
            lastError: e.toString(),
          ));
          continue;
        }
      }

      // Tahap 2: Upload foto meter secara terpisah dengan auto-retry hingga 3x (Proposal Bab 3.8.1)
      final hasPhotoPayload = item.photoBase64 != null && item.photoBase64!.isNotEmpty;
      if (hasPhotoPayload && item.photoSyncStatus != 'synced') {
        const maxPhotoAttempts = 3;
        final bytes = base64Decode(item.photoBase64!);
        final fname = item.photoFilename ?? 'meter_${item.nomorIdPelanggan}.jpg';
        var uploaded = false;
        var attemptsUsed = 0;
        String? lastPhotoErr;

        for (var attempt = 1; attempt <= maxPhotoAttempts; attempt++) {
          attemptsUsed = attempt;
          try {
            await _api.uploadReadingPhoto(
              readingId: readingId,
              bytes: bytes,
              filename: fname,
            );
            uploaded = true;
            break;
          } catch (e) {
            lastPhotoErr = e.toString();
            if (attempt < maxPhotoAttempts) {
              await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
            }
          }
        }

        if (uploaded) {
          syncedCount++;
          // Sukses penuh (data + foto) -> item dihapus dari antrean SQLite
        } else {
          hadNetworkError = true;
          remaining.add(item.copyWith(
            dataSyncStatus: 'synced',
            remoteReadingId: readingId,
            photoSyncStatus: 'failed',
            retryCount: item.retryCount + attemptsUsed,
            lastError: 'Foto gagal diunggah ($attemptsUsed× percobaan): $lastPhotoErr',
          ));
        }
      } else {
        // Tidak ada foto pending atau foto sudah tersinkron -> item selesai & dihapus
        syncedCount++;
      }
    }

    await _cache.savePendingQueue(remaining);
    if (syncedCount > 0 || remaining.isNotEmpty) {
      await _cache.appendSyncLog(
        eventType: 'push_sync',
        syncedCount: syncedCount,
        failedCount: remaining.length,
        message: remaining.isEmpty
            ? '$syncedCount catatan offline berhasil dikirim ke server.'
            : '$syncedCount terkirim, ${remaining.length} item masih tertunda di SQLite.',
      );
    }
    if (mounted) {
      state = state.copyWith(
        pendingQueue: remaining,
        syncLogs: _cache.readSyncLogs(),
      );
    }
    return (syncedCount: syncedCount, hadNetworkError: hadNetworkError);
  }

  /// Push antrean offline terlebih dahulu, lalu Pull-Sync dari server.
  /// Jika [periode] diisi, berpindah ke periode pilihan Cater; jika kosong, menarik periode aktif Admin.
  Future<bool> pullFromServer({String? periode}) async {
    state = state.copyWith(isSyncing: true, clearError: true, lastPushedCount: 0);
    try {
      // 1. Kirim semua antrean offline lebih dulu sebelum menarik state terbaru dari server
      final flushResult = await _flushPendingQueue();

      // 2. Tarik daftar pelanggan & status pencatatan terbaru dari server
      final res = await _api.pullSync(periode: periode);
      final data = Map<String, dynamic>.from(res['data'] as Map);

      final serverPeriode = (data['periode'] ?? state.periode).toString();
      PeriodeAktifInfo? periodeInfo;
      if (data['periode_aktif'] is Map) {
        periodeInfo = PeriodeAktifInfo.fromJson(
          Map<String, dynamic>.from(data['periode_aktif'] as Map),
        );
        await _cache.savePeriodeAktif(periodeInfo);
      }

      final daftarPeriode = ((data['daftar_periode'] as List?) ?? const [])
          .map((e) => PeriodeAktifInfo.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (daftarPeriode.isNotEmpty) {
        await _cache.saveDaftarPeriode(daftarPeriode);
      }

      final jalurList = ((data['jalur_penugasan'] as List?) ?? const [])
          .map((e) => JalurPenugasan.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (jalurList.isNotEmpty) {
        await _cache.saveJalurPenugasan(jalurList);
      }

      final customers = ((data['pelanggan'] as List?) ?? const [])
          .map((e) => CustomerItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final tarifs = ((data['tarif_aktif'] as List?) ?? const [])
          .map((e) => TarifAktif.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();

      // 3. Safety-net rekonsiliasi: hapus item antrean tanpa foto gagal yang pelanggannya sudah tercatat di server
      final recordedIdsOnServer = customers
          .where((c) => c.sudahDicatatPeriodeIni)
          .map((c) => c.id)
          .toSet();
      final reconciledQueue = state.pendingQueue.where((item) {
        final alreadyOnServer = item.periode == serverPeriode && recordedIdsOnServer.contains(item.pelangganId);
        final stillNeedsPhoto = item.photoBase64 != null &&
            item.photoBase64!.isNotEmpty &&
            item.photoSyncStatus != 'synced';
        return !(alreadyOnServer && !stillNeedsPhoto);
      }).toList();

      if (reconciledQueue.length != state.pendingQueue.length) {
        await _cache.savePendingQueue(reconciledQueue);
      }

      await _cache.saveCustomers(customers);
      await _cache.saveTarifs(tarifs);
      final canCaterWrite = data['cater_customer_write_enabled'] == true;
      final billingCfg = data['billing_config'] is Map
          ? Map<String, dynamic>.from(data['billing_config'] as Map)
          : const <String, dynamic>{};
      final meterUnit = (data['meter_unit'] ?? billingCfg['meter_unit'] ?? 'm3').toString();
      final requirePhoto = data.containsKey('require_meter_photo')
          ? data['require_meter_photo'] != false
          : (billingCfg.containsKey('require_meter_photo')
              ? billingCfg['require_meter_photo'] != false
              : true);
      final dueDay = (billingCfg['due_date_day'] as num?)?.toInt() ?? 25;
      final dueOffset = (billingCfg['due_date_month_offset'] as num?)?.toInt() ?? 0;

      state = state.copyWith(
        periode: periodeInfo?.periode ?? serverPeriode,
        periodeAktif: periodeInfo ?? state.periodeAktif,
        availablePeriods: daftarPeriode.isNotEmpty ? daftarPeriode : state.availablePeriods,
        jalurPenugasan: jalurList.isNotEmpty ? jalurList : state.jalurPenugasan,
        customers: customers,
        tarifs: tarifs,
        pendingQueue: reconciledQueue,
        isSyncing: false,
        isDeviceOffline: false,
        clearError: true,
        lastPushedCount: flushResult.syncedCount,
        caterCustomerWriteEnabled: canCaterWrite,
        meterUnit: meterUnit == 'liter' ? 'liter' : 'm3',
        requireMeterPhoto: requirePhoto,
        dueDateDay: dueDay,
        dueDateMonthOffset: dueOffset,
        lastSyncAt: DateTime.now().toIso8601String(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(isSyncing: false, syncError: e.toString());
      return false;
    }
  }

  Future<void> markCustomerRecordedLocally(
    int pelangganId,
    int newStan, {
    RecordedReadingSummary? summary,
  }) async {
    final updated = state.customers
        .map((c) => c.id == pelangganId
            ? c.copyWith(
                sudahDicatatPeriodeIni: true,
                catatanPeriodeIni: summary ?? c.catatanPeriodeIni,
              )
            : c)
        .toList();
    await _cache.saveCustomers(updated);
    state = state.copyWith(customers: updated);
  }

  Future<LaporanSalahCatatInfo> reportMisread({
    required int pelangganId,
    required int readingId,
    required String alasanKoreksi,
    int? stanUsulan,
  }) async {
    final res = await _api.reportReadingError(
      readingId: readingId,
      alasanKoreksi: alasanKoreksi,
      stanUsulan: stanUsulan,
    );
    final info = LaporanSalahCatatInfo.fromJson(
      Map<String, dynamic>.from(res['data'] as Map),
    );
    final updated = state.customers.map((c) {
      if (c.id == pelangganId && c.catatanPeriodeIni != null) {
        return c.copyWith(
          catatanPeriodeIni: c.catatanPeriodeIni!.copyWith(laporanSalahCatat: info),
        );
      }
      return c;
    }).toList();
    await _cache.saveCustomers(updated);
    state = state.copyWith(customers: updated);
    return info;
  }

  Future<void> enqueueOfflineReading(
    PendingReadingItem item, {
    RecordedReadingSummary? summary,
  }) async {
    final next = [
      ...state.pendingQueue.where((e) => e.clientSubmissionId != item.clientSubmissionId),
      item,
    ];
    await _cache.savePendingQueue(next);
    await _cache.appendSyncLog(
      eventType: 'offline_enqueue',
      syncedCount: 0,
      failedCount: 0,
      message: 'Disimpan offline ke SQLite: ${item.nomorIdPelanggan} (${item.periode}, ${item.stanKini} m³).',
    );
    state = state.copyWith(
      pendingQueue: next,
      syncLogs: _cache.readSyncLogs(),
    );
    await markCustomerRecordedLocally(item.pelangganId, item.stanKini, summary: summary);
  }
}

final caterDataProvider = StateNotifierProvider<CaterDataNotifier, CaterDataState>((ref) {
  return CaterDataNotifier(ref.watch(apiClientProvider), ref.watch(localCacheProvider));
});

/// State Buku Besar Setoran Tunai Cater (Sisa Periode Ini, Sebelumnya, Total, & Riwayat)
class CaterSetoranState {
  final CaterSetoranOverview? overview;
  final bool isLoading;
  final String? error;

  const CaterSetoranState({
    this.overview,
    this.isLoading = false,
    this.error,
  });

  CaterSetoranState copyWith({
    CaterSetoranOverview? overview,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      CaterSetoranState(
        overview: overview ?? this.overview,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

class CaterSetoranNotifier extends StateNotifier<CaterSetoranState> {
  final ApiClient _api;

  CaterSetoranNotifier(this._api) : super(const CaterSetoranState());

  Future<void> refresh({String? periode}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await _api.fetchSetoranOverview(periode: periode);
      final data = Map<String, dynamic>.from(res['data'] as Map);
      state = CaterSetoranState(
        overview: CaterSetoranOverview.fromJson(data),
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final caterSetoranProvider =
    StateNotifierProvider<CaterSetoranNotifier, CaterSetoranState>((ref) {
  return CaterSetoranNotifier(ref.watch(apiClientProvider));
});

/// State Menu Tunggakan Pelanggan Cater (dengan filter q, jalur, tahun, bulan)
class CaterArrearsState {
  final ArrearsOverview? overview;
  final bool isLoading;
  final String? error;
  final String query;
  final int? jalurId;
  final String? tahun;
  final String? bulan;

  const CaterArrearsState({
    this.overview,
    this.isLoading = false,
    this.error,
    this.query = '',
    this.jalurId,
    this.tahun,
    this.bulan,
  });

  CaterArrearsState copyWith({
    ArrearsOverview? overview,
    bool? isLoading,
    String? error,
    bool clearError = false,
    String? query,
    int? jalurId,
    bool clearJalur = false,
    String? tahun,
    bool clearTahun = false,
    String? bulan,
    bool clearBulan = false,
  }) =>
      CaterArrearsState(
        overview: overview ?? this.overview,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
        query: query ?? this.query,
        jalurId: clearJalur ? null : (jalurId ?? this.jalurId),
        tahun: clearTahun ? null : (tahun ?? this.tahun),
        bulan: clearBulan ? null : (bulan ?? this.bulan),
      );
}

class CaterArrearsNotifier extends StateNotifier<CaterArrearsState> {
  final ApiClient _api;

  CaterArrearsNotifier(this._api) : super(const CaterArrearsState());

  Future<void> refresh({
    String? q,
    int? jalurId,
    bool updateJalur = false,
    String? tahun,
    bool updateTahun = false,
    String? bulan,
    bool updateBulan = false,
  }) async {
    final nextQ = q ?? state.query;
    final nextJalur = updateJalur ? jalurId : state.jalurId;
    final nextTahun = updateTahun ? tahun : state.tahun;
    final nextBulan = updateBulan ? bulan : state.bulan;

    state = state.copyWith(
      isLoading: true,
      clearError: true,
      query: nextQ,
      jalurId: nextJalur,
      clearJalur: updateJalur && jalurId == null,
      tahun: nextTahun,
      clearTahun: updateTahun && (tahun == null || tahun.isEmpty),
      bulan: nextBulan,
      clearBulan: updateBulan && (bulan == null || bulan.isEmpty),
    );

    try {
      final res = await _api.fetchArrears(
        q: nextQ,
        jalurId: nextJalur,
        tahun: nextTahun,
        bulan: nextBulan,
      );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      state = state.copyWith(
        overview: ArrearsOverview.fromJson(data),
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> resetFilters() => refresh(
        q: '',
        jalurId: null,
        updateJalur: true,
        tahun: null,
        updateTahun: true,
        bulan: null,
        updateBulan: true,
      );
}

final caterArrearsProvider =
    StateNotifierProvider<CaterArrearsNotifier, CaterArrearsState>((ref) {
  return CaterArrearsNotifier(ref.watch(apiClientProvider));
});

/// Tab aktif pada CaterHomeScreen (0 = Beranda, 1 = Catat, 2 = Tunggakan, 3 = Setoran, 4 = Akun)
/// agar navigasi "Lanjut Catat / Pelanggan Berikutnya" selalu langsung mendarat di tab Catat.
final caterHomeTabProvider = StateProvider<int>((ref) => 0);
