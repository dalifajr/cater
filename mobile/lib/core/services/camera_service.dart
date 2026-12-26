import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Layanan untuk mengoperasikan kamera dan mengompres foto secara native
class CameraService {
  final ImagePicker _picker = ImagePicker();

  /// Mengambil foto meteran dari kamera dengan kompresi resolusi & kualitas otomatis
  Future<String?> captureCompressedImage() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1024,      // Maksimal lebar 1024 piksel
        maxHeight: 1024,     // Maksimal tinggi 1024 piksel
        imageQuality: 40,    // Kualitas dikurangi ke 40% (ukuran berkurang ke ~100-200 KB)
      );
      return photo?.path;
    } catch (e) {
      return null;
    }
  }

  /// Memilih foto dari galeri dengan kompresi otomatis
  Future<String?> pickCompressedImageFromGallery() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 40,
      );
      return image?.path;
    } catch (e) {
      return null;
    }
  }
}

/// Provider Riverpod untuk CameraService
final cameraServiceProvider = Provider<CameraService>((ref) {
  return CameraService();
});
