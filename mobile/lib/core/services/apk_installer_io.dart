import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

/// Pengunduh & Pemasang APK langsung di dalam aplikasi Android via Dio + MethodChannel + FileProvider.
/// Tanpa plugin pihak ketiga tambahan (bebas warning KGP / Gradle 9).
class ApkInstaller {
  ApkInstaller._();

  static const MethodChannel _channel = MethodChannel('com.tirtatama.kpspams/app_updater');

  static bool get supportsInAppInstall => Platform.isAndroid;

  static Future<String> downloadApk({
    required String url,
    required String filename,
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    final updateDir = await _channel.invokeMethod<String>('getUpdateDir');
    if (updateDir == null || updateDir.isEmpty) {
      throw Exception('Tidak dapat menyiapkan folder penyimpanan sementara update.');
    }

    final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final savePath = '$updateDir/$safeName';

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 5),
        followRedirects: true,
        maxRedirects: 10,
      ),
    );

    await dio.download(
      url,
      savePath,
      cancelToken: cancelToken,
      deleteOnError: true,
      onReceiveProgress: onProgress,
    );

    final file = File(savePath);
    if (!await file.exists() || await file.length() <= 0) {
      throw Exception('File APK gagal tersimpan dengan lengkap.');
    }

    return savePath;
  }

  /// Memicu Android Package Installer langsung dari dalam aplikasi.
  /// Mengembalikan `'started'` atau `'needs_permission'`.
  static Future<String> installApk(String filePath) async {
    final res = await _channel.invokeMethod<String>('installApk', {'path': filePath});
    return res ?? 'started';
  }
}
