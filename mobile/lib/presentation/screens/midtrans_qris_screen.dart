import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/network/api_client.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/theme/m3_theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/water_ui_widgets.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

class MidtransQrisArgs {
  final CustomerItem customer;
  final List<CustomerBillItem> bills;
  final String? customerPhone;

  const MidtransQrisArgs({
    required this.customer,
    required this.bills,
    this.customerPhone,
  });
}

/// Layar Pembayaran QRIS Midtrans langsung pada layar HP Petugas Cater:
/// - Menampilkan QRIS native (Core API) atau meluncurkan layar QRIS Midtrans Snap in-app
/// - Auto-polling status setiap 3 detik & langsung cek saat kembali dari layar Snap
/// - Setelah lunas: tagihan otomatis MASUK KAS (tidak menambah beban setoran tunai Cater),
///   lengkap dengan Kirim Bukti WhatsApp & Cetak Struk Thermal 58mm.
class MidtransQrisScreen extends ConsumerStatefulWidget {
  final MidtransQrisArgs args;

  const MidtransQrisScreen({super.key, required this.args});

  @override
  ConsumerState<MidtransQrisScreen> createState() => _MidtransQrisScreenState();
}

class _MidtransQrisScreenState extends ConsumerState<MidtransQrisScreen>
    with WidgetsBindingObserver {
  bool _isCreating = true;
  bool _isChecking = false;
  bool _isCancelling = false;
  bool _isSimulating = false;
  bool _isSharingQr = false;
  String? _error;
  CaterMidtransQrisSession? _session;
  CaterMidtransStatusResult? _status;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_initQrisSession);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _session != null &&
        !(_status?.isPaid ?? false)) {
      _checkStatus(force: true);
    }
  }

  Future<void> _initQrisSession() async {
    _pollTimer?.cancel();
    setState(() {
      _isCreating = true;
      _error = null;
      _status = null;
    });

    try {
      final res = await ref.read(apiClientProvider).createCaterMidtransQris(
            tagihanIds: widget.args.bills.map((b) => b.tagihanId).toList(),
          );
      final session = CaterMidtransQrisSession.fromJson(
        Map<String, dynamic>.from(res['data'] as Map),
      );

      if (!mounted) return;
      setState(() {
        _session = session;
        _isCreating = false;
      });

      _startPolling();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isCreating = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal membuat QRIS Cashless: $e';
        _isCreating = false;
      });
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || _session == null) return;
      if (_status?.isPaid == true) {
        _pollTimer?.cancel();
        return;
      }
      _checkStatus(force: false);
    });
  }

  Future<void> _checkStatus({required bool force}) async {
    final session = _session;
    if (session == null || _isChecking) return;

    setState(() => _isChecking = true);
    try {
      final res = await ref.read(apiClientProvider).fetchCaterMidtransStatus(
            orderId: session.orderId,
            force: force,
          );
      final status = CaterMidtransStatusResult.fromJson(
        Map<String, dynamic>.from(res['data'] as Map),
      );
      if (!mounted) return;

      final becamePaid = status.isPaid && !(_status?.isPaid ?? false);
      setState(() {
        _status = status;
        _isChecking = false;
      });

      if (status.isPaid) {
        _pollTimer?.cancel();
        if (becamePaid) {
          final periode = ref.read(caterDataProvider).periode;
          ref.read(caterDataProvider.notifier).pullFromServer(periode: periode);
          ref.read(caterSetoranProvider.notifier).refresh(periode: periode);
          ref.read(caterArrearsProvider.notifier).refresh();
          AppToast.success(context, 'Pembayaran QRIS Cashless berhasil diverifikasi LUNAS!');
        }
      } else if (const ['expire', 'cancel', 'deny', 'failure']
          .contains(status.transactionStatus)) {
        _pollTimer?.cancel();
      }
    } catch (_) {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _openSnapInApp(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      if (!ok) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      if (!mounted) return;
      AppToast.error(context, 'Tidak dapat membuka halaman QRIS Cashless.');
    }
  }

  Future<void> _confirmAndCancelQris() async {
    final session = _session;
    if (session == null || _isCancelling) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Center(
            child: WaterDialogIconBadge(
              icon: Icons.cancel_outlined,
              background: s.errorContainer,
              foreground: s.onErrorContainer,
            ),
          ),
          title: const Text('Batalkan Transaksi QRIS?'),
          content: const Text(
            'Kode QRIS ini akan dibatalkan sehingga tidak dapat dipindai lagi.\n\nTagihan pelanggan tetap berstatus Belum Bayar dan dapat dibayar secara Cash atau dibuatkan QRIS baru.',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Lanjut Tunggu'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: s.error,
                foregroundColor: s.onError,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Ya, Batalkan QRIS'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isCancelling = true);
    _pollTimer?.cancel();

    try {
      await ref
          .read(apiClientProvider)
          .cancelCaterMidtransQris(orderId: session.orderId);
      if (!mounted) return;
      AppToast.info(
        context,
        'Transaksi QRIS dibatalkan. Tagihan tetap Belum Bayar.',
      );
      Navigator.of(context).pop(false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isCancelling = false);
      if (e.statusCode == 409) {
        // Pembayaran baru saja diterima LUNAS di Midtrans sebelum batal diproses!
        AppToast.success(context, e.message);
        await _checkStatus(force: true);
        return;
      }
      _startPolling();
      AppToast.error(context, e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCancelling = false);
      _startPolling();
      AppToast.error(context, 'Gagal membatalkan QRIS: $e');
    }
  }

  Future<void> _simulatePay() async {
    final session = _session;
    if (session == null || _isSimulating) return;
    setState(() => _isSimulating = true);
    try {
      await ref
          .read(apiClientProvider)
          .simulateCaterMidtransPay(orderId: session.orderId);
      await _checkStatus(force: true);
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, 'Simulasi pembayaran gagal: $e');
    } finally {
      if (mounted) setState(() => _isSimulating = false);
    }
  }

  Uri _buildWaUri(String message) {
    final digits = (widget.args.customerPhone ?? '').replaceAll(RegExp(r'\D'), '');
    String? waPhone;
    if (digits.startsWith('0') && digits.length >= 10) {
      waPhone = '62${digits.substring(1)}';
    } else if (digits.startsWith('62') && digits.length >= 11) {
      waPhone = digits;
    }
    return Uri.parse(
      waPhone != null
          ? 'https://wa.me/$waPhone?text=${Uri.encodeComponent(message)}'
          : 'https://wa.me/?text=${Uri.encodeComponent(message)}',
    );
  }

  String _portalCheckUrl() {
    final base = ref.read(apiClientProvider).baseUrl;
    final cleanBase = (base.trim().isNotEmpty
            ? base.trim()
            : 'https://cater.belajaridn.com')
        .replaceAll(RegExp(r'/+$'), '');
    return '$cleanBase/cek-tagihan?id=${widget.args.customer.nomorIdPelanggan}';
  }

  String _buildBillWaMessage(CaterMidtransQrisSession session) {
    final periodes = widget.args.bills
        .map((b) => BillingCalculator.formatPeriode(b.periode,
            includeCode: false, shortMonth: true))
        .join(', ');
    final lines = <String>[
      '*TAGIHAN AIR & QRIS CASHLESS*',
      '*KP-SPAMS TIRTA TAMA - Desa Tanjung Makmur*',
      '',
      'ID Pelanggan: ${widget.args.customer.nomorIdPelanggan}',
      'Nama: ${widget.args.customer.namaLengkap}',
      'Periode: $periodes (${widget.args.bills.length} Bulan)',
      'Tagihan Pokok: ${BillingCalculator.formatRupiah(session.baseAmount)}',
    ];
    if (session.uniqueCode > 0) {
      lines.add('Kode Unik: +${session.uniqueCode}');
    }
    lines.addAll([
      'Total Transfer: *${BillingCalculator.formatRupiah(session.grossAmount)}*',
      '',
      'Cek tagihan & bayar QRIS online:',
      _portalCheckUrl(),
    ]);
    if (session.expiredAt != null && session.expiredAt!.isNotEmpty) {
      lines.add('Berlaku s/d: ${BillingCalculator.formatDateTime(session.expiredAt)}');
    }
    lines.add('');
    lines.add('Mohon transfer tepat sesuai nominal di atas agar otomatis terverifikasi LUNAS.');
    return lines.join('\n');
  }

  ui.Paragraph _qrParagraph(
    String text, {
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    TextAlign textAlign = TextAlign.left,
    int maxLines = 1,
    String? fontFamily,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: textAlign,
        maxLines: maxLines,
        ellipsis: '…',
      ),
    )
      ..pushStyle(
        ui.TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontFamily: fontFamily,
          height: 1.2,
        ),
      )
      ..addText(text);
    return builder.build()..layout(ui.ParagraphConstraints(width: maxWidth));
  }

  /// Render kartu QRIS Varian B — Minimalis Flat (Biru Air) ukuran 800x1080 PNG.
  Future<Uint8List> _renderVarianBQrisPng(
    CaterMidtransQrisSession session,
    String qrData,
  ) async {
    const double w = 800;
    const double h = 1080;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

    // Latar biru es lembut
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFEDF5FD),
    );

    // Logo bulat kiri atas
    ui.Image? uiLogo;
    try {
      final data = await rootBundle.load('assets/images/logo_tirta_tama.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      uiLogo = frame.image;
    } catch (_) {
      uiLogo = null;
    }

    const logoCenter = Offset(102, 90);
    const logoRadius = 38.0;
    canvas.drawCircle(
      logoCenter,
      logoRadius,
      Paint()..color = Colors.white,
    );
    if (uiLogo != null) {
      canvas.save();
      canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: logoCenter, radius: logoRadius - 4)),
      );
      final srcW = uiLogo.width.toDouble();
      final srcH = uiLogo.height.toDouble();
      final dst = (logoRadius - 4) * 2;
      final scale = (dst / srcW) < (dst / srcH) ? (dst / srcW) : (dst / srcH);
      final dw = srcW * scale;
      final dh = srcH * scale;
      canvas.drawImageRect(
        uiLogo,
        Rect.fromLTWH(0, 0, srcW, srcH),
        Rect.fromCenter(center: logoCenter, width: dw, height: dh),
        Paint()..filterQuality = FilterQuality.high,
      );
      canvas.restore();
      uiLogo.dispose();
    }

    // Header brand text
    final pTitle = _qrParagraph(
      'SiTirta · Tirta Tama',
      maxWidth: 400,
      fontSize: 30,
      fontWeight: FontWeight.w700,
      color: const Color(0xFF0B2239),
    );
    canvas.drawParagraph(pTitle, const Offset(156, 56));
    final pSub = _qrParagraph(
      'KP-SPAMS Desa Tanjung Makmur',
      maxWidth: 400,
      fontSize: 19,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF526B84),
    );
    canvas.drawParagraph(pSub, const Offset(156, 95));

    // Pill kanan
    final pillRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(w - 220, 66, 156, 46),
      const Radius.circular(23),
    );
    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = session.isSimulation
            ? const Color(0xFFB45309)
            : const Color(0xFF0959B8),
    );
    final pPill = _qrParagraph(
      session.isSimulation ? 'MODE DEMO' : 'QRIS DINAMIS',
      maxWidth: 156,
      fontSize: 16.5,
      fontWeight: FontWeight.w700,
      color: Colors.white,
      textAlign: TextAlign.center,
    );
    canvas.drawParagraph(
      pPill,
      Offset(w - 220, 66 + (46 - pPill.height) / 2),
    );

    // Kartu putih rata utama
    final cardRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(48, 152, w - 96, 820),
      const Radius.circular(34),
    );
    canvas.drawRRect(cardRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = const Color(0xFFCBE0F5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Kotak nominal biru es
    final amountBox = RRect.fromRectAndRadius(
      const Rect.fromLTWH(80, 184, w - 160, 142),
      const Radius.circular(22),
    );
    canvas.drawRRect(amountBox, Paint()..color = const Color(0xFFF3F8FE));

    final pAmtLabel = _qrParagraph(
      'TOTAL TRANSFER',
      maxWidth: w - 160,
      fontSize: 17,
      fontWeight: FontWeight.w700,
      color: const Color(0xFF0959B8),
      textAlign: TextAlign.center,
    );
    canvas.drawParagraph(pAmtLabel, const Offset(80, 200));

    final formattedGross = BillingCalculator.formatNumber(session.grossAmount);
    if (session.uniqueCode > 0 && formattedGross.length > 3) {
      final mainText =
          'Rp ${formattedGross.substring(0, formattedGross.length - 3)}';
      final codeText = formattedGross.substring(formattedGross.length - 3);
      final pMain = _qrParagraph(
        mainText,
        maxWidth: 420,
        fontSize: 52,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF0959B8),
        fontFamily: 'monospace',
      );
      final pCode = _qrParagraph(
        codeText,
        maxWidth: 200,
        fontSize: 52,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF92400E),
        fontFamily: 'monospace',
      );

      final w1 = pMain.maxIntrinsicWidth;
      final w2 = pCode.maxIntrinsicWidth;
      const padX = 9.0;
      const gap = 3.0;
      final totalW = w1 + gap + w2 + (padX * 2);
      final startX = (w - totalW) / 2;
      const yAmt = 228.0;

      canvas.drawParagraph(pMain, Offset(startX, yAmt));
      final codeRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(startX + w1 + gap, yAmt - 1, w2 + (padX * 2), pCode.height + 2),
        const Radius.circular(10),
      );
      canvas.drawRRect(codeRect, Paint()..color = const Color(0xFFFEF3C7));
      canvas.drawParagraph(pCode, Offset(startX + w1 + gap + padX, yAmt));
    } else {
      final pFullAmt = _qrParagraph(
        BillingCalculator.formatRupiah(session.grossAmount),
        maxWidth: w - 160,
        fontSize: 52,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF0959B8),
        textAlign: TextAlign.center,
        fontFamily: 'monospace',
      );
      canvas.drawParagraph(pFullAmt, const Offset(80, 228));
    }

    final breakdown = session.uniqueCode > 0
        ? 'Tagihan ${BillingCalculator.formatRupiah(session.baseAmount)}  •  Kode Unik +${session.uniqueCode}'
        : 'Tagihan ${BillingCalculator.formatRupiah(session.baseAmount)}';
    final pBreakdown = _qrParagraph(
      breakdown,
      maxWidth: w - 160,
      fontSize: 18,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF526B84),
      textAlign: TextAlign.center,
    );
    canvas.drawParagraph(pBreakdown, const Offset(80, 294));

    // QR tengah dengan ruang putih lega
    const qrSize = 440.0;
    const qrX = (w - qrSize) / 2;
    const qrY = 366.0;
    final painter = QrPainter(
      data: qrData,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Color(0xFF0B1F33),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Color(0xFF0B1F33),
      ),
    );
    canvas.save();
    canvas.translate(qrX, qrY);
    painter.paint(canvas, const Size(qrSize, qrSize));
    canvas.restore();

    // Garis pemisah tipis
    canvas.drawLine(
      const Offset(96, 838),
      const Offset(w - 96, 838),
      Paint()
        ..color = const Color(0xFFE2ECF5)
        ..strokeWidth = 2,
    );

    // Info 2 kolom bawah
    final periodes = widget.args.bills
        .map((b) => BillingCalculator.formatPeriode(
              b.periode,
              includeCode: false,
              shortMonth: true,
            ))
        .join(', ');

    canvas.drawParagraph(
      _qrParagraph(
        'PELANGGAN',
        maxWidth: 400,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF64748B),
      ),
      const Offset(96, 858),
    );
    canvas.drawParagraph(
      _qrParagraph(
        '${widget.args.customer.nomorIdPelanggan}  •  ${widget.args.customer.namaLengkap}',
        maxWidth: 400,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF0B2239),
      ),
      const Offset(96, 880),
    );
    canvas.drawParagraph(
      _qrParagraph(
        'Periode: $periodes (${widget.args.bills.length} Bln)',
        maxWidth: 400,
        fontSize: 17.5,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF526B84),
      ),
      const Offset(96, 912),
    );

    String expDate = '-';
    String expTime = '-';
    if (session.expiredAt != null && session.expiredAt!.isNotEmpty) {
      final parsed = DateTime.tryParse(session.expiredAt!);
      if (parsed != null) {
        final wib = parsed.toUtc().add(const Duration(hours: 7));
        const months = [
          'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
          'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
        ];
        expDate =
            '${wib.day.toString().padLeft(2, '0')} ${months[wib.month - 1]} ${wib.year}';
        expTime =
            'Pukul ${wib.hour.toString().padLeft(2, '0')}:${wib.minute.toString().padLeft(2, '0')} WIB';
      }
    }

    canvas.drawParagraph(
      _qrParagraph(
        'BERLAKU S/D',
        maxWidth: 230,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF64748B),
        textAlign: TextAlign.right,
      ),
      const Offset(w - 326, 858),
    );
    canvas.drawParagraph(
      _qrParagraph(
        expDate,
        maxWidth: 230,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF0B2239),
        textAlign: TextAlign.right,
      ),
      const Offset(w - 326, 880),
    );
    canvas.drawParagraph(
      _qrParagraph(
        expTime,
        maxWidth: 230,
        fontSize: 17.5,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF526B84),
        textAlign: TextAlign.right,
      ),
      const Offset(w - 326, 912),
    );

    // Footer luar kartu
    canvas.drawParagraph(
      _qrParagraph(
        'Pindai via DANA, GoPay, OVO, ShopeePay, atau m-Banking',
        maxWidth: w - 80,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF0959B8),
        textAlign: TextAlign.center,
      ),
      const Offset(40, 998),
    );
    canvas.drawParagraph(
      _qrParagraph(
        'Status lunas terverifikasi otomatis  •  Order ${session.orderId}',
        maxWidth: w - 80,
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF526B84),
        textAlign: TextAlign.center,
      ),
      const Offset(40, 1028),
    );

    final img = await recorder.endRecording().toImage(w.toInt(), h.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (byteData == null) {
      throw Exception('Gagal merender gambar QRIS.');
    }
    return byteData.buffer.asUint8List();
  }

  Future<void> _shareQrisImageToWa(CaterMidtransQrisSession session) async {
    if (_isSharingQr) return;
    final qrData = session.qrString;
    if (qrData == null || qrData.isEmpty) {
      await _sendBillCheckWa(session);
      return;
    }

    setState(() => _isSharingQr = true);
    try {
      final pngBytes = await _renderVarianBQrisPng(session, qrData);
      final file = XFile.fromData(
        pngBytes,
        mimeType: 'image/png',
        name: 'QRIS_${widget.args.customer.nomorIdPelanggan}_${session.grossAmount}.png',
      );

      await SharePlus.instance.share(
        ShareParams(
          files: [file],
          text: _buildBillWaMessage(session),
          subject: 'QRIS Tagihan Air ${widget.args.customer.namaLengkap}',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, 'Gagal membagikan QRIS: $e');
    } finally {
      if (mounted) setState(() => _isSharingQr = false);
    }
  }

  Future<void> _sendBillCheckWa(CaterMidtransQrisSession session) async {
    try {
      await launchUrl(
        _buildWaUri(_buildBillWaMessage(session)),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (!mounted) return;
      AppToast.error(context, 'Tidak dapat membuka WhatsApp di perangkat ini.');
    }
  }

  Future<void> _sendPaidReceiptWa() async {
    final st = _status;
    if (st == null) return;
    final lines = <String>[
      '*BUKTI PEMBAYARAN AIR (CASHLESS)*',
      '*KP-SPAMS TIRTA TAMA - Desa Tanjung Makmur*',
      '',
      'Order ID: ${st.orderId}',
      'ID Pelanggan: ${widget.args.customer.nomorIdPelanggan}',
      'Nama: ${widget.args.customer.namaLengkap}',
      'Tanggal Bayar: ${BillingCalculator.formatDateTime(st.settledAt)}',
      '',
      'Rincian Periode Lunas (${st.pembayaran.length} Bulan):',
    ];
    for (final p in st.pembayaran) {
      lines.add(
        '• ${BillingCalculator.formatPeriode(p.periode, includeCode: false, shortMonth: true)} '
        '(${p.pemakaianM3} m³) — *${BillingCalculator.formatRupiah(p.nominalBayar)}* (${p.nomorBukti})',
      );
    }
    lines.addAll([
      '',
      'Total Dibayar: *${BillingCalculator.formatRupiah(st.totalNominal)}*',
      'Status: *LUNAS OTOMATIS (Cashless • Masuk Kas)*',
      '',
      'Terima kasih telah membayar tagihan air bersih tepat waktu.',
    ]);

    try {
      await launchUrl(_buildWaUri(lines.join('\n')),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      AppToast.error(context, 'Tidak dapat membuka WhatsApp di perangkat ini.');
    }
  }

  void _printPaidReceipt() {
    final st = _status;
    if (st == null) return;
    final caterName = ref.read(caterAuthProvider).user?.name ?? 'Petugas Cater';
    if (st.pembayaran.length == 1 && widget.args.bills.length == 1) {
      final b = widget.args.bills.first;
      final text = ref.read(printerServiceProvider).buildReceiptText(
            nomorIdPelanggan: widget.args.customer.nomorIdPelanggan,
            namaPelanggan: widget.args.customer.namaLengkap,
            periode: b.periode,
            stanLalu: b.stanLalu,
            stanKini: b.stanKini,
            pemakaianM3: b.pemakaianM3,
            biayaPemakaian: b.biayaPemakaian,
            biayaAbodemen: b.biayaAbodemen,
            totalTagihan: b.totalTagihan,
            statusTagihan: 'LUNAS (CASHLESS)',
            namaCater: caterName,
          );
      ref.read(printerServiceProvider).printOrSimulate(context, receiptText: text);
      return;
    }

    final text = ref.read(printerServiceProvider).buildBatchPaymentReceiptText(
          nomorIdPelanggan: widget.args.customer.nomorIdPelanggan,
          namaPelanggan: widget.args.customer.namaLengkap,
          payments: st.pembayaran
              .map((p) => (
                    periode: p.periode,
                    nomorBukti: p.nomorBukti,
                    pemakaianM3: p.pemakaianM3,
                    nominalBayar: p.nominalBayar,
                  ))
              .toList(),
          tanggalBayar: st.settledAt ?? DateTime.now().toIso8601String(),
          namaCater: '$caterName (QRIS)',
        );
    ref.read(printerServiceProvider).printOrSimulate(context, receiptText: text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = widget.args.bills.fold<int>(0, (s, b) => s + b.totalTagihan);
    final isPaid = _status?.isPaid == true;
    final isFailed = !isPaid &&
        const ['expire', 'cancel', 'deny', 'failure']
            .contains(_status?.transactionStatus);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(isPaid);
      },
      child: SkyHorizonPageShell(
        title: 'Bayar Cashless (QRIS)',
        subtitle: '${widget.args.customer.nomorIdPelanggan} • ${widget.args.customer.namaLengkap}',
        onBack: () => Navigator.of(context).pop(isPaid),
        body: _isCreating
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(
                      'Menyiapkan kode QRIS Cashless...',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.error_outline_rounded,
                              size: 46, color: scheme.error),
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _initQrisSession,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : isPaid
                    ? _buildPaidSuccessBody(context)
                    : isFailed
                        ? _buildFailedBody(context)
                        : _buildWaitingQrisBody(context, total),
      ),
    );
  }

  Widget _buildNominalWithUniqueCode(
    BuildContext context,
    CaterMidtransQrisSession session,
  ) {
    final exactFormatted = BillingCalculator.formatRupiah(session.grossAmount);
    if (session.uniqueCode <= 0 || exactFormatted.length <= 3) {
      return Text(
        exactFormatted,
        style: M3Theme.monoStyle(
          context,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: const Color(0xFF0369A1),
        ),
      );
    }

    final prefix = exactFormatted.substring(0, exactFormatted.length - 3);
    final suffix = exactFormatted.substring(exactFormatted.length - 3);

    return RichText(
      textAlign: TextAlign.center,
      text: TextSpan(
        children: [
          TextSpan(
            text: prefix,
            style: M3Theme.monoStyle(
              context,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0369A1),
            ),
          ),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                suffix,
                style: M3Theme.monoStyle(
                  context,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFB45309),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaitingQrisBody(BuildContext context, int total) {
    final scheme = Theme.of(context).colorScheme;
    final session = _session!;
    final periodLabels = widget.args.bills
        .map((b) => BillingCalculator.formatPeriode(b.periode,
            includeCode: false, shortMonth: true))
        .join(', ');
    final merchantTitle = (session.merchantName != null &&
            session.merchantName!.trim().isNotEmpty)
        ? session.merchantName!.trim().toUpperCase()
        : 'KP-SPAMS TIRTA TAMA';
    final merchantSubtitle = (session.merchantCity != null &&
            session.merchantCity!.trim().isNotEmpty)
        ? 'QRIS Dinamis • ${session.merchantCity}'
        : 'QRIS Dinamis Pembayaran Air';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Kartu QRIS Putih Kontras Tinggi (Rapi & Siap Scan / Bagikan)
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            merchantTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF0B2239),
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              letterSpacing: 0.2,
                            ),
                          ),
                          Text(
                            merchantSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF557189),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: session.isSimulation
                            ? const Color(0xFFFEF3C7)
                            : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        session.isSimulation ? 'MODE DEMO' : 'QRIS DINAMIS',
                        style: TextStyle(
                          color: session.isSimulation
                              ? const Color(0xFFB45309)
                              : const Color(0xFF0369A1),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 12),

                // Total Transfer + Tombol Salin Ringkas
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: _buildNominalWithUniqueCode(context, session)),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Salin Nominal',
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFE0F2FE),
                        foregroundColor: const Color(0xFF0369A1),
                      ),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: '${session.grossAmount}'),
                        );
                        if (!context.mounted) return;
                        AppToast.success(
                          context,
                          'Nominal ${BillingCalculator.formatRupiah(session.grossAmount)} disalin.',
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                    ),
                  ],
                ),
                if (session.uniqueCode > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Pokok ${BillingCalculator.formatRupiah(session.baseAmount)} + Kode Unik ${session.uniqueCode}',
                    style: const TextStyle(
                      color: Color(0xFFB45309),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  '${widget.args.customer.nomorIdPelanggan} • ${widget.args.customer.namaLengkap}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF0B2239),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  'Periode: $periodLabels (${widget.args.bills.length} Bulan)',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF557189),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),

                // Area Visual QRIS Dinamis langsung di layar HP petugas
                if (session.qrString != null && session.qrString!.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFBAE6FD), width: 1.5),
                    ),
                    child: QrImageView(
                      data: session.qrString!,
                      version: QrVersions.auto,
                      size: 224,
                      backgroundColor: Colors.white,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Color(0xFF0B2239),
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Color(0xFF0B2239),
                      ),
                    ),
                  ),
                  if (session.isSimulation) ...[
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: _isSimulating ? null : _simulatePay,
                      icon: _isSimulating
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.science_outlined, size: 17),
                      label: const Text('Simulasikan Dana Masuk (Demo)'),
                    ),
                  ],
                ] else if (session.snapRedirectUrl != null &&
                    session.snapRedirectUrl!.isNotEmpty) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openSnapInApp(session.snapRedirectUrl!),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Buka Layar QRIS Cashless'),
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                Text(
                  session.orderId,
                  style: M3Theme.monoStyle(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF557189),
                  ),
                ),
                if (session.expiredAt != null && session.expiredAt!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Berlaku s/d ${BillingCalculator.formatDateTime(session.expiredAt)}',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Aksi Kirim QRIS & Link Cek Tagihan ke WhatsApp Pelanggan
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _isSharingQr ? null : () => _shareQrisImageToWa(session),
                  icon: _isSharingQr
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: Text(
                    _isSharingQr ? 'Menyiapkan...' : 'Kirim QRIS ke WA',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _sendBillCheckWa(session),
                  icon: const Icon(Icons.chat_rounded, size: 17),
                  label: const Text(
                    'Kirim Tagihan WA',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final url = _portalCheckUrl();
              await Clipboard.setData(ClipboardData(text: url));
              if (!context.mounted) return;
              AppToast.success(context, 'Link cek tagihan disalin.');
            },
            icon: const Icon(Icons.link_rounded, size: 17),
            label: Text(
              'Salin Link Cek Tagihan (${widget.args.customer.nomorIdPelanggan})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),

          const SizedBox(height: 12),

          // Status Auto-Polling Ringkas
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Menunggu pembayaran • cek otomatis tiap 3 detik',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: (_isChecking || _isCancelling)
                      ? null
                      : () => _checkStatus(force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(_isChecking ? 'Memeriksa...' : 'Cek Status Sekarang'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
                ),
                onPressed: _isCancelling ? null : _confirmAndCancelQris,
                child: Text(_isCancelling ? 'Batal...' : 'Batal'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPaidSuccessBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final st = _status!;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  WaterDialogIconBadge(
                    icon: Icons.check_circle_outline_rounded,
                    background: scheme.tertiaryContainer,
                    foreground: scheme.tertiary,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Pembayaran Cashless Lunas!',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.args.customer.nomorIdPelanggan} • ${widget.args.customer.namaLengkap}',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    BillingCalculator.formatRupiah(st.totalNominal),
                    style: M3Theme.monoStyle(
                      context,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: scheme.tertiary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: scheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.account_balance_rounded,
                            size: 15, color: scheme.onTertiaryContainer),
                        const SizedBox(width: 6),
                        Text(
                          'Otomatis Masuk Kas • Tanpa Setor Tunai',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.onTertiaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Order: ${st.orderId}',
                    style: M3Theme.monoStyle(
                      context,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (st.settledAt != null && st.settledAt!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Dibayar: ${BillingCalculator.formatDateTime(st.settledAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (st.pembayaran.isNotEmpty) ...[
                    const Divider(height: 22),
                    ...st.pembayaran.map(
                      (p) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${BillingCalculator.formatPeriode(p.periode, includeCode: false, shortMonth: true)} • ${p.nomorBukti}',
                                style: M3Theme.monoStyle(
                                  context,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Text(
                              BillingCalculator.formatRupiah(p.nominalBayar),
                              style: M3Theme.monoStyle(
                                context,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _sendPaidReceiptWa,
            icon: const Icon(Icons.chat_rounded, size: 18),
            label: const Text('Kirim Bukti Lunas ke WhatsApp'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _printPaidReceipt,
            icon: const Icon(Icons.print_rounded, size: 18),
            label: const Text('Cetak Struk Thermal 58mm'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              ref.read(caterHomeTabProvider.notifier).state = 1;
              context.go('/home');
            },
            child: const Text('Lanjut Pelanggan Berikutnya'),
          ),
        ],
      ),
    );
  }

  Widget _buildFailedBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final st = _status!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WaterDialogIconBadge(
              icon: Icons.timer_off_outlined,
              background: scheme.errorContainer,
              foreground: scheme.onErrorContainer,
            ),
            const SizedBox(height: 14),
            Text(
              'Transaksi ${st.transactionStatus.toUpperCase()}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Kode QRIS sebelumnya sudah kedaluwarsa atau dibatalkan. Tagihan tetap berstatus Belum Bayar.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _initQrisSession,
              icon: const Icon(Icons.qr_code_2_rounded, size: 18),
              label: const Text('Buat Kode QRIS Baru'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Kembali'),
            ),
          ],
        ),
      ),
    );
  }
}
