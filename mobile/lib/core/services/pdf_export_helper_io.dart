import 'dart:io';
import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';

Future<void> shareOrDownloadPdf({
  required Uint8List bytes,
  required String filename,
  required String title,
}) async {
  final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final file = File('${Directory.systemTemp.path}/$safeName');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf', name: safeName)],
      subject: title,
      text: title,
    ),
  );
}
