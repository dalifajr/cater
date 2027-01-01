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
import '../../providers/cater_providers.dart';

/// 1. Verifikasi Setoran Tunai Cater (FIFO & Smallest-First) untuk Bendahara
class BendaharaSetoranScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const BendaharaSetoranScreen({super.key, this.embedded = false});

  @override
  ConsumerState<BendaharaSetoranScreen> createState() =>
      _BendaharaSetoranScreenState();
}

class _BendaharaSetoranScreenState
    extends ConsumerState<BendaharaSetoranScreen> {
  bool _loading = true;
  String? _periode;
  List<Map<String, dynamic>> _caters = const [];
  List<Map<String, dynamic>> _pendingErrors = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/bendahara/setoran');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _periode = (data['periode'] ?? '').toString();
        _caters = ((data['caters'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _pendingErrors = ((data['pending_payment_errors'] as List?) ?? const [])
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

  Future<void> _forwardPaymentError(Map<String, dynamic> err, String aksi) async {
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/bendahara/koreksi-bayar/${err['id']}/resolve',
        data: {'aksi': aksi},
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
    final scheme = Theme.of(context).colorScheme;
    final totalSemua = _caters.fold<int>(
      0,
      (sum, c) =>
          sum +
          (((c['summary'] as Map?)?['total_sisa_belum_disetor'] as num?) ?? 0).toInt(),
    );

    return SkyHorizonPageShell(
      title: 'Verifikasi Setoran Cater',
      subtitle: 'Periode ${_periode != null && _periode!.isNotEmpty ? BillingCalculator.formatPeriode(_periode!, includeCode: false) : '-'}',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total Kas Tunai Belum Disetor Cater',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            BillingCalculator.formatRupiah(totalSemua),
            style: M3Theme.monoStyle(
              context,
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  if (_pendingErrors.isNotEmpty) ...[
                    Text(
                      'Laporan Salah Bayar Cater (${_pendingErrors.length})',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    ..._pendingErrors.map((e) => Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Dari ${e['pemohon_name']}',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 4),
                                Text((e['alasan_koreksi'] ?? '-').toString()),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton(
                                        onPressed: () =>
                                            _forwardPaymentError(e, 'setujui'),
                                        child: const Text('Rekomendasi Batal'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () =>
                                            _forwardPaymentError(e, 'tolak'),
                                        child: const Text('Rekomendasi Tolak'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )),
                    const SizedBox(height: 12),
                  ],
                  const Text(
                    'Daftar Kewajiban Setoran Petugas Cater',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Ketuk nama petugas untuk melihat rincian pelunasan cash, riwayat setoran & verifikasi FIFO.',
                    style: TextStyle(fontSize: 11.8, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  ..._caters.map((c) {
                    final sum = Map<String, dynamic>.from(c['summary'] as Map);
                    final sisa = (sum['total_sisa_belum_disetor'] as num? ?? 0).toInt();
                    final sisaIni = (sum['sisa_periode_ini'] as num? ?? 0).toInt();
                    final sisaLalu = (sum['sisa_periode_sebelumnya'] as num? ?? 0).toInt();
                    final jalurLabels = ((c['jalur_labels'] as List?) ?? const [])
                        .map((e) => e.toString())
                        .join(', ');

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          await context.push(
                            '/bendahara/setoran/${c['cater_id']}',
                            extra: (c['name'] ?? '').toString(),
                          );
                          if (mounted) await _load();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              SkyUserAvatar(
                                name: (c['name'] ?? 'C').toString(),
                                size: 42,
                                onSkyHeader: false,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (c['name'] ?? '-').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      jalurLabels.isNotEmpty
                                          ? jalurLabels
                                          : '@${c['username']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.8,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        SkyStatusPill(
                                          status: sisa > 0 ? 'belum_disetor' : 'lunas',
                                          labelOverride: sisa > 0 ? 'Ada Kewajiban' : 'Lunas',
                                        ),
                                        if (sisaLalu > 0)
                                          Text(
                                            'Periode lalu ${BillingCalculator.formatRupiah(sisaLalu)}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: scheme.error,
                                            ),
                                          )
                                        else if (sisaIni > 0)
                                          Text(
                                            'Periode ini ${BillingCalculator.formatRupiah(sisaIni)}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: scheme.onSurfaceVariant,
                                            ),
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
                                    BillingCalculator.formatRupiah(sisa),
                                    style: M3Theme.monoStyle(
                                      context,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: sisa > 0 ? scheme.error : scheme.tertiary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: scheme.onSurfaceVariant,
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
              ),
            ),
    );
  }
}

/// 2. Daftar Pelanggan & Terima Bayar Tunai Langsung untuk Bendahara
class BendaharaPelangganScreen extends ConsumerStatefulWidget {
  const BendaharaPelangganScreen({super.key});

  @override
  ConsumerState<BendaharaPelangganScreen> createState() =>
      _BendaharaPelangganScreenState();
}

class _BendaharaPelangganScreenState
    extends ConsumerState<BendaharaPelangganScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  bool _loading = true;
  bool _onlyArrears = false;
  String? _selectedPeriode;
  List<String> _periodes = const [];
  List<Map<String, dynamic>> _items = const [];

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

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final params = <String, dynamic>{};
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['q'] = _searchCtrl.text.trim();
      }
      if (_onlyArrears) params['status_bayar'] = 'menunggak';
      if (_selectedPeriode != null && _selectedPeriode!.isNotEmpty) {
        params['periode'] = _selectedPeriode;
      }
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/bendahara/pelanggan',
            queryParameters: params,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _items = ((data['items'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _periodes = ((data['periodes'] as List?) ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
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

  Future<void> _pickPeriode() async {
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
                icon: Icons.calendar_month_rounded,
                title: 'Filter Periode Tagihan',
                subtitle: 'Tampilkan status pembayaran pelanggan pada periode tertentu.',
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.all_inclusive_rounded),
                      title: const Text('Semua Periode'),
                      trailing: _selectedPeriode == null
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () => Navigator.pop(ctx, ''),
                    ),
                    ..._periodes.map((per) => ListTile(
                          leading: const Icon(Icons.calendar_today_rounded),
                          title: Text(BillingCalculator.formatPeriode(per)),
                          trailing: _selectedPeriode == per
                              ? const Icon(Icons.check_rounded)
                              : null,
                          onTap: () => Navigator.pop(ctx, per),
                        )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _selectedPeriode = chosen.isEmpty ? null : chosen);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Pelanggan & Bayar Tunai',
      subtitle: _selectedPeriode != null
          ? 'Filter: ${BillingCalculator.formatPeriode(_selectedPeriode!, includeCode: false)}'
          : 'Terima pembayaran langsung di kantor Bendahara',
      actions: [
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
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Hanya Belum Bayar'),
                  selected: _onlyArrears,
                  onSelected: (v) {
                    setState(() => _onlyArrears = v);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.calendar_month_rounded, size: 16),
                  label: Text(
                    _selectedPeriode == null
                        ? 'Semua Periode'
                        : BillingCalculator.formatPeriode(
                            _selectedPeriode!,
                            includeCode: false,
                            shortMonth: true,
                          ),
                  ),
                  onPressed: _periodes.isEmpty ? null : _pickPeriode,
                ),
              ],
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
                  final tung = (p['tunggakan_total'] as num? ?? 0).toInt();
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
                        '${p['nama_jalur']} • ${p['golongan']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: tung > 0
                          ? Text(
                              BillingCalculator.formatRupiah(tung),
                              style: M3Theme.monoStyle(
                                context,
                                fontSize: 12.5,
                                color: scheme.error,
                              ),
                            )
                          : Icon(Icons.check_circle_rounded, color: scheme.tertiary),
                      onTap: () => context.push('/bendahara/pelanggan/${p['id']}'),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// Detail Pelanggan Bendahara (Seragam dengan Master Pelanggan: Profil, Riwayat & Bayar + Ubah Stan + Batalkan Pelunasan + Edit/Hapus terbatas jalur penugasan)
class BendaharaPelangganDetailScreen extends ConsumerStatefulWidget {
  final int pelangganId;

  const BendaharaPelangganDetailScreen({super.key, required this.pelangganId});

  @override
  ConsumerState<BendaharaPelangganDetailScreen> createState() =>
      _BendaharaPelangganDetailScreenState();
}

class _BendaharaPelangganDetailScreenState
    extends ConsumerState<BendaharaPelangganDetailScreen> {
  bool _loading = true;
  int _historyTab = 0; // 0 = Profil, 1 = Riwayat, 2 = Bayar
  String _riwayatFilter = 'belum_bayar'; // belum_bayar | lunas
  Map<String, dynamic>? _data;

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
      final res = await ref
          .read(apiClientProvider)
          .getJson('/api/v1/bendahara/pelanggan/${widget.pelangganId}');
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

  Future<void> _payDirect(Map<String, dynamic> bill) async {
    final p = _data?['pelanggan'] is Map
        ? Map<String, dynamic>.from(_data!['pelanggan'] as Map)
        : const <String, dynamic>{};
    final st = (p['status'] ?? 'aktif').toString();
    final extraNote = st == 'putus_sementara'
        ? '\n\nInfo: Sambungan pelanggan sedang Putus Sementara. Untuk pengajuan pengaktifan kembali, pastikan seluruh tunggakan tersisa dilunasi.'
        : (st == 'nonaktif'
            ? '\n\nInfo: Sambungan pelanggan berstatus Nonaktif.'
            : '');
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terima Pembayaran Tunai?'),
        content: Text(
          'Catat tagihan periode ${bill['periode']} sebesar ${BillingCalculator.formatRupiah((bill['total_tagihan'] as num).toInt())} sebagai LUNAS & MASUK KAS?$extraNote',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Lunasi'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final res = await ref
          .read(apiClientProvider)
          .postJson('/api/v1/bendahara/tunggakan/${bill['id']}/pay');
      if (!mounted) return;
      AppToast.success(
          context, (res['message'] ?? 'Tagihan dilunasi.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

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
      final res = await ref.read(apiClientProvider).bendaharaUpdateReading(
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
          .bendaharaCancelPayment(payId, alasan: alasan);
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
          namaCater: (pay['penerima'] ?? 'Bendahara').toString(),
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
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _editReadingSheet(p, r);
                          },
                          icon: const Icon(Icons.edit_rounded, size: 17),
                          label: const Text('Ubah Stan Meter'),
                        ),
                      ),
                      if (r['tagihan_id'] != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _payDirect({
                                'id': r['tagihan_id'],
                                'periode': r['periode'],
                                'total_tagihan': r['total_tagihan'],
                              });
                            },
                            icon: const Icon(Icons.payments_rounded, size: 17),
                            label: const Text('Terima Tunai'),
                          ),
                        ),
                      ],
                    ],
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
                            '/api/v1/bendahara/tagihan/${pay['tagihan_id']}/bukti-pdf',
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
    final canManageCustomer = p['can_manage_customer'] == true;

    return SkyHorizonPageShell(
      title: p.isNotEmpty
          ? (p['nama_lengkap'] ?? 'Detail Pelanggan').toString()
          : 'Detail Pelanggan',
      subtitle: p.isNotEmpty
          ? 'ID ${p['nomor_id_pelanggan']} • ${p['nama_jalur'] ?? '-'}'
          : null,
      actions: [
        if (p.isNotEmpty && canManageCustomer) ...[
          SkyHeaderIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Edit Pelanggan',
            onPressed: () async {
              final changed = await context.push<bool>(
                '/bendahara/pelanggan/${widget.pelangganId}/edit',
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
                '/bendahara/pelanggan/${widget.pelangganId}/delete',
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
                    if (p['status'] == 'putus_sementara' ||
                        p['status'] == 'nonaktif') ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: M3Theme.warningBg(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: M3Theme.warningFg(context),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                p['status'] == 'putus_sementara'
                                    ? 'Pelanggan ini telah dilakukan pemutusan sementara (tidak tampil di Cater). Untuk pengajuan pengaktifan kembali, dimohon melunasi tunggakan tersisa terlebih dahulu.'
                                    : 'Pelanggan berstatus Nonaktif (tidak tampil di Cater).',
                                style: TextStyle(
                                  fontSize: 11.6,
                                  fontWeight: FontWeight.w600,
                                  color: M3Theme.warningFg(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (!canManageCustomer && p.isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Pelanggan berada di luar jalur penugasan Anda. Edit/hapus profil dibatasi, namun pembayaran & koreksi meter tetap dapat diproses.',
                                style: TextStyle(
                                  fontSize: 11.4,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
                                      const SizedBox(height: 3),
                                      if (isUnpaid && r['tagihan_id'] != null)
                                        FilledButton.tonal(
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(0, 28),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 9),
                                          ),
                                          onPressed: () => _payDirect({
                                            'id': r['tagihan_id'],
                                            'periode': r['periode'],
                                            'total_tagihan': r['total_tagihan'],
                                          }),
                                          child: const Text(
                                            'Terima Tunai',
                                            style: TextStyle(fontSize: 11),
                                          ),
                                        )
                                      else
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

/// 3. Daftar Tunggakan Bendahara (1 Kartu per Pelanggan + Filter Jalur & Periode -> Detail Bulan Menunggak)
class BendaharaTunggakanScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const BendaharaTunggakanScreen({super.key, this.embedded = false});

  @override
  ConsumerState<BendaharaTunggakanScreen> createState() =>
      _BendaharaTunggakanScreenState();
}

class _BendaharaTunggakanScreenState
    extends ConsumerState<BendaharaTunggakanScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  bool _loading = true;
  int _totalTunggakan = 0;
  int _pelangganCount = 0;
  int _butuhTindakanCount = 0;
  int? _selectedJalurId;
  String? _selectedPeriode;
  List<Map<String, dynamic>> _customers = const [];
  List<Map<String, dynamic>> _jalurs = const [];
  List<String> _periodes = const [];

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

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final params = <String, dynamic>{};
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['q'] = _searchCtrl.text.trim();
      }
      if (_selectedJalurId != null) params['jalur_id'] = _selectedJalurId;
      if (_selectedPeriode != null && _selectedPeriode!.isNotEmpty) {
        params['periode'] = _selectedPeriode;
      }
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/bendahara/tunggakan',
            queryParameters: params.isEmpty ? null : params,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _totalTunggakan = (data['total_tunggakan'] as num? ?? 0).toInt();
        _pelangganCount = (data['pelanggan_menunggak'] as num? ?? 0).toInt();
        _butuhTindakanCount =
            (data['butuh_tindakan_count'] as num? ?? 0).toInt();
        _customers = ((data['customers'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _jalurs = ((data['jalurs'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _periodes = ((data['periodes'] as List?) ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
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

  Future<void> _pickJalur() async {
    final chosen = await SkySelectorSheet.show<int>(
      context,
      icon: Icons.alt_route_rounded,
      title: 'Filter Jalur Operasional',
      options: [
        const SkySelectorOption(value: -1, label: 'Semua Jalur'),
        ..._jalurs.map(
          (j) => SkySelectorOption(
            value: (j['id'] as num).toInt(),
            label: '${j['kode_jalur']} - ${j['nama_jalur']}',
          ),
        ),
      ],
      selectedValue: _selectedJalurId ?? -1,
    );
    if (chosen == null || !mounted) return;
    setState(() => _selectedJalurId = chosen == -1 ? null : chosen);
    await _load();
  }

  Future<void> _pickPeriode() async {
    final chosen = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.calendar_month_rounded,
      title: 'Filter Periode Tunggakan',
      options: [
        const SkySelectorOption(value: '', label: 'Semua Periode'),
        ..._periodes.map(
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeJalur = _selectedJalurId == null
        ? null
        : _jalurs
            .where((j) => (j['id'] as num).toInt() == _selectedJalurId)
            .firstOrNull;

    return SkyHorizonPageShell(
      title: 'Daftar Tunggakan',
      subtitle: _butuhTindakanCount > 0
          ? '$_pelangganCount belum bayar • $_butuhTindakanCount butuh tindakan'
          : '$_pelangganCount pelanggan belum bayar',
      embedded: widget.embedded,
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
          Text(
            BillingCalculator.formatRupiah(_totalTunggakan),
            style: M3Theme.monoStyle(
              context,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Cari ID atau nama pelanggan...',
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
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SkyFilterPill(
                  icon: Icons.alt_route_rounded,
                  label: activeJalur != null
                      ? '${activeJalur['kode_jalur']} ${activeJalur['nama_jalur']}'
                      : 'Semua Jalur',
                  active: _selectedJalurId != null,
                  onTap: _jalurs.isEmpty ? null : _pickJalur,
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
                  onTap: _periodes.isEmpty ? null : _pickPeriode,
                ),
              ],
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _customers.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(20),
                      children: const [
                        Card(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'Tidak ada pelanggan menunggak sesuai filter.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      itemCount: _customers.length,
                      itemBuilder: (context, idx) {
                        final c = _customers[idx];
                        final bulan = (c['jumlah_bulan'] as num? ?? 1).toInt();
                        final total =
                            (c['total_tunggakan'] as num? ?? 0).toInt();
                        final needsAction = c['needs_action'] == true;
                        final pelStatus =
                            (c['pelanggan_status'] ?? 'aktif').toString();
                        final hasPendingReq =
                            c['pending_disconnect_request'] != null;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 7),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () async {
                              final paid = await context.push<bool>(
                                '/bendahara/tunggakan/detail',
                                extra: c,
                              );
                              if (paid == true && mounted) await _load();
                            },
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
                                        Text(
                                          '${c['nomor_id_pelanggan']} • ${c['nama_lengkap']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Wrap(
                                          spacing: 5,
                                          runSpacing: 3,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              (c['nama_jalur'] ?? '-')
                                                  .toString(),
                                              style: TextStyle(
                                                fontSize: 11.2,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                            SkyStatusPill(
                                              status: 'belum_bayar',
                                              labelOverride: '$bulan Bln',
                                            ),
                                            if (needsAction)
                                              const SkyStatusPill(
                                                status: 'butuh_tindakan',
                                                labelOverride: 'Butuh Tindakan',
                                                icon: Icons
                                                    .warning_amber_rounded,
                                              ),
                                            if (pelStatus != 'aktif')
                                              SkyStatusPill(status: pelStatus),
                                            if (hasPendingReq)
                                              const SkyStatusPill(
                                                status: 'menunggu',
                                                labelOverride: 'Diajukan Putus',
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
                                        BillingCalculator.formatRupiah(total),
                                        style: M3Theme.monoStyle(
                                          context,
                                          fontSize: 13.2,
                                          fontWeight: FontWeight.w800,
                                          color: scheme.error,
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
    );
  }
}

/// 4. Rekonsiliasi Transaksi Cashless (Midtrans)
class BendaharaCashlessScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const BendaharaCashlessScreen({super.key, this.embedded = false});

  @override
  ConsumerState<BendaharaCashlessScreen> createState() =>
      _BendaharaCashlessScreenState();
}

class _BendaharaCashlessScreenState
    extends ConsumerState<BendaharaCashlessScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  bool _loading = true;
  String _statusFilter = '';
  int _settledTotal = 0;
  int _pendingCount = 0;
  List<Map<String, dynamic>> _items = const [];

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

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final params = <String, dynamic>{};
      if (_statusFilter.isNotEmpty) params['status'] = _statusFilter;
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['q'] = _searchCtrl.text.trim();
      }
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/bendahara/midtrans',
            queryParameters: params.isEmpty ? null : params,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _settledTotal = (data['settled_total'] as num? ?? 0).toInt();
        _pendingCount = (data['pending_count'] as num? ?? 0).toInt();
        _items = ((data['items'] as List?) ?? const [])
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

  Future<void> _confirmTx(Map<String, dynamic> tx) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi Lunas QRIS?'),
        content: Text(
          'Pastikan dana sebesar ${BillingCalculator.formatRupiah((tx['gross_amount'] as num? ?? 0).toInt())} untuk ${tx['order_id']} sudah masuk ke mutasi QRIS sebelum konfirmasi manual.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Konfirmasi Lunas'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await ref
          .read(apiClientProvider)
          .confirmCashlessTransaction((tx['id'] as num).toInt());
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Transaksi QRIS dikonfirmasi lunas.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _cancelTx(Map<String, dynamic> tx) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Transaksi QRIS?'),
        content: Text(
          'Transaksi pending ${tx['order_id']} akan dibatalkan. Tagihan pelanggan tetap Belum Bayar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tutup'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await ref
          .read(apiClientProvider)
          .cancelCashlessTransaction((tx['id'] as num).toInt());
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Transaksi QRIS dibatalkan.').toString(),
      );
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _pickStatusFilter() async {
    final chosen = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.filter_list_rounded,
      title: 'Filter Status Transaksi QRIS',
      options: const [
        SkySelectorOption(value: '', label: 'Transaksi Aktif'),
        SkySelectorOption(value: 'settlement', label: 'Lunas'),
        SkySelectorOption(value: 'pending', label: 'Menunggu Bayar'),
        SkySelectorOption(value: 'cancelled_cash', label: 'Beralih Tunai'),
        SkySelectorOption(value: 'all_with_archive', label: 'Semua Arsip'),
      ],
      selectedValue: _statusFilter,
    );
    if (chosen == null || !mounted) return;
    setState(() => _statusFilter = chosen);
    await _load();
  }

  String get _statusFilterLabel => switch (_statusFilter) {
        'settlement' => 'Lunas',
        'pending' => 'Menunggu Bayar',
        'cancelled_cash' => 'Beralih Tunai',
        'all_with_archive' => 'Semua Arsip',
        _ => 'Transaksi Aktif',
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Rekonsiliasi Cashless QRIS',
      subtitle: 'Cashless masuk kas • $_pendingCount menunggu bayar',
      embedded: widget.embedded,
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
          Text(
            BillingCalculator.formatRupiah(_settledTotal),
            style: M3Theme.monoStyle(
              context,
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Cari Order ID, ID, atau nama pelanggan...',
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
          const SizedBox(height: 8),
          Row(
            children: [
              SkyFilterPill(
                icon: Icons.filter_list_rounded,
                label: _statusFilterLabel,
                active: _statusFilter.isNotEmpty,
                onTap: _pickStatusFilter,
              ),
            ],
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
                  final tx = _items[idx];
                  final st = (tx['transaction_status'] ?? '').toString();
                  final uniqueCode = (tx['unique_code'] as num? ?? 0).toInt();
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        final changed = await context.push<bool>(
                          '/bendahara/midtrans/${tx['id']}',
                          extra: tx,
                        );
                        if (changed == true && mounted) await _load();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 11),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${tx['nomor_id_pelanggan']} • ${tx['nama_pelanggan']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    (tx['order_id'] ?? '-').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: M3Theme.monoStyle(
                                      context,
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w500,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        BillingCalculator.formatRupiah(
                                          (tx['gross_amount'] as num? ?? 0)
                                              .toInt(),
                                        ),
                                        style: M3Theme.monoStyle(
                                          context,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: scheme.primary,
                                        ),
                                      ),
                                      if (uniqueCode > 0)
                                        Text(
                                          '(+$uniqueCode)',
                                          style: M3Theme.monoStyle(
                                            context,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: M3Theme.warningFg(context),
                                          ),
                                        ),
                                      SkyStatusPill(status: st),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (st == 'pending') ...[
                              IconButton(
                                tooltip: 'Konfirmasi Lunas Manual',
                                color: scheme.tertiary,
                                onPressed: () => _confirmTx(tx),
                                icon: const Icon(
                                    Icons.check_circle_outline_rounded),
                              ),
                              IconButton(
                                tooltip: 'Batalkan Transaksi',
                                color: scheme.error,
                                onPressed: () => _cancelTx(tx),
                                icon: const Icon(Icons.cancel_outlined),
                              ),
                            ],
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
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

/// 5. Rekap Kas Bulanan Bendahara + Ekspor PDF & Excel
class BendaharaRekapScreen extends ConsumerStatefulWidget {
  const BendaharaRekapScreen({super.key});

  @override
  ConsumerState<BendaharaRekapScreen> createState() =>
      _BendaharaRekapScreenState();
}

class _BendaharaRekapScreenState extends ConsumerState<BendaharaRekapScreen> {
  bool _loading = true;
  String? _periode;
  String _basis = 'periode';
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/bendahara/rekap',
            queryParameters: {
              if (_periode != null) 'periode': _periode,
              'basis': _basis,
            },
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _data = data;
        _periode = (data['periode'] ?? '').toString();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final periods = ((_data?['available_periods'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    final rows = ((_data?['rows'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final totals = _data?['totals'] is Map
        ? Map<String, dynamic>.from(_data!['totals'] as Map)
        : <String, dynamic>{};

    return SkyHorizonPageShell(
      title: 'Rekap Kas Bulanan',
      subtitle: _periode != null && _periode!.isNotEmpty
          ? BillingCalculator.formatPeriode(_periode!)
          : 'Ringkasan penerimaan per jalur',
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
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (periods.isNotEmpty)
                            DropdownButtonFormField<String>(
                              initialValue: periods.contains(_periode) ? _periode : periods.first,
                              decoration: const InputDecoration(labelText: 'Periode Rekap'),
                              items: periods
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p,
                                      child: Text(BillingCalculator.formatPeriode(p)),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                setState(() => _periode = v);
                                _load();
                              },
                            ),
                          const SizedBox(height: 10),
                          SkySegmentedTabs(
                            labels: const ['Per Periode Tagihan', 'Per Tanggal Bayar'],
                            selectedIndex: _basis == 'kas' ? 1 : 0,
                            onChanged: (idx) {
                              final next = idx == 1 ? 'kas' : 'periode';
                              if (next != _basis) {
                                setState(() => _basis = next);
                                _load();
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () async {
                                    final user =
                                        ref.read(caterAuthProvider).user;
                                    final sigMap = _data?['signatories'] is Map
                                        ? Map<String, dynamic>.from(
                                            _data!['signatories'] as Map)
                                        : user?.signatories;
                                    final sigParams =
                                        await SkyPdfSignatorySheet.pick(
                                      context,
                                      signatories: sigMap,
                                      includePimpinan: true,
                                      includeBendahara: true,
                                      actorIsMultiRole:
                                          user?.isMultiRole ?? false,
                                    );
                                    if (sigParams == null || !context.mounted) {
                                      return;
                                    }
                                    await FileExportHelper.downloadAndShare(
                                      context,
                                      api: ref.read(apiClientProvider),
                                      endpoint:
                                          '/api/v1/bendahara/rekap/export/pdf',
                                      queryParameters: {
                                        if (_periode != null)
                                          'periode': _periode,
                                        'basis': _basis,
                                        ...sigParams,
                                      },
                                      filename:
                                          'rekap-keuangan-${_periode ?? "aktif"}.pdf',
                                      mimeType: 'application/pdf',
                                      subject:
                                          'Rekap Kas Bulanan KP-SPAMS Tirta Tama',
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.picture_as_pdf_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Ekspor PDF'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => FileExportHelper.downloadAndShare(
                                    context,
                                    api: ref.read(apiClientProvider),
                                    endpoint: '/api/v1/bendahara/rekap/export/excel',
                                    queryParameters: {
                                      if (_periode != null) 'periode': _periode,
                                      'basis': _basis,
                                    },
                                    filename: 'rekap-keuangan-${_periode ?? "aktif"}.xlsx',
                                    mimeType:
                                        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                                  ),
                                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                                  label: const Text('Ekspor Excel'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SkyKeyValueCard(
                    title: 'Ringkasan Kas Periode',
                    items: [
                      SkyKeyValueItem(
                        label: 'Total Tagihan Terbit',
                        value: BillingCalculator.formatRupiah((totals['total_tagihan'] as num? ?? 0).toInt()),
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Tunai Masuk Kas',
                        value: BillingCalculator.formatRupiah((totals['tunai_masuk_kas'] as num? ?? 0).toInt()),
                        mono: true,
                        valueColor: Theme.of(context).colorScheme.tertiary,
                      ),
                      SkyKeyValueItem(
                        label: 'Cashless Masuk Kas',
                        value: BillingCalculator.formatRupiah((totals['cashless_masuk_kas'] as num? ?? 0).toInt()),
                        mono: true,
                        valueColor: Theme.of(context).colorScheme.primary,
                      ),
                      SkyKeyValueItem(
                        label: 'Sisa Piutang Warga',
                        value: BillingCalculator.formatRupiah((totals['sisa_piutang'] as num? ?? 0).toInt()),
                        mono: true,
                        valueColor: Theme.of(context).colorScheme.error,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...rows.map((r) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                            '${r['nama_jalur']} (${r['cater_name']})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            'Tercatat ${r['tercatat']}/${r['pelanggan_aktif']} • '
                            'Tunai: ${BillingCalculator.formatRupiah((r['tunai_masuk_kas'] as num? ?? 0).toInt())} • '
                            'Cashless: ${BillingCalculator.formatRupiah((r['cashless_masuk_kas'] as num? ?? 0).toInt())}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      )),
                ],
              ),
            ),
    );
  }
}
