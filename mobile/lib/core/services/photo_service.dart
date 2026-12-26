import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

class CapturedMeterPhoto {
  final Uint8List bytes;
  final String filename;
  final int sizeKb;

  const CapturedMeterPhoto({
    required this.bytes,
    required this.filename,
    required this.sizeKb,
  });
}

/// Pengambilan & kompresi foto meter air (target <= 250 KB, maks lebar 1024px).
/// OCR dihapus sesuai keputusan — foto murni untuk bukti & portal cek tagihan pelanggan.
class PhotoService {
  final ImagePicker _picker = ImagePicker();

  Future<CapturedMeterPhoto?> captureMeterPhoto({bool fromGallery = false}) async {
    final source = (kIsWeb || fromGallery) ? ImageSource.gallery : ImageSource.camera;
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 80,
    );
    if (picked == null) return null;

    final rawBytes = await picked.readAsBytes();
    final compressed = _compressJpeg(rawBytes);
    final sizeKb = (compressed.length / 1024).ceil();

    return CapturedMeterPhoto(
      bytes: compressed,
      filename: 'meter_${DateTime.now().millisecondsSinceEpoch}.jpg',
      sizeKb: sizeKb,
    );
  }

  Uint8List _compressJpeg(Uint8List rawBytes) {
    try {
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) return rawBytes;
      final resized = decoded.width > 1024
          ? img.copyResize(decoded, width: 1024)
          : decoded;
      return Uint8List.fromList(img.encodeJpg(resized, quality: 75));
    } catch (_) {
      return rawBytes;
    }
  }
}
