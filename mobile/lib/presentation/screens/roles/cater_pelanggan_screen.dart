import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/m3_theme.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../providers/cater_providers.dart';

/// ── Kelola Pelanggan Khusus Role Cater (Scoping Jalur Penugasan + Mengikuti Toggle Read/Write Admin) ──
class CaterPelangganScreen extends ConsumerStatefulWidget {
  const CaterPelangganScreen({super.key});

  @override
  ConsumerState<CaterPelangganScreen> createState() =>
      _CaterPelangganScreenState();
}

class _CaterPelangganScreenState extends ConsumerState<CaterPelangganScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  bool _loading = true;
  bool _canWrite = false;
  String _unitLabel = 'm³';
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

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final params = <String, dynamic>{
        'include_all_status': '1',
      };
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['q'] = _searchCtrl.text.trim();
      }
      if (_selectedJalurId != null) params['jalur_id'] = _selectedJalurId;
      if (_selectedStatus != null && _selectedStatus!.isNotEmpty) {
        params['status'] = _selectedStatus;
      }

      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/cater/customers',
            queryParameters: params,
          );
      final meta = res['meta'] is Map
          ? Map<String, dynamic>.from(res['meta'] as Map)
          : const <String, dynamic>{};
      final items = ((res['data'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final jalurs = ((meta['jalurs'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      if (!mounted) return;
      setState(() {
        _items = items;
        _jalurs = jalurs;
        _total = (meta['total'] as num?)?.toInt() ?? items.length;
        _canWrite = meta['cater_customer_write_enabled'] == true;
        _unitLabel = (meta['meter_unit_label'] ?? 'm³').toString();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _openCreate() async {
    if (!_canWrite) {
      AppToast.warning(
        context,
        'Mode Read-Only aktif. Hubungi Admin untuk mengaktifkan hak ubah pelanggan.',
      );
      return;
    }
    final changed = await context.push<bool>('/cater/pelanggan/create');
    if (changed == true && mounted) {
      await _load();
      await ref.read(caterDataProvider.notifier).pullFromServer(
            periode: ref.read(caterDataProvider).periode,
          );
    }
  }

  Future<void> _openDetailSheet(Map<String, dynamic> p) async {
    final scheme = Theme.of(context).colorScheme;
    final nomorId = (p['nomor_id_pelanggan'] ?? '-').toString();
    final nama = (p['nama_lengkap'] ?? '-').toString();
    final jalur = (p['nama_jalur'] ?? '-').toString();
    final gol = (p['nama_golongan'] ?? '-').toString();
    final alamat = (p['alamat'] ?? '-').toString();
    final wa = (p['nomor_telepon'] ?? '').toString().trim();
    final status = (p['status'] ?? 'aktif').toString();
    final avg = (p['avg_pemakaian_m3'] as num? ?? 0).toDouble();
    final tglGabung = (p['tanggal_bergabung'] ?? '-').toString();

    final localCustomer = ref
        .read(caterDataProvider)
        .customers
        .where((c) => c.nomorIdPelanggan == nomorId)
        .firstOrNull;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WaterModalSheetHeader(
                icon: Icons.person_outline_rounded,
                title: '$nomorId • $nama',
                subtitle: '$jalur • $gol',
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    _sheetRow(context, 'Status', SkyStatusLabels.format(status)),
                    const Divider(height: 12),
                    _sheetRow(context, 'Alamat', alamat),
                    const Divider(height: 12),
                    _sheetRow(context, 'WhatsApp', wa.isEmpty ? 'Belum ada nomor WA' : wa),
                    const Divider(height: 12),
                    _sheetRow(
                      context,
                      'Rata-rata Pakai',
                      '${avg.toStringAsFixed(1)} $_unitLabel / bulan',
                    ),
                    const Divider(height: 12),
                    _sheetRow(context, 'Tanggal Bergabung', tglGabung),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (localCustomer != null && status == 'aktif') ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          context.push('/reading', extra: localCustomer);
                        },
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: const Text('Catat / Meter'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          context.push('/payment', extra: localCustomer);
                        },
                        icon: const Icon(Icons.payments_outlined, size: 18),
                        label: const Text('Tagihan / Bayar'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (_canWrite)
                FilledButton.tonalIcon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final changed = await context.push<bool>(
                      '/cater/pelanggan/${p['id']}/edit',
                      extra: p,
                    );
                    if (changed == true && mounted) {
                      await _load();
                      await ref.read(caterDataProvider.notifier).pullFromServer(
                            periode: ref.read(caterDataProvider).periode,
                          );
                    }
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit Data Pelanggan'),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mode Read-Only: perubahan data pelanggan dinonaktifkan oleh Admin.',
                          style: TextStyle(fontSize: 11.6, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetRow(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: M3Theme.monoStyle(
              context,
              fontSize: 12.2,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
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
      title: 'Pelanggan Jalur',
      subtitle: '$_total pelanggan • ${_canWrite ? 'Mode Read/Write' : 'Mode Read-Only'}',
      actions: [
        if (_canWrite) ...[
          SkyHeaderIconButton(
            icon: Icons.person_add_alt_1_rounded,
            tooltip: 'Tambah Pelanggan',
            onPressed: _openCreate,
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
      headerContent: Column(
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Cari ID 6 digit, nama, alamat, atau WA...',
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
                if (_jalurs.length > 1) ...[
                  ChoiceChip(
                    label: const Text('Semua Jalur', style: TextStyle(fontSize: 11.5)),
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
                  const SizedBox(width: 10),
                ],
                for (final st in const [
                  (null, 'Semua Status'),
                  ('aktif', 'Aktif'),
                  ('putus_sementara', 'Putus'),
                  ('nonaktif', 'Nonaktif'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(st.$2, style: const TextStyle(fontSize: 11.5)),
                      selected: _selectedStatus == st.$1,
                      onSelected: (_) {
                        setState(() => _selectedStatus = st.$1);
                        _load();
                      },
                    ),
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
              child: _items.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(32),
                      children: [
                        Center(
                          child: Text(
                            'Tidak ada pelanggan di jalur penugasan Anda yang cocok dengan filter.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      itemCount: _items.length,
                      itemBuilder: (context, idx) {
                        final p = _items[idx];
                        return CustomerDirectoryCard(
                          nomorId: (p['nomor_id_pelanggan'] ?? '-').toString(),
                          nama: (p['nama_lengkap'] ?? '-').toString(),
                          jalur: (p['nama_jalur'] ?? '-').toString(),
                          golongan: (p['nama_golongan'] ?? '-').toString(),
                          alamat: (p['alamat'] ?? '').toString(),
                          phone: p['nomor_telepon']?.toString(),
                          status: (p['status'] ?? 'aktif').toString(),
                          avgUsage: (p['avg_pemakaian_m3'] as num? ?? 0).toDouble(),
                          unitLabel: _unitLabel,
                          onTap: () => _openDetailSheet(p),
                        );
                      },
                    ),
            ),
    );
  }
}
