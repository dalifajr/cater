import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/billing_calculator.dart';
import '../../../core/theme/m3_theme.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/smooth_swipe_tab_pager.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../widgets/note_template_chips.dart';
import '../../../data/models/cater_models.dart';
import '../../providers/cater_providers.dart';
import '../meter_reading_screen.dart';

/// Laman Khusus Detail Kewajiban Setoran Cater untuk Bendahara (Poin #7):
/// - Filter Tahun & Periode seragam (SkyFilterPill)
/// - Tombol utama Verifikasi Terima Setoran (FIFO) dengan kalkulator selisih langsung
/// - 2 Tab Swipe halus: Pelunasan Cash Pelanggan & Riwayat Setoran
class BendaharaSetoranDetailScreen extends ConsumerStatefulWidget {
  final int caterId;
  final String? initialName;

  const BendaharaSetoranDetailScreen({
    super.key,
    required this.caterId,
    this.initialName,
  });

  @override
  ConsumerState<BendaharaSetoranDetailScreen> createState() =>
      _BendaharaSetoranDetailScreenState();
}

class _BendaharaSetoranDetailScreenState
    extends ConsumerState<BendaharaSetoranDetailScreen> {
  bool _loading = true;
  bool _canAdjustDirect = false;
  int _activeTab = 0; // 0 = Pelunasan Cash, 1 = Riwayat Setoran
  String? _selectedYear;
  String? _selectedPeriode;
  Map<String, dynamic> _cater = const {};
  Map<String, dynamic> _summary = const {};
  List<String> _availableYears = const [];
  List<String> _availablePeriodes = const [];
  List<Map<String, dynamic>> _cashPayments = const [];
  List<Map<String, dynamic>> _riwayatSetoran = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final params = <String, dynamic>{};
      if (_selectedYear != null && _selectedYear!.isNotEmpty) {
        params['tahun'] = _selectedYear;
      }
      if (_selectedPeriode != null && _selectedPeriode!.isNotEmpty) {
        params['periode'] = _selectedPeriode;
      }
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/bendahara/setoran/${widget.caterId}/detail',
            queryParameters: params.isEmpty ? null : params,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _canAdjustDirect = data['can_adjust_setoran_direct'] == true ||
            (ref.read(caterAuthProvider).user?.canAdjustSetoranDirect ?? false);
        _cater = data['cater'] is Map
            ? Map<String, dynamic>.from(data['cater'] as Map)
            : const {};
        _summary = data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : const {};
        _availableYears = ((data['available_years'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        _availablePeriodes = ((data['available_periodes'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        _cashPayments = _mapList(data['pembayaran_cash']);
        _riwayatSetoran = _mapList(data['riwayat_setoran']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _pickYear() async {
    final chosen = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.calendar_today_rounded,
      title: 'Filter Tahun Setoran',
      options: [
        const SkySelectorOption(value: '', label: 'Semua Tahun'),
        ..._availableYears.map(
          (y) => SkySelectorOption(value: y, label: 'Tahun $y'),
        ),
      ],
      selectedValue: _selectedYear ?? '',
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _selectedYear = chosen.isEmpty ? null : chosen;
      if (_selectedYear != null &&
          _selectedPeriode != null &&
          !_selectedPeriode!.startsWith('$_selectedYear-')) {
        _selectedPeriode = null;
      }
    });
    await _load();
  }

  Future<void> _pickPeriode() async {
    final scoped = _selectedYear == null
        ? _availablePeriodes
        : _availablePeriodes
            .where((p) => p.startsWith('$_selectedYear-'))
            .toList();
    final chosen = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.calendar_month_rounded,
      title: 'Filter Periode Bulan',
      options: [
        const SkySelectorOption(value: '', label: 'Semua Periode'),
        ...scoped.map(
          (p) => SkySelectorOption(
            value: p,
            label: BillingCalculator.formatPeriode(p),
          ),
        ),
      ],
      selectedValue: _selectedPeriode ?? '',
    );
    if (chosen == null || !mounted) return;
    setState(() => _selectedPeriode = chosen.isEmpty ? null : chosen);
    await _load();
  }

  Future<void> _openVerifySheet() async {
    final totalSisa =
        (_summary['total_sisa_belum_disetor'] as num? ?? 0).toInt();
    final nomCtrl =
        TextEditingController(text: totalSisa > 0 ? '$totalSisa' : '');
    final noteCtrl = TextEditingController();

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final scheme = Theme.of(ctx).colorScheme;
          final inputNom =
              int.tryParse(nomCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
          final selisih = inputNom - totalSisa;
          final String diffLabel;
          final Color diffBg;
          final Color diffFg;
          if (inputNom <= 0) {
            diffLabel = 'Masukkan nominal uang fisik diterima';
            diffBg = scheme.surfaceContainer;
            diffFg = scheme.onSurfaceVariant;
          } else if (selisih == 0) {
            diffLabel = 'Cocok 100% (Lunas)';
            diffBg = scheme.tertiaryContainer;
            diffFg = scheme.onTertiaryContainer;
          } else if (selisih < 0) {
            diffLabel =
                'Setoran Sebagian (Sisa ${BillingCalculator.formatRupiah(selisih.abs())})';
            diffBg = M3Theme.warningBg(ctx);
            diffFg = M3Theme.warningFg(ctx);
          } else {
            diffLabel =
                'Melebihi kewajiban (+${BillingCalculator.formatRupiah(selisih)})';
            diffBg = scheme.errorContainer;
            diffFg = scheme.onErrorContainer;
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 18,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WaterModalSheetHeader(
                    icon: Icons.verified_rounded,
                    title: 'Verifikasi Terima Setoran (FIFO)',
                    subtitle:
                        '${_cater['name'] ?? widget.initialName ?? 'Cater'} • Kewajiban ${BillingCalculator.formatRupiah(totalSisa)}',
                  ),
                  TextField(
                    controller: nomCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setD(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Nominal Uang Fisik Diterima (Rp)',
                      prefixText: 'Rp ',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: diffBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      diffLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: diffFg,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  NoteTemplateChips(
                    controller: noteCtrl,
                    templates: const [
                      'Setoran penuh sesuai catatan sistem',
                      'Setoran sebagian, sisa menyusul',
                      'Uang fisik diterima lengkap di kantor',
                      'Titipan sebagian kas periode berjalan',
                    ],
                  ),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (wajib jika setor sebagian)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () {
                      final val = int.tryParse(nomCtrl.text.trim()) ?? 0;
                      if (val <= 0) {
                        AppToast.warning(
                            ctx, 'Masukkan nominal uang fisik yang valid.');
                        return;
                      }
                      if (val < totalSisa && noteCtrl.text.trim().isEmpty) {
                        AppToast.warning(
                            ctx, 'Setoran sebagian wajib mengisi catatan.');
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Simpan Verifikasi Setoran'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/bendahara/setoran/${widget.caterId}/verify',
        data: {
          'nominal_fisik': int.parse(nomCtrl.text.trim()),
          'catatan': noteCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Setoran berhasil dicatat.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _openReportVoidDialog(Map<String, dynamic> setoran) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ajukan Pembatalan ${setoran['kode_setoran']}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NoteTemplateChips(
              controller: reasonCtrl,
              templates: const [
                'Selisih hitung uang tunai fisik',
                'Salah nominal saat input setoran',
                'Salah pilih akun petugas penerima',
                'Revisi sesuai bukti serah terima',
              ],
            ),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Alasan salah setor (min 5 karakter)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (reasonCtrl.text.trim().length < 5) {
                AppToast.warning(ctx, 'Alasan minimal 5 karakter.');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Kirim ke Pimpinan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/bendahara/setoran/${setoran['id']}/report-error',
        data: {'alasan_koreksi': reasonCtrl.text.trim()},
      );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Pengajuan pembatalan dikirim ke Pimpinan.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _openAdjustNominalSheet(Map<String, dynamic> setoran) async {
    final currentNom = (setoran['nominal_fisik'] as num? ?? 0).toInt();
    final nomCtrl = TextEditingController(text: '$currentNom');
    final noteCtrl = TextEditingController(
      text: (setoran['catatan'] ?? '').toString(),
    );

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WaterModalSheetHeader(
                icon: Icons.edit_rounded,
                title: 'Ubah Nominal Setoran',
                subtitle:
                    '${setoran['kode_setoran']} • Sebelumnya ${BillingCalculator.formatRupiah(currentNom)}',
              ),
              TextField(
                controller: nomCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nominal Fisik Baru (Rp)',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Alasan / Catatan Perubahan *',
                  hintText: 'Contoh: Salah ketik angka setoran fisik...',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  final parsed = int.tryParse(
                    nomCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                  );
                  if (parsed == null || parsed <= 0) {
                    AppToast.warning(ctx, 'Masukkan nominal baru yang valid.');
                    return;
                  }
                  if (noteCtrl.text.trim().length < 3) {
                    AppToast.warning(ctx, 'Catatan perubahan minimal 3 karakter.');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan Perubahan Nominal'),
              ),
            ],
          ),
        ),
      ),
    );
    final newNom = int.tryParse(
          nomCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
        ) ??
        0;
    final note = noteCtrl.text.trim();
    nomCtrl.dispose();
    noteCtrl.dispose();
    if (ok != true || !mounted) return;

    try {
      final res = await ref.read(apiClientProvider).adjustSetoran(
            setoranId: (setoran['id'] as num).toInt(),
            nominalFisik: newNom,
            catatan: note,
          );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Nominal setoran diperbarui.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  void _openCashPaymentCaterDetail(Map<String, dynamic> p) {
    final pelangganId = (p['pelanggan_id'] as num?)?.toInt();
    if (pelangganId == null || pelangganId <= 0) return;

    final periode = (p['periode'] ?? '').toString();
    final stanLalu = (p['stan_lalu'] as num? ?? 0).toInt();
    final stanKini = (p['stan_kini'] as num? ?? 0).toInt();
    final pemakaian = (p['pemakaian_m3'] as num? ?? 0).toInt();
    final totalTagihan =
        (p['total_tagihan'] as num? ?? p['nominal_bayar'] as num? ?? 0).toInt();

    final summary = RecordedReadingSummary(
      readingId: (p['reading_id'] as num?)?.toInt(),
      stanLalu: stanLalu,
      stanKini: stanKini,
      pemakaianM3: pemakaian,
      biayaPemakaian: (p['biaya_pemakaian'] as num? ?? 0).toInt(),
      biayaAbodemen: (p['biaya_abodemen'] as num? ?? 0).toInt(),
      totalTagihan: totalTagihan,
      statusTagihan: (p['status_tagihan'] ?? 'lunas').toString(),
      tanggalBaca: p['tanggal_baca']?.toString(),
      caterName: p['cater_name']?.toString(),
      kanalBayar: (p['kanal_bayar'] ?? 'tunai_cater').toString(),
      tanggalBayar: p['tanggal_bayar']?.toString(),
      photoUrl: p['photo_url']?.toString(),
    );

    final customer = CustomerItem(
      id: pelangganId,
      nomorIdPelanggan: (p['nomor_id_pelanggan'] ?? '-').toString(),
      namaLengkap: (p['nama_pelanggan'] ?? '-').toString(),
      alamat: (p['alamat'] ?? '-').toString(),
      jalurId: (p['jalur_id'] as num? ?? 0).toInt(),
      kodeJalur: (p['kode_jalur'] ?? '').toString(),
      namaJalur: (p['nama_jalur'] ?? '-').toString(),
      golonganId: (p['golongan_id'] as num? ?? 0).toInt(),
      namaGolongan: (p['nama_golongan'] ?? '-').toString(),
      stanLalu: stanLalu,
      sudahDicatatPeriodeIni: true,
      catatanPeriodeIni: summary,
      jumlahTunggakan: 0,
      totalTunggakan: 0,
    );

    context.push(
      '/reading',
      extra: MeterReadingArgs(
        customer: customer,
        periodeOverride: periode.isNotEmpty && periode != '-' ? periode : null,
        fromBendaharaSetoran: true,
      ),
    );
  }

  void _showSetoranDetailSheet(Map<String, dynamic> r) {
    final alokasi = _mapList(r['alokasi']);
    final revStatus = r['koreksi_status']?.toString();
    final revAlasan = (r['koreksi_alasan'] ?? '').toString().trim();
    final revCatatan = (r['koreksi_catatan_pimpinan'] ?? '').toString().trim();
    final isVoid = r['status'] == 'dibatalkan';
    final isPendingRev = revStatus == 'menunggu';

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
                WaterModalSheetHeader(
                  icon: Icons.receipt_long_rounded,
                  title: (r['kode_setoran'] ?? 'Detail Setoran').toString(),
                  subtitle:
                      'Diterima ${r['bendahara_name'] ?? '-'} • ${BillingCalculator.formatDateTime(r['tanggal_serah_terima']?.toString())}',
                  trailing: SkyStatusPill(status: r['status']?.toString()),
                ),
                if (revStatus != null && revStatus.isNotEmpty) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: isPendingRev
                          ? M3Theme.warningBg(ctx)
                          : (revStatus == 'disetujui'
                              ? scheme.tertiaryContainer
                              : scheme.errorContainer),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          switch (revStatus) {
                            'menunggu' => 'Diajukan Revisi (Menunggu ACC Pimpinan)',
                            'disetujui' => 'Revisi Setoran Disetujui Pimpinan',
                            'ditolak' => 'Pengajuan Revisi Ditolak Pimpinan',
                            _ => 'Status Revisi: $revStatus',
                          },
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: isPendingRev
                                ? M3Theme.warningFg(ctx)
                                : (revStatus == 'disetujui'
                                    ? scheme.onTertiaryContainer
                                    : scheme.onErrorContainer),
                          ),
                        ),
                        if (revAlasan.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Alasan: $revAlasan',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isPendingRev
                                  ? M3Theme.warningFg(ctx)
                                  : (revStatus == 'disetujui'
                                      ? scheme.onTertiaryContainer
                                      : scheme.onErrorContainer),
                            ),
                          ),
                        ],
                        if (revCatatan.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Catatan Pimpinan: $revCatatan',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isPendingRev
                                  ? M3Theme.warningFg(ctx)
                                  : (revStatus == 'disetujui'
                                      ? scheme.onTertiaryContainer
                                      : scheme.onErrorContainer),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                SkyKeyValueCard(
                  items: [
                    SkyKeyValueItem(
                      label: 'Nominal Fisik Disetor',
                      value: BillingCalculator.formatRupiah(
                        (r['nominal_fisik'] as num? ?? 0).toInt(),
                      ),
                      mono: true,
                      valueColor: scheme.tertiary,
                    ),
                    SkyKeyValueItem(
                      label: 'Sisa Sebelum Setor',
                      value: BillingCalculator.formatRupiah(
                        (r['sisa_sebelum'] as num? ?? 0).toInt(),
                      ),
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Sisa Sesudah Setor',
                      value: BillingCalculator.formatRupiah(
                        (r['sisa_sesudah'] as num? ?? 0).toInt(),
                      ),
                      mono: true,
                    ),
                    if ((r['catatan'] ?? '').toString().trim().isNotEmpty)
                      SkyKeyValueItem(
                        label: 'Catatan',
                        value: (r['catatan'] ?? '').toString(),
                      ),
                  ],
                ),
                if (alokasi.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Alokasi FIFO (${alokasi.length} Periode)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: alokasi
                        .map((a) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${a['periode']}: ${BillingCalculator.formatRupiah((a['nominal_dialokasikan'] as num? ?? 0).toInt())}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                ],
                if (!isVoid) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (_canAdjustDirect) ...[
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _openAdjustNominalSheet(r);
                            },
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            label: const Text('Ubah Nominal'),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isPendingRev
                              ? null
                              : () {
                                  Navigator.of(ctx).pop();
                                  _openReportVoidDialog(r);
                                },
                          icon: const Icon(Icons.flag_outlined, size: 17),
                          label: Text(
                            isPendingRev
                                ? 'Revisi Menunggu'
                                : 'Ajukan Salah Setor',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = (_cater['name'] ?? widget.initialName ?? 'Petugas Cater').toString();
    final jalurs = ((_cater['jalur_labels'] as List?) ?? const [])
        .map((e) => e.toString())
        .join(', ');
    final sisaTotal =
        (_summary['total_sisa_belum_disetor'] as num? ?? 0).toInt();
    final sisaIni = (_summary['sisa_periode_ini'] as num? ?? 0).toInt();
    final sisaLalu =
        (_summary['sisa_periode_sebelumnya'] as num? ?? 0).toInt();

    return SkyHorizonPageShell(
      title: name,
      subtitle: jalurs.isNotEmpty ? jalurs : 'Detail Kewajiban Setoran Cater',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Kewajiban Belum Disetor',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      BillingCalculator.formatRupiah(sisaTotal),
                      style: M3Theme.monoStyle(
                        context,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Periode ini ${BillingCalculator.formatRupiah(sisaIni)} • Sebelumnya ${BillingCalculator.formatRupiah(sisaLalu)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.84),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SkyFilterPill(
                  icon: Icons.calendar_today_rounded,
                  label: _selectedYear != null
                      ? 'Tahun $_selectedYear'
                      : 'Semua Tahun',
                  active: _selectedYear != null,
                  onTap: _availableYears.isEmpty ? null : _pickYear,
                ),
                const SizedBox(width: 8),
                SkyFilterPill(
                  icon: Icons.calendar_month_rounded,
                  label: _selectedPeriode != null
                      ? BillingCalculator.formatPeriode(
                          _selectedPeriode!,
                          includeCode: false,
                          shortMonth: true,
                        )
                      : 'Semua Periode',
                  active: _selectedPeriode != null,
                  onTap: _availablePeriodes.isEmpty ? null : _pickPeriode,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: FilledButton.icon(
            onPressed: (!_loading && sisaTotal > 0) ? _openVerifySheet : null,
            icon: const Icon(Icons.verified_rounded),
            label: Text(
              sisaTotal > 0
                  ? 'Verifikasi Terima Setoran (FIFO)'
                  : 'Semua Kewajiban Setoran Lunas',
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SmoothSwipeTabPager(
                selectedIndex: _activeTab,
                leftLabel: 'Pelunasan Cash (${_cashPayments.length})',
                rightLabel: 'Riwayat Setoran (${_riwayatSetoran.length})',
                onIndexChanged: (idx) => setState(() => _activeTab = idx),
                leftPage: RefreshIndicator(
                  onRefresh: _load,
                  child: _cashPayments.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(20),
                          children: const [
                            Card(
                              child: Padding(
                                padding: EdgeInsets.all(20),
                                child: Text(
                                  'Belum ada pembayaran tunai pelanggan pada filter ini.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: _cashPayments.length,
                          itemBuilder: (_, idx) {
                            final p = _cashPayments[idx];
                            final cov = (p['coverage_status'] ?? 'belum').toString();
                            final nominal =
                                (p['nominal_bayar'] as num? ?? 0).toInt();
                            final covered =
                                (p['nominal_tercukupi'] as num? ?? 0).toInt();
                            final sisaCov =
                                (p['sisa_belum_tercukupi'] as num? ?? 0).toInt();
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: p['pelanggan_id'] != null
                                    ? () => _openCashPaymentCaterDetail(p)
                                    : null,
                                child: Padding(
                                  padding: const EdgeInsets.all(13),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${p['nomor_id_pelanggan']} • ${p['nama_pelanggan']}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            BillingCalculator.formatRupiah(
                                                nominal),
                                            style: M3Theme.monoStyle(
                                              context,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: scheme.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${BillingCalculator.formatPeriode(p['periode'].toString(), includeCode: false)} • ${p['nomor_bukti']}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          SkyStatusPill(status: cov),
                                        ],
                                      ),
                                      if (cov == 'sebagian') ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'Tercukupi ${BillingCalculator.formatRupiah(covered)} • Sisa ${BillingCalculator.formatRupiah(sisaCov)}',
                                          style: TextStyle(
                                            fontSize: 11.2,
                                            fontWeight: FontWeight.w700,
                                            color: M3Theme.warningFg(context),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // Tab 2: Riwayat Setoran Cater
                rightPage: RefreshIndicator(
                  onRefresh: _load,
                  child: _riwayatSetoran.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(20),
                          children: const [
                            Card(
                              child: Padding(
                                padding: EdgeInsets.all(20),
                                child: Text(
                                  'Belum ada riwayat setoran pada filter ini.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                          itemCount: _riwayatSetoran.length,
                          itemBuilder: (_, idx) {
                            final r = _riwayatSetoran[idx];
                            final revStatus = r['koreksi_status']?.toString();
                            final String? revLabel = switch (revStatus) {
                              'menunggu' => 'Diajukan Revisi',
                              'disetujui' => 'Revisi Disetujui',
                              'ditolak' => 'Revisi Ditolak',
                              _ => null,
                            };
                            final isVoid = r['status'] == 'dibatalkan';
                            return Card(
                              margin: const EdgeInsets.only(bottom: 7),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _showSetoranDetailSheet(r),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 5,
                                              runSpacing: 4,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  (r['kode_setoran'] ?? '-')
                                                      .toString(),
                                                  style: M3Theme.monoStyle(
                                                    context,
                                                    fontSize: 12.2,
                                                    fontWeight: FontWeight.w800,
                                                    color: scheme.primary,
                                                  ),
                                                ),
                                                SkyStatusPill(
                                                  status:
                                                      r['status']?.toString(),
                                                ),
                                                if (revLabel != null)
                                                  SkyStatusPill(
                                                    status: revStatus ==
                                                            'menunggu'
                                                        ? 'butuh_tinjauan'
                                                        : revStatus,
                                                    labelOverride: revLabel,
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${BillingCalculator.formatDateTime(r['tanggal_serah_terima']?.toString(), withTime: false)} • ${r['bendahara_name'] ?? '-'}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.2,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            BillingCalculator.formatRupiah(
                                              (r['nominal_fisik'] as num? ?? 0)
                                                  .toInt(),
                                            ),
                                            style: M3Theme.monoStyle(
                                              context,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: isVoid
                                                  ? scheme.onSurfaceVariant
                                                  : scheme.tertiary,
                                            ),
                                          ),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 16,
                                            color: scheme.onSurfaceVariant,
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
            ),
    );
  }
}

/// Laman Detail Tunggakan Pelanggan untuk Bendahara (Poin #9):
/// - Menampilkan daftar bulan menunggak milik 1 pelanggan dengan ceklis multi-bulan
/// - Melunasi 1 atau beberapa bulan sekaligus via Tunai Kantor (batch) + pengingat WA
class BendaharaTunggakanDetailScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> customerGroup;

  const BendaharaTunggakanDetailScreen({
    super.key,
    required this.customerGroup,
  });

  @override
  ConsumerState<BendaharaTunggakanDetailScreen> createState() =>
      _BendaharaTunggakanDetailScreenState();
}

class _BendaharaTunggakanDetailScreenState
    extends ConsumerState<BendaharaTunggakanDetailScreen> {
  final Set<int> _selectedBillIds = <int>{};
  late List<Map<String, dynamic>> _bills;
  bool _submitting = false;
  bool _actionBusy = false;
  late String _pelangganStatus;
  Map<String, dynamic>? _pendingDisconnectReq;

  @override
  void initState() {
    super.initState();
    _pelangganStatus =
        (widget.customerGroup['pelanggan_status'] ?? 'aktif').toString();
    _pendingDisconnectReq =
        widget.customerGroup['pending_disconnect_request'] is Map
            ? Map<String, dynamic>.from(
                widget.customerGroup['pending_disconnect_request'] as Map,
              )
            : null;
    _bills = ((widget.customerGroup['bills'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    // Default ceklis semua bulan menunggak pelanggan ini
    for (final b in _bills) {
      final id = (b['id'] as num?)?.toInt();
      if (id != null) _selectedBillIds.add(id);
    }
  }

  Future<void> _requestDisconnect() async {
    final pelangganId = (widget.customerGroup['pelanggan_id'] as num?)?.toInt();
    if (pelangganId == null || _actionBusy) return;
    final alasanCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const WaterDialogIconBadge(icon: Icons.power_off_rounded),
        title: const Text('Ajukan Pemutusan Sementara?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Permohonan pemutusan sambungan sementara untuk ${widget.customerGroup['nama_lengkap']} akan dikirim ke Admin & Pimpinan.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: alasanCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Catatan Pengajuan (opsional)',
                hintText: 'Contoh: Sudah diberi peringatan ke-3...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ajukan Pemutusan'),
          ),
        ],
      ),
    );
    final alasan = alasanCtrl.text.trim();
    alasanCtrl.dispose();
    if (ok != true || !mounted) return;
    setState(() => _actionBusy = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .requestDisconnect(pelangganId, alasan: alasan);
      if (!mounted) return;
      setState(() {
        _pendingDisconnectReq = {
          'status': 'menunggu',
          'alasan_koreksi': alasan,
        };
      });
      AppToast.success(
        context,
        (res['message'] ?? 'Pengajuan pemutusan dikirim.').toString(),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _changeCustomerStatus() async {
    final pelangganId = (widget.customerGroup['pelanggan_id'] as num?)?.toInt();
    if (pelangganId == null || _actionBusy) return;
    final chosen = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.manage_accounts_rounded,
      title: 'Ubah Status Pelanggan',
      subtitle:
          '${widget.customerGroup['nomor_id_pelanggan']} • ${widget.customerGroup['nama_lengkap']}',
      options: const [
        SkySelectorOption(
          value: 'putus_sementara',
          label: 'Putus Sementara',
          subtitle: 'Hentikan layanan air sementara sampai tunggakan dilunasi',
          icon: Icons.power_off_rounded,
        ),
        SkySelectorOption(
          value: 'nonaktif',
          label: 'Nonaktif',
          subtitle: 'Nonaktifkan pelanggan dari daftar tagihan aktif',
          icon: Icons.block_rounded,
        ),
        SkySelectorOption(
          value: 'aktif',
          label: 'Aktif Kembali',
          subtitle: 'Aktifkan kembali sambungan pelanggan',
          icon: Icons.check_circle_outline_rounded,
        ),
      ],
      selectedValue: _pelangganStatus,
    );
    if (chosen == null || chosen == _pelangganStatus || !mounted) return;
    setState(() => _actionBusy = true);
    try {
      final res = await ref.read(apiClientProvider).updatePelangganStatus(
            pelangganId: pelangganId,
            status: chosen,
            alasan: 'Tindak lanjut tunggakan >= 3 bulan berturut-turut',
          );
      if (!mounted) return;
      setState(() => _pelangganStatus = chosen);
      AppToast.success(
        context,
        (res['message'] ?? 'Status pelanggan berhasil diubah.').toString(),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  int get _selectedTotal {
    var sum = 0;
    for (final b in _bills) {
      final id = (b['id'] as num?)?.toInt();
      if (id != null && _selectedBillIds.contains(id)) {
        sum += (b['total_tagihan'] as num? ?? 0).toInt();
      }
    }
    return sum;
  }

  Future<void> _paySelected() async {
    if (_selectedBillIds.isEmpty) {
      AppToast.warning(context, 'Pilih minimal 1 bulan tagihan.');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const WaterDialogIconBadge(icon: Icons.payments_rounded),
        title: const Text('Lunasi Tagihan Terpilih?'),
        content: Text(
          'Catat ${_selectedBillIds.length} bulan tagihan senilai ${BillingCalculator.formatRupiah(_selectedTotal)} sebagai LUNAS & MASUK KAS Bendahara?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Lunasi'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/bendahara/payments/batch',
        data: {'tagihan_ids': _selectedBillIds.toList()},
      );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Tagihan berhasil dilunasi.').toString(),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sendWhatsAppReminder() async {
    final rawPhone = (widget.customerGroup['nomor_telepon'] ?? '').toString();
    final digits = rawPhone.replaceAll(RegExp(r'\D+'), '');
    if (digits.length < 9) {
      AppToast.warning(context, 'Pelanggan belum memiliki nomor WhatsApp valid.');
      return;
    }
    final waPhone = digits.startsWith('0')
        ? '62${digits.substring(1)}'
        : (digits.startsWith('62') ? digits : '62$digits');
    final nama = (widget.customerGroup['nama_lengkap'] ?? '-').toString();
    final nomorId = (widget.customerGroup['nomor_id_pelanggan'] ?? '-').toString();
    final bulanList = _bills
        .map((b) =>
            '- ${BillingCalculator.formatPeriode(b['periode'].toString(), includeCode: false)}: ${BillingCalculator.formatRupiah((b['total_tagihan'] as num? ?? 0).toInt())}')
        .join('\n');
    final total = _bills.fold<int>(
        0, (s, b) => s + (b['total_tagihan'] as num? ?? 0).toInt());
    final msg = 'Yth. Bapak/Ibu $nama (ID $nomorId),\n\n'
        'Berikut rincian tagihan air bersih KP-SPAMS Tirta Tama yang belum terbayar:\n'
        '$bulanList\n\n'
        'Total: ${BillingCalculator.formatRupiah(total)}\n'
        'Pembayaran dapat dilakukan di Kantor Bendahara, melalui Petugas Cater, atau online di https://cater.belajaridn.com\n\n'
        'Terima kasih.';
    final uri = Uri.parse(
        'https://wa.me/$waPhone?text=${Uri.encodeComponent(msg)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = widget.customerGroup;
    final allSelected =
        _bills.isNotEmpty && _selectedBillIds.length == _bills.length;

    return SkyHorizonPageShell(
      title: (p['nama_lengkap'] ?? 'Tunggakan Pelanggan').toString(),
      subtitle:
          'ID ${p['nomor_id_pelanggan']} • ${p['nama_jalur'] ?? '-'} • ${_bills.length} bulan',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.chat_outlined,
          tooltip: 'Kirim Pengingat WhatsApp',
          onPressed: _sendWhatsAppReminder,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.person_search_rounded,
          tooltip: 'Buka Riwayat Lengkap Pelanggan',
          onPressed: p['pelanggan_id'] != null
              ? () => context.push('/bendahara/pelanggan/${p['pelanggan_id']}')
              : null,
        ),
      ],
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_selectedBillIds.length} bulan dipilih',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      BillingCalculator.formatRupiah(_selectedTotal),
                      style: M3Theme.monoStyle(
                        context,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: (_submitting || _selectedBillIds.isEmpty)
                    ? null
                    : _paySelected,
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.payments_rounded),
                label: const Text('Lunasi Tunai'),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Builder(
            builder: (bCtx) {
              final consecutive =
                  (p['consecutive_unpaid_months'] as num? ?? 0).toInt();
              final needsAction =
                  (p['needs_action'] == true || consecutive >= 3) &&
                      _pelangganStatus == 'aktif';
              final user = ref.watch(caterAuthProvider).user;
              final canDirectUpdate =
                  user != null && (user.isAdmin || user.isPimpinan);

              if (!needsAction && _pelangganStatus == 'aktif') {
                return const SizedBox.shrink();
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.errorContainer.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: scheme.error.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: scheme.onErrorContainer,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _pelangganStatus == 'aktif'
                                ? 'Butuh Tindakan ($consecutive Bulan Berturut-turut)'
                                : 'Status Pelanggan: ${SkyStatusLabels.format(_pelangganStatus)}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _pelangganStatus == 'aktif'
                          ? (canDirectUpdate
                              ? 'Pelanggan menunggak minimal 3 bulan berturut-turut. Anda dapat mengubah status sambungan langsung menjadi Putus Sementara.'
                              : 'Pelanggan menunggak minimal 3 bulan berturut-turut. Ajukan pemutusan sementara kepada Admin/Pimpinan.')
                          : 'Sambungan pelanggan saat ini berstatus ${SkyStatusLabels.format(_pelangganStatus)}.',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (canDirectUpdate)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
                        ),
                        onPressed: _actionBusy ? null : _changeCustomerStatus,
                        icon: const Icon(Icons.power_off_rounded, size: 18),
                        label: const Text('Ubah Status'),
                      )
                    else if (_pelangganStatus == 'aktif' &&
                        _pendingDisconnectReq != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: M3Theme.warningBg(bCtx),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Menunggu Persetujuan Pemutusan dari Pimpinan / Admin',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.8,
                            fontWeight: FontWeight.w700,
                            color: M3Theme.warningFg(bCtx),
                          ),
                        ),
                      )
                    else if (_pelangganStatus == 'aktif')
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
                        ),
                        onPressed: _actionBusy ? null : _requestDisconnect,
                        icon: const Icon(Icons.report_outlined, size: 18),
                        label: const Text('Ajukan Pemutusan'),
                      ),
                  ],
                ),
              );
            },
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Rincian Bulan Tunggakan (${_bills.length} Bulan)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    if (allSelected) {
                      _selectedBillIds.clear();
                    } else {
                      for (final b in _bills) {
                        final id = (b['id'] as num?)?.toInt();
                        if (id != null) _selectedBillIds.add(id);
                      }
                    }
                  });
                },
                child: Text(allSelected ? 'Batal Semua' : 'Pilih Semua'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ..._bills.map((b) {
            final id = (b['id'] as num).toInt();
            final checked = _selectedBillIds.contains(id);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: CheckboxListTile(
                value: checked,
                onChanged: (v) {
                  setState(() {
                    if (v == true) {
                      _selectedBillIds.add(id);
                    } else {
                      _selectedBillIds.remove(id);
                    }
                  });
                },
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        BillingCalculator.formatPeriode(b['periode'].toString()),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Text(
                      BillingCalculator.formatRupiah(
                        (b['total_tagihan'] as num? ?? 0).toInt(),
                      ),
                      style: M3Theme.monoStyle(
                        context,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.error,
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  'Stan ${b['stan_lalu'] ?? 0} -> ${b['stan_kini'] ?? 0} (${b['pemakaian_m3'] ?? 0} m³) • ${b['nomor_tagihan'] ?? '-'}',
                  style: const TextStyle(fontSize: 11.8),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// Laman Detail Transaksi Cashless QRIS untuk Bendahara:
/// - Pending: menampilkan QRIS Dinamis aktif + nominal eksak + tombol Terima Pembayaran & Batalkan
/// - Cancel/Expire: menampilkan keterangan pembatalan / kedaluwarsa
/// - Settlement: menampilkan status Lunas + Log Notifikasi Android Listener / konfirmasi manual
class BendaharaCashlessDetailScreen extends ConsumerStatefulWidget {
  final int txId;
  final Map<String, dynamic>? initialTx;

  const BendaharaCashlessDetailScreen({
    super.key,
    required this.txId,
    this.initialTx,
  });

  @override
  ConsumerState<BendaharaCashlessDetailScreen> createState() =>
      _BendaharaCashlessDetailScreenState();
}

class _BendaharaCashlessDetailScreenState
    extends ConsumerState<BendaharaCashlessDetailScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _mutated = false;
  Map<String, dynamic> _tx = const {};

  @override
  void initState() {
    super.initState();
    if (widget.initialTx != null) {
      _tx = Map<String, dynamic>.from(widget.initialTx!);
    }
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .fetchCashlessTransactionDetail(widget.txId);
      if (!mounted) return;
      setState(() {
        _tx = res['data'] is Map
            ? Map<String, dynamic>.from(res['data'] as Map)
            : _tx;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _confirmPayment() async {
    if (_busy) return;
    final gross = (_tx['gross_amount'] as num? ?? 0).toInt();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terima Pembayaran QRIS?'),
        content: Text(
          'Pastikan dana sebesar ${BillingCalculator.formatRupiah(gross)} untuk ${_tx['order_id']} sudah masuk ke mutasi QRIS sebelum menandai transaksi LUNAS.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Terima Pembayaran'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .confirmCashlessTransaction(widget.txId);
      if (!mounted) return;
      _mutated = true;
      AppToast.success(
        context,
        (res['message'] ?? 'Transaksi dikonfirmasi lunas.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelPayment() async {
    if (_busy) return;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Transaksi QRIS?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Transaksi pending ${_tx['order_id']} akan dibatalkan. Tagihan pelanggan tetap berstatus Belum Bayar.',
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Keterangan Pembatalan (opsional)',
                hintText: 'Contoh: Pelanggan beralih bayar tunai...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tutup'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final res = await ref.read(apiClientProvider).cancelCashlessTransaction(
            widget.txId,
            alasan: reason,
          );
      if (!mounted) return;
      _mutated = true;
      AppToast.success(
        context,
        (res['message'] ?? 'Transaksi dibatalkan.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyAmount(int amount) async {
    await Clipboard.setData(ClipboardData(text: '$amount'));
    if (!mounted) return;
    AppToast.success(context, 'Nominal Rp $amount disalin.');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final st = (_tx['transaction_status'] ?? 'pending').toString();
    final isPending = st == 'pending';
    final isSettled = st == 'settlement' || st == 'capture';
    final isCancelledOrExpired =
        st == 'cancel' || st == 'expire' || st == 'deny' || st == 'failure';

    final gross = (_tx['gross_amount'] as num? ?? 0).toInt();
    final baseAmount = (_tx['base_amount'] as num? ?? gross).toInt();
    final uniqueCode = (_tx['unique_code'] as num? ?? 0).toInt();
    final qrString = (_tx['qr_string'] ?? '').toString().trim();
    final merchantName = (_tx['merchant_name'] ?? 'KP-SPAMS Tirta Tama').toString();
    final merchantCity = (_tx['merchant_city'] ?? '').toString();
    final periodes = ((_tx['periodes'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final cancelReason = (_tx['cancelled_reason'] ?? '').toString().trim();
    final cancelBy = (_tx['cancelled_by'] ?? '').toString().trim();
    final listenerLog = _tx['listener_log'] is Map
        ? Map<String, dynamic>.from(_tx['listener_log'] as Map)
        : const <String, dynamic>{};

    final settledVia = (listenerLog['settled_via'] ?? '').toString();
    final isAutoListener = settledVia == 'android_listener_webhook';
    final listenerApp = (listenerLog['listener_app'] ??
            listenerLog['listener_package'] ??
            '')
        .toString()
        .trim();
    final listenerTitle = (listenerLog['listener_title'] ?? '').toString().trim();
    final listenerText = (listenerLog['listener_text'] ?? '').toString().trim();
    final listenerRef =
        (listenerLog['listener_reference'] ?? '').toString().trim();
    final receivedAt = (listenerLog['received_at'] ?? '').toString().trim();
    final confirmedBy = (listenerLog['confirmed_by'] ?? '').toString().trim();
    final manualNote = (listenerLog['manual_note'] ?? '').toString().trim();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_mutated);
        }
      },
      child: SkyHorizonPageShell(
        title: 'Detail Transaksi QRIS',
        subtitle: (_tx['order_id'] ?? '#${widget.txId}').toString(),
        actions: [
          SkyHeaderIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Muat Ulang',
            loading: _loading,
            onPressed: _load,
          ),
        ],
        bottomNavigationBar: isPending
            ? SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    border: Border(
                      top: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: scheme.error,
                            side: BorderSide(color: scheme.error),
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: _busy ? null : _cancelPayment,
                          icon: const Icon(Icons.cancel_outlined, size: 18),
                          label: const Text('Batal'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: _busy ? null : _confirmPayment,
                          icon: _busy
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_circle_rounded, size: 18),
                          label: const Text('Terima Pembayaran'),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : null,
        body: _loading && _tx.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    // 1. Jika Pending -> tampilkan QRIS Dinamis Aktif
                    if (isPending) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'QRIS Dinamis Aktif',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SkyStatusPill(status: st),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (qrString.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                        color: scheme.outlineVariant),
                                  ),
                                  child: QrImageView(
                                    data: qrString,
                                    version: QrVersions.auto,
                                    size: 215,
                                    backgroundColor: Colors.white,
                                  ),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'Payload QRIS tidak tersedia pada transaksi ini.',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              const SizedBox(height: 10),
                              Text(
                                merchantCity.isNotEmpty
                                    ? '$merchantName • $merchantCity'
                                    : merchantName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.8,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                BillingCalculator.formatRupiah(gross),
                                style: M3Theme.monoStyle(
                                  context,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                ),
                              ),
                              if (uniqueCode > 0)
                                Text(
                                  'Pokok ${BillingCalculator.formatRupiah(baseAmount)} + Kode Unik +$uniqueCode',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: M3Theme.warningFg(context),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (_tx['expired_at'] != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Berlaku s/d ${BillingCalculator.formatDateTime(_tx['expired_at']?.toString())}',
                                  style: TextStyle(
                                    fontSize: 11.4,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () => _copyAmount(gross),
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('Salin Nominal Eksak'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 2. Jika Batal / Kedaluwarsa -> tampilkan Keterangan Pembatalan
                    if (isCancelledOrExpired) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  st == 'expire'
                                      ? Icons.timer_off_rounded
                                      : Icons.cancel_rounded,
                                  size: 20,
                                  color: scheme.onErrorContainer,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    st == 'expire'
                                        ? 'Transaksi Kedaluwarsa'
                                        : 'Transaksi Dibatalkan',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              cancelReason.isNotEmpty
                                  ? cancelReason
                                  : 'Transaksi dibatalkan sebelum dana diterima.',
                              style: TextStyle(
                                fontSize: 12.2,
                                color: scheme.onErrorContainer,
                              ),
                            ),
                            if (cancelBy.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Dibatalkan oleh: $cancelBy',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onErrorContainer,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

                    // 3. Jika Lunas -> tampilkan Banner Lunas + Log Notifikasi Android Listener
                    if (isSettled) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 24,
                              color: scheme.onTertiaryContainer,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Pembayaran Lunas & Masuk Kas',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onTertiaryContainer,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isAutoListener
                                        ? 'Terverifikasi otomatis dari Android Notification Listener'
                                        : 'Dikonfirmasi manual${confirmedBy.isNotEmpty ? ' oleh $confirmedBy' : ''}',
                                    style: TextStyle(
                                      fontSize: 11.8,
                                      color: scheme.onTertiaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SkyKeyValueCard(
                        title: isAutoListener
                            ? 'Log Notifikasi Android Listener'
                            : 'Log Verifikasi Pembayaran',
                        trailing: SkyStatusPill(
                          status: 'lunas',
                          labelOverride: isAutoListener ? 'Otomatis' : 'Manual',
                        ),
                        items: [
                          if ((_tx['nomor_bukti'] ?? '').toString().isNotEmpty)
                            SkyKeyValueItem(
                              label: 'No. Bukti Lunas',
                              value: _tx['nomor_bukti'].toString(),
                              mono: true,
                            ),
                          SkyKeyValueItem(
                            label: 'Waktu Lunas',
                            value: BillingCalculator.formatDateTime(
                                _tx['settled_at']?.toString()),
                          ),
                          if (listenerApp.isNotEmpty)
                            SkyKeyValueItem(
                              label: 'Aplikasi Sumber',
                              value: listenerApp,
                              mono: true,
                            ),
                          if (listenerRef.isNotEmpty)
                            SkyKeyValueItem(
                              label: 'Referensi',
                              value: listenerRef,
                              mono: true,
                            ),
                          if (receivedAt.isNotEmpty)
                            SkyKeyValueItem(
                              label: 'Waktu Diterima Listener',
                              value:
                                  BillingCalculator.formatDateTime(receivedAt),
                            ),
                          if (listenerTitle.isNotEmpty)
                            SkyKeyValueItem(
                              label: 'Judul Notifikasi',
                              value: listenerTitle,
                            ),
                          if (listenerText.isNotEmpty)
                            SkyKeyValueItem(
                              label: 'Teks Notifikasi',
                              value: listenerText,
                            ),
                          if (confirmedBy.isNotEmpty)
                            SkyKeyValueItem(
                              label: 'Dikonfirmasi Oleh',
                              value: confirmedBy,
                            ),
                          if (manualNote.isNotEmpty)
                            SkyKeyValueItem(
                              label: 'Catatan Konfirmasi',
                              value: manualNote,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 4. Rincian Transaksi & Pelanggan
                    SkyKeyValueCard(
                      title: 'Rincian Transaksi',
                      trailing: SkyStatusPill(status: st),
                      items: [
                        SkyKeyValueItem(
                          label: 'Order ID',
                          value: (_tx['order_id'] ?? '-').toString(),
                          mono: true,
                        ),
                        SkyKeyValueItem(
                          label: 'Pelanggan',
                          value:
                              '${_tx['nomor_id_pelanggan'] ?? '-'} • ${_tx['nama_pelanggan'] ?? '-'}',
                        ),
                        if ((_tx['nama_jalur'] ?? '').toString().isNotEmpty)
                          SkyKeyValueItem(
                            label: 'Jalur',
                            value: _tx['nama_jalur'].toString(),
                          ),
                        SkyKeyValueItem(
                          label: 'Periode Tagihan',
                          value: periodes.isNotEmpty
                              ? periodes
                                  .map((p) => BillingCalculator.formatPeriode(p,
                                      includeCode: false, shortMonth: true))
                                  .join(', ')
                              : (_tx['periode'] ?? '-').toString(),
                        ),
                        SkyKeyValueItem(
                          label: 'Pokok Tagihan',
                          value: BillingCalculator.formatRupiah(baseAmount),
                          mono: true,
                        ),
                        if (uniqueCode > 0)
                          SkyKeyValueItem(
                            label: 'Kode Unik 3 Digit',
                            value: '+$uniqueCode',
                            mono: true,
                            valueColor: M3Theme.warningFg(context),
                          ),
                        SkyKeyValueItem(
                          label: 'Total Nominal QRIS',
                          value: BillingCalculator.formatRupiah(gross),
                          mono: true,
                          valueColor: scheme.primary,
                        ),
                        SkyKeyValueItem(
                          label: 'Dibuat Pada',
                          value: BillingCalculator.formatDateTime(
                              _tx['created_at']?.toString()),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
