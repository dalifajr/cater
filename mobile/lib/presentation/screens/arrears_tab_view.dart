import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/services/pdf_export_helper.dart';
import '../../core/theme/m3_theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/water_ui_widgets.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

/// Menu Tunggakan Aplikasi Cater (Masukan Pimpinan):
/// - List pelanggan menunggak (terisolasi jalur penugasan Cater)
/// - Filter pencarian (ID/nama/alamat), jalur, tahun, & bulan
/// - Ceklis pelunasan beberapa tagihan bulanan sekaligus (batch atomik)
/// - Print tagihan thermal 58mm, kirim pesan WhatsApp, & ekspor PDF resmi
class ArrearsTabView extends ConsumerStatefulWidget {
  final List<JalurPenugasan> assignedJalurs;
  final bool showBack;

  const ArrearsTabView({
    super.key,
    required this.assignedJalurs,
    this.showBack = false,
  });

  @override
  ConsumerState<ArrearsTabView> createState() => _ArrearsTabViewState();
}

class _ArrearsTabViewState extends ConsumerState<ArrearsTabView> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _isExportingPdf = false;

  @override
  void initState() {
    super.initState();
    final initialQ = ref.read(caterArrearsProvider).query;
    _searchCtrl.text = initialQ;
    Future.microtask(() {
      if (ref.read(caterArrearsProvider).overview == null) {
        ref.read(caterArrearsProvider.notifier).refresh();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      ref.read(caterArrearsProvider.notifier).refresh(q: val.trim());
    });
  }

  static String _initialsFromName(String raw) {
    final words = raw
        .trim()
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[^a-zA-Z]'), ''))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'P';
    if (words.length == 1) {
      final w = words.first;
      return w.substring(0, w.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }

  Future<void> _exportListPdf(CaterArrearsState st) async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      final bytes = await ref.read(apiClientProvider).downloadArrearsPdf(
            q: st.query,
            jalurId: st.jalurId,
            tahun: st.tahun,
            bulan: st.bulan,
          );
      await PdfExportHelper.shareOrDownloadPdf(
        bytes: bytes,
        filename: 'daftar-tunggakan-kpspams.pdf',
        title: 'Daftar Tunggakan Pelanggan - KP-SPAMS Tirta Tama',
      );
      if (!mounted) return;
      AppToast.success(context, 'PDF Daftar Tunggakan siap dibagikan / dibuka.');
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, 'Gagal mengekspor PDF: $e');
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  Future<void> _exportCustomerPdf(
    ArrearsCustomerItem customer,
    List<ArrearsBillItem> bills,
  ) async {
    try {
      AppToast.info(context, 'Menyiapkan PDF tagihan ${customer.nomorIdPelanggan}...');
      final bytes = await ref.read(apiClientProvider).downloadArrearsPdf(
            pelangganId: customer.id,
            tagihanIds: bills.map((b) => b.tagihanId).toList(),
          );
      await PdfExportHelper.shareOrDownloadPdf(
        bytes: bytes,
        filename: 'tagihan-tunggakan-${customer.nomorIdPelanggan}.pdf',
        title: 'Tagihan Tunggakan Air - ${customer.nomorIdPelanggan} (${customer.namaLengkap})',
      );
      if (!mounted) return;
      AppToast.success(context, 'PDF tagihan ${customer.nomorIdPelanggan} siap dibagikan.');
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, 'Gagal mengekspor PDF pelanggan: $e');
    }
  }

  Future<void> _sendArrearsWhatsApp(
    ArrearsCustomerItem customer,
    List<ArrearsBillItem> bills,
  ) async {
    if (bills.isEmpty) return;
    final total = bills.fold<int>(0, (s, b) => s + b.totalTagihan);
    final lines = <String>[
      '*PEMBERITAHUAN TAGIHAN TUNGGAKAN AIR*',
      '*KP-SPAMS TIRTA TAMA - Desa Tanjung Makmur*',
      '',
      'ID Pelanggan: ${customer.nomorIdPelanggan}',
      'Nama: ${customer.namaLengkap}',
      'Jalur: ${customer.namaJalur}',
      '',
      'Rincian Tagihan Belum Bayar (${bills.length} Bulan):',
    ];
    for (final b in bills) {
      final tglBaca = b.tanggalBaca != null
          ? ' (Catat: ${BillingCalculator.formatDateTime(b.tanggalBaca, withTime: false)})'
          : '';
      lines.add(
        '• ${BillingCalculator.formatPeriode(b.periode, includeCode: false, shortMonth: true)}: '
        '${b.stanLalu}→${b.stanKini} m³ (${b.pemakaianM3} m³) = *${BillingCalculator.formatRupiah(b.totalTagihan)}*$tglBaca',
      );
    }
    lines.addAll([
      '',
      'Total Tunggakan: *${BillingCalculator.formatRupiah(total)}*',
      '',
      'Pembayaran dapat dilakukan tunai melalui Petugas Cater, langsung ke Bendahara, atau online (QRIS / Virtual Account) di https://kpspams.belajaridn.com/cek-tagihan?id=${customer.nomorIdPelanggan}',
      'Terima kasih.',
    ]);

    final digits = (customer.nomorTelepon ?? '').replaceAll(RegExp(r'\D'), '');
    String? waPhone;
    if (digits.startsWith('0') && digits.length >= 10) {
      waPhone = '62${digits.substring(1)}';
    } else if (digits.startsWith('62') && digits.length >= 11) {
      waPhone = digits;
    }

    final uri = Uri.parse(
      waPhone != null
          ? 'https://wa.me/$waPhone?text=${Uri.encodeComponent(lines.join('\n'))}'
          : 'https://wa.me/?text=${Uri.encodeComponent(lines.join('\n'))}',
    );

    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      AppToast.error(context, 'Tidak dapat membuka WhatsApp di perangkat ini.');
    }
  }

  void _printArrearsNotice(
    ArrearsCustomerItem customer,
    List<ArrearsBillItem> bills,
  ) {
    if (bills.isEmpty) return;
    final caterName = ref.read(caterAuthProvider).user?.name ?? 'Petugas Cater';
    final text = ref.read(printerServiceProvider).buildArrearsNoticeText(
          nomorIdPelanggan: customer.nomorIdPelanggan,
          namaPelanggan: customer.namaLengkap,
          alamat: customer.alamat,
          bills: bills
              .map((b) => (
                    periode: b.periode,
                    stanLalu: b.stanLalu,
                    stanKini: b.stanKini,
                    pemakaianM3: b.pemakaianM3,
                    totalTagihan: b.totalTagihan,
                  ))
              .toList(),
          namaCater: caterName,
        );
    ref.read(printerServiceProvider).printOrSimulate(context, receiptText: text);
  }

  Future<void> _showJalurPicker(CaterArrearsState st) async {
    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const WaterModalSheetHeader(
                icon: Icons.route_rounded,
                title: 'Filter Jalur Tunggakan',
                subtitle: 'Pilih jalur operasional untuk menyaring daftar penunggak.',
              ),
              _pickerOption(
                ctx,
                title: 'Semua Jalur',
                selected: st.jalurId == null,
                onTap: () => Navigator.of(ctx).pop(-1),
              ),
              const SizedBox(height: 8),
              ...widget.assignedJalurs.map((j) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _pickerOption(
                      ctx,
                      title: '${j.namaJalur.isNotEmpty ? j.namaJalur : "Jalur ${j.kodeJalur}"} (Kode ${j.kodeJalur})',
                      selected: st.jalurId == j.jalurId,
                      onTap: () => Navigator.of(ctx).pop(j.jalurId),
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      ref.read(caterArrearsProvider.notifier).refresh(
            jalurId: chosen == -1 ? null : chosen,
            updateJalur: true,
          );
    }
  }

  Future<void> _showYearPicker(CaterArrearsState st) async {
    final years = st.overview?.availableYears ?? const <String>[];
    final currentYear = DateTime.now().year.toString();
    final options = years.isNotEmpty ? years : [currentYear];

    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const WaterModalSheetHeader(
                icon: Icons.calendar_today_rounded,
                title: 'Filter Tahun Tunggakan',
                subtitle: 'Saring tagihan belum dibayar berdasarkan tahun.',
              ),
              _pickerOption(
                ctx,
                title: 'Semua Tahun',
                selected: st.tahun == null || st.tahun!.isEmpty,
                onTap: () => Navigator.of(ctx).pop(''),
              ),
              const SizedBox(height: 8),
              ...options.map((yr) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _pickerOption(
                      ctx,
                      title: 'Tahun $yr',
                      selected: st.tahun == yr,
                      onTap: () => Navigator.of(ctx).pop(yr),
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      ref.read(caterArrearsProvider.notifier).refresh(
            tahun: chosen.isEmpty ? null : chosen,
            updateTahun: true,
          );
    }
  }

  Future<void> _showMonthPicker(CaterArrearsState st) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const WaterModalSheetHeader(
                  icon: Icons.date_range_rounded,
                  title: 'Filter Bulan Tunggakan',
                  subtitle: 'Pilih bulan tertentu atau tampilkan seluruh bulan.',
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      _pickerOption(
                        ctx,
                        title: 'Semua Bulan',
                        selected: st.bulan == null || st.bulan!.isEmpty,
                        onTap: () => Navigator.of(ctx).pop(''),
                      ),
                      const SizedBox(height: 8),
                      ...List.generate(12, (i) {
                        final code = (i + 1).toString().padLeft(2, '0');
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _pickerOption(
                            ctx,
                            title: BillingCalculator.monthNameFull(i + 1),
                            selected: st.bulan == code,
                            onTap: () => Navigator.of(ctx).pop(code),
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
      ),
    );
    if (chosen != null && mounted) {
      ref.read(caterArrearsProvider.notifier).refresh(
            bulan: chosen.isEmpty ? null : chosen,
            updateBulan: true,
          );
    }
  }

  Widget _pickerOption(
    BuildContext ctx, {
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(ctx).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                  ),
                ),
              ),
              if (selected) Icon(Icons.check_circle_rounded, size: 18, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }

  void _openCustomerPaymentScreen(ArrearsCustomerItem c) {
    final cachedCustomers = ref.read(caterDataProvider).customers;
    CustomerItem? existing;
    for (final item in cachedCustomers) {
      if (item.id == c.id) {
        existing = item;
        break;
      }
    }

    final target = existing ??
        CustomerItem(
          id: c.id,
          nomorIdPelanggan: c.nomorIdPelanggan,
          namaLengkap: c.namaLengkap,
          alamat: c.alamat,
          jalurId: c.jalurId,
          kodeJalur: c.kodeJalur,
          namaJalur: c.namaJalur,
          golonganId: c.golonganId,
          namaGolongan: c.namaGolongan,
          stanLalu: c.tagihan.isNotEmpty ? c.tagihan.last.stanKini : 0,
          sudahDicatatPeriodeIni: false,
          jumlahTunggakan: c.jumlahTunggakan,
          totalTunggakan: c.totalTunggakan,
        );

    context.push('/payment', extra: target);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<CaterArrearsState>(caterArrearsProvider, (prev, next) {
      if (prev?.query != next.query && next.query != _searchCtrl.text.trim()) {
        _searchCtrl.text = next.query;
      }
    });
    final scheme = Theme.of(context).colorScheme;
    final st = ref.watch(caterArrearsProvider);
    final overview = st.overview;
    final customers = overview?.pelanggan ?? const <ArrearsCustomerItem>[];

    final hasFilter = st.query.isNotEmpty ||
        st.jalurId != null ||
        (st.tahun != null && st.tahun!.isNotEmpty) ||
        (st.bulan != null && st.bulan!.isEmpty == false);

    final activeJalurLabel = st.jalurId == null
        ? 'Semua Jalur'
        : widget.assignedJalurs
            .where((j) => j.jalurId == st.jalurId)
            .map((j) => j.namaJalur.isNotEmpty ? j.namaJalur : 'Kode ${j.kodeJalur}')
            .firstOrNull ??
            'Jalur';

    final activeYearLabel = (st.tahun != null && st.tahun!.isNotEmpty) ? st.tahun! : 'Tahun';
    final activeMonthLabel = (st.bulan != null && st.bulan!.isNotEmpty)
        ? BillingCalculator.monthNameShort(int.tryParse(st.bulan!) ?? 0)
        : 'Bulan';

    final topInset = MediaQuery.of(context).padding.top;

    return Column(
      children: [
        // ── SKY HORIZON TUNGGAKAN HEADER (Varian F) ──
        SkyHorizonHeader(
          roundedBottom: true,
          padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkyHorizonTopBar(
                title: 'Belum Bayar',
                subtitle: '${widget.assignedJalurs.length} Jalur Penugasan • Ceklis & Pelunasan',
                showBack: widget.showBack,
                actions: [
                  FilledButton.icon(
                    onPressed: _isExportingPdf ? null : () => _exportListPdf(st),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      backgroundColor: Colors.white,
                      foregroundColor: M3Theme.skyDeep,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    ),
                    icon: _isExportingPdf
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: M3Theme.skyDeep),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined, size: 16),
                    label: const Text('PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${overview?.totalPelangganMenunggak ?? 0} Pelanggan Belum Bayar',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          BillingCalculator.formatRupiah(overview?.totalNominalTunggakan ?? 0),
                          style: M3Theme.monoStyle(
                            context,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Pencarian ID / Nama / Alamat
              TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                style: TextStyle(color: scheme.onSurface, fontSize: 13.5),
                decoration: InputDecoration(
                  fillColor: scheme.surfaceContainerLow,
                  hintText: 'Cari ID, nama, atau alamat penunggak...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            ref.read(caterArrearsProvider.notifier).refresh(q: '');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 9),

              // Filter Chips: Jalur | Tahun | Bulan | Reset
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterPill(
                      context,
                      icon: Icons.route_rounded,
                      label: activeJalurLabel,
                      active: st.jalurId != null,
                      onTap: () => _showJalurPicker(st),
                    ),
                    const SizedBox(width: 6),
                    _filterPill(
                      context,
                      icon: Icons.calendar_today_rounded,
                      label: activeYearLabel,
                      active: st.tahun != null && st.tahun!.isNotEmpty,
                      onTap: () => _showYearPicker(st),
                    ),
                    const SizedBox(width: 6),
                    _filterPill(
                      context,
                      icon: Icons.date_range_rounded,
                      label: activeMonthLabel,
                      active: st.bulan != null && st.bulan!.isNotEmpty,
                      onTap: () => _showMonthPicker(st),
                    ),
                    if (hasFilter) ...[
                      const SizedBox(width: 6),
                      Material(
                        color: const Color(0xFF7F1D1D).withValues(alpha: 0.60),
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            _searchCtrl.clear();
                            ref.read(caterArrearsProvider.notifier).resetFilters();
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.refresh_rounded, size: 14, color: Color(0xFFFECACA)),
                                SizedBox(width: 4),
                                Text('Reset', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFFEE2E2))),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Daftar Pelanggan Menunggak
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref.read(caterArrearsProvider.notifier).refresh(),
            child: st.isLoading && overview == null
                ? const Center(child: CircularProgressIndicator())
                : st.error != null && overview == null
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          Icon(Icons.wifi_off_rounded, size: 40, color: scheme.error),
                          const SizedBox(height: 10),
                          Text(st.error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          Center(
                            child: FilledButton(
                              onPressed: () => ref.read(caterArrearsProvider.notifier).refresh(),
                              child: const Text('Coba Lagi'),
                            ),
                          ),
                        ],
                      )
                    : customers.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(24),
                            children: [
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
                                  child: Column(
                                    children: [
                                      WaterDialogIconBadge(
                                        icon: Icons.check_circle_outline_rounded,
                                        background: scheme.tertiaryContainer,
                                        foreground: scheme.onTertiaryContainer,
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'Tidak Ada Tunggakan',
                                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        hasFilter
                                            ? 'Tidak ada pelanggan menunggak yang cocok dengan filter yang dipilih.'
                                            : 'Seluruh pelanggan di jalur penugasan Anda sudah melunasi tagihan.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                            itemCount: customers.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              final c = customers[idx];
                              final periodPreview = c.tagihan
                                  .take(3)
                                  .map((b) => BillingCalculator.formatPeriode(b.periode, includeCode: false, shortMonth: true))
                                  .join(', ');
                              final moreCount = c.tagihan.length > 3 ? ' +${c.tagihan.length - 3} bln' : '';

                              return Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => _openCustomerPaymentScreen(c),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                color: scheme.errorContainer,
                                                shape: BoxShape.circle,
                                              ),
                                              alignment: Alignment.center,
                                              child: Text(
                                                _initialsFromName(c.namaLengkap),
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: scheme.onErrorContainer,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 11),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${c.nomorIdPelanggan} • ${c.namaLengkap}',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${c.namaJalur} • ${c.alamat}',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(fontSize: 11.8, color: scheme.onSurfaceVariant),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Column(
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: [
                                                Text(
                                                  BillingCalculator.formatRupiah(c.totalTunggakan),
                                                  style: M3Theme.monoStyle(
                                                    context,
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w800,
                                                    color: scheme.error,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: scheme.errorContainer,
                                                    borderRadius: BorderRadius.circular(999),
                                                  ),
                                                  child: Text(
                                                    '${c.jumlahTunggakan} Bulan',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w700,
                                                      color: scheme.onErrorContainer,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Periode: $periodPreview$moreCount',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: FilledButton.tonalIcon(
                                                onPressed: () => _openCustomerPaymentScreen(c),
                                                style: FilledButton.styleFrom(
                                                  minimumSize: const Size(0, 38),
                                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                                ),
                                                icon: const Icon(Icons.checklist_rounded, size: 17),
                                                label: const Text('Ceklis & Lunasi', style: TextStyle(fontSize: 12.5)),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            _iconAction(
                                              context,
                                              tooltip: 'Kirim Pesan WhatsApp',
                                              icon: Icons.chat_rounded,
                                              color: scheme.tertiary,
                                              onTap: () => _sendArrearsWhatsApp(c, c.tagihan),
                                            ),
                                            const SizedBox(width: 6),
                                            _iconAction(
                                              context,
                                              tooltip: 'Print Tagihan Thermal 58mm',
                                              icon: Icons.print_outlined,
                                              color: scheme.primary,
                                              onTap: () => _printArrearsNotice(c, c.tagihan),
                                            ),
                                            const SizedBox(width: 6),
                                            _iconAction(
                                              context,
                                              tooltip: 'Ekspor PDF Pelanggan',
                                              icon: Icons.picture_as_pdf_outlined,
                                              color: scheme.error,
                                              onTap: () => _exportCustomerPdf(c, c.tagihan),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ),
      ],
    );
  }

  Widget _filterPill(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final fg = active ? const Color(0xFF0959B8) : Colors.white;
    return Material(
      color: active ? Colors.white : Colors.white.withValues(alpha: 0.16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: active ? Colors.white : Colors.white.withValues(alpha: 0.28),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.8,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: fg,
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 15,
                color: fg.withValues(alpha: active ? 0.9 : 0.85),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconAction(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 18, color: color),
          ),
        ),
      ),
    );
  }
}
