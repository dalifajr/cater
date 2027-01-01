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
                        label: 'Rata-rata Penggunaan',
                        value: '${((p['rata_rata_pemakaian_m3'] as num?) ?? 0).toDouble().toStringAsFixed(1)} m³/bln',
                        mono: true,
                        valueColor: scheme.primary,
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
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Cari ID atau nama pelanggan...',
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
                          margin: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              final paid = await context.push<bool>(
                                '/bendahara/tunggakan/detail',
                                extra: c,
                              );
                              if (paid == true && mounted) await _load();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(14),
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
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${c['nama_jalur']} • ${c['alamat']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.8,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            SkyStatusPill(
                                              status: 'belum_bayar',
                                              labelOverride:
                                                  '$bulan Bulan Tunggakan',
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
                                                labelOverride:
                                                    'Diajukan Putus',
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        BillingCalculator.formatRupiah(total),
                                        style: M3Theme.monoStyle(
                                          context,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: scheme.error,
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
                              icon: const Icon(Icons.check_circle_outline_rounded),
                            ),
                            IconButton(
                              tooltip: 'Batalkan Transaksi',
                              color: scheme.error,
                              onPressed: () => _cancelTx(tx),
                              icon: const Icon(Icons.cancel_outlined),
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
