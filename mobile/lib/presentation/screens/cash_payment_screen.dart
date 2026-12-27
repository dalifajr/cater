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

/// Layar Pembayaran Tunai Lapangan (100% sesuai Mockup Pembayaran Tunai & Dialog Konfirmasi):
/// - Menampilkan tagihan belum bayar urut FIFO (periode paling lama di atas).
/// - Kartu peringatan amber: "Diterima Petugas (Belum Disetor) • Terkunci".
/// - Setelah tersimpan -> muncul Dialog Konfirmasi Pembayaran Berhasil Disimpan + Kirim Bukti WhatsApp + Cetak Struk 58mm.
class CashPaymentScreen extends ConsumerStatefulWidget {
  final CustomerItem customer;

  const CashPaymentScreen({super.key, required this.customer});

  @override
  ConsumerState<CashPaymentScreen> createState() => _CashPaymentScreenState();
}

class _CashPaymentScreenState extends ConsumerState<CashPaymentScreen> {
  bool _isLoading = true;
  bool _isPaying = false;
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
      'Periode: ${bill.periode}',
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

      // Refresh cache pelanggan & ringkasan setoran di background
      final currentPeriode = ref.read(caterDataProvider).periode;
      ref.read(caterDataProvider.notifier).pullFromServer(periode: currentPeriode);
      ref.read(caterSetoranProvider.notifier).refresh(periode: currentPeriode);

      await _loadBills();
      if (!mounted) return;
      setState(() => _isPaying = false);

      // Tampilkan Dialog Konfirmasi Pembayaran Berhasil Disimpan (Persis Mockup 7 Kanan)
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pembayaran Tunai'),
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
                      // Kartu Identitas Pelanggan
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${widget.customer.nomorIdPelanggan} • ${widget.customer.namaLengkap}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                widget.customer.alamat,
                                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Tagihan Belum Bayar (Urut FIFO — Periode Terlama Di Atas)
                      const Text(
                        'Tagihan Belum Bayar (Urut Periode Terlama)',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                      ),
                      const SizedBox(height: 8),

                      if (_unpaidBills.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Row(
                              children: [
                                Icon(Icons.check_circle_rounded, color: scheme.tertiary),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Tidak ada tagihan belum bayar untuk pelanggan ini.',
                                    style: TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ..._unpaidBills.map((bill) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: scheme.primaryContainer,
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              'Periode ${bill.periode}',
                                              style: M3Theme.monoStyle(
                                                context,
                                                fontSize: 12,
                                                color: scheme.onPrimaryContainer,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${bill.pemakaianM3} m³',
                                            style: M3Theme.monoStyle(context, fontSize: 13, color: scheme.primary),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      _row(context, 'Stan Meter', '${bill.stanLalu} → ${bill.stanKini} m³'),
                                      _row(context, 'Biaya Pemakaian', BillingCalculator.formatRupiah(bill.biayaPemakaian)),
                                      _row(context, 'Biaya Abodemen', BillingCalculator.formatRupiah(bill.biayaAbodemen)),
                                      _row(context, 'Metode Bayar', 'Tunai Lapangan'),
                                      const Divider(height: 20),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Total Tagihan', style: TextStyle(fontWeight: FontWeight.w700)),
                                          Text(
                                            BillingCalculator.formatRupiah(bill.totalTagihan),
                                            style: M3Theme.monoStyle(context, fontSize: 19, color: scheme.primary),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),

                                      // Kartu Peringatan Amber Persis Mockup
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: M3Theme.warningBg(context),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(Icons.lock_outline_rounded, size: 18, color: M3Theme.warningFg(context)),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Status setelah simpan: Diterima Petugas (Belum Disetor) & Terkunci di server.',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: M3Theme.warningFg(context),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 12),

                                      FilledButton.icon(
                                        onPressed: _isPaying ? null : () => _payBill(bill),
                                        icon: _isPaying
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                              )
                                            : const Icon(Icons.payments_rounded),
                                        label: const Text('Simpan & Terima Tunai'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )),

                      if (_paidBills.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'Riwayat Pembayaran Terakhir',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                        ),
                        const SizedBox(height: 8),
                        ..._paidBills.map((bill) {
                          final pay = bill.pembayaran;
                          final isPendingDeposit = pay?.statusDana == 'diterima_petugas';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Periode ${bill.periode}',
                                          style: M3Theme.monoStyle(context, fontSize: 13.5),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: isPendingDeposit
                                                ? M3Theme.warningBg(context)
                                                : scheme.tertiaryContainer,
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            isPendingDeposit ? 'Di Tangan Cater (Terkunci)' : 'Lunas / Masuk Kas',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: isPendingDeposit
                                                  ? M3Theme.warningFg(context)
                                                  : scheme.onTertiaryContainer,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${BillingCalculator.formatRupiah(bill.totalTagihan)} • ${pay?.nomorBukti ?? bill.nomorTagihan}',
                                      style: M3Theme.monoStyle(context, fontSize: 12.5, color: scheme.onSurfaceVariant),
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 36),
                                            padding: const EdgeInsets.symmetric(horizontal: 12),
                                          ),
                                          onPressed: () => _sendWhatsAppReceipt(
                                            bill,
                                            pay?.nomorBukti ?? bill.nomorTagihan,
                                          ),
                                          icon: const Icon(Icons.chat_outlined, size: 15),
                                          label: const Text('WhatsApp', style: TextStyle(fontSize: 12)),
                                        ),
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 36),
                                            padding: const EdgeInsets.symmetric(horizontal: 12),
                                          ),
                                          onPressed: () => _printReceipt(
                                            bill,
                                            isPendingDeposit ? 'LUNAS (TUNAI)' : 'LUNAS',
                                          ),
                                          icon: const Icon(Icons.print_outlined, size: 15),
                                          label: const Text('Struk 58mm', style: TextStyle(fontSize: 12)),
                                        ),
                                        if (isPendingDeposit && pay != null && pay.laporanSalahBayar == null)
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 36),
                                              padding: const EdgeInsets.symmetric(horizontal: 12),
                                              foregroundColor: scheme.error,
                                              side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
                                            ),
                                            onPressed: () => _reportPaymentError(pay),
                                            icon: const Icon(Icons.flag_outlined, size: 15),
                                            label: const Text('Salah Input Bayar', style: TextStyle(fontSize: 12)),
                                          ),
                                      ],
                                    ),
                                    if (pay?.laporanSalahBayar != null) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'Laporan pembatalan (${pay!.laporanSalahBayar!.status.toUpperCase()}): ${pay.laporanSalahBayar!.alasanKoreksi}',
                                        style: TextStyle(fontSize: 11.5, color: M3Theme.warningFg(context), fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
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
