import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import '../../core/network/api_client.dart';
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

  const ArrearsTabView({
    super.key,
    required this.assignedJalurs,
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
        title: 'Daftar Tunggakan Pelanggan — KP-SPAMS Tirta Tama',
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
        title: 'Tagihan Tunggakan Air — ${customer.nomorIdPelanggan} (${customer.namaLengkap})',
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
      '*KP-SPAMS TIRTA TAMA — Desa Tanjung Makmur*',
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

  void _openCustomerArrearsSheet(ArrearsCustomerItem customer) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CustomerArrearsDetailSheet(
        customer: customer,
        onPrintNotice: _printArrearsNotice,
        onSendWhatsApp: _sendArrearsWhatsApp,
        onExportPdf: _exportCustomerPdf,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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

    return Column(
      children: [
        // Sticky Control & Filter Card
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Ringkasan Tunggakan + Tombol Ekspor PDF
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${overview?.totalPelangganMenunggak ?? 0} Pelanggan • ${overview?.totalTagihanBelumBayar ?? 0} Bulan',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              BillingCalculator.formatRupiah(overview?.totalNominalTunggakan ?? 0),
                              style: M3Theme.monoStyle(
                                context,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: scheme.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _isExportingPdf ? null : () => _exportListPdf(st),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        icon: _isExportingPdf
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.picture_as_pdf_outlined, size: 17),
                        label: const Text('Ekspor PDF', style: TextStyle(fontSize: 12)),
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
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(Icons.refresh_rounded, size: 14, color: scheme.error),
                            label: Text('Reset', style: TextStyle(fontSize: 11.5, color: scheme.error)),
                            onPressed: () {
                              _searchCtrl.clear();
                              ref.read(caterArrearsProvider.notifier).resetFilters();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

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
                                  onTap: () => _openCustomerArrearsSheet(c),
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
                                                onPressed: () => _openCustomerArrearsSheet(c),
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
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: active ? scheme.primaryContainer : scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: active ? scheme.onPrimaryContainer : scheme.primary),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.8,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? scheme.onPrimaryContainer : scheme.onSurface,
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: active ? scheme.onPrimaryContainer : scheme.onSurfaceVariant),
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

/// Bottom Sheet Detail Tunggakan Pelanggan: Ceklis Beberapa Bulan Sekaligus + Batch Bayar + Print + WA + PDF.
class _CustomerArrearsDetailSheet extends ConsumerStatefulWidget {
  final ArrearsCustomerItem customer;
  final void Function(ArrearsCustomerItem, List<ArrearsBillItem>) onPrintNotice;
  final Future<void> Function(ArrearsCustomerItem, List<ArrearsBillItem>) onSendWhatsApp;
  final Future<void> Function(ArrearsCustomerItem, List<ArrearsBillItem>) onExportPdf;

  const _CustomerArrearsDetailSheet({
    required this.customer,
    required this.onPrintNotice,
    required this.onSendWhatsApp,
    required this.onExportPdf,
  });

  @override
  ConsumerState<_CustomerArrearsDetailSheet> createState() => _CustomerArrearsDetailSheetState();
}

class _CustomerArrearsDetailSheetState extends ConsumerState<_CustomerArrearsDetailSheet> {
  late Set<int> _selectedIds;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    // Default semua bulan tunggakan tercentang agar Cater bisa langsung melunasi atau mencentang sebagian
    _selectedIds = widget.customer.tagihan.map((b) => b.tagihanId).toSet();
  }

  List<ArrearsBillItem> get _selectedBills =>
      widget.customer.tagihan.where((b) => _selectedIds.contains(b.tagihanId)).toList();

  int get _selectedTotal => _selectedBills.fold<int>(0, (s, b) => s + b.totalTagihan);

  Future<void> _sendBatchReceiptWhatsApp(BatchPaymentResult res) async {
    final caterName = ref.read(caterAuthProvider).user?.name ?? 'Petugas Cater';
    final lines = <String>[
      '*BUKTI PELUNASAN TAGIHAN AIR (MULTI-BULAN)*',
      '*KP-SPAMS TIRTA TAMA — Desa Tanjung Makmur*',
      '',
      'ID Pelanggan: ${widget.customer.nomorIdPelanggan}',
      'Nama: ${widget.customer.namaLengkap}',
      'Tanggal Bayar: ${BillingCalculator.formatDateTime(res.tanggalBayar)}',
      '',
      'Rincian Periode Lunas (${res.jumlahTagihan} Bulan):',
    ];
    for (final p in res.pembayaran) {
      lines.add(
        '• ${BillingCalculator.formatPeriode(p.periode, includeCode: false, shortMonth: true)} '
        '(${p.pemakaianM3} m³) — *${BillingCalculator.formatRupiah(p.nominalBayar)}* (${p.nomorBukti})',
      );
    }
    lines.addAll([
      '',
      'Total Dibayar: *${BillingCalculator.formatRupiah(res.totalNominal)}*',
      'Status: *LUNAS* (Tunai via Petugas: $caterName)',
      '',
      'Terima kasih telah melunasi tagihan air bersih.',
    ]);

    final digits = (widget.customer.nomorTelepon ?? '').replaceAll(RegExp(r'\D'), '');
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

  void _printBatchReceipt(BatchPaymentResult res) {
    final caterName = ref.read(caterAuthProvider).user?.name ?? 'Petugas Cater';
    final text = ref.read(printerServiceProvider).buildBatchPaymentReceiptText(
          nomorIdPelanggan: widget.customer.nomorIdPelanggan,
          namaPelanggan: widget.customer.namaLengkap,
          payments: res.pembayaran
              .map((p) => (
                    periode: p.periode,
                    nomorBukti: p.nomorBukti,
                    pemakaianM3: p.pemakaianM3,
                    nominalBayar: p.nominalBayar,
                  ))
              .toList(),
          tanggalBayar: res.tanggalBayar,
          namaCater: caterName,
        );
    ref.read(printerServiceProvider).printOrSimulate(context, receiptText: text);
  }

  Future<void> _submitBatchPayment() async {
    final bills = _selectedBills;
    if (bills.isEmpty || _isSubmitting) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Center(
            child: WaterDialogIconBadge(
              icon: Icons.payments_rounded,
              background: s.primaryContainer,
              foreground: s.onPrimaryContainer,
            ),
          ),
          title: Text('Lunasi ${bills.length} Bulan Sekaligus?'),
          content: Text(
            'Pelanggan ${widget.customer.nomorIdPelanggan} (${widget.customer.namaLengkap}) akan dilunasi sebanyak ${bills.length} tagihan dengan total ${BillingCalculator.formatRupiah(_selectedTotal)}.\n\nPembayaran tunai langsung terkunci sebagai kas diterima petugas.',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Terima Tunai'),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      final batchId = const Uuid().v4();
      final res = await ref.read(apiClientProvider).submitBatchCashPayment(
            clientBatchId: batchId,
            tagihanIds: bills.map((b) => b.tagihanId).toList(),
          );
      final parsed = BatchPaymentResult.fromJson(
        Map<String, dynamic>.from(res['data'] as Map),
      );

      final periodeAktif = ref.read(caterDataProvider).periode;
      ref.read(caterArrearsProvider.notifier).refresh();
      ref.read(caterDataProvider.notifier).pullFromServer(periode: periodeAktif);
      ref.read(caterSetoranProvider.notifier).refresh(periode: periodeAktif);

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      final action = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final s = Theme.of(ctx).colorScheme;
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WaterDialogIconBadge(
                    icon: Icons.check_circle_outline_rounded,
                    background: s.tertiaryContainer,
                    foreground: s.tertiary,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${parsed.jumlahTagihan} Tagihan Lunas Disimpan',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${widget.customer.nomorIdPelanggan} • ${widget.customer.namaLengkap}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    BillingCalculator.formatRupiah(parsed.totalNominal),
                    style: M3Theme.monoStyle(ctx, fontSize: 25, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Dibayar: ${BillingCalculator.formatDateTime(parsed.tanggalBayar)}',
                    style: TextStyle(fontSize: 11.5, color: s.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(ctx).pop('whatsapp'),
                    icon: const Icon(Icons.chat_rounded, size: 18),
                    label: const Text('Kirim Bukti Lunas ke WhatsApp'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(ctx).pop('print'),
                    icon: const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Cetak Struk Thermal 58mm'),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop('close'),
                    child: const Text('Selesai'),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (!mounted) return;
      if (action == 'whatsapp') {
        await _sendBatchReceiptWhatsApp(parsed);
      } else if (action == 'print') {
        _printBatchReceipt(parsed);
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      AppToast.error(context, e.message);
      if (e.statusCode == 409) {
        ref.read(caterArrearsProvider.notifier).refresh();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      AppToast.error(context, 'Gagal melunasi tagihan: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bills = widget.customer.tagihan;
    final allSelected = _selectedIds.length == bills.length && bills.isNotEmpty;
    final selectedBills = _selectedBills;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WaterModalSheetHeader(
                    icon: Icons.checklist_rounded,
                    iconBg: scheme.errorContainer,
                    iconColor: scheme.onErrorContainer,
                    title: '${widget.customer.nomorIdPelanggan} • ${widget.customer.namaLengkap}',
                    subtitle: '${widget.customer.namaJalur} • ${widget.customer.alamat}',
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_selectedIds.length} dari ${bills.length} bulan dipilih',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: scheme.onSurface),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            if (allSelected) {
                              _selectedIds = {};
                            } else {
                              _selectedIds = bills.map((b) => b.tagihanId).toSet();
                            }
                          });
                        },
                        child: Text(allSelected ? 'Hapus Pilihan' : 'Pilih Semua'),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Daftar Ceklis Tagihan Bulanan
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                itemCount: bills.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, idx) {
                  final b = bills[idx];
                  final checked = _selectedIds.contains(b.tagihanId);
                  return Material(
                    color: checked ? scheme.primaryContainer.withValues(alpha: 0.45) : scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() {
                          if (checked) {
                            _selectedIds.remove(b.tagihanId);
                          } else {
                            _selectedIds.add(b.tagihanId);
                          }
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: checked ? scheme.primary : scheme.outlineVariant,
                            width: checked ? 1.4 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: checked,
                              onChanged: (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedIds.add(b.tagihanId);
                                  } else {
                                    _selectedIds.remove(b.tagihanId);
                                  }
                                });
                              },
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    BillingCalculator.formatPeriode(b.periode, includeCode: false),
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${b.stanLalu} → ${b.stanKini} m³ (${b.pemakaianM3} m³)',
                                    style: M3Theme.monoStyle(
                                      context,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (b.tanggalBaca != null && b.tanggalBaca!.isNotEmpty)
                                    Text(
                                      'Dicatat: ${BillingCalculator.formatDateTime(b.tanggalBaca)}',
                                      style: TextStyle(fontSize: 10.8, color: scheme.onSurfaceVariant),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              BillingCalculator.formatRupiah(b.totalTagihan),
                              style: M3Theme.monoStyle(
                                context,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: scheme.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Sticky Bottom Bar: Total Dipilih + Lunasi + Print + WA + PDF
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Dipilih (${selectedBills.length} Bln)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
                      ),
                      Text(
                        BillingCalculator.formatRupiah(_selectedTotal),
                        style: M3Theme.monoStyle(context, fontSize: 18, fontWeight: FontWeight.w800, color: scheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: selectedBills.isEmpty || _isSubmitting ? null : _submitBatchPayment,
                          icon: _isSubmitting
                              ? SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onPrimary),
                                )
                              : const Icon(Icons.payments_rounded, size: 18),
                          label: Text(_isSubmitting ? 'Menyimpan...' : 'Lunasi Dipilih'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Print Tagihan Thermal 58mm',
                        child: OutlinedButton(
                          onPressed: selectedBills.isEmpty
                              ? null
                              : () => widget.onPrintNotice(widget.customer, selectedBills),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(46, 48),
                            padding: EdgeInsets.zero,
                          ),
                          child: const Icon(Icons.print_outlined, size: 20),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: 'Kirim Pesan WhatsApp',
                        child: OutlinedButton(
                          onPressed: selectedBills.isEmpty
                              ? null
                              : () => widget.onSendWhatsApp(widget.customer, selectedBills),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(46, 48),
                            padding: EdgeInsets.zero,
                          ),
                          child: Icon(Icons.chat_rounded, size: 20, color: scheme.tertiary),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: 'Ekspor PDF Tagihan',
                        child: OutlinedButton(
                          onPressed: selectedBills.isEmpty
                              ? null
                              : () => widget.onExportPdf(widget.customer, selectedBills),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(46, 48),
                            padding: EdgeInsets.zero,
                          ),
                          child: Icon(Icons.picture_as_pdf_outlined, size: 20, color: scheme.error),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
