import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  bool _isSimulating = false;
  bool _didAutoOpenSnap = false;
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
      _didAutoOpenSnap = false;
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

      // Jika fallback ke Midtrans Snap Redirect (karena Server Key hanya izin Snap Checkout),
      // otomatis buka layar QRIS Midtrans di in-app browser agar pelanggan langsung scan!
      if (session.displayMode == 'snap_redirect' &&
          session.snapRedirectUrl != null &&
          session.snapRedirectUrl!.isNotEmpty &&
          !_didAutoOpenSnap) {
        _didAutoOpenSnap = true;
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) _openSnapInApp(session.snapRedirectUrl!);
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isCreating = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal membuat QRIS Midtrans: $e';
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
          AppToast.success(context, 'Pembayaran QRIS Midtrans berhasil diverifikasi LUNAS!');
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
      AppToast.error(context, 'Tidak dapat membuka halaman QRIS Midtrans.');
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

  Future<void> _sharePaymentLinkWa(String url) async {
    final total = widget.args.bills.fold<int>(0, (s, b) => s + b.totalTagihan);
    final periodes = widget.args.bills
        .map((b) => BillingCalculator.formatPeriode(b.periode, includeCode: false, shortMonth: true))
        .join(', ');
    final msg = [
      '*LINK PEMBAYARAN QRIS / VA MIDTRANS*',
      '*KP-SPAMS TIRTA TAMA — Desa Tanjung Makmur*',
      '',
      'ID Pelanggan: ${widget.args.customer.nomorIdPelanggan}',
      'Nama: ${widget.args.customer.namaLengkap}',
      'Periode: $periodes',
      'Total Tagihan: *${BillingCalculator.formatRupiah(total)}*',
      '',
      'Silakan selesaikan pembayaran melalui tautan resmi Midtrans berikut:',
      url,
      '',
      'Status tagihan akan otomatis LUNAS setelah pembayaran berhasil.',
    ].join('\n');

    try {
      await launchUrl(_buildWaUri(msg), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      AppToast.error(context, 'Tidak dapat membuka WhatsApp di perangkat ini.');
    }
  }

  Future<void> _sendPaidReceiptWa() async {
    final st = _status;
    if (st == null) return;
    final lines = <String>[
      '*BUKTI PEMBAYARAN AIR (QRIS MIDTRANS)*',
      '*KP-SPAMS TIRTA TAMA — Desa Tanjung Makmur*',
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
      'Status: *LUNAS OTOMATIS (Midtrans • Masuk Kas)*',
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
            statusTagihan: 'LUNAS (QRIS MIDTRANS)',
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
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(isPaid),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Bayar QRIS Midtrans'),
              Text(
                '${widget.args.customer.nomorIdPelanggan} • ${widget.args.customer.namaLengkap}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        body: _isCreating
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(
                      'Menyiapkan kode QRIS Midtrans...',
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

  Widget _buildWaitingQrisBody(BuildContext context, int total) {
    final scheme = Theme.of(context).colorScheme;
    final session = _session!;
    final periodLabels = widget.args.bills
        .map((b) => BillingCalculator.formatPeriode(b.periode,
            includeCode: false, shortMonth: true))
        .join(', ');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Badge Mode & Info Keunggulan Masuk Kas Langsung
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_outlined,
                    size: 18, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Pelanggan cukup scan QRIS dari e-wallet / m-banking. Dana langsung masuk kas KP-SPAMS (tidak menambah beban setoran tunai Anda).',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Kartu QRIS Putih Kontras Tinggi (Siap Disodorkan ke Kamera HP Pelanggan)
          Container(
            padding: const EdgeInsets.all(18),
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
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'KP-SPAMS TIRTA TAMA',
                          style: TextStyle(
                            color: Color(0xFF0B2239),
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            letterSpacing: 0.2,
                          ),
                        ),
                        Text(
                          'QRIS Pembayaran Air Bersih',
                          style: TextStyle(
                            color: Color(0xFF557189),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        session.isProduction
                            ? 'MIDTRANS LIVE'
                            : (session.isSimulation
                                ? 'SIMULASI'
                                : 'MIDTRANS SANDBOX'),
                        style: const TextStyle(
                          color: Color(0xFF0369A1),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 14),

                Text(
                  BillingCalculator.formatRupiah(total),
                  style: M3Theme.monoStyle(
                    context,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0369A1),
                  ),
                ),
                const SizedBox(height: 4),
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
                const SizedBox(height: 16),

                // Area Visual QRIS sesuai mode API
                if (session.displayMode == 'core_qris' &&
                    session.qrCodeUrl != null &&
                    session.qrCodeUrl!.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFCFE1EE)),
                    ),
                    child: Image.network(
                      session.qrCodeUrl!,
                      width: 245,
                      height: 245,
                      fit: BoxFit.contain,
                      loadingBuilder: (_, child, progress) => progress == null
                          ? child
                          : const SizedBox(
                              width: 245,
                              height: 245,
                              child: Center(child: CircularProgressIndicator()),
                            ),
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: 245,
                        height: 200,
                        child: Center(
                          child: Text(
                            'Gambar QRIS gagal dimuat.\nPeriksa koneksi internet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF557189)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Arahkan kamera QRIS (GoPay, OVO, DANA, ShopeePay, BCA, BRI, Mandiri) ke kode di atas',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF557189), fontSize: 11.5),
                  ),
                  if (session.qrString != null &&
                      session.qrString!.isNotEmpty &&
                      !session.isProduction) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                            ClipboardData(text: session.qrString!));
                        AppToast.info(
                            context, 'String QRIS disalin (untuk Midtrans Simulator).');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('Salin String QRIS (Sandbox)'),
                    ),
                  ],
                ] else if (session.displayMode == 'snap_redirect' &&
                    session.snapRedirectUrl != null &&
                    session.snapRedirectUrl!.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F7FB),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFCFE1EE)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.qr_code_2_rounded,
                            size: 68, color: Color(0xFF0369A1)),
                        const SizedBox(height: 10),
                        const Text(
                          'Layar QRIS & Virtual Account Midtrans Siap',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF0B2239),
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Tekan tombol di bawah untuk menampilkan QRIS Midtrans di layar HP Anda, atau kirim tautan bayar ke WhatsApp pelanggan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF557189),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () =>
                                _openSnapInApp(session.snapRedirectUrl!),
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            label: const Text('Tampilkan Layar QRIS Midtrans'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _sharePaymentLinkWa(session.snapRedirectUrl!),
                            icon: const Icon(Icons.chat_rounded, size: 18),
                            label: const Text('Kirim Link Bayar ke WA Pelanggan'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F7FB),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFCFE1EE)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.qr_code_2_rounded,
                            size: 84, color: Color(0xFF0369A1)),
                        const SizedBox(height: 8),
                        const Text(
                          'Mode Simulasi Sandbox QRIS',
                          style: TextStyle(
                            color: Color(0xFF0B2239),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _isSimulating ? null : _simulatePay,
                          icon: _isSimulating
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.check_circle_outline_rounded),
                          label: const Text('Simulasikan Pelanggan Scan & Bayar'),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),
                Text(
                  'Order: ${session.orderId}',
                  style: M3Theme.monoStyle(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF557189),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Status Auto-Polling + Tombol Cek Manual
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Menunggu Pembayaran Pelanggan...',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        Text(
                          'Status otomatis diperbarui setiap 3 detik setelah pelanggan selesai scan.',
                          style: TextStyle(
                              fontSize: 11.5, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _isChecking ? null : () => _checkStatus(force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(_isChecking ? 'Memeriksa...' : 'Cek Status Sekarang'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Batal'),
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
                    'Pembayaran QRIS Midtrans Lunas!',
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
