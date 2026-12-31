import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

  Future<void> _openVerifyDialog(Map<String, dynamic> cater) async {
    final summary = Map<String, dynamic>.from(cater['summary'] as Map);
    final totalSisa = (summary['total_sisa_belum_disetor'] as num? ?? 0).toInt();
    final nomCtrl = TextEditingController(text: totalSisa > 0 ? '$totalSisa' : '');
    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final scheme = Theme.of(ctx).colorScheme;
          final inputNom = int.tryParse(nomCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
          final selisih = inputNom - totalSisa;
          final String diffLabel;
          final Color diffBg;
          final Color diffFg;
          if (inputNom <= 0) {
            diffLabel = 'Masukkan nominal fisik diterima';
            diffBg = scheme.surfaceContainer;
            diffFg = scheme.onSurfaceVariant;
          } else if (selisih == 0) {
            diffLabel = 'Cocok 100% (Lunas)';
            diffBg = scheme.tertiaryContainer;
            diffFg = scheme.onTertiaryContainer;
          } else if (selisih < 0) {
            diffLabel = 'Setoran Sebagian (Sisa ${BillingCalculator.formatRupiah(selisih.abs())})';
            diffBg = M3Theme.warningBg(ctx);
            diffFg = M3Theme.warningFg(ctx);
          } else {
            diffLabel = 'Melebihi kewajiban (+${BillingCalculator.formatRupiah(selisih)})';
            diffBg = scheme.errorContainer;
            diffFg = scheme.onErrorContainer;
          }

          return AlertDialog(
            title: Text('Verifikasi Setoran ${cater['name']}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sisa kewajiban total: ${BillingCalculator.formatRupiah(totalSisa)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nomCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Nominal Uang Fisik Diterima (Rp)',
                      prefixText: 'Rp ',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (wajib jika setor sebagian)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
              FilledButton(
                onPressed: () {
                  final val = int.tryParse(nomCtrl.text.trim()) ?? 0;
                  if (val <= 0) {
                    AppToast.warning(ctx, 'Masukkan nominal uang fisik yang valid.');
                    return;
                  }
                  if (val < totalSisa && noteCtrl.text.trim().isEmpty) {
                    AppToast.warning(ctx, 'Setoran sebagian wajib mengisi catatan.');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Simpan Setoran'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/bendahara/setoran/${cater['cater_id']}/verify',
        data: {
          'nominal_fisik': int.parse(nomCtrl.text.trim()),
          'catatan': noteCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Setoran tercatat.').toString());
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
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan salah setor (min 5 karakter)',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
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
      AppToast.success(context, (res['message'] ?? 'Pengajuan dikirim.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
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
                  const SizedBox(height: 8),
                  ..._caters.map((c) {
                    final sum = Map<String, dynamic>.from(c['summary'] as Map);
                    final sisa = (sum['total_sisa_belum_disetor'] as num? ?? 0).toInt();
                    final riwayat = ((c['riwayat_setoran'] as List?) ?? const [])
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList();
                    final jalurLabels = ((c['jalur_labels'] as List?) ?? const [])
                        .map((e) => e.toString())
                        .join(', ');

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (c['name'] ?? '-').toString(),
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        jalurLabels.isNotEmpty
                                            ? jalurLabels
                                            : '@${c['username']}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  BillingCalculator.formatRupiah(sisa),
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: sisa > 0 ? scheme.error : scheme.tertiary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: sisa > 0 ? () => _openVerifyDialog(c) : null,
                              icon: const Icon(Icons.verified_rounded, size: 18),
                              label: Text(
                                sisa > 0
                                    ? 'Verifikasi Terima Setoran (FIFO)'
                                    : 'Setoran Lunas',
                              ),
                            ),
                            if (riwayat.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Divider(height: 1),
                              const SizedBox(height: 8),
                              Text(
                                'Riwayat Setoran Terakhir',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ...riwayat.take(3).map((r) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${r['kode_setoran']} • ${BillingCalculator.formatRupiah((r['nominal_fisik'] as num? ?? 0).toInt())}',
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  SkyStatusPill(status: r['status']?.toString()),
                                                  Text(
                                                    'Sisa ${BillingCalculator.formatRupiah((r['sisa_sesudah'] as num? ?? 0).toInt())}',
                                                    style: TextStyle(
                                                      fontSize: 11.2,
                                                      color: scheme.onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (r['status'] != 'dibatalkan')
                                          TextButton(
                                            onPressed: () => _openReportVoidDialog(r),
                                            child: const Text(
                                              'Salah Setor',
                                              style: TextStyle(fontSize: 11.5),
                                            ),
                                          ),
                                      ],
                                    ),
                                  )),
                            ],
                          ],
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
    _searchCtrl.dispose();
    super.dispose();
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
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Cari ID 6 digit, nama, atau alamat...',
              filled: true,
              fillColor: scheme.surfaceContainerLowest,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                onPressed: _load,
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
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

/// Detail Pelanggan Bendahara (Grafik Pemakaian Air + Bayar Tunai Langsung + Unduh Bukti PDF)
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
          .getJson('/api/v1/bendahara/pelanggan/${widget.pelangganId}');
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(res['data'] as Map);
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
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terima Pembayaran Tunai?'),
        content: Text(
          'Catat tagihan periode ${bill['periode']} sebesar ${BillingCalculator.formatRupiah((bill['total_tagihan'] as num).toInt())} sebagai LUNAS & MASUK KAS?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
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
      AppToast.success(context, (res['message'] ?? 'Tagihan dilunasi.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = _data?['pelanggan'] is Map
        ? Map<String, dynamic>.from(_data!['pelanggan'] as Map)
        : <String, dynamic>{};
    final usage = ((_data?['usage_chart'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final bills = ((_data?['tagihan'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return SkyHorizonPageShell(
      title: p.isNotEmpty ? (p['nama_lengkap'] ?? 'Detail Pelanggan').toString() : 'Detail Pelanggan',
      subtitle: p.isNotEmpty ? 'ID ${p['nomor_id_pelanggan']} • ${p['nama_jalur'] ?? '-'}' : null,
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
                    title: 'Profil Pelanggan',
                    trailing: SkyStatusPill(status: p['status']?.toString()),
                    items: [
                      SkyKeyValueItem(
                        label: 'ID Pelanggan',
                        value: (p['nomor_id_pelanggan'] ?? '-').toString(),
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Alamat',
                        value: (p['alamat'] ?? '-').toString(),
                      ),
                      SkyKeyValueItem(
                        label: 'Jalur / Golongan',
                        value: '${p['nama_jalur'] ?? '-'} • ${p['nama_golongan'] ?? '-'}',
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
                            const Text(
                              'Grafik Pemakaian Air (m³)',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 10),
                            WaterBarChart(
                              labels: usage.map((u) => u['periode'].toString()).toList(),
                              values: usage
                                  .map((u) => (u['pemakaian_m3'] as num? ?? 0).toInt())
                                  .toList(),
                              unitSuffix: 'm³',
                              height: 145,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Tagihan & Riwayat Pembayaran',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ...bills.map((b) {
                    final unpaid = b['status'] == 'belum_bayar';
                    final pay = b['pembayaran'] is Map
                        ? Map<String, dynamic>.from(b['pembayaran'] as Map)
                        : null;
                    final rawPhoto = b['photo_url']?.toString();
                    final resolvedPhoto = ref.read(apiClientProvider).resolveMediaUrl(rawPhoto);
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
                                    BillingCalculator.formatPeriode(b['periode'].toString()),
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                SkyStatusPill(status: b['status']?.toString()),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Meter ${b['stan_lalu']} -> ${b['stan_kini']} (${b['pemakaian_m3']} m³)',
                                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                                  ),
                                ),
                                Text(
                                  BillingCalculator.formatRupiah(
                                    (b['total_tagihan'] as num? ?? 0).toInt(),
                                  ),
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: unpaid ? scheme.error : scheme.tertiary,
                                  ),
                                ),
                              ],
                            ),
                            if (pay != null) ...[
                              const SizedBox(height: 5),
                              Text(
                                'Bukti ${pay['nomor_bukti']} • ${SkyStatusLabels.format(pay['kanal_bayar']?.toString())}',
                                style: TextStyle(fontSize: 11.5, color: scheme.tertiary),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                if (resolvedPhoto != null) ...[
                                  OutlinedButton.icon(
                                    onPressed: () => SkyPhotoLightbox.show(
                                      context,
                                      imageUrl: resolvedPhoto,
                                      title: 'Foto Meter • ${BillingCalculator.formatPeriode(b['periode'].toString(), includeCode: false)}',
                                      subtitle: '${p['nomor_id_pelanggan']} • ${p['nama_lengkap']}',
                                    ),
                                    icon: const Icon(Icons.photo_camera_outlined, size: 17),
                                    label: const Text('Foto'),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                if (unpaid)
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => _payDirect(b),
                                      icon: const Icon(Icons.payments_rounded, size: 17),
                                      label: const Text('Terima Tunai (Lunas)'),
                                    ),
                                  )
                                else
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => FileExportHelper.downloadAndShare(
                                        context,
                                        api: ref.read(apiClientProvider),
                                        endpoint: '/api/v1/bendahara/tagihan/${b['id']}/bukti-pdf',
                                        filename: 'bukti-${b['nomor_tagihan']}.pdf',
                                        mimeType: 'application/pdf',
                                      ),
                                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                                      label: const Text('Unduh Bukti PDF'),
                                    ),
                                  ),
                              ],
                            ),
                          ],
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

/// 3. Daftar Tunggakan Bendahara + Bayar Langsung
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
  bool _loading = true;
  int _totalTunggakan = 0;
  int _pelangganCount = 0;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/bendahara/tunggakan',
            queryParameters: _searchCtrl.text.trim().isNotEmpty
                ? {'q': _searchCtrl.text.trim()}
                : null,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _totalTunggakan = (data['total_tunggakan'] as num? ?? 0).toInt();
        _pelangganCount = (data['pelanggan_menunggak'] as num? ?? 0).toInt();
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

  Future<void> _payDirect(Map<String, dynamic> item) async {
    try {
      final res = await ref
          .read(apiClientProvider)
          .postJson('/api/v1/bendahara/tunggakan/${item['id']}/pay');
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Tagihan dilunasi.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Daftar Tunggakan',
      subtitle: '$_pelangganCount pelanggan belum bayar',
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
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchCtrl,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Cari ID atau nama pelanggan...',
              filled: true,
              fillColor: scheme.surfaceContainerLowest,
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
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
                  final item = _items[idx];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item['nomor_id_pelanggan']} • ${item['nama_lengkap']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  '${BillingCalculator.formatPeriode(item['periode'].toString())} • ${item['pemakaian_m3']} m³',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  BillingCalculator.formatRupiah(
                                    (item['total_tagihan'] as num? ?? 0).toInt(),
                                  ),
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 13.5,
                                    color: scheme.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonal(
                            onPressed: () => _payDirect(item),
                            child: const Text('Lunasi'),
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

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/bendahara/midtrans',
            queryParameters: _statusFilter.isNotEmpty ? {'status': _statusFilter} : null,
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

  Future<void> _syncTx(int id) async {
    try {
      final res = await ref
          .read(apiClientProvider)
          .postJson('/api/v1/bendahara/midtrans/$id/sync');
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Status disinkronkan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Rekonsiliasi Cashless',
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('Aktif', ''),
                const SizedBox(width: 6),
                _chip('Lunas', 'settlement'),
                const SizedBox(width: 6),
                _chip('Menunggu', 'pending'),
                const SizedBox(width: 6),
                _chip('Beralih Tunai', 'cancelled_cash'),
                const SizedBox(width: 6),
                _chip('Semua Arsip', 'all_with_archive'),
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
                  final tx = _items[idx];
                  final st = (tx['transaction_status'] ?? '').toString();
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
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
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (tx['order_id'] ?? '-').toString(),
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
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      BillingCalculator.formatRupiah(
                                        (tx['gross_amount'] as num? ?? 0).toInt(),
                                      ),
                                      style: M3Theme.monoStyle(
                                        context,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: scheme.primary,
                                      ),
                                    ),
                                    SkyStatusPill(status: st),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (st == 'pending')
                            IconButton(
                              tooltip: 'Sinkron Status Midtrans',
                              onPressed: () => _syncTx((tx['id'] as num).toInt()),
                              icon: const Icon(Icons.sync_rounded),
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

  Widget _chip(String label, String value) {
    final active = _statusFilter == value;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: active,
      onSelected: (_) {
        setState(() => _statusFilter = value);
        _load();
      },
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
            queryParameters: _periode != null ? {'periode': _periode} : null,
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
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => FileExportHelper.downloadAndShare(
                                    context,
                                    api: ref.read(apiClientProvider),
                                    endpoint: '/api/v1/bendahara/rekap/export/pdf',
                                    queryParameters: _periode != null ? {'periode': _periode} : null,
                                    filename: 'rekap-keuangan-${_periode ?? "aktif"}.pdf',
                                    mimeType: 'application/pdf',
                                  ),
                                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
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
                                    queryParameters: _periode != null ? {'periode': _periode} : null,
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
