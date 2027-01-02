import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../config/api_config.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// REST API Client (Dio) untuk berkomunikasi dengan Server Pusat Laravel KP-SPAMS Tirta Tama.
class ApiClient {
  late final Dio _dio;
  String? _bearerToken;

  ApiClient({String? baseUrl}) {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.normalizeBaseUrl(baseUrl ?? ApiConfig.defaultBaseUrl),
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 25),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (_bearerToken != null && _bearerToken!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_bearerToken';
          }
          handler.next(options);
        },
      ),
    );
  }

  String get baseUrl => _dio.options.baseUrl;

  void setBaseUrl(String baseUrl) {
    _dio.options.baseUrl = ApiConfig.normalizeBaseUrl(baseUrl);
  }

  void setToken(String? token) {
    _bearerToken = token;
  }

  /// Helper generik GET JSON untuk seluruh endpoint REST API v1 (Hub, Admin, Bendahara, Pimpinan).
  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final res = await _dio.get(path, queryParameters: queryParameters);
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final res = await _dio.post(path, data: data);
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final res = await _dio.put(path, data: data);
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> deleteJson(String path) async {
    try {
      final res = await _dio.delete(path);
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Uint8List> downloadBytes(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final res = await _dio.get<List<int>>(
        path,
        queryParameters: queryParameters,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 60),
          headers: {'Accept': '*/*'},
        ),
      );
      final bytes = res.data;
      if (bytes == null || bytes.isEmpty) {
        throw const ApiException('Server mengembalikan berkas kosong.');
      }
      return Uint8List.fromList(bytes);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmation,
  }) async {
    return postJson('/api/v1/auth/change-password', data: {
      'current_password': currentPassword,
      'new_password': newPassword,
      'new_password_confirmation': confirmation,
    });
  }

  Future<Map<String, dynamic>> uploadProfilePhoto({
    required Uint8List bytes,
    required String filename,
  }) async {
    try {
      final formData = FormData.fromMap({
        'avatar': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post(
        '/api/v1/auth/avatar',
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> deleteProfilePhoto() async {
    return deleteJson('/api/v1/auth/avatar');
  }

  Future<Map<String, dynamic>> impersonateUser(int userId) async {
    return postJson('/api/v1/admin/users/$userId/impersonate');
  }

  Future<Map<String, dynamic>> stopImpersonate() async {
    return postJson('/api/v1/auth/stop-impersonate');
  }

  Future<Map<String, dynamic>> adminUpdateReading({
    required int readingId,
    required int stanKini,
    String? tipePembacaan,
    String? alasan,
  }) async {
    return putJson('/api/v1/cater/readings/$readingId', data: {
      'stan_kini': stanKini,
      'tipe_pembacaan': ?tipePembacaan,
      if (alasan != null && alasan.trim().isNotEmpty) 'alasan': alasan.trim(),
    });
  }

  Future<Map<String, dynamic>> adminCancelReading(int readingId) async {
    return deleteJson('/api/v1/cater/readings/$readingId');
  }

  /// Khusus Admin: membatalkan pelunasan tagihan yang sudah terbayar.
  Future<Map<String, dynamic>> adminCancelPayment(
    int pembayaranId, {
    String? alasan,
  }) async {
    try {
      final res = await _dio.delete(
        '/api/v1/cater/payments/$pembayaranId',
        data: alasan != null && alasan.trim().isNotEmpty
            ? {'alasan': alasan.trim()}
            : null,
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Admin: unggah gambar QRIS statis untuk diekstrak otomatis oleh server.
  Future<Map<String, dynamic>> uploadQrisImage({
    required Uint8List bytes,
    required String filename,
  }) async {
    try {
      final formData = FormData.fromMap({
        'qris_image': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post(
        '/api/v1/admin/settings/qris-image',
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> uploadOrgLogo({
    required Uint8List bytes,
    required String filename,
  }) async {
    try {
      final formData = FormData.fromMap({
        'logo': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post(
        '/api/v1/admin/org-profile/logo',
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> regenerateListenerSecret() async {
    return postJson('/api/v1/admin/settings/listener-secret/regenerate');
  }

  Future<Map<String, dynamic>> testAndroidListenerWebhook({
    String? orderId,
    int? amount,
    String? text,
  }) async {
    return postJson('/api/v1/admin/settings/qris-test', data: {
      if (orderId != null && orderId.trim().isNotEmpty) 'order_id': orderId.trim(),
      'amount': ?amount,
      if (text != null && text.trim().isNotEmpty) 'text': text.trim(),
    });
  }

  /// Bendahara / Admin+Pimpinan: ubah nominal fisik setoran Cater langsung tanpa ACC Pimpinan.
  Future<Map<String, dynamic>> adjustSetoran({
    required int setoranId,
    required int nominalFisik,
    required String catatan,
  }) async {
    return putJson('/api/v1/bendahara/setoran/$setoranId/adjust', data: {
      'nominal_fisik': nominalFisik,
      'catatan': catatan.trim(),
    });
  }

  /// Bendahara: ajukan pemutusan sementara untuk pelanggan menunggak >= 3 bulan berturut-turut.
  Future<Map<String, dynamic>> requestDisconnect(
    int pelangganId, {
    String? alasan,
  }) async {
    return postJson(
      '/api/v1/bendahara/pelanggan/$pelangganId/request-disconnect',
      data: alasan != null && alasan.trim().isNotEmpty
          ? {'alasan': alasan.trim()}
          : null,
    );
  }

  /// Admin & Pimpinan: ubah status sambungan pelanggan (aktif / putus_sementara / nonaktif).
  Future<Map<String, dynamic>> updatePelangganStatus({
    required int pelangganId,
    required String status,
    String? alasan,
  }) async {
    return postJson('/api/v1/pelanggan/$pelangganId/status', data: {
      'status': status,
      if (alasan != null && alasan.trim().isNotEmpty) 'alasan': alasan.trim(),
    });
  }

  /// Tandai satu notifikasi sudah dibaca.
  Future<Map<String, dynamic>> markNotificationRead(String notificationId) async {
    return postJson('/api/v1/notifications/$notificationId/read');
  }

  /// Bendahara: ubah stan meter pada tagihan belum bayar dari menu Pelanggan & Bayar.
  Future<Map<String, dynamic>> bendaharaUpdateReading({
    required int readingId,
    required int stanKini,
    String? tipePembacaan,
    String? alasan,
  }) async {
    return putJson('/api/v1/bendahara/readings/$readingId', data: {
      'stan_kini': stanKini,
      'tipe_pembacaan': ?tipePembacaan,
      if (alasan != null && alasan.trim().isNotEmpty) 'alasan': alasan.trim(),
    });
  }

  /// Bendahara: batalkan pelunasan tagihan dari menu Pelanggan & Bayar.
  Future<Map<String, dynamic>> bendaharaCancelPayment(
    int pembayaranId, {
    String? alasan,
  }) async {
    try {
      final res = await _dio.delete(
        '/api/v1/bendahara/payments/$pembayaranId',
        data: alasan != null && alasan.trim().isNotEmpty
            ? {'alasan': alasan.trim()}
            : null,
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> fetchCashlessTransactionDetail(int txId) async {
    return getJson('/api/v1/bendahara/midtrans/$txId');
  }

  Future<Map<String, dynamic>> confirmCashlessTransaction(int txId) async {
    return postJson('/api/v1/bendahara/midtrans/$txId/confirm');
  }

  Future<Map<String, dynamic>> cancelCashlessTransaction(
    int txId, {
    String? alasan,
  }) async {
    return postJson(
      '/api/v1/bendahara/midtrans/$txId/cancel',
      data: alasan != null && alasan.trim().isNotEmpty
          ? {'alasan': alasan.trim()}
          : null,
    );
  }

  /// Pastikan URL foto relatif selalu menjadi URL absolut terhadap baseUrl API,
  /// dan upgrade scheme http -> https apabila host sama dengan baseUrl HTTPS.
  String? resolveMediaUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    final baseUri = Uri.tryParse(_dio.options.baseUrl);
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.tryParse(trimmed);
      if (parsed != null &&
          baseUri != null &&
          baseUri.scheme == 'https' &&
          parsed.scheme == 'http' &&
          parsed.host == baseUri.host) {
        return parsed.replace(scheme: 'https').toString();
      }
      return trimmed;
    }
    if (baseUri == null) return trimmed;
    return baseUri.resolve(trimmed).toString();
  }

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    String deviceName = 'Android Cater',
  }) async {
    try {
      final res = await _dio.post('/api/v1/auth/login', data: {
        'username': username,
        'password': password,
        'device_name': deviceName,
      });
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> me() async {
    try {
      final res = await _dio.get('/api/v1/auth/me');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post('/api/v1/auth/logout');
    } catch (_) {
      // Tetap lanjut hapus sesi lokal meski sedang offline
    }
  }

  Future<Map<String, dynamic>> pullSync({String? periode}) async {
    try {
      final res = await _dio.get(
        '/api/v1/cater/sync/pull',
        queryParameters: periode != null && periode.isNotEmpty ? {'periode': periode} : null,
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> submitReading({
    required String clientSubmissionId,
    required int pelangganId,
    required String periode,
    required int stanKini,
    String tipePembacaan = 'normal',
    String? catatanPengecualian,
  }) async {
    try {
      final res = await _dio.post('/api/v1/cater/readings', data: {
        'client_submission_id': clientSubmissionId,
        'pelanggan_id': pelangganId,
        'periode': periode,
        'stan_kini': stanKini,
        'tipe_pembacaan': tipePembacaan,
        if (catatanPengecualian != null && catatanPengecualian.trim().isNotEmpty)
          'catatan_pengecualian': catatanPengecualian.trim(),
      });
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Unggah foto bukti meter terpisah dari JSON baca meter (Proposal Bab 2.8.6).
  Future<Map<String, dynamic>> uploadReadingPhoto({
    required int readingId,
    required Uint8List bytes,
    required String filename,
  }) async {
    try {
      final formData = FormData.fromMap({
        'photo': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post(
        '/api/v1/cater/readings/$readingId/photo',
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Laporkan kesalahan catat meter agar Admin menerima notifikasi & dapat meninjau.
  Future<Map<String, dynamic>> reportReadingError({
    required int readingId,
    required String alasanKoreksi,
    int? stanUsulan,
  }) async {
    try {
      final res = await _dio.post(
        '/api/v1/cater/readings/$readingId/report-error',
        data: {
          'alasan_koreksi': alasanKoreksi.trim(),
          'stan_usulan': ?stanUsulan,
        },
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Ambil daftar tagihan belum bayar (FIFO) & riwayat pembayaran pelanggan.
  Future<Map<String, dynamic>> fetchCustomerBills(int pelangganId) async {
    try {
      final res = await _dio.get('/api/v1/cater/customers/$pelangganId/bills');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Catat pembayaran tunai lapangan terkunci (idempoten & anti double-payment).
  Future<Map<String, dynamic>> submitCashPayment({
    required String clientSubmissionId,
    required int tagihanId,
  }) async {
    try {
      final res = await _dio.post('/api/v1/cater/payments', data: {
        'client_submission_id': clientSubmissionId,
        'tagihan_id': tagihanId,
      });
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Laporkan salah input pembayaran tunai ke Bendahara.
  Future<Map<String, dynamic>> reportPaymentError({
    required int pembayaranId,
    required String alasanKoreksi,
  }) async {
    try {
      final res = await _dio.post(
        '/api/v1/cater/payments/$pembayaranId/report-error',
        data: {'alasan_koreksi': alasanKoreksi.trim()},
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Ambil ringkasan setoran (sisa periode ini, sebelumnya, total, & riwayat lintas periode).
  Future<Map<String, dynamic>> fetchSetoranOverview({String? periode}) async {
    try {
      final res = await _dio.get(
        '/api/v1/cater/setoran',
        queryParameters: periode != null && periode.isNotEmpty ? {'periode': periode} : null,
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Ambil daftar pelanggan menunggak + rincian tagihan belum bayar sesuai filter.
  Future<Map<String, dynamic>> fetchArrears({
    String? q,
    int? jalurId,
    String? tahun,
    String? bulan,
  }) async {
    try {
      final params = <String, dynamic>{};
      if (q != null && q.trim().isNotEmpty) params['q'] = q.trim();
      if (jalurId != null) params['jalur_id'] = jalurId;
      if (tahun != null && tahun.isNotEmpty) params['tahun'] = tahun;
      if (bulan != null && bulan.isNotEmpty) params['bulan'] = bulan;
      final res = await _dio.get(
        '/api/v1/cater/arrears',
        queryParameters: params.isEmpty ? null : params,
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Pelunasan beberapa tagihan bulanan sekaligus (batch atomik di server).
  Future<Map<String, dynamic>> submitBatchCashPayment({
    required String clientBatchId,
    required List<int> tagihanIds,
  }) async {
    try {
      final res = await _dio.post('/api/v1/cater/payments/batch', data: {
        'client_batch_id': clientBatchId,
        'tagihan_ids': tagihanIds,
      });
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Buat transaksi QRIS Midtrans (Core API QRIS atau fallback Snap) di layar HP Petugas Cater.
  Future<Map<String, dynamic>> createCaterMidtransQris({
    required List<int> tagihanIds,
  }) async {
    try {
      final res = await _dio.post('/api/v1/cater/payments/midtrans/qris', data: {
        'tagihan_ids': tagihanIds,
      });
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Cek status pembayaran QRIS Midtrans (auto-sinkron ke Midtrans Status API).
  Future<Map<String, dynamic>> fetchCaterMidtransStatus({
    required String orderId,
    bool force = false,
  }) async {
    try {
      final res = await _dio.get(
        '/api/v1/cater/payments/midtrans/$orderId/status',
        queryParameters: force ? {'force': 1} : null,
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Batalkan transaksi QRIS Midtrans yang masih pending di server & Midtrans.
  Future<Map<String, dynamic>> cancelCaterMidtransQris({
    required String orderId,
  }) async {
    try {
      final res = await _dio.post('/api/v1/cater/payments/midtrans/$orderId/cancel');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Simulasikan pelunasan QRIS (hanya mode dev/simulasi non-production).
  Future<Map<String, dynamic>> simulateCaterMidtransPay({
    required String orderId,
  }) async {
    try {
      final res = await _dio.post('/api/v1/cater/payments/midtrans/$orderId/simulate-pay');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Unduh PDF Laporan Tunggakan / Surat Tagihan Tunggakan Pelanggan (DomPDF dari server).
  Future<Uint8List> downloadArrearsPdf({
    String? q,
    int? jalurId,
    String? tahun,
    String? bulan,
    int? pelangganId,
    List<int>? tagihanIds,
  }) async {
    try {
      final params = <String, dynamic>{};
      if (q != null && q.trim().isNotEmpty) params['q'] = q.trim();
      if (jalurId != null) params['jalur_id'] = jalurId;
      if (tahun != null && tahun.isNotEmpty) params['tahun'] = tahun;
      if (bulan != null && bulan.isNotEmpty) params['bulan'] = bulan;
      if (pelangganId != null) params['pelanggan_id'] = pelangganId;
      if (tagihanIds != null && tagihanIds.isNotEmpty) {
        params['tagihan_ids'] = tagihanIds.join(',');
      }
      final res = await _dio.get<List<int>>(
        '/api/v1/cater/arrears/export-pdf',
        queryParameters: params.isEmpty ? null : params,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'application/pdf'},
        ),
      );
      final bytes = res.data;
      if (bytes == null || bytes.isEmpty) {
        throw const ApiException('Server mengembalikan file PDF kosong.');
      }
      return Uint8List.fromList(bytes);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  ApiException _mapError(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      return ApiException(data['message'].toString(), statusCode: e.response?.statusCode);
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.receiveTimeout) {
      return const ApiException('Tidak dapat terhubung ke server. Periksa koneksi internet atau alamat server.');
    }
    return ApiException(e.message ?? 'Terjadi kesalahan jaringan.', statusCode: e.response?.statusCode);
  }
}
