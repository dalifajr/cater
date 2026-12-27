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

  void setBaseUrl(String baseUrl) {
    _dio.options.baseUrl = ApiConfig.normalizeBaseUrl(baseUrl);
  }

  void setToken(String? token) {
    _bearerToken = token;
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
