import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/billing_calculator.dart';
import '../../../core/services/file_export_helper.dart';
import '../../../core/theme/m3_theme.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/role_charts.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../widgets/note_template_chips.dart';
import '../../providers/cater_providers.dart';

/// 1. Dashboard & Grafik Analitik Eksekutif Pimpinan
class PimpinanDashboardScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const PimpinanDashboardScreen({super.key, this.embedded = false});

  @override
  ConsumerState<PimpinanDashboardScreen> createState() =>
      _PimpinanDashboardScreenState();
}

class _PimpinanDashboardScreenState
    extends ConsumerState<PimpinanDashboardScreen> {
  bool _loading = true;
  String? _error;
  String _mode = 'bulanan'; // bulanan | tahunan
  String _basis = 'periode'; // periode | kas
  String? _selectedPeriode;
  String? _selectedYear;
  Map<String, dynamic>? _data;

  // Filter grafik pertumbuhan pelanggan
  int _growthYear = DateTime.now().year;
  int? _growthMonth;
  int? _growthJalurId;
  Map<String, dynamic>? _growthData;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? mode, String? basis, String? periode, String? tahun}) async {
    final nextMode = mode ?? _mode;
    final nextBasis = basis ?? _basis;
    final nextPeriode = periode ?? _selectedPeriode;
    final nextYear = tahun ?? _selectedYear;
    setState(() {
      _mode = nextMode;
      _basis = nextBasis;
      _loading = true;
      _error = null;
    });
    try {
      final params = <String, dynamic>{
        'mode': nextMode,
        'basis': nextBasis,
      };
      if (nextMode == 'tahunan' && nextYear != null && nextYear.isNotEmpty) {
        params['tahun'] = nextYear;
      } else if (nextPeriode != null && nextPeriode.isNotEmpty) {
        params['periode'] = nextPeriode;
      }
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/pimpinan/dashboard',
            queryParameters: params,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _data = data;
        _selectedPeriode = (data['periode'] ?? '').toString();
        _selectedYear = (data['tahun'] ?? DateTime.now().year).toString();
        _growthData = data['chart_customer_growth'] is Map
            ? Map<String, dynamic>.from(data['chart_customer_growth'] as Map)
            : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _reloadGrowth() async {
    try {
      final params = <String, dynamic>{'tahun': _growthYear};
      if (_growthMonth != null) params['bulan'] = _growthMonth;
      if (_growthJalurId != null) params['jalur_id'] = _growthJalurId;
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/pimpinan/customer-growth',
            queryParameters: params,
          );
      if (!mounted) return;
      setState(() {
        _growthData = Map<String, dynamic>.from(res['data'] as Map);
      });
    } catch (e) {
      if (mounted) AppToast.error(context, 'Gagal memuat grafik pelanggan: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final kpi = _data?['kpi'] is Map
        ? Map<String, dynamic>.from(_data!['kpi'] as Map)
        : <String, dynamic>{};
    final periods = ((_data?['periods'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    final years = ((_data?['available_years'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    final jalurs = ((_data?['jalurs'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return SkyHorizonPageShell(
      title: 'Analitik Pimpinan',
      subtitle: _mode == 'tahunan'
          ? 'Ringkasan eksekutif Tahun ${_selectedYear ?? DateTime.now().year}'
          : 'Ringkasan eksekutif & kinerja penagihan',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: () => _load(),
        ),
      ],
      headerContent: _loading || _error != null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkySegmentedTabs(
                  labels: const ['Bulanan', 'Tahunan'],
                  selectedIndex: _mode == 'tahunan' ? 1 : 0,
                  onSkyHeader: true,
                  onChanged: (idx) {
                    final next = idx == 1 ? 'tahunan' : 'bulanan';
                    if (next != _mode) _load(mode: next);
                  },
                ),
                const SizedBox(height: 8),
                SkySegmentedTabs(
                  labels: const ['Per Periode Tagihan', 'Per Tanggal Bayar'],
                  selectedIndex: _basis == 'kas' ? 1 : 0,
                  onSkyHeader: true,
                  onChanged: (idx) {
                    final next = idx == 1 ? 'kas' : 'periode';
                    if (next != _basis) _load(basis: next);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _basis == 'kas'
                                ? (_mode == 'tahunan'
                                    ? 'Arus Kas Masuk Tahun ${_selectedYear ?? ''}'
                                    : 'Arus Kas Masuk Periode Ini')
                                : (_mode == 'tahunan'
                                    ? 'Kas Riil Masuk Tahun ${_selectedYear ?? ''}'
                                    : 'Kas Riil Masuk Periode Ini'),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.84),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            BillingCalculator.formatRupiah(
                              (kpi['total_kas_masuk'] as num? ?? 0).toInt(),
                            ),
                            style: M3Theme.monoStyle(
                              context,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          if (_basis == 'kas') ...[
                            const SizedBox(height: 2),
                            Text(
                              'Bayar warga: ${BillingCalculator.formatRupiah((kpi['penerimaan_warga_total'] as num? ?? 0).toInt())} • Lintas periode: ${BillingCalculator.formatRupiah((kpi['lintas_periode_total'] as num? ?? 0).toInt())}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_mode == 'tahunan' && years.isNotEmpty)
                      SkyFilterPill(
                        icon: Icons.calendar_today_rounded,
                        label: 'Tahun ${_selectedYear ?? years.first}',
                        active: true,
                        onTap: () async {
                          final picked = await SkySelectorSheet.show<String>(
                            context,
                            icon: Icons.calendar_today_rounded,
                            title: 'Pilih Tahun Analitik',
                            options: years
                                .map((y) => SkySelectorOption(
                                      value: y,
                                      label: 'Tahun $y',
                                    ))
                                .toList(),
                            selectedValue: _selectedYear ?? years.first,
                          );
                          if (picked != null) {
                            await _load(mode: 'tahunan', tahun: picked);
                          }
                        },
                      )
                    else if (periods.isNotEmpty)
                      SkyFilterPill(
                        icon: Icons.calendar_month_rounded,
                        label: BillingCalculator.formatPeriode(
                          periods.contains(_selectedPeriode)
                              ? _selectedPeriode!
                              : periods.first,
                          includeCode: false,
                          shortMonth: true,
                        ),
                        active: true,
                        onTap: () async {
                          final picked = await SkySelectorSheet.show<String>(
                            context,
                            icon: Icons.calendar_month_rounded,
                            title: 'Pilih Periode Analitik',
                            options: periods
                                .map((p) => SkySelectorOption(
                                      value: p,
                                      label: BillingCalculator.formatPeriode(p),
                                    ))
                                .toList(),
                            selectedValue: periods.contains(_selectedPeriode)
                                ? _selectedPeriode
                                : periods.first,
                          );
                          if (picked != null) {
                            await _load(mode: 'bulanan', periode: picked);
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _skyMiniStat(
                      'Kolektibilitas',
                      '${kpi['kolektibilitas_pct'] ?? 0}%',
                    ),
                    const SizedBox(width: 8),
                    _skyMiniStat(
                      'Kas di Cater',
                      BillingCalculator.formatRupiah(
                        (kpi['total_kas_di_cater'] as num? ?? 0).toInt(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _skyMiniStat(
                      'Piutang Warga',
                      BillingCalculator.formatRupiah(
                        (kpi['total_tunggakan'] as num? ?? 0).toInt(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: () => _load(periode: _selectedPeriode),
                          child: const Text('Muat Ulang'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(periode: _selectedPeriode),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      _buildChannelMixCard(context),
                      const SizedBox(height: 12),
                      _buildVolumeTrendCard(context),
                      const SizedBox(height: 12),
                      _buildCustomerGrowthCard(context, jalurs),
                      const SizedBox(height: 12),
                      _buildAgingCard(context),
                    ],
                  ),
                ),
    );
  }

  Widget _skyMiniStat(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withValues(alpha: 0.82),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChannelMixCard(BuildContext context) {
    final mix = _data?['chart_channel_mix'] is Map
        ? Map<String, dynamic>.from(_data!['chart_channel_mix'] as Map)
        : <String, dynamic>{};
    final labels = ((mix['labels'] as List?) ?? const []).map((e) => e.toString()).toList();
    final values = ((mix['values'] as List?) ?? const [])
        .map((e) => (e as num? ?? 0).toInt())
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Porsi Kanal Pembayaran & Piutang',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            WaterChannelDonutChart(
              labels: labels,
              values: values,
              colors: const [
                Color(0xFF0E7AE6),
                Color(0xFF0F9D58),
                Color(0xFF7C3AED),
                Color(0xFFD9382E),
              ],
              formatter: BillingCalculator.formatRupiah,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVolumeTrendCard(BuildContext context) {
    final vol = _data?['chart_volume'] is Map
        ? Map<String, dynamic>.from(_data!['chart_volume'] as Map)
        : <String, dynamic>{};
    final labels = ((vol['labels'] as List?) ?? const []).map((e) => e.toString()).toList();
    final values = ((vol['volume_m3'] as List?) ?? const [])
        .map((e) => (e as num? ?? 0).toInt())
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tren Pemakaian Air 6 Bulan (m³)',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            WaterBarChart(
              labels: labels,
              values: values,
              unitSuffix: 'm³',
              barColor: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomerGrowthCard(
    BuildContext context,
    List<Map<String, dynamic>> jalurs,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final gd = _growthData ?? <String, dynamic>{};
    final mode = (gd['mode'] ?? 'yearly').toString();
    final availableYears = ((gd['available_years'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toList();
    if (!availableYears.contains(_growthYear)) {
      availableYears.insert(0, _growthYear);
    }

    final labels = ((gd['labels'] as List?) ?? const []).map((e) => e.toString()).toList();
    final values = mode == 'single_month'
        ? ((gd['values'] as List?) ?? const []).map((e) => (e as num? ?? 0).toInt()).toList()
        : ((gd['totals_monthly'] as List?) ?? const []).map((e) => (e as num? ?? 0).toInt()).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Penambahan Pelanggan Baru',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '+${gd['total_penambahan'] ?? 0} Pelanggan',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                DropdownButton<int>(
                  value: _growthYear,
                  isDense: true,
                  items: availableYears
                      .map((y) => DropdownMenuItem(value: y, child: Text('Tahun $y')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _growthYear = v);
                      _reloadGrowth();
                    }
                  },
                ),
                DropdownButton<int?>(
                  value: _growthMonth,
                  isDense: true,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua Bulan')),
                    ...List.generate(
                      12,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text(
                          BillingCalculator.formatPeriode(
                            '2026-${(i + 1).toString().padLeft(2, '0')}',
                            includeCode: false,
                          ).split(' ').first,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _growthMonth = v);
                    _reloadGrowth();
                  },
                ),
                DropdownButton<int?>(
                  value: _growthJalurId,
                  isDense: true,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua Jalur')),
                    ...jalurs.map(
                      (j) => DropdownMenuItem(
                        value: (j['id'] as num).toInt(),
                        child: Text((j['nama_jalur'] ?? '').toString()),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _growthJalurId = v);
                    _reloadGrowth();
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            WaterBarChart(
              labels: labels,
              values: values,
              unitSuffix: 'pelanggan',
              barColor: scheme.tertiary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgingCard(BuildContext context) {
    final aging = _data?['chart_arrears_aging'] is Map
        ? Map<String, dynamic>.from(_data!['chart_arrears_aging'] as Map)
        : <String, dynamic>{};
    final labels = ((aging['labels'] as List?) ?? const []).map((e) => e.toString()).toList();
    final counts = ((aging['counts'] as List?) ?? const [])
        .map((e) => (e as num? ?? 0).toInt())
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Distribusi Umur Tunggakan Pelanggan',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            WaterBarChart(
              labels: labels,
              values: counts,
              unitSuffix: 'pelanggan',
              barColor: Theme.of(context).colorScheme.error,
              height: 148,
            ),
          ],
        ),
      ),
    );
  }
}

/// 2. Persetujuan Versi Tarif oleh Pimpinan
class PimpinanTarifScreen extends ConsumerStatefulWidget {
  const PimpinanTarifScreen({super.key});

  @override
  ConsumerState<PimpinanTarifScreen> createState() => _PimpinanTarifScreenState();
}

class _PimpinanTarifScreenState extends ConsumerState<PimpinanTarifScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _pending = const [];
  List<Map<String, dynamic>> _active = const [];
  List<Map<String, dynamic>> _history = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/pimpinan/tarif');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _pending = _mapList(data['pending']);
        _active = _mapList(data['active']);
        _history = _mapList(data['history']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) => ((raw as List?) ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  Future<void> _openDecideDialog(Map<String, dynamic> tarif, String aksi) async {
    final noteCtrl = TextEditingController();
    final isSelf = tarif['is_self_proposed'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(aksi == 'setujui' ? 'Setujui Versi Tarif?' : 'Tolak Usulan Tarif?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${tarif['nama_golongan']} v${tarif['nomor_versi']} • ${BillingCalculator.formatRupiah((tarif['tarif_per_m3'] as num).toInt())}/m³',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (isSelf) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: M3Theme.warningBg(ctx),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Perhatian Multi-Role: Usulan ini diajukan oleh akun Anda sendiri dan akan ditandai khusus pada jejak audit.',
                  style: TextStyle(fontSize: 12, color: M3Theme.warningFg(ctx)),
                ),
              ),
            ],
            const SizedBox(height: 12),
            NoteTemplateChips(
              controller: noteCtrl,
              templates: aksi == 'setujui'
                  ? const [
                      'Disetujui sesuai hasil musyawarah',
                      'Disetujui berlaku periode berikutnya',
                    ]
                  : const [
                      'Ditolak, perlu peninjauan ulang tarif',
                      'Ditolak, tunggu evaluasi kas bulan ini',
                    ],
            ),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Catatan Keputusan Pimpinan (wajib)',
                hintText: 'Minimal 5 karakter...',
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
              if (noteCtrl.text.trim().length < 5) {
                AppToast.warning(ctx, 'Catatan keputusan minimal 5 karakter.');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(aksi == 'setujui' ? 'Ya, Setujui' : 'Ya, Tolak'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/pimpinan/tarif/${tarif['id']}/decide',
        data: {'aksi': aksi, 'catatan_persetujuan': noteCtrl.text.trim()},
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Keputusan disimpan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Persetujuan Tarif',
      subtitle: '${_pending.length} usulan menunggu persetujuan',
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
                  Text(
                    'Menunggu Persetujuan (${_pending.length})',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  if (_pending.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Text(
                          'Tidak ada usulan perubahan tarif yang menunggu persetujuan.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    ..._pending.map((t) => Card(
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
                                        '${t['nama_golongan']} • Versi v${t['nomor_versi']}',
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: M3Theme.warningBg(context),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        'Menunggu',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: M3Theme.warningFg(context),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Tarif Usulan: ${BillingCalculator.formatRupiah((t['tarif_per_m3'] as num).toInt())}/m³ • Abodemen: ${BillingCalculator.formatRupiah((t['biaya_abodemen'] as num).toInt())}',
                                  style: M3Theme.monoStyle(context, fontSize: 12.5),
                                ),
                                Text(
                                  'Diajukan oleh ${t['diajukan_oleh']} • Berlaku mulai ${t['berlaku_mulai']}',
                                  style: TextStyle(
                                    fontSize: 11.8,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.icon(
                                        onPressed: () => _openDecideDialog(t, 'setujui'),
                                        icon: const Icon(Icons.check_rounded, size: 17),
                                        label: const Text('Setujui'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _openDecideDialog(t, 'tolak'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: scheme.error,
                                          side: BorderSide(color: scheme.error),
                                        ),
                                        icon: const Icon(Icons.close_rounded, size: 17),
                                        label: const Text('Tolak'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )),
                  const SizedBox(height: 16),
                  const Text(
                    'Tarif Aktif Saat Ini',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ..._active.map((t) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                            '${t['nama_golongan']} (v${t['nomor_versi']})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            'Abodemen ${BillingCalculator.formatRupiah((t['biaya_abodemen'] as num).toInt())} • Berlaku ${t['berlaku_mulai']}',
                          ),
                          trailing: Text(
                            '${BillingCalculator.formatRupiah((t['tarif_per_m3'] as num).toInt())}/m³',
                            style: M3Theme.monoStyle(
                              context,
                              fontSize: 13,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      )),
                  if (_history.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Riwayat Versi Tarif',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    ..._history.take(10).map((t) => Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            dense: true,
                            title: Text('${t['nama_golongan']} v${t['nomor_versi']} (${t['status']})'),
                            subtitle: Text(
                              '${BillingCalculator.formatRupiah((t['tarif_per_m3'] as num).toInt())}/m³ • ${t['catatan_persetujuan'] ?? '-'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )),
                  ],
                ],
              ),
            ),
    );
  }
}

/// 3. Persetujuan Koreksi & Jejak Audit Pimpinan
class PimpinanAuditScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const PimpinanAuditScreen({super.key, this.embedded = false});

  @override
  ConsumerState<PimpinanAuditScreen> createState() => _PimpinanAuditScreenState();
}

class _PimpinanAuditScreenState extends ConsumerState<PimpinanAuditScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  bool _loading = true;
  List<Map<String, dynamic>> _koreksi = const [];
  List<Map<String, dynamic>> _logs = const [];

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/pimpinan/audit');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _koreksi = ((data['koreksi'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _logs = ((data['audit_logs'] as List?) ?? const [])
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

  Future<void> _resolve(Map<String, dynamic> k, String aksi) async {
    final noteCtrl = TextEditingController();
    final stanCtrl = TextEditingController(
      text: (k['nilai_sesudah'] is Map
              ? ((k['nilai_sesudah']['stan_kini_rekomendasi_admin'] ??
                      k['nilai_sesudah']['stan_kini_usulan']) ??
                  '')
              : '')
          .toString(),
    );
    final isMeter = k['entitas_tipe'] == 'pembacaan_meter';
    final isSelf = k['is_self_requested'] == true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(aksi == 'setujui' ? 'Setujui Koreksi?' : 'Tolak Koreksi?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tipe: ${SkyStatusLabels.format(k['entitas_tipe']?.toString())} • Pemohon: ${k['pemohon_name']}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (isSelf) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: M3Theme.warningBg(ctx),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Perhatian Multi-Role: Permohonan ini diajukan oleh akun Anda sendiri dan tercatat pada audit log.',
                    style: TextStyle(fontSize: 12, color: M3Theme.warningFg(ctx)),
                  ),
                ),
              ],
              if (isMeter && aksi == 'setujui') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: stanCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Stan Kini Baru (m³)',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              NoteTemplateChips(
                controller: noteCtrl,
                templates: aksi == 'setujui'
                    ? const [
                        'Disetujui sesuai bukti foto meter',
                        'Disetujui berdasarkan verifikasi Admin',
                        'Disetujui untuk penyesuaian pembukuan',
                      ]
                    : const [
                        'Ditolak, data sudah sesuai fisik',
                        'Ditolak, bukti kurang lengkap',
                      ],
              ),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Catatan Pimpinan (min 5 karakter)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              if (noteCtrl.text.trim().length < 5) {
                AppToast.warning(ctx, 'Catatan Pimpinan minimal 5 karakter.');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(aksi == 'setujui' ? 'Setujui' : 'Tolak'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final body = <String, dynamic>{
        'aksi': aksi,
        'catatan_pimpinan': noteCtrl.text.trim(),
      };
      if (isMeter && aksi == 'setujui' && int.tryParse(stanCtrl.text.trim()) != null) {
        body['stan_kini_baru'] = int.parse(stanCtrl.text.trim());
      }
      final res = await ref.read(apiClientProvider).postJson(
            '/api/v1/pimpinan/koreksi/${k['id']}/resolve',
            data: body,
          );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Koreksi diproses.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final waitingCount = _koreksi.where((k) => k['status'] == 'menunggu').length;
    return SkyHorizonPageShell(
      title: 'Persetujuan & Audit',
      subtitle: waitingCount > 0
          ? '$waitingCount permohonan koreksi menunggu keputusan'
          : 'Koreksi transaksi & riwayat jejak audit',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: TabBar(
          controller: _tab,
          labelColor: M3Theme.skyDeep,
          unselectedLabelColor: Colors.white,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          indicator: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          tabs: const [
            Tab(text: 'Permohonan Koreksi'),
            Tab(text: 'Jejak Audit'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tab,
              children: [
                RefreshIndicator(
                  onRefresh: _load,
                  child: _koreksi.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(24),
                          children: const [
                            Card(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Text('Belum ada permohonan koreksi.'),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: _koreksi.length,
                          itemBuilder: (context, idx) {
                            final k = _koreksi[idx];
                            final isWaiting = k['status'] == 'menunggu';
                            final detail = k['detail'] is Map
                                ? Map<String, dynamic>.from(k['detail'] as Map)
                                : <String, dynamic>{};
                            final rawPhoto = detail['photo_url']?.toString();
                            final resolvedPhoto = ref.read(apiClientProvider).resolveMediaUrl(rawPhoto);
                            final visibleDetails = detail.entries
                                .where((e) => e.key != 'photo_url' && e.value != null && e.value.toString().isNotEmpty)
                                .toList();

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
                                            '${SkyStatusLabels.format(k['entitas_tipe']?.toString())} #${k['entitas_id']}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        SkyStatusPill(status: k['status']?.toString()),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Pemohon: ${k['pemohon_name']}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      (k['alasan_koreksi'] ?? '-').toString(),
                                      style: const TextStyle(fontSize: 12.8),
                                    ),
                                    if (visibleDetails.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainer,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Column(
                                          children: visibleDetails
                                              .map((e) => Padding(
                                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                                    child: Row(
                                                      children: [
                                                        Expanded(
                                                          flex: 5,
                                                          child: Text(
                                                            SkyStatusLabels.format(e.key),
                                                            style: TextStyle(
                                                              fontSize: 11.5,
                                                              color: scheme.onSurfaceVariant,
                                                            ),
                                                          ),
                                                        ),
                                                        Expanded(
                                                          flex: 6,
                                                          child: Text(
                                                            e.value.toString(),
                                                            textAlign: TextAlign.right,
                                                            style: const TextStyle(
                                                              fontSize: 11.8,
                                                              fontWeight: FontWeight.w700,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ))
                                              .toList(),
                                        ),
                                      ),
                                    ],
                                    if (resolvedPhoto != null) ...[
                                      const SizedBox(height: 8),
                                      OutlinedButton.icon(
                                        onPressed: () => SkyPhotoLightbox.show(
                                          context,
                                          imageUrl: resolvedPhoto,
                                          title: 'Bukti Foto Meter • Koreksi #${k['entitas_id']}',
                                          subtitle: 'Pemohon: ${k['pemohon_name']}',
                                        ),
                                        icon: const Icon(Icons.photo_camera_outlined, size: 17),
                                        label: const Text('Lihat Bukti Foto Meter'),
                                      ),
                                    ],
                                    if (isWaiting) ...[
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: FilledButton(
                                              onPressed: () => _resolve(k, 'setujui'),
                                              child: const Text('Setujui'),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: OutlinedButton(
                                              onPressed: () => _resolve(k, 'tolak'),
                                              child: const Text('Tolak'),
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
                RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: _logs.length,
                    itemBuilder: (context, idx) {
                      final log = _logs[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          dense: true,
                          title: Text(
                            '${SkyStatusLabels.format(log['action']?.toString())} • ${SkyStatusLabels.format(log['entity_type']?.toString())}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            '${log['actor_name']} • ${BillingCalculator.formatDateTime(log['created_at']?.toString())}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

/// 4. Laporan Strategis Pimpinan + Ekspor PDF Kop Resmi & Excel
class PimpinanLaporanScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const PimpinanLaporanScreen({super.key, this.embedded = false});

  @override
  ConsumerState<PimpinanLaporanScreen> createState() =>
      _PimpinanLaporanScreenState();
}

class _PimpinanLaporanScreenState extends ConsumerState<PimpinanLaporanScreen> {
  bool _loading = true;
  String? _periode;
  String _basis = 'periode';
  int? _jalurId;
  Map<String, dynamic>? _report;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final params = <String, dynamic>{'basis': _basis};
      if (_periode != null) params['periode'] = _periode;
      if (_jalurId != null) params['jalur_id'] = _jalurId;
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/pimpinan/laporan',
            queryParameters: params,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _report = data;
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
    final scheme = Theme.of(context).colorScheme;
    final periods = ((_report?['periods'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    final rows = ((_report?['rows'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final totals = _report?['totals'] is Map
        ? Map<String, dynamic>.from(_report!['totals'] as Map)
        : <String, dynamic>{};

    final kolPct = (totals['kolektibilitas_pct'] as num? ?? 0).toDouble().clamp(0.0, 100.0);
    final totalSaldoMengendap = (totals['total_saldo_mengendap'] as num? ?? 0).toInt();

    return SkyHorizonPageShell(
      title: 'Laporan Strategis',
      subtitle: _periode != null && _periode!.isNotEmpty
          ? BillingCalculator.formatPeriode(_periode!)
          : 'Rekapitulasi strategis KP-SPAMS Tirta Tama',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: _loading
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkySegmentedTabs(
                  labels: const ['Per Periode Tagihan', 'Per Tanggal Bayar'],
                  selectedIndex: _basis == 'kas' ? 1 : 0,
                  onSkyHeader: true,
                  onChanged: (idx) {
                    final next = idx == 1 ? 'kas' : 'periode';
                    if (next != _basis) {
                      setState(() => _basis = next);
                      _load();
                    }
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total Kolektibilitas Periode',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.84),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${kolPct.toStringAsFixed(1)}%',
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
                    if (periods.isNotEmpty)
                      SkyFilterPill(
                        icon: Icons.calendar_month_rounded,
                        label: BillingCalculator.formatPeriode(
                          periods.contains(_periode) ? _periode! : periods.first,
                          includeCode: false,
                          shortMonth: true,
                        ),
                        active: true,
                        onTap: () async {
                          final picked = await SkySelectorSheet.show<String>(
                            context,
                            icon: Icons.calendar_month_rounded,
                            title: 'Pilih Periode Laporan',
                            options: periods
                                .map((p) => SkySelectorOption(
                                      value: p,
                                      label: BillingCalculator.formatPeriode(p),
                                    ))
                                .toList(),
                            selectedValue: periods.contains(_periode) ? _periode : periods.first,
                          );
                          if (picked != null && picked != _periode) {
                            setState(() => _periode = picked);
                            _load();
                          }
                        },
                      ),
                  ],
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
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            final user = ref.read(caterAuthProvider).user;
                            final sigMap = _report?['signatories'] is Map
                                ? Map<String, dynamic>.from(
                                    _report!['signatories'] as Map)
                                : user?.signatories;
                            final sigParams =
                                await SkyPdfSignatorySheet.pick(
                              context,
                              signatories: sigMap,
                              includePimpinan: true,
                              includeBendahara: false,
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
                                  '/api/v1/pimpinan/laporan/export/pdf',
                              queryParameters: {
                                if (_periode != null)
                                  'periode': _periode,
                                if (_jalurId != null)
                                  'jalur_id': _jalurId,
                                'basis': _basis,
                                ...sigParams,
                              },
                              filename:
                                  'laporan-strategis-${_periode ?? "aktif"}.pdf',
                              mimeType: 'application/pdf',
                              subject:
                                  'Laporan Strategis KP-SPAMS Tirta Tama',
                            );
                          },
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
                            endpoint: '/api/v1/pimpinan/laporan/export/excel',
                            queryParameters: {
                              if (_periode != null) 'periode': _periode,
                              if (_jalurId != null) 'jalur_id': _jalurId,
                              'basis': _basis,
                            },
                            filename: 'laporan-strategis-${_periode ?? "aktif"}.xlsx',
                            mimeType:
                                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                            subject: 'Laporan Strategis Excel KP-SPAMS Tirta Tama',
                          ),
                          icon: const Icon(Icons.table_chart_outlined, size: 18),
                          label: const Text('Ekspor Excel'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SkyKeyValueCard(
                    title: 'Ringkasan Keseluruhan Periode',
                    trailing: SkyStatusPill(
                      status: kolPct >= 80 ? 'lunas' : 'sebagian',
                      labelOverride: '${kolPct.toStringAsFixed(1)}% Kolektibel',
                    ),
                    items: [
                      SkyKeyValueItem(
                        label: 'Tagihan Terbit',
                        value: BillingCalculator.formatRupiah((totals['total_tagihan'] as num? ?? 0).toInt()),
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Terbayar',
                        value: BillingCalculator.formatRupiah((totals['total_terbayar'] as num? ?? 0).toInt()),
                        mono: true,
                        valueColor: scheme.tertiary,
                      ),
                      SkyKeyValueItem(
                        label: 'Sisa Tunggakan',
                        value: BillingCalculator.formatRupiah((totals['sisa_tunggakan'] as num? ?? 0).toInt()),
                        mono: true,
                        valueColor: scheme.error,
                      ),
                      SkyKeyValueItem(
                        label: 'Saldo Mengendap di Petugas',
                        value: BillingCalculator.formatRupiah(totalSaldoMengendap),
                        mono: true,
                        valueColor: totalSaldoMengendap > 0 ? const Color(0xFFB45309) : scheme.tertiary,
                      ),
                      SkyKeyValueItem(
                        label: 'Total Volume Air',
                        value: '${totals['volume_m3'] ?? 0} m³',
                        mono: true,
                        valueColor: scheme.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 8),
                    child: Text(
                      'Kinerja per Jalur (${rows.length})',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  ...rows.map((r) {
                    final rPct = (r['kolektibilitas_pct'] as num? ?? 0).toDouble().clamp(0.0, 100.0);
                    final pengampu = (r['pengampu_label'] ?? 'Belum ditugaskan').toString();
                    final saldo = (r['saldo_mengendap'] as num? ?? 0).toInt();
                    final tagihan = (r['total_tagihan'] as num? ?? 0).toInt();
                    final cashless = (r['digital_midtrans'] as num? ?? 0).toInt();
                    final tunggakan = (r['sisa_tunggakan'] as num? ?? 0).toInt();
                    final pelAktif = (r['pelanggan_aktif'] as num? ?? 0).toInt();
                    final pctColor = rPct >= 85
                        ? const Color(0xFF047857)
                        : (rPct >= 60 ? const Color(0xFFB45309) : scheme.error);

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${r['nama_jalur']} (${r['kode_jalur'] ?? '-'})',
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Icon(Icons.person_outline_rounded, size: 14, color: scheme.onSurfaceVariant),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              '$pengampu • $pelAktif plg aktif',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.8,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SkyStatusPill(
                                  status: rPct >= 85 ? 'lunas' : (rPct >= 60 ? 'sebagian' : 'belum'),
                                  labelOverride: '${rPct.toStringAsFixed(1)}%',
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: rPct / 100.0,
                                minHeight: 6,
                                backgroundColor: scheme.surfaceContainerHighest,
                                color: pctColor,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _laporanMiniStat(
                                    context,
                                    label: 'Tagihan Terbit',
                                    value: BillingCalculator.formatRupiah(tagihan),
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _laporanMiniStat(
                                    context,
                                    label: 'Cashless',
                                    value: BillingCalculator.formatRupiah(cashless),
                                    color: scheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _laporanMiniStat(
                                    context,
                                    label: 'Sisa Tunggakan',
                                    value: BillingCalculator.formatRupiah(tunggakan),
                                    color: tunggakan > 0 ? scheme.error : scheme.tertiary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _laporanMiniStat(
                                    context,
                                    label: 'Saldo Mengendap',
                                    value: BillingCalculator.formatRupiah(saldo),
                                    color: saldo > 0 ? const Color(0xFFB45309) : scheme.tertiary,
                                    highlight: saldo > 0,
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

  Widget _laporanMiniStat(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
    bool highlight = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlight
            ? const Color(0xFFFEF3C7).withValues(alpha: 0.6)
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? const Color(0xFFF59E0B).withValues(alpha: 0.4)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10.6, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: M3Theme.monoStyle(
              context,
              fontSize: 12.6,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
