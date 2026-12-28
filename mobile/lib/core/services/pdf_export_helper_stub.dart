import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';

Future<void> shareOrDownloadPdf({
  required Uint8List bytes,
  required String filename,
  required String title,
}) async {
  final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: safeName)],
      subject: title,
      text: title,
    ),
  );
}
