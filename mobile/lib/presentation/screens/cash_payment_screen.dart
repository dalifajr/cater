import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import '../../core/network/api_client.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/theme/m3_theme.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

/// Layar Pembayaran Tunai & Riwayat Tagihan Pelanggan (2 Tab):
/// - Tab 0 (Belum Bayar): List card tunggakan bulanan minimalis & simple (tap -> detail rincian, foto meter, & bayar tunai).
/// - Tab 1 (Riwayat Bayar): List riwayat pembayaran bulanan (tap -> detail meter sebelum/sesudah, dokumentasi foto meter, WA, Struk 58mm, & Lapor Salah Bayar).
class CashPaymentScreen extends ConsumerStatefulWidget {
  final CustomerItem customer;

  const CashPaymentScreen({super.key, required this.customer});

  @override
  ConsumerState<CashPaymentScreen> createState() => _CashPaymentScreenState();
}

class _CashPaymentScreenState extends ConsumerState<CashPaymentScreen> {
  bool _isLoading = true;
  bool _isPaying = false;
  int _activeTab = 0; // 0 = Belum Bayar, 1 = Riwayat Bayar
  String? _error;
  String? _customerPhone;
  List<CustomerBillItem> _unpaidBills = const [];
  List<CustomerBillItem> _paidBills = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadBills);
  }

  Future<void> _loadBills() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).fetchCustomerBills(widget.customer.id);
      final data = Map<String, dynamic>.from(res['data'] as Map);
      final pel = Map<String, dynamic>.from((data['pelanggan'] as Map?) ?? const {});
      final unpaid = ((data['tagihan_belum_bayar'] as List?) ?? const [])
          .map((e) => CustomerBillItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final paid = ((data['riwayat_pembayaran'] as List?) ?? const [])
          .map((e) => CustomerBillItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();

      if (!mounted) return;
      setState(() {
        _customerPhone = pel['nomor_telepon']?.toString();
        _unpaidBills = unpaid;
        _paidBills = paid;
        if (unpaid.isEmpty && paid.isNotEmpty) {
          _activeTab = 1;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _sendWhatsAppReceipt(CustomerBillItem bill, String nomorBukti) async {
    final caterName = ref.read(caterAuthProvider).user?.name ?? 'Petugas Cater';
    final msg = [
      '*BUKTI PEMBAYARAN AIR — KP-SPAMS TIRTA TAMA*',
      'Desa Tanjung Makmur',
      '',
      'No. Bukti: $nomorBukti',
      'ID Pelanggan: ${widget.customer.nomorIdPelanggan}',
      'Nama: ${widget.customer.namaLengkap}',
      'Periode: ${BillingCalculator.formatPeriode(bill.periode)}',
      'Meter: ${bill.stanLalu} -> ${bill.stanKini} m³ (${bill.pemakaianM3} m³)',
      'Total Dibayar: *${BillingCalculator.formatRupiah(bill.totalTagihan)}*',
      'Status: *LUNAS* (Pembayaran Tunai via Petugas: $caterName)',
      '',
      'Terima kasih telah membayar tagihan air bersih tepat waktu.',
    ].join('\n');

    final digits = (_customerPhone ?? '').replaceAll(RegExp(r'\D'), '');
    String? waPhone;
    if (digits.startsWith('0') && digits.length >= 10) {
      waPhone = '62${digits.substring(1)}';
    } else if (digits.startsWith('62') && digits.length >= 11) {
      waPhone = digits;
    }

    final uri = Uri.parse(
      waPhone != null
          ? 'https://wa.me/$waPhone?text=${Uri.encodeComponent(msg)}'
          : 'https://wa.me/?text=${Uri.encodeComponent(msg)}',
    );

    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka WhatsApp di perangkat ini.')),
      );
    }
  }

  void _printReceipt(CustomerBillItem bill, String statusText) {
    final caterName = ref.read(caterAuthProvider).user?.name ?? 'Cater';
    final text = ref.read(printerServiceProvider).buildReceiptText(
          nomorIdPelanggan: widget.customer.nomorIdPelanggan,
          namaPelanggan: widget.customer.namaLengkap,
          periode: bill.periode,
          stanLalu: bill.stanLalu,
          stanKini: bill.stanKini,
          pemakaianM3: bill.pemakaianM3,
          biayaPemakaian: bill.biayaPemakaian,
          biayaAbodemen: bill.biayaAbodemen,
          totalTagihan: bill.totalTagihan,
          statusTagihan: statusText,
          namaCater: caterName,
        );
    ref.read(printerServiceProvider).printOrSimulate(context, receiptText: text);
  }

  void _openFullScreenPhoto(String url, String title) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Gagal memuat foto meter.', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 12,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _payBill(CustomerBillItem bill) async {
    setState(() => _isPaying = true);
    try {
      final submissionId = const Uuid().v4();
      final res = await ref.read(apiClientProvider).submitCashPayment(
            clientSubmissionId: submissionId,
            tagihanId: bill.tagihanId,
          );
      final payData = Map<String, dynamic>.from((res['data']['pembayaran'] as Map?) ?? const {});
      final nomorBukti = (payData['nomor_bukti'] ?? bill.nomorTagihan).toString();

      final currentPeriode = ref.read(caterDataProvider).periode;
      ref.read(caterDataProvider.notifier).pullFromServer(periode: currentPeriode);
      ref.read(caterSetoranProvider.notifier).refresh(periode: currentPeriode);

      await _loadBills();
      if (!mounted) return;
      setState(() => _isPaying = false);

      final action = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final scheme = Theme.of(ctx).colorScheme;
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: scheme.tertiaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.check_circle_outline_rounded, size: 32, color: scheme.tertiary),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Pembayaran Berhasil Disimpan',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.customer.nomorIdPelanggan} • ${widget.customer.namaLengkap}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    BillingCalculator.formatRupiah(bill.totalTagihan),
                    style: M3Theme.monoStyle(context, fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: M3Theme.warningBg(ctx),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_rounded, size: 14, color: M3Theme.warningFg(ctx)),
                        const SizedBox(width: 6),
                        Text(
                          'Terkunci • Belum Disetor ke Bendahara',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: M3Theme.warningFg(ctx),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tersinkron ke Server • No. $nomorBukti',
                    style: M3Theme.monoStyle(ctx, fontSize: 11, fontWeight: FontWeight.w400, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(ctx).pop('whatsapp'),
                    icon: const Icon(Icons.chat_rounded, size: 18),
                    label: const Text('Kirim Bukti ke WhatsApp'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(ctx).pop('print'),
                    icon: const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Cetak Struk Thermal 58mm'),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop('next'),
                    child: const Text('Lanjut Pelanggan Berikutnya'),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (!mounted) return;
      if (action == 'whatsapp') {
        await _sendWhatsAppReceipt(bill, nomorBukti);
      } else if (action == 'print') {
        _printReceipt(bill, 'LUNAS (TUNAI)');
      } else if (action == 'next') {
        ref.read(caterHomeTabProvider.notifier).state = 1;
        context.go('/home');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isPaying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      if (e.statusCode == 409) {
        _loadBills();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isPaying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mencatat pembayaran: $e')),
      );
    }
  }

  Future<void> _reportPaymentError(BillPaymentInfo pay) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ReportPaymentErrorDialog(
        nomorBukti: pay.nomorBukti,
        nominal: pay.nominalBayar,
      ),
    );
    if (reason == null || !mounted) return;

    try {
      await ref.read(apiClientProvider).reportPaymentError(
            pembayaranId: pay.id,
            alasanKoreksi: reason,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Laporan salah input bayar berhasil dikirim ke Bendahara.')),
      );
      await _loadBills();
      ref.read(caterSetoranProvider.notifier).refresh(periode: ref.read(caterDataProvider).periode);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim laporan: $e')),
      );
    }
  }

  /// Bottom Sheet Detail Tagihan Belum Bayar (dengan Foto Meter + Rincian + Tombol Bayar)
  void _showUnpaidBillDetailSheet(CustomerBillItem bill) {
    final resolvedPhoto = ref.read(apiClientProvider).resolveMediaUrl(bill.photoUrl);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Tagihan ${BillingCalculator.formatPeriode(bill.periode)}',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Belum Bayar',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: scheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                _buildMeterPhotoPreview(ctx, resolvedPhoto, 'Foto Meter • ${bill.periode}'),
                const SizedBox(height: 12),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      _row(ctx, 'Meter Sebelum', '${bill.stanLalu} m³'),
                      _row(ctx, 'Meter Sesudah', '${bill.stanKini} m³'),
                      _row(ctx, 'Volume Pemakaian', '${bill.pemakaianM3} m³'),
                      _row(ctx, 'Biaya Pemakaian', BillingCalculator.formatRupiah(bill.biayaPemakaian)),
                      _row(ctx, 'Biaya Abodemen', BillingCalculator.formatRupiah(bill.biayaAbodemen)),
                      const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Tagihan', style: TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            BillingCalculator.formatRupiah(bill.totalTagihan),
                            style: M3Theme.monoStyle(ctx, fontSize: 18, color: scheme.primary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: M3Theme.warningBg(ctx),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 17, color: M3Theme.warningFg(ctx)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Setelah disimpan, pembayaran tunai terkunci sebagai kas diterima petugas hingga disetor ke Bendahara.',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: M3Theme.warningFg(ctx)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                FilledButton.icon(
                  onPressed: _isPaying
                      ? null
                      : () {
                          Navigator.of(ctx).pop();
                          _payBill(bill);
                        },
                  icon: const Icon(Icons.payments_rounded),
                  label: Text('Simpan & Terima Tunai (${BillingCalculator.formatRupiah(bill.totalTagihan)})'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Bottom Sheet Detail Riwayat Pembayaran (Meter Sebelum & Sesudah + Dokumentasi Foto + WA + Struk + Lapor Salah Bayar)
  void _showPaidBillDetailSheet(CustomerBillItem bill) {
    final pay = bill.pembayaran;
    final isPendingDeposit = pay?.statusDana == 'diterima_petugas';
    final resolvedPhoto = ref.read(apiClientProvider).resolveMediaUrl(bill.photoUrl);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Riwayat • ${BillingCalculator.formatPeriode(bill.periode)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: isPendingDeposit ? M3Theme.warningBg(ctx) : scheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isPendingDeposit ? 'Di Tangan Cater' : 'Lunas / Masuk Kas',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isPendingDeposit ? M3Theme.warningFg(ctx) : scheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'No. Bukti: ${pay?.nomorBukti ?? bill.nomorTagihan}',
                  style: M3Theme.monoStyle(ctx, fontSize: 11.5, fontWeight: FontWeight.w400, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),

                // Dokumentasi Foto Meter Air
                _buildMeterPhotoPreview(ctx, resolvedPhoto, 'Dokumentasi Meter • ${bill.periode}'),
                const SizedBox(height: 12),

                // Rincian Meter Sebelum/Sesudah & Pembayaran
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      _row(ctx, 'Meter Sebelum', '${bill.stanLalu} m³'),
                      _row(ctx, 'Meter Sesudah', '${bill.stanKini} m³'),
                      _row(ctx, 'Volume Pemakaian', '${bill.pemakaianM3} m³'),
                      _row(ctx, 'Biaya Pemakaian', BillingCalculator.formatRupiah(bill.biayaPemakaian)),
                      _row(ctx, 'Biaya Abodemen', BillingCalculator.formatRupiah(bill.biayaAbodemen)),
                      _row(ctx, 'Kanal Bayar', (pay?.kanalBayar ?? '-').toUpperCase().replaceAll('_', ' ')),
                      const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Dibayar', style: TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            BillingCalculator.formatRupiah(bill.totalTagihan),
                            style: M3Theme.monoStyle(ctx, fontSize: 18, color: scheme.tertiary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (pay?.laporanSalahBayar != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: M3Theme.warningBg(ctx),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Laporan pembatalan (${pay!.laporanSalahBayar!.status.toUpperCase()}): ${pay.laporanSalahBayar!.alasanKoreksi}',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: M3Theme.warningFg(ctx)),
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _sendWhatsAppReceipt(bill, pay?.nomorBukti ?? bill.nomorTagihan);
                        },
                        icon: const Icon(Icons.chat_rounded, size: 17),
                        label: const Text('WhatsApp'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _printReceipt(bill, isPendingDeposit ? 'LUNAS (TUNAI)' : 'LUNAS');
                        },
                        icon: const Icon(Icons.print_outlined, size: 17),
                        label: const Text('Struk 58mm'),
                      ),
                    ),
                  ],
                ),
                if (isPendingDeposit && pay != null && pay.laporanSalahBayar == null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                      side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
                    ),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _reportPaymentError(pay);
                    },
                    icon: const Icon(Icons.flag_outlined, size: 17),
                    label: const Text('Laporkan Salah Input Bayar ke Bendahara'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMeterPhotoPreview(BuildContext ctx, String? photoUrl, String title) {
    final scheme = Theme.of(ctx).colorScheme;
    if (photoUrl == null) {
      return Container(
        height: 92,
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.image_not_supported_outlined, size: 22, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(
              'Dokumentasi foto meter belum tersedia',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: () => _openFullScreenPhoto(photoUrl, title),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          photoUrl,
          height: 175,
          width: double.infinity,
          fit: BoxFit.cover,
          frameBuilder: (ctx, child, frame, wasSync) {
            if (frame == null) return child;
            return Stack(
              alignment: Alignment.bottomRight,
              children: [
                child,
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.zoom_in_rounded, size: 14, color: Colors.white),
                        SizedBox(width: 4),
                        Text('Perbesar Foto', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
          loadingBuilder: (_, child, progress) => progress == null
              ? child
              : Container(
                  height: 175,
                  color: scheme.surfaceContainer,
                  child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
          errorBuilder: (_, _, _) => Container(
            height: 105,
            width: double.infinity,
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            alignment: Alignment.center,
            child: Text('Foto meter tidak dapat dimuat', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalTunggakan = _unpaidBills.fold<int>(0, (s, b) => s + b.totalTagihan);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pembayaran & Riwayat'),
            Text(
              '${widget.customer.nomorIdPelanggan} • ${widget.customer.namaLengkap}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadBills,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        child: _isLoading
            ? const Center(key: ValueKey('pay_loading'), child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    key: const ValueKey('pay_error'),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.wifi_off_rounded, size: 42, color: scheme.error),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 14),
                          FilledButton(onPressed: _loadBills, child: const Text('Coba Lagi')),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    key: const ValueKey('pay_content'),
                    onRefresh: _loadBills,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                      children: [
                        // Kartu Identitas + Ringkas Tunggakan
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${widget.customer.nomorIdPelanggan} • ${widget.customer.namaLengkap}',
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        widget.customer.alamat,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                                if (totalTunggakan > 0) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: scheme.errorContainer,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      BillingCalculator.formatRupiah(totalTunggakan),
                                      style: M3Theme.monoStyle(context, fontSize: 12, color: scheme.onErrorContainer),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 2 Tab: Belum Bayar | Riwayat Bayar
                        Row(
                          children: [
                            Expanded(
                              child: ChoiceChip(
                                label: Center(
                                  child: Text(
                                    'Belum Bayar (${_unpaidBills.length})',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: _activeTab == 0 ? FontWeight.w700 : FontWeight.w500,
                                      color: _activeTab == 0 ? scheme.onPrimary : scheme.onSurface,
                                    ),
                                  ),
                                ),
                                selected: _activeTab == 0,
                                showCheckmark: false,
                                selectedColor: scheme.primary,
                                backgroundColor: scheme.surfaceContainerLow,
                                side: BorderSide(color: _activeTab == 0 ? scheme.primary : scheme.outlineVariant),
                                onSelected: (_) => setState(() => _activeTab = 0),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ChoiceChip(
                                label: Center(
                                  child: Text(
                                    'Riwayat Bayar (${_paidBills.length})',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: _activeTab == 1 ? FontWeight.w700 : FontWeight.w500,
                                      color: _activeTab == 1 ? scheme.onPrimary : scheme.onSurface,
                                    ),
                                  ),
                                ),
                                selected: _activeTab == 1,
                                showCheckmark: false,
                                selectedColor: scheme.primary,
                                backgroundColor: scheme.surfaceContainerLow,
                                side: BorderSide(color: _activeTab == 1 ? scheme.primary : scheme.outlineVariant),
                                onSelected: (_) => setState(() => _activeTab = 1),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.04),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: _activeTab == 0
                              ? Column(
                                  key: const ValueKey('bills_unpaid_tab'),
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (_unpaidBills.isEmpty)
                                      Card(
                                        child: Padding(
                                          padding: const EdgeInsets.all(22),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(Icons.check_circle_rounded, color: scheme.tertiary),
                                              const SizedBox(width: 8),
                                              const Text('Tidak ada tunggakan belum bayar.', style: TextStyle(fontWeight: FontWeight.w600)),
                                            ],
                                          ),
                                        ),
                                      )
                                    else
                                      ..._unpaidBills.map((bill) => Padding(
                                            padding: const EdgeInsets.only(bottom: 8),
                                            child: Card(
                                              child: InkWell(
                                                borderRadius: BorderRadius.circular(14),
                                                onTap: () => _showUnpaidBillDetailSheet(bill),
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Row(
                                                              children: [
                                                                Container(
                                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                                                  decoration: BoxDecoration(
                                                                    color: scheme.primaryContainer,
                                                                    borderRadius: BorderRadius.circular(7),
                                                                  ),
                                                                  child: Text(
                                                                    BillingCalculator.formatPeriode(bill.periode, includeCode: false, shortMonth: true),
                                                                    style: TextStyle(
                                                                      fontSize: 12,
                                                                      fontWeight: FontWeight.w700,
                                                                      color: scheme.onPrimaryContainer,
                                                                    ),
                                                                  ),
                                                                ),
                                                                const SizedBox(width: 8),
                                                                Text(
                                                                  '${bill.stanLalu} → ${bill.stanKini} m³ (${bill.pemakaianM3} m³)',
                                                                  style: M3Theme.monoStyle(
                                                                    context,
                                                                    fontSize: 11.5,
                                                                    fontWeight: FontWeight.w500,
                                                                    color: scheme.onSurfaceVariant,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                            const SizedBox(height: 5),
                                                            Row(
                                                              children: [
                                                                if (bill.photoUrl != null) ...[
                                                                  Icon(Icons.photo_camera_outlined, size: 13, color: scheme.primary),
                                                                  const SizedBox(width: 4),
                                                                ],
                                                                Text(
                                                                  'Tap untuk rincian & terima tunai',
                                                                  style: TextStyle(fontSize: 11.5, color: scheme.primary, fontWeight: FontWeight.w600),
                                                                ),
                                                              ],
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Column(
                                                        crossAxisAlignment: CrossAxisAlignment.end,
                                                        children: [
                                                          Text(
                                                            BillingCalculator.formatRupiah(bill.totalTagihan),
                                                            style: M3Theme.monoStyle(
                                                              context,
                                                              fontSize: 14.5,
                                                              fontWeight: FontWeight.w800,
                                                              color: scheme.error,
                                                            ),
                                                          ),
                                                          Icon(Icons.chevron_right_rounded, size: 18, color: scheme.onSurfaceVariant),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          )),
                                  ],
                                )
                              : Column(
                                  key: const ValueKey('bills_paid_tab'),
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (_paidBills.isEmpty)
                                      Card(
                                        child: Padding(
                                          padding: const EdgeInsets.all(22),
                                          child: Text(
                                            'Belum ada riwayat pembayaran untuk pelanggan ini.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(color: scheme.onSurfaceVariant),
                                          ),
                                        ),
                                      )
                                    else
                                      ..._paidBills.map((bill) {
                                        final pay = bill.pembayaran;
                                        final isPendingDeposit = pay?.statusDana == 'diterima_petugas';
                                        return Padding(
                                          padding: const EdgeInsets.only(bottom: 8),
                                          child: Card(
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(14),
                                              onTap: () => _showPaidBillDetailSheet(bill),
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                                child: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          Row(
                                                            children: [
                                                              Text(
                                                                BillingCalculator.formatPeriode(bill.periode, includeCode: false),
                                                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                                                              ),
                                                              const SizedBox(width: 8),
                                                              Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                                decoration: BoxDecoration(
                                                                  color: isPendingDeposit
                                                                      ? M3Theme.warningBg(context)
                                                                      : scheme.tertiaryContainer,
                                                                  borderRadius: BorderRadius.circular(999),
                                                                ),
                                                                child: Text(
                                                                  isPendingDeposit ? 'Di Cater' : 'Lunas',
                                                                  style: TextStyle(
                                                                    fontSize: 10,
                                                                    fontWeight: FontWeight.w700,
                                                                    color: isPendingDeposit
                                                                        ? M3Theme.warningFg(context)
                                                                        : scheme.onTertiaryContainer,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(height: 4),
                                                          Row(
                                                            children: [
                                                              Text(
                                                                '${bill.stanLalu} → ${bill.stanKini} m³ (${bill.pemakaianM3} m³)',
                                                                style: M3Theme.monoStyle(
                                                                  context,
                                                                  fontSize: 11.5,
                                                                  fontWeight: FontWeight.w500,
                                                                  color: scheme.onSurfaceVariant,
                                                                ),
                                                              ),
                                                              if (bill.photoUrl != null) ...[
                                                                const SizedBox(width: 6),
                                                                Icon(Icons.photo_camera_outlined, size: 13, color: scheme.primary),
                                                              ],
                                                            ],
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Column(
                                                      crossAxisAlignment: CrossAxisAlignment.end,
                                                      children: [
                                                        Text(
                                                          BillingCalculator.formatRupiah(bill.totalTagihan),
                                                          style: M3Theme.monoStyle(
                                                            context,
                                                            fontSize: 14,
                                                            fontWeight: FontWeight.w800,
                                                            color: scheme.tertiary,
                                                          ),
                                                        ),
                                                        Text(
                                                          'Foto & Rincian →',
                                                          style: TextStyle(fontSize: 10.5, color: scheme.primary, fontWeight: FontWeight.w600),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String val) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
          Text(val, style: M3Theme.monoStyle(context, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ReportPaymentErrorDialog extends StatefulWidget {
  final String nomorBukti;
  final int nominal;

  const _ReportPaymentErrorDialog({required this.nomorBukti, required this.nominal});

  @override
  State<_ReportPaymentErrorDialog> createState() => _ReportPaymentErrorDialogState();
}

class _ReportPaymentErrorDialogState extends State<_ReportPaymentErrorDialog> {
  final _formKey = GlobalKey<FormState>();
  final _alasanCtrl = TextEditingController();

  @override
  void dispose() {
    _alasanCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      icon: Icon(Icons.flag_rounded, color: scheme.error),
      title: const Text('Laporkan Salah Input Bayar'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Permohonan pembatalan untuk bukti ${widget.nomorBukti} (${BillingCalculator.formatRupiah(widget.nominal)}) akan dikirim ke Bendahara.',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _alasanCtrl,
              maxLines: 3,
              style: TextStyle(color: scheme.onSurface),
              decoration: const InputDecoration(
                labelText: 'Alasan Pembatalan *',
                hintText: 'Contoh: Salah pilih nama pelanggan yang membayar...',
              ),
              validator: (v) => (v == null || v.trim().length < 5) ? 'Alasan minimal 5 karakter' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop(_alasanCtrl.text.trim());
            }
          },
          child: const Text('Kirim ke Bendahara'),
        ),
      ],
    );
  }
}
