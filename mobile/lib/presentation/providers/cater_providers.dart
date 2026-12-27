import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';
import '../../core/services/photo_service.dart';
import '../../core/services/printer_service.dart';
import '../../data/models/cater_models.dart';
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
final printerServiceProvider = Provider<PrinterService>((ref) => PrinterService());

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
  final bool isSyncing;
  final String? lastSyncAt;
  final String? syncError;

  const CaterDataState({
    required this.periode,
    this.periodeAktif,
    this.availablePeriods = const [],
    this.jalurPenugasan = const [],
    this.customers = const [],
    this.tarifs = const [],
    this.pendingQueue = const [],
    this.isSyncing = false,
    this.lastSyncAt,
    this.syncError,
  });

  bool get isPeriodeOpen => periodeAktif?.isOpen ?? true;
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
    bool? isSyncing,
    String? lastSyncAt,
    String? syncError,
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
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      syncError: clearError ? null : (syncError ?? this.syncError),
    );
  }
}

class CaterDataNotifier extends StateNotifier<CaterDataState> {
  final ApiClient _api;
  final LocalCacheService _cache;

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
            lastSyncAt: _cache.readLastSyncAt(),
          ),
        );

  /// Pull-sync dari server. Jika [periode] diisi, berpindah ke periode pilihan Cater.
  /// Jika kosong, otomatis menarik periode aktif yang ditetapkan Admin.
  Future<bool> pullFromServer({String? periode}) async {
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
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

      await _cache.saveCustomers(customers);
      await _cache.saveTarifs(tarifs);

      state = state.copyWith(
        periode: periodeInfo?.periode ?? serverPeriode,
        periodeAktif: periodeInfo ?? state.periodeAktif,
        availablePeriods: daftarPeriode.isNotEmpty ? daftarPeriode : state.availablePeriods,
        jalurPenugasan: jalurList.isNotEmpty ? jalurList : state.jalurPenugasan,
        customers: customers,
        tarifs: tarifs,
        isSyncing: false,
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
    final next = [...state.pendingQueue, item];
    await _cache.savePendingQueue(next);
    state = state.copyWith(pendingQueue: next);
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

/// Tab aktif pada CaterHomeScreen (0 = Beranda, 1 = Catat, 2 = Setoran, 3 = Akun)
/// agar navigasi "Lanjut Catat / Pelanggan Berikutnya" selalu langsung mendarat di tab Catat.
final caterHomeTabProvider = StateProvider<int>((ref) => 0);
