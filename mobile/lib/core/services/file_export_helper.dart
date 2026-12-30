import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../network/api_client.dart';
import '../widgets/app_toast.dart';

/// Helper ekspor & berbagi berkas PDF / Excel / Backup SQL langsung dari API terautentikasi.
class FileExportHelper {
  static Future<void> downloadAndShare(
    BuildContext context, {
    required ApiClient api,
    required String endpoint,
    required String filename,
    required String mimeType,
    String? subject,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      AppToast.info(context, 'Menyiapkan $filename...');
      final Uint8List bytes = await api.downloadBytes(
        endpoint,
        queryParameters: queryParameters,
      );
      final xfile = XFile.fromData(bytes, name: filename, mimeType: mimeType);
      await SharePlus.instance.share(
        ShareParams(
          files: [xfile],
          subject: subject ?? filename,
          text: subject ?? 'Dokumen KP-SPAMS Tirta Tama: $filename',
        ),
      );
    } catch (e) {
      if (context.mounted) {
        AppToast.error(context, 'Gagal mengunduh berkas: $e');
      }
    }
  }
}
