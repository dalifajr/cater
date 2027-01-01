import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

/// Data watermark yang otomatis dibubuhkan ke setiap foto meter air.
class MeterPhotoWatermark {
  final String nomorIdPelanggan;
  final String namaPelanggan;
  final String alamat;
  final String namaJalur;
  final String periode;
  final String petugasCater;
  final DateTime capturedAt;

  const MeterPhotoWatermark({
    required this.nomorIdPelanggan,
    required this.namaPelanggan,
    required this.alamat,
    required this.namaJalur,
    required this.periode,
    required this.petugasCater,
    required this.capturedAt,
  });

  static const List<String> _bulanSingkat = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  static const List<String> _bulanPenuh = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
    'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
  ];

  String get formattedTanggalWib {
    final wib = capturedAt.toUtc().add(const Duration(hours: 7));
    final dd = wib.day.toString().padLeft(2, '0');
    final mmm = _bulanSingkat[wib.month - 1];
    final yyyy = wib.year;
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$dd $mmm $yyyy, $hh:$mm WIB';
  }

  String get formattedPeriode {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(periode.trim());
    if (match == null) return periode;
    final monthIdx = int.tryParse(match.group(2)!) ?? 0;
    if (monthIdx < 1 || monthIdx > 12) return periode;
    return '${_bulanPenuh[monthIdx - 1]} ${match.group(1)} ($periode)';
  }
}

/// Pengambilan, watermark otomatis KP-SPAMS Tirta Tama, & kompresi foto meter air
/// (maks lebar 1024px, JPEG ringan untuk upload lapangan & portal cek tagihan).
class PhotoService {
  static const String logoAssetPath = 'assets/images/logo_tirta_tama.png';

  final ImagePicker _picker = ImagePicker();
  Uint8List? _cachedLogoBytes;

  Future<CapturedMeterPhoto?> captureMeterPhoto({
    bool fromGallery = false,
    MeterPhotoWatermark? watermark,
  }) async {
    final source =
        (kIsWeb || fromGallery) ? ImageSource.gallery : ImageSource.camera;
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 85,
    );
    if (picked == null) return null;

    final rawBytes = await picked.readAsBytes();
    final prepared = _normalizeAndResize(rawBytes);
    final finalBytes = watermark != null
        ? await applyWatermark(prepared, watermark)
        : Uint8List.fromList(img.encodeJpg(prepared, quality: 75));
    final sizeKb = (finalBytes.length / 1024).ceil();

    return CapturedMeterPhoto(
      bytes: finalBytes,
      filename: 'meter_${DateTime.now().millisecondsSinceEpoch}.jpg',
      sizeKb: sizeKb,
    );
  }

  img.Image _normalizeAndResize(Uint8List rawBytes) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Gagal membaca format gambar foto meter.');
    }
    final oriented = img.bakeOrientation(decoded);
    return oriented.width > 1024
        ? img.copyResize(oriented, width: 1024)
        : oriented;
  }

  /// Membubuhkan banner watermark (logo KP-SPAMS + identitas pelanggan + tanggal + periode + cater).
  /// Jika gagal memuat canvas/asset, fallback ke JPEG terkompresi tanpa watermark.
  Future<Uint8List> applyWatermark(
    img.Image baseImage,
    MeterPhotoWatermark wm,
  ) async {
    try {
      final pngBytes = Uint8List.fromList(img.encodePng(baseImage));
      final baseCodec = await ui.instantiateImageCodec(pngBytes);
      final baseFrame = await baseCodec.getNextFrame();
      final uiBase = baseFrame.image;

      final w = uiBase.width.toDouble();
      final h = uiBase.height.toDouble();
      final s = (w / 1024.0).clamp(0.58, 1.35);

      ui.Image? uiLogo;
      try {
        _cachedLogoBytes ??=
            (await rootBundle.load(logoAssetPath)).buffer.asUint8List();
        final logoCodec = await ui.instantiateImageCodec(_cachedLogoBytes!);
        final logoFrame = await logoCodec.getNextFrame();
        uiLogo = logoFrame.image;
      } catch (_) {
        uiLogo = null;
      }

      final padX = 20.0 * s;
      final padY = 16.0 * s;
      final logoBoxSize = uiLogo != null ? 92.0 * s : 0.0;
      final logoGap = uiLogo != null ? 16.0 * s : 0.0;
      final textLeft = padX + logoBoxSize + logoGap;
      final textMaxWidth = (w - textLeft - padX).clamp(160.0, w);

      final pBrand = _buildParagraph(
        'KP-SPAMS TIRTA TAMA  •  BUKTI FOTO METER',
        maxWidth: textMaxWidth,
        fontSize: 19.0 * s,
        fontWeight: ui.FontWeight.w700,
        color: const ui.Color(0xFF7DD3FC),
        maxLines: 1,
      );
      final pCustomer = _buildParagraph(
        '${wm.nomorIdPelanggan}  •  ${wm.namaPelanggan.trim().isEmpty ? "-" : wm.namaPelanggan.trim()}',
        maxWidth: textMaxWidth,
        fontSize: 23.0 * s,
        fontWeight: ui.FontWeight.w700,
        color: const ui.Color(0xFFFFFFFF),
        maxLines: 2,
      );
      final pAddress = _buildParagraph(
        'Alamat: ${wm.alamat.trim().isEmpty ? "-" : wm.alamat.trim()}  •  Jalur: ${wm.namaJalur.trim().isEmpty ? "-" : wm.namaJalur.trim()}',
        maxWidth: textMaxWidth,
        fontSize: 18.0 * s,
        fontWeight: ui.FontWeight.w500,
        color: const ui.Color(0xFFE2E8F0),
        maxLines: 2,
      );
      final pTime = _buildParagraph(
        'Periode: ${wm.formattedPeriode}  •  ${wm.formattedTanggalWib}',
        maxWidth: textMaxWidth,
        fontSize: 18.0 * s,
        fontWeight: ui.FontWeight.w500,
        color: const ui.Color(0xFFE2E8F0),
        maxLines: 2,
      );
      final pOfficer = _buildParagraph(
        'Petugas Cater: ${wm.petugasCater.trim().isEmpty ? "-" : wm.petugasCater.trim()}',
        maxWidth: textMaxWidth,
        fontSize: 18.0 * s,
        fontWeight: ui.FontWeight.w600,
        color: const ui.Color(0xFFBAE6FD),
        maxLines: 1,
      );

      final lineGap = 4.0 * s;
      final textBlockHeight = pBrand.height +
          lineGap +
          pCustomer.height +
          lineGap +
          pAddress.height +
          lineGap +
          pTime.height +
          lineGap +
          pOfficer.height;

      final contentHeight =
          textBlockHeight > logoBoxSize ? textBlockHeight : logoBoxSize;
      final bannerHeight = contentHeight + (padY * 2);
      final bannerTop = (h - bannerHeight).clamp(0.0, h);

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, w, h));

      // Gambar foto asli meter air
      canvas.drawImage(uiBase, ui.Offset.zero, ui.Paint());

      // Latar banner gelap semi-transparan di bagian bawah foto
      canvas.drawRect(
        ui.Rect.fromLTWH(0, bannerTop, w, h - bannerTop),
        ui.Paint()..color = const ui.Color(0xD60B1F33),
      );
      // Garis aksen biru air tipis di tepi atas banner
      canvas.drawRect(
        ui.Rect.fromLTWH(0, bannerTop, w, 4.0 * s),
        ui.Paint()..color = const ui.Color(0xFF0EA5E9),
      );

      // Logo KP-SPAMS Tirta Tama di dalam kotak putih membulat agar tetap kontras
      if (uiLogo != null) {
        final logoTop = bannerTop + ((h - bannerTop) - logoBoxSize) / 2;
        final badgeRect = ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(padX, logoTop, logoBoxSize, logoBoxSize),
          ui.Radius.circular(14.0 * s),
        );
        canvas.drawRRect(
          badgeRect,
          ui.Paint()..color = const ui.Color(0xF5FFFFFF),
        );

        final innerPad = 6.0 * s;
        final dstSize = logoBoxSize - (innerPad * 2);
        final srcW = uiLogo.width.toDouble();
        final srcH = uiLogo.height.toDouble();
        final scale = (dstSize / srcW) < (dstSize / srcH)
            ? (dstSize / srcW)
            : (dstSize / srcH);
        final drawW = srcW * scale;
        final drawH = srcH * scale;
        final drawX = padX + (logoBoxSize - drawW) / 2;
        final drawY = logoTop + (logoBoxSize - drawH) / 2;

        canvas.drawImageRect(
          uiLogo,
          ui.Rect.fromLTWH(0, 0, srcW, srcH),
          ui.Rect.fromLTWH(drawX, drawY, drawW, drawH),
          ui.Paint()..filterQuality = ui.FilterQuality.high,
        );
      }

      // Render baris teks informasi di sebelah kanan logo
      var y = bannerTop + ((h - bannerTop) - textBlockHeight) / 2;
      canvas.drawParagraph(pBrand, ui.Offset(textLeft, y));
      y += pBrand.height + lineGap;
      canvas.drawParagraph(pCustomer, ui.Offset(textLeft, y));
      y += pCustomer.height + lineGap;
      canvas.drawParagraph(pAddress, ui.Offset(textLeft, y));
      y += pAddress.height + lineGap;
      canvas.drawParagraph(pTime, ui.Offset(textLeft, y));
      y += pTime.height + lineGap;
      canvas.drawParagraph(pOfficer, ui.Offset(textLeft, y));

      final picture = recorder.endRecording();
      final rendered = await picture.toImage(uiBase.width, uiBase.height);
      final outPng =
          await rendered.toByteData(format: ui.ImageByteFormat.png);

      uiLogo?.dispose();
      uiBase.dispose();
      rendered.dispose();
      picture.dispose();

      if (outPng == null) {
        return Uint8List.fromList(img.encodeJpg(baseImage, quality: 75));
      }
      final outImg = img.decodePng(outPng.buffer.asUint8List());
      if (outImg == null) {
        return Uint8List.fromList(img.encodeJpg(baseImage, quality: 75));
      }
      return Uint8List.fromList(img.encodeJpg(outImg, quality: 78));
    } catch (_) {
      return Uint8List.fromList(img.encodeJpg(baseImage, quality: 75));
    }
  }

  ui.Paragraph _buildParagraph(
    String text, {
    required double maxWidth,
    required double fontSize,
    required ui.FontWeight fontWeight,
    required ui.Color color,
    required int maxLines,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        maxLines: maxLines,
        ellipsis: '…',
        textAlign: ui.TextAlign.left,
      ),
    )
      ..pushStyle(
        ui.TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: 1.2,
          shadows: const [
            ui.Shadow(
              offset: ui.Offset(0, 1),
              blurRadius: 2,
              color: ui.Color(0x99000000),
            ),
          ],
        ),
      )
      ..addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: maxWidth));
    return paragraph;
  }
}
