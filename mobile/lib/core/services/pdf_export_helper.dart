import 'dart:typed_data';
import 'pdf_export_helper_stub.dart'
    if (dart.library.io) 'pdf_export_helper_io.dart' as impl;

/// Helper lintas-platform untuk menyimpan & membagikan PDF (Android via Share Sheet, Web via download/share).
class PdfExportHelper {
  PdfExportHelper._();

  static Future<void> shareOrDownloadPdf({
    required Uint8List bytes,
    required String filename,
    required String title,
  }) =>
      impl.shareOrDownloadPdf(bytes: bytes, filename: filename, title: title);
}
