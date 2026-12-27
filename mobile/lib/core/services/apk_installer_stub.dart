import 'package:dio/dio.dart';

/// Stub untuk Flutter Web (browser tidak dapat menginstal file .apk secara native).
class ApkInstaller {
  ApkInstaller._();

  static bool get supportsInAppInstall => false;

  static Future<String> downloadApk({
    required String url,
    required String filename,
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) {
    throw UnsupportedError('Unduh & pasang APK di dalam aplikasi hanya tersedia di Android.');
  }

  static Future<String> installApk(String filePath) {
    throw UnsupportedError('Pemasangan APK native hanya tersedia di Android.');
  }
}
