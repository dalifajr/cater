import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/billing_calculator.dart';
import '../../../core/services/file_export_helper.dart';
import '../../../core/theme/m3_theme.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/role_charts.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../widgets/note_template_chips.dart';
import '../../providers/cater_providers.dart';

/// 1. Kelola Master Pelanggan (CRUD + Auto ID 6 Digit + Filter Tanggal Bergabung)
class AdminPelangganScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const AdminPelangganScreen({super.key, this.embedded = false});

  @override
  ConsumerState<AdminPelangganScreen> createState() =>
      _AdminPelangganScreenState();
}

class _AdminPelangganScreenState extends ConsumerState<AdminPelangganScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  bool _loading = true;
  bool _exportingPdf = false;
  int _total = 0;
  int? _selectedJalurId;
  String? _selectedStatus;
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _jalurs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load();
    });
  }

  Map<String, dynamic> _activeFilterParams() {
    final params = <String, dynamic>{};
    if (_searchCtrl.text.trim().isNotEmpty) {
      params['q'] = _searchCtrl.text.trim();
    }
    if (_selectedJalurId != null) params['jalur_id'] = _selectedJalurId;
    if (_selectedStatus != null && _selectedStatus!.isNotEmpty) {
      params['status'] = _selectedStatus;
    }
    return params;
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final params = _activeFilterParams();
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/admin/pelanggan',
            queryParameters: params.isEmpty ? null : params,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _total = (data['total'] as num? ?? 0).toInt();
        _items = _mapList(data['items']);
        _jalurs = _mapList(data['jalurs']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _openCreatePage() async {
    final changed = await context.push<bool>('/admin/pelanggan/create');
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _exportingPdf = true);
    try {
      final params = _activeFilterParams();
      await FileExportHelper.downloadAndShare(
        context,
        api: ref.read(apiClientProvider),
        endpoint: '/api/v1/admin/pelanggan/export/pdf',
        queryParameters: params.isEmpty ? null : params,
        filename: 'master-pelanggan-kpspams.pdf',
        mimeType: 'application/pdf',
        subject: 'Daftar Master Pelanggan KP-SPAMS Tirta Tama',
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Master Pelanggan',
      subtitle: '$_total pelanggan terdaftar',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.picture_as_pdf_rounded,
          tooltip: 'Ekspor PDF Pelanggan',
          loading: _exportingPdf,
          onPressed: _exportPdf,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.person_add_alt_1_rounded,
          tooltip: 'Tambah Pelanggan',
          onPressed: _openCreatePage,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: Column(
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Cari ID 6 digit, nama, atau alamat...',
              filled: true,
              fillColor: scheme.surfaceContainerLowest,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                        _load();
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    )
                  : null,
              isDense: true,
            ),
          ),
          if (_jalurs.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Semua Jalur',
                        style: TextStyle(fontSize: 11.5)),
                    selected: _selectedJalurId == null,
                    onSelected: (_) {
                      setState(() => _selectedJalurId = null);
                      _load();
                    },
                  ),
                  ..._jalurs.map((j) {
                    final jId = (j['id'] as num).toInt();
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(
                          '${j['kode_jalur']} ${j['nama_jalur']}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: _selectedJalurId == jId,
                        onSelected: (_) {
                          setState(() => _selectedJalurId = jId);
                          _load();
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _items.length,
                itemBuilder: (context, idx) {
                  final p = _items[idx];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        '${p['nomor_id_pelanggan']} • ${p['nama_lengkap']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${p['nama_jalur']} • ${p['nama_golongan']} • Gabung: ${p['tanggal_bergabung'] ?? '-'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.8),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final changed = await context
                            .push('/admin/pelanggan/${p['id']}');
                        if (changed != null && mounted) await _load();
                      },
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// Detail Pelanggan Admin (Grafik Air + Edit / Hapus Laman Penuh + Riwayat Cater & Riwayat Pembayaran)
class AdminPelangganDetailScreen extends ConsumerStatefulWidget {
  final int pelangganId;

  const AdminPelangganDetailScreen({super.key, required this.pelangganId});

  @override
  ConsumerState<AdminPelangganDetailScreen> createState() =>
      _AdminPelangganDetailScreenState();
}

class _AdminPelangganDetailScreenState
    extends ConsumerState<AdminPelangganDetailScreen> {
  bool _loading = true;
  int _historyTab = 0; // 0 = Profil, 1 = Riwayat, 2 = Bayar
  String _riwayatFilter = 'belum_bayar'; // belum_bayar | lunas
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .getJson('/api/v1/admin/pelanggan/${widget.pelangganId}');
      if (!mounted) return;
      final parsed = Map<String, dynamic>.from(res['data'] as Map);
      final riwayat = _mapList(parsed['riwayat_cater']);
      final hasUnpaid =
          riwayat.any((r) => r['status_tagihan'] == 'belum_bayar');
      setState(() {
        _data = parsed;
        if (!hasUnpaid && riwayat.isNotEmpty) {
          _riwayatFilter = 'lunas';
        }
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _editReadingSheet(
    Map<String, dynamic> p,
    Map<String, dynamic> r,
  ) async {
    final readingId = (r['id'] as num?)?.toInt();
    if (readingId == null) return;
    final stanCtrl = TextEditingController(text: '${r['stan_kini'] ?? 0}');
    final alasanCtrl = TextEditingController();
    String tipe = (r['tipe_pembacaan'] ?? 'normal').toString();
    if (!['normal', 'pergantian_meter', 'pengecualian'].contains(tipe)) {
      tipe = 'normal';
    }

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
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
                  icon: Icons.edit_note_rounded,
                  title: 'Ubah Stan Meter',
                  subtitle:
                      '${p['nomor_id_pelanggan']} • Stan lalu ${r['stan_lalu'] ?? 0} m³',
                ),
                TextField(
                  controller: stanCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Angka Stan Kini Baru (m³)',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: tipe,
                  decoration:
                      const InputDecoration(labelText: 'Tipe Pembacaan'),
                  items: const [
                    DropdownMenuItem(value: 'normal', child: Text('Normal')),
                    DropdownMenuItem(
                      value: 'pergantian_meter',
                      child: Text('Pergantian Meter'),
                    ),
                    DropdownMenuItem(
                      value: 'pengecualian',
                      child: Text('Pengecualian'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setD(() => tipe = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: alasanCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alasan Perubahan (Audit Log)',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () {
                    final parsed = int.tryParse(stanCtrl.text.trim());
                    if (parsed == null || parsed < 0) {
                      AppToast.warning(ctx, 'Masukkan angka stan yang valid.');
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Simpan Perubahan Stan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final newStan = int.tryParse(stanCtrl.text.trim());
    final alasan = alasanCtrl.text.trim();
    stanCtrl.dispose();
    alasanCtrl.dispose();
    if (ok != true || newStan == null || !mounted) return;
    try {
      final res = await ref.read(apiClientProvider).adminUpdateReading(
            readingId: readingId,
            stanKini: newStan,
            tipePembacaan: tipe,
            alasan: alasan,
          );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Stan meter diperbarui.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _sendPaymentWhatsApp(
    Map<String, dynamic> p,
    Map<String, dynamic> pay,
  ) async {
    final kanalLabel = switch (pay['kanal_bayar']?.toString()) {
      'midtrans' => 'Cashless',
      'tunai_cater' => 'Tunai Petugas Cater',
      'tunai_bendahara' => 'Tunai Kantor Bendahara',
      _ => 'Tunai',
    };
    final msg = [
      '*BUKTI PEMBAYARAN AIR - KP-SPAMS TIRTA TAMA*',
      'Desa Tanjung Makmur',
      '',
      'No. Bukti: ${pay['nomor_bukti'] ?? '-'}',
      'ID Pelanggan: ${p['nomor_id_pelanggan'] ?? '-'}',
      'Nama: ${p['nama_lengkap'] ?? '-'}',
      'Periode: ${BillingCalculator.formatPeriode((pay['periode'] ?? '-').toString())}',
      'Meter: ${pay['stan_lalu'] ?? 0} -> ${pay['stan_kini'] ?? 0} m³ (${pay['pemakaian_m3'] ?? 0} m³)',
      'Total Dibayar: *${BillingCalculator.formatRupiah((pay['nominal_bayar'] as num? ?? 0).toInt())}*',
      'Status: *LUNAS* ($kanalLabel)',
      '',
      'Terima kasih telah membayar tagihan air bersih tepat waktu.',
    ].join('\n');

    final digits =
        (p['nomor_telepon'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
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
      if (mounted) AppToast.error(context, 'Tidak dapat membuka WhatsApp.');
    }
  }

  void _printPaymentReceipt(
    Map<String, dynamic> p,
    Map<String, dynamic> pay,
  ) {
    final text = ref.read(printerServiceProvider).buildReceiptText(
          nomorIdPelanggan: (p['nomor_id_pelanggan'] ?? '-').toString(),
          namaPelanggan: (p['nama_lengkap'] ?? '-').toString(),
          periode: (pay['periode'] ?? '-').toString(),
          stanLalu: (pay['stan_lalu'] as num? ?? 0).toInt(),
          stanKini: (pay['stan_kini'] as num? ?? 0).toInt(),
          pemakaianM3: (pay['pemakaian_m3'] as num? ?? 0).toInt(),
          biayaPemakaian: (pay['biaya_pemakaian'] as num? ?? 0).toInt(),
          biayaAbodemen: (pay['biaya_abodemen'] as num? ?? 0).toInt(),
          totalTagihan: (pay['nominal_bayar'] as num? ?? 0).toInt(),
          statusTagihan: 'LUNAS',
          namaCater: (pay['penerima'] ?? 'Admin').toString(),
        );
    ref.read(printerServiceProvider).printOrSimulate(context, receiptText: text);
  }

  void _showReadingDetailSheet(
    Map<String, dynamic> p,
    Map<String, dynamic> r,
  ) {
    final resolvedPhoto =
        ref.read(apiClientProvider).resolveMediaUrl(r['photo_url']?.toString());
    final canEditStan = r['status_tagihan'] == 'belum_bayar' && r['id'] != null;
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
                  icon: Icons.speed_rounded,
                  title: BillingCalculator.formatPeriode(
                      (r['periode'] ?? '-').toString()),
                  subtitle:
                      'Dicatat oleh ${r['cater_name'] ?? '-'} • ${BillingCalculator.formatDateTime(r['tanggal_baca']?.toString())}',
                  trailing:
                      SkyStatusPill(status: r['status_tagihan']?.toString()),
                ),
                if (resolvedPhoto != null) ...[
                  GestureDetector(
                    onTap: () => SkyPhotoLightbox.show(
                      ctx,
                      imageUrl: resolvedPhoto,
                      title:
                          'Foto Meter • ${BillingCalculator.formatPeriode(r['periode'].toString(), includeCode: false)}',
                      subtitle:
                          '${p['nomor_id_pelanggan']} • ${p['nama_lengkap']}',
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        resolvedPhoto,
                        height: 175,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          height: 90,
                          color: scheme.surfaceContainer,
                          alignment: Alignment.center,
                          child: const Text('Foto meter gagal dimuat'),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SkyKeyValueCard(
                  items: [
                    SkyKeyValueItem(
                      label: 'Meter Sebelum',
                      value: '${r['stan_lalu'] ?? 0} m³',
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Meter Sesudah',
                      value: '${r['stan_kini'] ?? 0} m³',
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Volume Pemakaian',
                      value: '${r['pemakaian_m3'] ?? 0} m³',
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Total Tagihan',
                      value: BillingCalculator.formatRupiah(
                        (r['total_tagihan'] as num? ?? 0).toInt(),
                      ),
                      mono: true,
                      valueColor: scheme.primary,
                    ),
                    SkyKeyValueItem(
                      label: 'Status Validasi',
                      value: SkyStatusLabels.format(
                          r['status_validasi']?.toString()),
                    ),
                  ],
                ),
                if (canEditStan) ...[
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _editReadingSheet(p, r);
                    },
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Ubah Stan Meter'),
                  ),
                ],
                if (resolvedPhoto != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => SkyPhotoLightbox.show(
                      ctx,
                      imageUrl: resolvedPhoto,
                      title:
                          'Foto Meter • ${BillingCalculator.formatPeriode(r['periode'].toString(), includeCode: false)}',
                      subtitle:
                          '${p['nomor_id_pelanggan']} • ${p['nama_lengkap']}',
                    ),
                    icon: const Icon(Icons.zoom_in_rounded, size: 18),
                    label: const Text('Perbesar Foto Meter'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmCancelPayment(Map<String, dynamic> pay) async {
    final payId = (pay['id'] as num?)?.toInt();
    if (payId == null) return;
    final alasanCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Center(
            child: WaterDialogIconBadge(
              icon: Icons.undo_rounded,
              background: s.errorContainer,
              foreground: s.onErrorContainer,
            ),
          ),
          title: const Text('Batalkan Pelunasan?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Bukti ${pay['nomor_bukti']} sebesar ${BillingCalculator.formatRupiah((pay['nominal_bayar'] as num? ?? 0).toInt())} akan dibatalkan dan tagihan dikembalikan ke Belum Bayar.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: alasanCtrl,
                decoration: const InputDecoration(
                  labelText: 'Alasan Pembatalan (opsional)',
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
              style: FilledButton.styleFrom(
                backgroundColor: s.error,
                foregroundColor: s.onError,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ya, Batalkan'),
            ),
          ],
        );
      },
    );
    final alasan = alasanCtrl.text.trim();
    alasanCtrl.dispose();
    if (confirm != true || !mounted) return;
    try {
      final res = await ref
          .read(apiClientProvider)
          .adminCancelPayment(payId, alasan: alasan);
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Pelunasan dibatalkan.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  void _showPaymentDetailSheet(
    Map<String, dynamic> p,
    Map<String, dynamic> pay,
  ) {
    final resolvedPhoto = ref
        .read(apiClientProvider)
        .resolveMediaUrl(pay['photo_url']?.toString());
    final periodeStr = (pay['periode'] ?? '-').toString();
    final isPendingDeposit = pay['status_dana'] == 'diterima_petugas';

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
                  icon: Icons.verified_outlined,
                  iconBg: scheme.tertiaryContainer,
                  iconColor: scheme.onTertiaryContainer,
                  title:
                      'Riwayat • ${BillingCalculator.formatPeriode(periodeStr, includeCode: false)}',
                  subtitle: 'No. Bukti: ${pay['nomor_bukti'] ?? '-'}',
                  trailing: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: scheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Lunas',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ),
                if (resolvedPhoto != null) ...[
                  GestureDetector(
                    onTap: () => SkyPhotoLightbox.show(
                      ctx,
                      imageUrl: resolvedPhoto,
                      title: 'Dokumentasi Meter • $periodeStr',
                      subtitle:
                          '${p['nomor_id_pelanggan']} • ${p['nama_lengkap']}',
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        resolvedPhoto,
                        height: 170,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          height: 90,
                          color: scheme.surfaceContainer,
                          alignment: Alignment.center,
                          child: const Text('Foto meter tidak dapat dimuat'),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ] else ...[
                  Container(
                    height: 76,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.image_not_supported_outlined,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Dokumentasi foto meter belum tersedia',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                SkyKeyValueCard(
                  items: [
                    SkyKeyValueItem(
                      label: 'Meter Sebelum',
                      value: '${pay['stan_lalu'] ?? 0} m³',
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Meter Sesudah',
                      value: '${pay['stan_kini'] ?? 0} m³',
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Volume Pemakaian',
                      value: '${pay['pemakaian_m3'] ?? 0} m³',
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Tanggal Dicatat',
                      value: BillingCalculator.formatDateTime(
                          pay['tanggal_baca']?.toString()),
                    ),
                    SkyKeyValueItem(
                      label: 'Tanggal Dibayar',
                      value: BillingCalculator.formatDateTime(
                          pay['tanggal_bayar']?.toString()),
                    ),
                    SkyKeyValueItem(
                      label: 'Biaya Pemakaian',
                      value: BillingCalculator.formatRupiah(
                        (pay['biaya_pemakaian'] as num? ?? 0).toInt(),
                      ),
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Biaya Abodemen',
                      value: BillingCalculator.formatRupiah(
                        (pay['biaya_abodemen'] as num? ?? 0).toInt(),
                      ),
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Kanal Bayar',
                      value: switch (pay['kanal_bayar']?.toString()) {
                        'midtrans' => 'Cashless',
                        'tunai_cater' => 'Cash (Petugas Cater)',
                        'tunai_bendahara' => 'Cash (Kantor Bendahara)',
                        _ => '-',
                      },
                    ),
                    SkyKeyValueItem(
                      label: 'Status Dana',
                      value: isPendingDeposit
                          ? 'Di Petugas (Belum Disetor)'
                          : 'Masuk Kas',
                    ),
                    SkyKeyValueItem(
                      label: 'Total Dibayar',
                      value: BillingCalculator.formatRupiah(
                        (pay['nominal_bayar'] as num? ?? 0).toInt(),
                      ),
                      mono: true,
                      valueColor: scheme.tertiary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _sendPaymentWhatsApp(p, pay);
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
                          _printPaymentReceipt(p, pay);
                        },
                        icon: const Icon(Icons.print_outlined, size: 17),
                        label: const Text('Struk 58mm'),
                      ),
                    ),
                  ],
                ),
                if (pay['tagihan_id'] != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      FileExportHelper.downloadAndShare(
                        context,
                        api: ref.read(apiClientProvider),
                        endpoint:
                            '/api/v1/admin/tagihan/${pay['tagihan_id']}/bukti-pdf',
                        filename:
                            'bukti-${pay['nomor_tagihan'] ?? pay['tagihan_id']}.pdf',
                        mimeType: 'application/pdf',
                        subject: 'Bukti Pembayaran ${pay['nomor_bukti']}',
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: const Text('Unduh Bukti Pembayaran PDF'),
                  ),
                ],
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    side: BorderSide(
                      color: scheme.error.withValues(alpha: 0.45),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _confirmCancelPayment(pay);
                  },
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Batalkan Pelunasan'),
                ),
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
    final p = _data?['pelanggan'] is Map
        ? Map<String, dynamic>.from(_data!['pelanggan'] as Map)
        : <String, dynamic>{};
    final usage = _mapList(_data?['usage_chart']);
    final riwayatCater = _mapList(_data?['riwayat_cater']);
    final riwayatBayar = _mapList(_data?['riwayat_pembayaran']);
    final unpaidReadings = riwayatCater
        .where((r) => r['status_tagihan'] == 'belum_bayar')
        .toList();
    final paidReadings = riwayatCater
        .where((r) => r['status_tagihan'] != 'belum_bayar')
        .toList();
    final filteredRiwayat =
        _riwayatFilter == 'belum_bayar' ? unpaidReadings : paidReadings;
    final avgUsage = (p['rata_rata_pemakaian_m3'] as num? ?? 0).toDouble();
    final totalTunggakan = (p['total_tunggakan'] as num? ?? 0).toInt();
    final jmlTunggakan = (p['jumlah_tunggakan'] as num? ?? 0).toInt();

    return SkyHorizonPageShell(
      title: p.isNotEmpty
          ? (p['nama_lengkap'] ?? 'Detail Pelanggan').toString()
          : 'Detail Pelanggan',
      subtitle: p.isNotEmpty
          ? 'ID ${p['nomor_id_pelanggan']} • ${p['nama_jalur'] ?? '-'}'
          : null,
      actions: [
        if (p.isNotEmpty) ...[
          SkyHeaderIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Edit Pelanggan',
            onPressed: () async {
              final changed = await context.push<bool>(
                '/admin/pelanggan/${widget.pelangganId}/edit',
                extra: p,
              );
              if (changed == true && mounted) await _load();
            },
          ),
          const SizedBox(width: 6),
          SkyHeaderIconButton(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Hapus / Nonaktifkan',
            onPressed: () async {
              final res = await context.push<String>(
                '/admin/pelanggan/${widget.pelangganId}/delete',
              );
              if (!context.mounted) return;
              if (res == 'deleted') {
                Navigator.of(context).pop(true);
              } else if (res == 'deactivated') {
                await _load();
              }
            },
          ),
          const SizedBox(width: 6),
        ],
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: SkySegmentedTabs(
        labels: [
          'Profil',
          'Riwayat (${riwayatCater.length})',
          'Bayar (${riwayatBayar.length})',
        ],
        selectedIndex: _historyTab,
        onSkyHeader: true,
        onChanged: (idx) => setState(() => _historyTab = idx),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  if (_historyTab == 0) ...[
                    SkyKeyValueCard(
                      title: 'Informasi Pelanggan',
                      trailing: SkyStatusPill(status: p['status']?.toString()),
                      items: [
                        SkyKeyValueItem(
                          label: 'ID Pelanggan',
                          value: (p['nomor_id_pelanggan'] ?? '-').toString(),
                          mono: true,
                        ),
                        SkyKeyValueItem(
                          label: 'Nama Lengkap',
                          value: (p['nama_lengkap'] ?? '-').toString(),
                        ),
                        SkyKeyValueItem(
                          label: 'Alamat',
                          value: (p['alamat'] ?? '-').toString(),
                        ),
                        SkyKeyValueItem(
                          label: 'Nomor Telepon',
                          value: (p['nomor_telepon'] ?? '-').toString(),
                          mono: true,
                        ),
                        SkyKeyValueItem(
                          label: 'Jalur / Golongan',
                          value:
                              '${p['nama_jalur'] ?? '-'} • ${p['nama_golongan'] ?? '-'}',
                        ),
                        SkyKeyValueItem(
                          label: 'Stan Awal',
                          value: '${p['stan_awal'] ?? 0} m³',
                          mono: true,
                        ),
                        SkyKeyValueItem(
                          label: 'Rata-rata Penggunaan',
                          value: '${avgUsage.toStringAsFixed(1)} m³/bln',
                          mono: true,
                          valueColor: scheme.primary,
                        ),
                        SkyKeyValueItem(
                          label: 'Tunggakan Aktif',
                          value: jmlTunggakan > 0
                              ? '$jmlTunggakan bln (${BillingCalculator.formatRupiah(totalTunggakan)})'
                              : 'Tidak ada',
                          mono: jmlTunggakan > 0,
                          valueColor:
                              jmlTunggakan > 0 ? scheme.error : scheme.tertiary,
                        ),
                        SkyKeyValueItem(
                          label: 'Tanggal Bergabung',
                          value: (p['tanggal_bergabung'] ?? '-').toString(),
                        ),
                      ],
                    ),
                    if (usage.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Grafik Pemakaian Air (m³)',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  Text(
                                    'Rata-rata ${avgUsage.toStringAsFixed(1)} m³',
                                    style: M3Theme.monoStyle(
                                      context,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              WaterBarChart(
                                labels: usage
                                    .map((u) => u['periode'].toString())
                                    .toList(),
                                values: usage
                                    .map((u) =>
                                        (u['pemakaian_m3'] as num? ?? 0)
                                            .toInt())
                                    .toList(),
                                unitSuffix: 'm³',
                                height: 150,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ] else if (_historyTab == 1) ...[
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: Center(
                              child: Text(
                                'Belum Bayar (${unpaidReadings.length})',
                                style: const TextStyle(
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            selected: _riwayatFilter == 'belum_bayar',
                            onSelected: (_) =>
                                setState(() => _riwayatFilter = 'belum_bayar'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: Center(
                              child: Text(
                                'Lunas (${paidReadings.length})',
                                style: const TextStyle(
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            selected: _riwayatFilter == 'lunas',
                            onSelected: (_) =>
                                setState(() => _riwayatFilter = 'lunas'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (filteredRiwayat.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            _riwayatFilter == 'belum_bayar'
                                ? 'Tidak ada riwayat pencatatan yang belum dibayar.'
                                : 'Belum ada riwayat pencatatan yang berstatus lunas.',
                          ),
                        ),
                      )
                    else
                      ...filteredRiwayat.map((r) {
                        final isUnpaid = r['status_tagihan'] == 'belum_bayar';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _showReadingDetailSheet(p, r),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                BillingCalculator.formatPeriode(
                                                  r['periode'].toString(),
                                                  includeCode: false,
                                                ),
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w800),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            SkyStatusPill(
                                              status: isUnpaid
                                                  ? 'belum_bayar'
                                                  : 'lunas',
                                              labelOverride: isUnpaid
                                                  ? 'Belum Bayar'
                                                  : 'Lunas',
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Stan ${r['stan_lalu']} → ${r['stan_kini']} (${r['pemakaian_m3']} m³) • ${r['cater_name'] ?? '-'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        BillingCalculator.formatRupiah(
                                          (r['total_tagihan'] as num? ?? 0)
                                              .toInt(),
                                        ),
                                        style: M3Theme.monoStyle(
                                          context,
                                          fontSize: 13.2,
                                          fontWeight: FontWeight.w800,
                                          color: isUnpaid
                                              ? scheme.error
                                              : scheme.tertiary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (r['photo_url'] != null)
                                            Icon(
                                              Icons.photo_camera_outlined,
                                              size: 13,
                                              color: scheme.primary,
                                            ),
                                          if (r['photo_url'] != null)
                                            const SizedBox(width: 3),
                                          Text(
                                            'Detail →',
                                            style: TextStyle(
                                              fontSize: 10.8,
                                              fontWeight: FontWeight.w700,
                                              color: scheme.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ] else ...[
                    if (riwayatBayar.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text('Belum ada riwayat pembayaran tagihan.'),
                        ),
                      )
                    else
                      ...riwayatBayar.map((pay) {
                        final isCashless = pay['kanal_bayar'] == 'midtrans';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _showPaymentDetailSheet(p, pay),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                BillingCalculator.formatPeriode(
                                                  pay['periode'].toString(),
                                                  includeCode: false,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: scheme.tertiaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                'Lunas',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: scheme
                                                      .onTertiaryContainer,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isCashless
                                                    ? scheme.primaryContainer
                                                    : scheme.surfaceContainer,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                isCashless ? 'Cashless' : 'Cash',
                                                style: TextStyle(
                                                  fontSize: 9.8,
                                                  fontWeight: FontWeight.w700,
                                                  color: isCashless
                                                      ? scheme
                                                          .onPrimaryContainer
                                                      : scheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Text(
                                              '${pay['stan_lalu'] ?? 0} → ${pay['stan_kini'] ?? 0} m³ (${pay['pemakaian_m3'] ?? 0} m³)',
                                              style: M3Theme.monoStyle(
                                                context,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w500,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                            if (pay['photo_url'] != null) ...[
                                              const SizedBox(width: 6),
                                              Icon(
                                                Icons.photo_camera_outlined,
                                                size: 13,
                                                color: scheme.primary,
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'Catat: ${BillingCalculator.formatDateTime(pay['tanggal_baca']?.toString(), withTime: false)} • Bayar: ${BillingCalculator.formatDateTime(pay['tanggal_bayar']?.toString())}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.8,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        BillingCalculator.formatRupiah(
                                          (pay['nominal_bayar'] as num? ?? 0)
                                              .toInt(),
                                        ),
                                        style: M3Theme.monoStyle(
                                          context,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: scheme.tertiary,
                                        ),
                                      ),
                                      Text(
                                        'Foto & Rincian →',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: scheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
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
    );
  }
}

/// 2. Manajemen Pengguna & MULTI-ROLE (Ceklis 1 atau Lebih Peran per Akun, misal Gunadi = Pimpinan + Bendahara)
class AdminUsersScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const AdminUsersScreen({super.key, this.embedded = false});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _users = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).getJson('/api/v1/admin/users');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _users = ((data['users'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _openCreatePage() async {
    final changed = await context.push<bool>('/admin/users/create');
    if (changed == true && mounted) await _load();
  }

  Future<void> _openEditPage(Map<String, dynamic> user) async {
    final changed = await context.push<bool>(
      '/admin/users/${user['id']}/edit',
      extra: user,
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> _impersonateUser(Map<String, dynamic> user) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const WaterDialogIconBadge(icon: Icons.login_rounded),
        title: Text('Masuk sebagai ${user['name']}?'),
        content: Text(
          'Anda akan masuk sementara ke aplikasi sebagai @${user['username']}. Anda dapat kembali ke akun Admin kapan saja dari Tab Akun.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Masuk'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      final msg = await ref
          .read(caterAuthProvider.notifier)
          .impersonateUser((user['id'] as num).toInt());
      if (!mounted) return;
      AppToast.success(context, msg);
      context.go('/home');
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final api = ref.read(apiClientProvider);
    final currentUserId = ref.watch(caterAuthProvider).user?.id;
    return SkyHorizonPageShell(
      title: 'Pengguna',
      subtitle: '${_users.length} akun pengurus terdaftar',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.person_add_alt_1_rounded,
          tooltip: 'Tambah Pengguna',
          onPressed: _openCreatePage,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _users.length,
                itemBuilder: (context, idx) {
                  final u = _users[idx];
                  final roles = ((u['role_labels'] as List?) ?? const [])
                      .map((e) => e.toString())
                      .toList();
                  final active = u['is_active'] == true;
                  final isSelf = (u['id'] as num?)?.toInt() == currentUserId;
                  final phone = (u['phone'] ?? '').toString().trim();
                  final avatarUrl =
                      api.resolveMediaUrl(u['avatar_url']?.toString());
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _openEditPage(u),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                SkyUserAvatar(
                                  name: (u['name'] ?? 'U').toString(),
                                  avatarUrl: avatarUrl,
                                  size: 40,
                                  onSkyHeader: false,
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${u['name']} (@${u['username']})',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        phone.isNotEmpty
                                            ? '$phone • ${u['email'] ?? '-'}'
                                            : (u['email'] ?? '-').toString(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.6,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      ...roles.map((r) => Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: scheme.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              r,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    scheme.onPrimaryContainer,
                                              ),
                                            ),
                                          )),
                                      SkyStatusPill(
                                          status:
                                              active ? 'aktif' : 'nonaktif'),
                                    ],
                                  ),
                                ),
                                if (!isSelf && active) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 34),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    onPressed: () => _impersonateUser(u),
                                    icon: const Icon(
                                      Icons.login_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Login As',
                                      style: TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                ],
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
    );
  }
}

/// 3. Kelola Periode Pencatatan (Filter Tahun + Metrik Lengkap + Pemilih Kalender)
class AdminPeriodeScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const AdminPeriodeScreen({super.key, this.embedded = false});

  @override
  ConsumerState<AdminPeriodeScreen> createState() => _AdminPeriodeScreenState();
}

class _AdminPeriodeScreenState extends ConsumerState<AdminPeriodeScreen> {
  bool _loading = true;
  String? _selectedYear;
  List<String> _availableYears = const [];
  bool _autoRollover = true;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/admin/periode',
            queryParameters:
                _selectedYear != null ? {'tahun': _selectedYear} : null,
          );
      final meta = res['meta'] is Map
          ? Map<String, dynamic>.from(res['meta'] as Map)
          : const <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _items = ((res['data'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _availableYears = ((meta['available_years'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        _autoRollover = meta['auto_period_rollover'] != false;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  static const _bulanNames = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _createPeriode() async {
    final now = DateTime.now();
    int year = now.year;
    int month = now.month;
    DateTime tglMulai = DateTime(year, month, 1);
    DateTime tglSelesai = DateTime(year, month + 1, 0);
    int jatuhTempoHari = 25;
    bool setAktif = true;

    final years = List<int>.generate(6, (i) => now.year - 1 + i);

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          void syncDates() {
            tglMulai = DateTime(year, month, 1);
            tglSelesai = DateTime(year, month + 1, 0);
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
                  const WaterModalSheetHeader(
                    icon: Icons.calendar_month_rounded,
                    title: 'Buka Periode Pencatatan Baru',
                    subtitle: 'Pilih bulan, tahun & tanggal operasional dari kalender.',
                  ),
                  Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: DropdownButtonFormField<int>(
                          initialValue: month,
                          decoration: const InputDecoration(labelText: 'Bulan'),
                          items: List.generate(
                            12,
                            (i) => DropdownMenuItem(
                              value: i + 1,
                              child: Text(_bulanNames[i]),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) {
                              setD(() {
                                month = v;
                                syncDates();
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 4,
                        child: DropdownButtonFormField<int>(
                          initialValue: year,
                          decoration: const InputDecoration(labelText: 'Tahun'),
                          items: years
                              .map((y) => DropdownMenuItem(
                                    value: y,
                                    child: Text('$y'),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setD(() {
                                year = v;
                                syncDates();
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: tglMulai,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setD(() => tglMulai = picked);
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal Mulai',
                              suffixIcon: Icon(Icons.calendar_today_rounded, size: 17),
                            ),
                            child: Text(_isoDate(tglMulai)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: tglSelesai,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setD(() => tglSelesai = picked);
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal Selesai',
                              suffixIcon: Icon(Icons.calendar_today_rounded, size: 17),
                            ),
                            child: Text(_isoDate(tglSelesai)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: jatuhTempoHari,
                    decoration: const InputDecoration(
                      labelText: 'Tanggal Jatuh Tempo (Setiap Bulan)',
                    ),
                    items: List.generate(
                      28,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text('Tanggal ${i + 1}'),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) setD(() => jatuhTempoHari = v);
                    },
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Langsung jadikan periode aktif'),
                    value: setAktif,
                    onChanged: (v) => setD(() => setAktif = v),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      'Buat Periode $year-${month.toString().padLeft(2, '0')}',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (ok != true) return;
    final periodeCode = '$year-${month.toString().padLeft(2, '0')}';
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/periode',
        data: {
          'periode': periodeCode,
          'tanggal_mulai': _isoDate(tglMulai),
          'tanggal_selesai': _isoDate(tglSelesai),
          'jatuh_tempo_hari': jatuhTempoHari,
          'set_aktif': setAktif,
        },
      );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Periode dibuat.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _action(String path) async {
    try {
      final res = await ref.read(apiClientProvider).postJson(path);
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Berhasil.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _pickYear() async {
    final chosen = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.calendar_today_rounded,
      title: 'Filter Tahun Periode',
      options: [
        const SkySelectorOption(value: '', label: 'Semua Tahun'),
        ..._availableYears.map(
          (yr) => SkySelectorOption(value: yr, label: 'Tahun $yr'),
        ),
      ],
      selectedValue: _selectedYear ?? '',
    );
    if (chosen == null || !mounted) return;
    setState(() => _selectedYear = chosen.isEmpty ? null : chosen);
    await _load();
  }

  Widget _compactStat(
    BuildContext context, {
    required String label,
    required String value,
    Color? color,
    bool alignEnd = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            value,
            style: M3Theme.monoStyle(
              context,
              fontSize: 11.8,
              fontWeight: FontWeight.w800,
              color: color ?? scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Periode Pencatatan',
      subtitle: _autoRollover
          ? 'Otomatis aktif setiap awal bulan'
          : 'Mode manual • buka & tutup periode',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Buat Periode Baru',
          onPressed: _createPeriode,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: _availableYears.isEmpty
          ? null
          : Row(
              children: [
                SkyFilterPill(
                  icon: Icons.calendar_today_rounded,
                  label: _selectedYear != null
                      ? 'Tahun $_selectedYear'
                      : 'Semua Tahun',
                  active: _selectedYear != null,
                  onTap: _pickYear,
                ),
                const SizedBox(width: 8),
                Text(
                  '${_items.length} periode',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _items.length,
                itemBuilder: (context, idx) {
                  final p = _items[idx];
                  final isAktif = p['is_aktif'] == true;
                  final isOpen = p['is_open'] == true;
                  final totalPlg = (p['total_pelanggan'] as num? ?? 0).toInt();
                  final tercatat = (p['tercatat_count'] as num? ?? 0).toInt();
                  final est = (p['estimasi_pendapatan'] as num? ?? 0).toInt();
                  final real = (p['pendapatan_real'] as num? ?? 0).toInt();
                  final vol = (p['volume_air_m3'] as num? ?? 0).toInt();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  BillingCalculator.formatPeriode(
                                    p['periode'].toString(),
                                    includeCode: false,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (isAktif) ...[
                                const SkyStatusPill(
                                  status: 'aktif',
                                  labelOverride: 'Aktif',
                                ),
                                const SizedBox(width: 5),
                              ],
                              SkyStatusPill(status: p['status']?.toString()),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _compactStat(
                                    context,
                                    label: 'Estimasi',
                                    value: BillingCalculator.formatRupiah(est),
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 22,
                                  color: scheme.outlineVariant,
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6),
                                    child: _compactStat(
                                      context,
                                      label: 'Diterima',
                                      value:
                                          BillingCalculator.formatRupiah(real),
                                      color: scheme.tertiary,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 22,
                                  color: scheme.outlineVariant,
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: _compactStat(
                                      context,
                                      label: 'Catat • Air',
                                      value: '$tercatat/$totalPlg • ${vol}m³',
                                      color: scheme.primary,
                                      alignEnd: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (!isAktif) ...[
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 36),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                    ),
                                    onPressed: () => _action(
                                        '/api/v1/admin/periode/${p['id']}/activate'),
                                    child: const Text(
                                      'Jadikan Aktif',
                                      style: TextStyle(fontSize: 12.2),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 36),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                  ),
                                  onPressed: () => _action(
                                      '/api/v1/admin/periode/${p['id']}/toggle'),
                                  child: Text(
                                    isOpen ? 'Tutup Periode' : 'Buka Kembali',
                                    style: const TextStyle(fontSize: 12.2),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// 4. Kelola Jalur & Penugasan Cater (Tambah, Edit, Hapus Jalur + Atur Cater)
class AdminJalurScreen extends ConsumerStatefulWidget {
  const AdminJalurScreen({super.key});

  @override
  ConsumerState<AdminJalurScreen> createState() => _AdminJalurScreenState();
}

class _AdminJalurScreenState extends ConsumerState<AdminJalurScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _jalurs = const [];
  List<Map<String, dynamic>> _caters = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).getJson('/api/v1/admin/jalur');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _jalurs = ((data['jalurs'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _caters = ((data['caters'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _openJalurSheet({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final kodeCtrl =
        TextEditingController(text: existing?['kode_jalur']?.toString() ?? '');
    final namaCtrl =
        TextEditingController(text: existing?['nama_jalur']?.toString() ?? '');
    final descCtrl =
        TextEditingController(text: existing?['deskripsi']?.toString() ?? '');
    bool isActive = existing?['is_active'] != false;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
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
                  icon: Icons.alt_route_rounded,
                  title: isEdit ? 'Edit Jalur Operasional' : 'Tambah Jalur Baru',
                  subtitle: isEdit
                      ? 'Kode jalur ${existing['kode_jalur']} tidak dapat diubah'
                      : 'Masukkan kode jalur 2 digit (contoh: 09) dan nama area',
                ),
                if (!isEdit) ...[
                  TextField(
                    controller: kodeCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 2,
                    decoration: const InputDecoration(
                      labelText: 'Kode Jalur (2 digit, misal 09)',
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: namaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Jalur / Wilayah',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan Wilayah (Opsional)',
                  ),
                ),
                if (isEdit) ...[
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Status Jalur Aktif'),
                    value: isActive,
                    onChanged: (v) => setD(() => isActive = v),
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () {
                    if (!isEdit &&
                        !RegExp(r'^\d{2}$').hasMatch(kodeCtrl.text.trim())) {
                      AppToast.warning(ctx, 'Kode jalur wajib tepat 2 digit angka.');
                      return;
                    }
                    if (namaCtrl.text.trim().isEmpty) {
                      AppToast.warning(ctx, 'Nama jalur wajib diisi.');
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.save_rounded),
                  label: Text(isEdit ? 'Simpan Perubahan' : 'Tambah Jalur'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      final api = ref.read(apiClientProvider);
      final res = isEdit
          ? await api.putJson(
              '/api/v1/admin/jalur/${existing['id']}',
              data: {
                'nama_jalur': namaCtrl.text.trim(),
                'deskripsi': descCtrl.text.trim(),
                'is_active': isActive,
              },
            )
          : await api.postJson(
              '/api/v1/admin/jalur',
              data: {
                'kode_jalur': kodeCtrl.text.trim(),
                'nama_jalur': namaCtrl.text.trim(),
                'deskripsi': descCtrl.text.trim(),
              },
            );
      if (!mounted) return;
      AppToast.success(
          context, (res['message'] ?? 'Jalur disimpan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _deleteJalur(Map<String, dynamic> jalur) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus Jalur ${jalur['kode_jalur']}?'),
        content: Text(
          'Jalur "${jalur['nama_jalur']}" hanya dapat dihapus jika tidak memiliki pelanggan.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final res = await ref
          .read(apiClientProvider)
          .deleteJson('/api/v1/admin/jalur/${jalur['id']}');
      if (!mounted) return;
      AppToast.success(
          context, (res['message'] ?? 'Jalur dihapus.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _assignCater(Map<String, dynamic> jalur) async {
    if (_caters.isEmpty) {
      AppToast.warning(context, 'Belum ada pengguna dengan peran Cater.');
      return;
    }
    final selectedIds = <int>{
      ...((jalur['cater_ids'] as List?) ?? const [])
          .map((e) => (e as num).toInt()),
    };
    if (selectedIds.isEmpty && jalur['cater_id'] != null) {
      selectedIds.add((jalur['cater_id'] as num).toInt());
    }

    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WaterModalSheetHeader(
                  icon: Icons.groups_rounded,
                  title: 'Tugaskan Cater • ${jalur['nama_jalur']}',
                  subtitle:
                      'Anda dapat memilih lebih dari satu petugas Cater untuk jalur ini.',
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: _caters.map((c) {
                      final id = (c['id'] as num).toInt();
                      final checked = selectedIds.contains(id);
                      return CheckboxListTile(
                        value: checked,
                        title: Text(
                          (c['name'] ?? '-').toString(),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text('@${c['username']}'),
                        onChanged: (v) {
                          setD(() {
                            if (v == true) {
                              selectedIds.add(id);
                            } else {
                              selectedIds.remove(id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.save_rounded),
                  label: Text('Simpan Penugasan (${selectedIds.length} Petugas)'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/jalur/${jalur['id']}/assign',
        data: {'user_ids': selectedIds.toList()},
      );
      if (!mounted) return;
      AppToast.success(
          context, (res['message'] ?? 'Penugasan disimpan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Jalur & Penugasan Cater',
      subtitle: '${_jalurs.length} jalur operasional terdaftar',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Tambah Jalur Baru',
          onPressed: () => _openJalurSheet(),
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: _jalurs.length,
                itemBuilder: (context, idx) {
                  final j = _jalurs[idx];
                  final plgCount = (j['pelanggan_count'] as num? ?? 0).toInt();
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Kode ${j['kode_jalur']}',
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  (j['nama_jalur'] ?? '-').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              SkyStatusPill(
                                status: j['is_active'] == false
                                    ? 'nonaktif'
                                    : 'aktif',
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '$plgCount pelanggan • Petugas: ${j['cater_name'] ?? "Belum ditugaskan"}',
                            style: TextStyle(
                              fontSize: 12.2,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (j['deskripsi'] != null &&
                              j['deskripsi'].toString().trim().isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              j['deskripsi'].toString(),
                              style: TextStyle(
                                fontSize: 11.8,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: () => _assignCater(j),
                                  icon: const Icon(Icons.person_pin_circle_outlined, size: 17),
                                  label: const Text('Atur Cater'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.outlined(
                                tooltip: 'Edit Jalur',
                                onPressed: () => _openJalurSheet(existing: j),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                              ),
                              if (plgCount == 0) ...[
                                const SizedBox(width: 6),
                                IconButton.outlined(
                                  tooltip: 'Hapus Jalur',
                                  onPressed: () => _deleteJalur(j),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: scheme.error,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// 5. Kelola Tarif Dasar / Usulan Tarif Admin (adaptif sesuai konfigurasi sistem)
class AdminTarifScreen extends ConsumerStatefulWidget {
  const AdminTarifScreen({super.key});

  @override
  ConsumerState<AdminTarifScreen> createState() => _AdminTarifScreenState();
}

class _AdminTarifScreenState extends ConsumerState<AdminTarifScreen> {
  bool _loading = true;
  bool _requireApproval = false;
  String _unitLabel = 'm³';
  int _activeTab = 0; // 0 = Jenis Tarif (Golongan), 1 = Biaya Lain (Abodemen, Admin Transfer, dll)
  List<Map<String, dynamic>> _golongans = const [];
  List<Map<String, dynamic>> _biayaLain = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).getJson('/api/v1/admin/tarif');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _requireApproval = data['require_tarif_approval'] == true;
        _unitLabel = (data['meter_unit_label'] ?? 'm³').toString();
        _golongans = ((data['golongans'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _biayaLain = ((data['biaya_lain'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _openBiayaLainSheet({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final kodeCtrl = TextEditingController(
      text: existing?['kode']?.toString() ?? '',
    );
    final namaCtrl = TextEditingController(
      text: existing?['nama']?.toString() ?? '',
    );
    final nominalCtrl = TextEditingController(
      text: (existing?['nominal'] ?? 0).toString(),
    );
    final ketCtrl = TextEditingController(
      text: existing?['keterangan']?.toString() ?? '',
    );
    String kategori = (existing?['kategori'] ?? 'lainnya').toString();
    String berlakuUntuk = (existing?['berlaku_untuk'] ?? 'semua').toString();
    final initialIds = ((existing?['golongan_ids'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toSet();
    if (initialIds.isEmpty && existing?['golongan_id'] != null) {
      initialIds.add((existing!['golongan_id'] as num).toInt());
    }
    bool applyAllGolongan = existing == null
        ? true
        : (existing['apply_all_golongan'] == true || initialIds.isEmpty);
    final selectedGolonganIds = <int>{...initialIds};
    bool isActive = existing == null ? true : existing['is_active'] == true;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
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
                  icon: Icons.receipt_long_rounded,
                  title: isEdit ? 'Edit Biaya Lain' : 'Tambah Biaya Lain',
                  subtitle: 'Kelola abodemen, admin transfer, atau biaya tambahan tagihan.',
                ),
                if (!isEdit) ...[
                  TextField(
                    controller: kodeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Kode Biaya (misal: ABODEMEN, ADMIN_TF)',
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: namaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Biaya (misal: Biaya Abodemen, Admin Transfer)',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: kategori,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: const [
                    DropdownMenuItem(value: 'abodemen', child: Text('Abodemen')),
                    DropdownMenuItem(value: 'admin_transfer', child: Text('Admin Transfer')),
                    DropdownMenuItem(value: 'lainnya', child: Text('Biaya Lainnya')),
                  ],
                  onChanged: (v) {
                    if (v != null) setD(() => kategori = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nominalCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nominal (Rp)',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: berlakuUntuk,
                  decoration: const InputDecoration(labelText: 'Berlaku Untuk'),
                  items: const [
                    DropdownMenuItem(value: 'semua', child: Text('Semua Tagihan')),
                    DropdownMenuItem(value: 'cashless', child: Text('Khusus Cashless / QRIS')),
                  ],
                  onChanged: (v) {
                    if (v != null) setD(() => berlakuUntuk = v);
                  },
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(ctx).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Terapkan ke Semua Golongan',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          applyAllGolongan
                              ? 'Otomatis berlaku untuk seluruh jenis tarif.'
                              : 'Centang jenis tarif yang memakai biaya ini.',
                          style: const TextStyle(fontSize: 11.4),
                        ),
                        value: applyAllGolongan,
                        onChanged: (v) => setD(() {
                          applyAllGolongan = v;
                          if (v) selectedGolonganIds.clear();
                        }),
                      ),
                      if (!applyAllGolongan) ...[
                        const Divider(height: 8),
                        ..._golongans.map((g) {
                          final gid = (g['id'] as num).toInt();
                          final checked = selectedGolonganIds.contains(gid);
                          final plgCnt = (g['pelanggan_count'] as num? ?? 0).toInt();
                          return CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: checked,
                            title: Text(
                              '${g['kode_golongan']} • ${g['nama_golongan']}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            secondary: Text(
                              '$plgCnt plg',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            onChanged: (val) => setD(() {
                              if (val == true) {
                                selectedGolonganIds.add(gid);
                              } else {
                                selectedGolonganIds.remove(gid);
                              }
                            }),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ketCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan (Opsional)',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktifkan Biaya Ini', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  value: isActive,
                  onChanged: (v) => setD(() => isActive = v),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () {
                    if ((!isEdit && kodeCtrl.text.trim().isEmpty) ||
                        namaCtrl.text.trim().isEmpty) {
                      AppToast.warning(ctx, 'Kode dan nama biaya wajib diisi.');
                      return;
                    }
                    if (!applyAllGolongan && selectedGolonganIds.isEmpty) {
                      AppToast.warning(ctx, 'Centang minimal 1 jenis tarif atau aktifkan Semua Golongan.');
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.save_rounded),
                  label: Text(isEdit ? 'Simpan Perubahan' : 'Tambah Biaya'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      final api = ref.read(apiClientProvider);
      final payload = {
        if (!isEdit) 'kode': kodeCtrl.text.trim(),
        'nama': namaCtrl.text.trim(),
        'kategori': kategori,
        'nominal': int.tryParse(nominalCtrl.text.trim()) ?? 0,
        'berlaku_untuk': berlakuUntuk,
        'golongan_ids': applyAllGolongan ? <int>[] : selectedGolonganIds.toList(),
        'is_active': isActive,
        'keterangan': ketCtrl.text.trim(),
      };
      final res = isEdit
          ? await api.putJson('/api/v1/admin/biaya-lain/${existing['id']}', data: payload)
          : await api.postJson('/api/v1/admin/biaya-lain', data: payload);
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Biaya lain disimpan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _toggleBiayaLain(Map<String, dynamic> item, bool nextVal) async {
    try {
      final res = await ref.read(apiClientProvider).putJson(
        '/api/v1/admin/biaya-lain/${item['id']}',
        data: {'is_active': nextVal},
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Status biaya diperbarui.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _deleteBiayaLain(Map<String, dynamic> item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${item['nama']}?'),
        content: const Text('Komponen biaya ini tidak akan diterapkan pada tagihan baru.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final res = await ref.read(apiClientProvider).deleteJson('/api/v1/admin/biaya-lain/${item['id']}');
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Biaya dihapus.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _openGolonganSheet({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final kodeCtrl = TextEditingController(
      text: existing?['kode_golongan']?.toString() ?? '',
    );
    final namaCtrl = TextEditingController(
      text: existing?['nama_golongan']?.toString() ?? '',
    );
    final descCtrl = TextEditingController(
      text: existing?['deskripsi']?.toString() ?? '',
    );
    final tarifCtrl = TextEditingController(text: '2500');
    final abodemenCtrl = TextEditingController(text: '5000');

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
                icon: Icons.category_rounded,
                title: isEdit ? 'Edit Jenis Tarif' : 'Tambah Jenis Tarif Baru',
                subtitle: isEdit
                    ? 'Perbarui kode, nama, atau keterangan golongan tarif.'
                    : 'Buat kategori pelanggan baru beserta tarif awal aktif.',
              ),
              TextField(
                controller: kodeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Kode Golongan (misal: IND, UMUM, SOS2)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: namaCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Jenis Tarif (misal: Industri Kecil)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Keterangan (Opsional)',
                ),
              ),
              if (!isEdit) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: tarifCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tarif Awal per m³ (Rp)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: abodemenCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Biaya Abodemen Awal (Rp)',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  if (kodeCtrl.text.trim().isEmpty ||
                      namaCtrl.text.trim().isEmpty) {
                    AppToast.warning(ctx, 'Kode dan nama jenis tarif wajib diisi.');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                icon: const Icon(Icons.save_rounded),
                label: Text(isEdit ? 'Simpan Perubahan' : 'Tambah Jenis Tarif'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      final api = ref.read(apiClientProvider);
      final res = isEdit
          ? await api.putJson(
              '/api/v1/admin/golongan/${existing['id']}',
              data: {
                'kode_golongan': kodeCtrl.text.trim(),
                'nama_golongan': namaCtrl.text.trim(),
                'deskripsi': descCtrl.text.trim(),
              },
            )
          : await api.postJson(
              '/api/v1/admin/golongan',
              data: {
                'kode_golongan': kodeCtrl.text.trim(),
                'nama_golongan': namaCtrl.text.trim(),
                'deskripsi': descCtrl.text.trim(),
                'tarif_per_m3': int.tryParse(tarifCtrl.text.trim()) ?? 2500,
                'biaya_abodemen':
                    int.tryParse(abodemenCtrl.text.trim()) ?? 5000,
              },
            );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Jenis tarif berhasil disimpan.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _deleteGolongan(Map<String, dynamic> gol) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus Jenis Tarif ${gol['nama_golongan']}?'),
        content: const Text(
          'Jenis tarif hanya dapat dihapus jika belum digunakan oleh pelanggan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final res = await ref
          .read(apiClientProvider)
          .deleteJson('/api/v1/admin/golongan/${gol['id']}');
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Jenis tarif dihapus.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _proposeDialog() async {
    if (_golongans.isEmpty) return;
    int golId = (_golongans.first['id'] as num).toInt();
    final tarifCtrl = TextEditingController(text: '2500');
    final abodemenCtrl = TextEditingController(text: '5000');
    final noteCtrl = TextEditingController();
    DateTime berlakuMulai = DateTime.now();

    String isoDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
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
                  icon: Icons.sell_rounded,
                  title: _requireApproval
                      ? 'Ajukan Usulan Tarif Baru'
                      : 'Tetapkan Tarif Dasar Baru',
                  subtitle: _requireApproval
                      ? 'Usulan akan menunggu persetujuan Pimpinan.'
                      : 'Tarif langsung berlaku aktif untuk golongan terpilih.',
                ),
                DropdownButtonFormField<int>(
                  initialValue: golId,
                  decoration: const InputDecoration(labelText: 'Jenis Tarif / Golongan'),
                  items: _golongans
                      .map((g) => DropdownMenuItem(
                            value: (g['id'] as num).toInt(),
                            child: Text(g['nama_golongan'].toString()),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setD(() => golId = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tarifCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Tarif per m³ (Rp)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: abodemenCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Abodemen Tetap (Rp)'),
                ),
                const SizedBox(height: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: berlakuMulai,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setD(() => berlakuMulai = picked);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Berlaku Mulai',
                      suffixIcon: Icon(Icons.calendar_today_rounded, size: 17),
                    ),
                    child: Text(isoDate(berlakuMulai)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Catatan Tarif'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(
                    _requireApproval
                        ? 'Ajukan ke Pimpinan'
                        : 'Simpan & Aktifkan Tarif',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/tarif/propose',
        data: {
          'golongan_id': golId,
          'tarif_per_m3': int.tryParse(tarifCtrl.text.trim()) ?? 2500,
          'biaya_abodemen': int.tryParse(abodemenCtrl.text.trim()) ?? 5000,
          'berlaku_mulai': isoDate(berlakuMulai),
          'catatan_persetujuan': noteCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Tarif berhasil disimpan.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: _requireApproval ? 'Jenis & Usulan Tarif' : 'Kelola Tarif Dasar',
      subtitle: '${_golongans.length} jenis tarif • ${_biayaLain.length} biaya lain',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.add_rounded,
          tooltip: _activeTab == 0 ? 'Tambah Jenis Tarif' : 'Tambah Biaya Lain',
          onPressed: _activeTab == 0
              ? () => _openGolonganSheet()
              : () => _openBiayaLainSheet(),
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: SkySegmentedTabs(
        labels: ['Jenis Tarif (${_golongans.length})', 'Biaya Lain (${_biayaLain.length})'],
        selectedIndex: _activeTab,
        onSkyHeader: true,
        onChanged: (idx) => setState(() => _activeTab = idx),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _activeTab == 0
                  ? ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      itemCount: _golongans.length,
                      itemBuilder: (context, idx) {
                        final g = _golongans[idx];
                        final plgCount =
                            (g['pelanggan_count'] as num? ?? 0).toInt();
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: scheme.primaryContainer,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        (g['kode_golongan'] ?? '-').toString(),
                                        style: M3Theme.monoStyle(
                                          context,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: scheme.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        (g['nama_golongan'] ?? '-').toString(),
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '$plgCount plg',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Aktif: ${BillingCalculator.formatRupiah((g['active_tarif_per_m3'] as num? ?? 0).toInt())}/$_unitLabel • Abodemen diatur di tab Biaya Lain',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.primary,
                                  ),
                                ),
                                if (g['deskripsi'] != null &&
                                    g['deskripsi'].toString().trim().isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    g['deskripsi'].toString(),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.tonal(
                                        onPressed: _proposeDialog,
                                        child: Text(_requireApproval
                                            ? 'Ajukan Tarif Baru'
                                            : 'Ubah Nominal'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton.outlined(
                                      tooltip: 'Edit Jenis Tarif',
                                      onPressed: () =>
                                          _openGolonganSheet(existing: g),
                                      icon: const Icon(Icons.edit_outlined,
                                          size: 18),
                                    ),
                                    if (plgCount == 0) ...[
                                      const SizedBox(width: 6),
                                      IconButton.outlined(
                                        tooltip: 'Hapus Jenis Tarif',
                                        onPressed: () => _deleteGolongan(g),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: scheme.error,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    )
                  : _biayaLain.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(16, 40, 16, 24),
                          children: [
                            Center(
                              child: Column(
                                children: [
                                  Icon(Icons.receipt_long_outlined, size: 42, color: scheme.onSurfaceVariant),
                                  const SizedBox(height: 8),
                                  const Text('Belum ada biaya tambahan', style: TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Tambahkan Abodemen, Admin Transfer, atau biaya lainnya.',
                                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.icon(
                                    onPressed: () => _openBiayaLainSheet(),
                                    icon: const Icon(Icons.add_rounded),
                                    label: const Text('Tambah Biaya Lain'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                          itemCount: _biayaLain.length,
                          itemBuilder: (context, idx) {
                            final b = _biayaLain[idx];
                            final isActive = b['is_active'] == true;
                            final scope = (b['berlaku_untuk'] ?? 'semua').toString();
                            final applyAll = b['apply_all_golongan'] == true;
                            final golLabels = ((b['golongan_labels'] as List?) ?? const [])
                                .map((e) => e.toString())
                                .where((e) => e.isNotEmpty)
                                .toList();
                            final kat = (b['kategori'] ?? 'lainnya').toString();
                            final katLabel = kat == 'abodemen'
                                ? 'Abodemen'
                                : (kat == 'admin_transfer' ? 'Admin Transfer' : 'Lainnya');
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                (b['nama'] ?? '-').toString(),
                                                style: const TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '$katLabel • ${scope == 'cashless' ? 'Khusus Cashless' : 'Semua Tagihan'}',
                                                style: TextStyle(
                                                  fontSize: 11.4,
                                                  color: scheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Switch(
                                          value: isActive,
                                          onChanged: (v) => _toggleBiayaLain(b, v),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 5,
                                      children: applyAll || golLabels.isEmpty
                                          ? [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: scheme.secondaryContainer,
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  'Semua Golongan',
                                                  style: TextStyle(
                                                    fontSize: 10.6,
                                                    fontWeight: FontWeight.w700,
                                                    color: scheme.onSecondaryContainer,
                                                  ),
                                                ),
                                              ),
                                            ]
                                          : golLabels
                                              .map((lbl) => Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: scheme.primaryContainer,
                                                      borderRadius: BorderRadius.circular(999),
                                                    ),
                                                    child: Text(
                                                      lbl,
                                                      style: TextStyle(
                                                        fontSize: 10.6,
                                                        fontWeight: FontWeight.w700,
                                                        color: scheme.onPrimaryContainer,
                                                      ),
                                                    ),
                                                  ))
                                              .toList(),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      BillingCalculator.formatRupiah((b['nominal'] as num? ?? 0).toInt()),
                                      style: M3Theme.monoStyle(
                                        context,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: isActive ? scheme.primary : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    if (b['keterangan'] != null &&
                                        b['keterangan'].toString().trim().isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        b['keterangan'].toString(),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: FilledButton.tonalIcon(
                                            onPressed: () => _openBiayaLainSheet(existing: b),
                                            icon: const Icon(Icons.edit_outlined, size: 17),
                                            label: const Text('Edit Biaya'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton.outlined(
                                          tooltip: 'Hapus Biaya',
                                          onPressed: () => _deleteBiayaLain(b),
                                          icon: Icon(
                                            Icons.delete_outline_rounded,
                                            size: 18,
                                            color: scheme.error,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
    );
  }
}

/// 6. Tinjau Laporan Salah Catat (Verifikasi Admin -> Teruskan ke Pimpinan)
class AdminKoreksiScreen extends ConsumerStatefulWidget {
  const AdminKoreksiScreen({super.key});

  @override
  ConsumerState<AdminKoreksiScreen> createState() => _AdminKoreksiScreenState();
}

class _AdminKoreksiScreenState extends ConsumerState<AdminKoreksiScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/koreksi');
      if (!mounted) return;
      setState(() {
        _items = ((res['data'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _forward(Map<String, dynamic> k, String aksi) async {
    final reading = k['reading'] is Map
        ? Map<String, dynamic>.from(k['reading'] as Map)
        : <String, dynamic>{};
    final stanCtrl = TextEditingController(
      text: ((k['nilai_sesudah'] is Map ? k['nilai_sesudah']['stan_kini_usulan'] : null) ??
              reading['stan_kini'] ??
              '')
          .toString(),
    );
    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(aksi == 'koreksi' ? 'Teruskan Rekomendasi Koreksi' : 'Teruskan Rekomendasi Tolak'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (aksi == 'koreksi')
              TextField(
                controller: stanCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Rekomendasi Stan Kini Baru (m³)'),
              ),
            const SizedBox(height: 10),
            NoteTemplateChips(
              controller: noteCtrl,
              templates: aksi == 'koreksi'
                  ? const [
                      'Sesuai foto meter yang terlampir',
                      'Sudah dikonfirmasi dengan petugas cater',
                      'Salah baca digit terakhir pada meteran',
                    ]
                  : const [
                      'Data awal sudah sesuai foto meter',
                      'Tidak ditemukan kesalahan pencatatan',
                    ],
            ),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Catatan Verifikasi Admin'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kirim ke Pimpinan')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/koreksi/${k['id']}/resolve',
        data: {
          'aksi': aksi,
          if (aksi == 'koreksi') 'stan_kini_baru': int.tryParse(stanCtrl.text.trim()) ?? 0,
          'catatan_admin': noteCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Diteruskan ke Pimpinan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return SkyHorizonPageShell(
      title: 'Laporan Salah Catat',
      subtitle: 'Verifikasi laporan Cater & teruskan ke Pimpinan',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: const [
                        Card(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Belum ada laporan salah catat meter.'),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      itemCount: _items.length,
                      itemBuilder: (context, idx) {
                        final k = _items[idx];
                        final r = k['reading'] is Map
                            ? Map<String, dynamic>.from(k['reading'] as Map)
                            : <String, dynamic>{};
                        final waiting = k['status'] == 'menunggu';
                        final resolvedPhoto = ref
                            .read(apiClientProvider)
                            .resolveMediaUrl(r['photo_url']?.toString());
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${r['nomor_id_pelanggan'] ?? '-'} • ${r['nama_pelanggan'] ?? '-'}',
                                        style: const TextStyle(fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    SkyStatusPill(status: k['status']?.toString()),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Stan tercatat: ${r['stan_lalu'] ?? 0} -> ${r['stan_kini'] ?? 0} • Pelapor: ${k['pemohon_name']}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                const SizedBox(height: 4),
                                Text((k['alasan_koreksi'] ?? '-').toString()),
                                if (resolvedPhoto != null) ...[
                                  const SizedBox(height: 8),
                                  OutlinedButton.icon(
                                    onPressed: () => SkyPhotoLightbox.show(
                                      context,
                                      imageUrl: resolvedPhoto,
                                      title: 'Foto Meter • ${r['nomor_id_pelanggan'] ?? '-'}',
                                      subtitle: (r['nama_pelanggan'] ?? '').toString(),
                                    ),
                                    icon: const Icon(Icons.photo_camera_outlined, size: 16),
                                    label: const Text('Lihat Foto Meter'),
                                  ),
                                ],
                                if (waiting) ...[
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: () => _forward(k, 'koreksi'),
                                          child: const Text('Teruskan Koreksi'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () => _forward(k, 'tolak'),
                                          child: const Text('Rekomendasi Tolak'),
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
                    ),
            ),
    );
  }
}

/// 7. Kesehatan Sistem VPS & Backup Database untuk Admin
class AdminSistemScreen extends ConsumerStatefulWidget {
  const AdminSistemScreen({super.key});

  @override
  ConsumerState<AdminSistemScreen> createState() => _AdminSistemScreenState();
}

class _AdminSistemScreenState extends ConsumerState<AdminSistemScreen> {
  bool _loading = true;
  bool _busy = false;
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _backups = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/sistem');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _stats = Map<String, dynamic>.from(data['stats'] as Map);
        _backups = ((data['backups'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _runPost(String path) async {
    setState(() => _busy = true);
    try {
      final res = await ref.read(apiClientProvider).postJson(path);
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Berhasil.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteBackup(String filename) async {
    try {
      final res = await ref
          .read(apiClientProvider)
          .deleteJson('/api/v1/admin/sistem/backup/$filename');
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Backup dihapus.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final counts = _stats['counts'] is Map
        ? Map<String, dynamic>.from(_stats['counts'] as Map)
        : <String, dynamic>{};
    final diskPct = ((_stats['disk_used_pct'] as num? ?? 0).toDouble() / 100.0).clamp(0.0, 1.0);

    return SkyHorizonPageShell(
      title: 'Sistem & Backup VPS',
      subtitle: 'Status server, penyimpanan & arsip basis data',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  SkyKeyValueCard(
                    title: 'Status Server VPS & Database',
                    trailing: SkyStatusPill(
                      status: (_stats['db_status']?.toString().toLowerCase() == 'ok' ||
                              _stats['db_status']?.toString().toLowerCase() == 'terhubung')
                          ? 'aktif'
                          : 'pending',
                      labelOverride: (_stats['db_status'] ?? 'OK').toString(),
                    ),
                    items: [
                      SkyKeyValueItem(
                        label: 'Runtime Server',
                        value: 'Laravel ${_stats['laravel_version'] ?? '-'} • PHP ${_stats['php_version'] ?? '-'}',
                      ),
                      SkyKeyValueItem(
                        label: 'Basis Data',
                        value: '${_stats['db_connection'] ?? '-'} (${_stats['db_latency_ms'] ?? 0} ms)',
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Foto Meter',
                        value: '${_stats['photo_files'] ?? 0} berkas (${_stats['photo_mb'] ?? 0} MB)',
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Total Data',
                        value: '${counts['pelanggan'] ?? 0} plg • ${counts['tagihan'] ?? 0} tagihan • ${counts['audit_logs'] ?? 0} audit',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Kapasitas Penyimpanan VPS',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(
                                '${_stats['disk_used_pct'] ?? 0}% terpakai',
                                style: M3Theme.monoStyle(
                                  context,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: diskPct > 0.85 ? scheme.error : scheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: diskPct,
                              minHeight: 8,
                              color: diskPct > 0.85 ? scheme.error : scheme.primary,
                              backgroundColor: scheme.surfaceContainerHighest,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tersisa ${_stats['disk_free_gb'] ?? 0} GB dari ${_stats['disk_total_gb'] ?? 0} GB',
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _runPost('/api/v1/admin/sistem/backup'),
                                  icon: const Icon(Icons.backup_rounded, size: 17),
                                  label: const Text('Buat Backup DB'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _runPost('/api/v1/admin/sistem/clear-cache'),
                                  icon: const Icon(Icons.cleaning_services_outlined, size: 17),
                                  label: const Text('Bersihkan Cache'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Arsip Backup Database (${_backups.length})',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ..._backups.map((b) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                            b['name'].toString(),
                            style: M3Theme.monoStyle(context, fontSize: 12),
                          ),
                          subtitle: Text('${b['size_kb']} KB • ${b['modified_at']} • ${b['source']}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Unduh & Bagikan',
                                onPressed: () => FileExportHelper.downloadAndShare(
                                  context,
                                  api: ref.read(apiClientProvider),
                                  endpoint: '/api/v1/admin/sistem/backup/${b['name']}/download',
                                  filename: b['name'].toString(),
                                  mimeType: 'application/gzip',
                                ),
                                icon: const Icon(Icons.download_rounded),
                              ),
                              if (b['deletable'] == true)
                                IconButton(
                                  tooltip: 'Hapus',
                                  onPressed: () => _deleteBackup(b['name'].toString()),
                                  icon: const Icon(Icons.delete_outline_rounded),
                                ),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
            ),
    );
  }
}
