import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Layanan OCR lokal menggunakan Google ML Kit untuk mendeteksi angka stan meter air
class OcrService {
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  /// Mendeteksi angka sekuensial stan meter dari gambar hasil foto
  Future<String?> detectMeterValue(String imagePath) async {
    final InputImage inputImage = InputImage.fromFilePath(imagePath);
    try {
      final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);
      
      // Pola Regex untuk angka meteran air (biasanya 4-6 digit murni seperti 00342 atau 1420)
      final RegExp targetRegex = RegExp(r'\b\d{4,6}\b');
      
      for (final textBlock in recognizedText.blocks) {
        for (final line in textBlock.lines) {
          // Bersihkan spasi jika digit dibaca terpisah (misal "0 1 4 2" menjadi "0142")
          final cleanText = line.text.replaceAll(RegExp(r'\s+'), '');
          final match = targetRegex.firstMatch(cleanText);
          if (match != null) {
            return match.group(0);
          }
        }
      }
      
      // Fallback: Cari deret angka murni 3-8 digit jika pola 4-6 digit tidak didapat
      final RegExp fallbackRegex = RegExp(r'\d{3,8}');
      for (final textBlock in recognizedText.blocks) {
        for (final line in textBlock.lines) {
          final cleanText = line.text.replaceAll(RegExp(r'\s+'), '');
          final match = fallbackRegex.firstMatch(cleanText);
          if (match != null) {
            return match.group(0);
          }
        }
      }
    } catch (e) {
      // Mengembalikan null jika ada kesalahan parsing gambar
    }
    return null;
  }

  /// Menutup resource recognizer
  void close() {
    _textRecognizer.close();
  }
}

/// Provider Riverpod untuk OcrService
final ocrServiceProvider = Provider<OcrService>((ref) {
  final service = OcrService();
  ref.onDispose(() => service.close());
  return service;
});
