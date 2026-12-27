import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/api_config.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/theme/m3_theme.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

/// Shell Utama Mobile Cater — 100% sesuai Mockup (4 Tab: Jalur, Catat, Setoran, Akun)
/// Mempertahankan Sticky Control Card, Multi-Periode Picker, Mode Malam penuh, & Sinkronisasi SQLite.
class CaterHomeScreen extends ConsumerStatefulWidget {
  const CaterHomeScreen({super.key});

  @override
  ConsumerState<CaterHomeScreen> createState() => _CaterHomeScreenState();
}

class _CaterHomeScreenState extends ConsumerState<CaterHomeScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _filter = 'semua'; // semua | belum | sudah | tunggakan
  int _selectedTab = 0; // 0 = Jalur, 1 = Catat, 2 = Setoran, 3 = Akun

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(caterDataProvider.notifier).pullFromServer();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<CustomerItem> _applyFilters(List<CustomerItem> all, {bool onlyUnrecorded = false}) {
    return all.where((c) {
      if (onlyUnrecorded && c.sudahDicatatPeriodeIni) return false;
      if (!onlyUnrecorded) {
        if (_filter == 'belum' && c.sudahDicatatPeriodeIni) return false;
        if (_filter == 'sudah' && !c.sudahDicatatPeriodeIni) return false;
        if (_filter == 'tunggakan' && c.jumlahTunggakan == 0) return false;
      }

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return c.nomorIdPelanggan.toLowerCase().contains(q) ||
            c.namaLengkap.toLowerCase().contains(q) ||
            c.alamat.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  Future<void> _showPeriodPicker(CaterDataState data) async {
    final periods = data.availablePeriods;
    if (periods.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tekan ikon Sync untuk memuat daftar periode dari Admin.')),
      );
      return;
    }

    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pilih Periode Pencatatan',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pilih periode bulan yang dibuka oleh Admin Tata Usaha.',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: periods.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final p = periods[idx];
                      final isSelected = p.periode == data.periode;
                      return Material(
                        color: isSelected ? scheme.primaryContainer : scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.of(ctx).pop(p.periode),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Icon(
                                  p.isOpen ? Icons.lock_open_rounded : Icons.lock_rounded,
                                  size: 18,
                                  color: p.isOpen ? scheme.tertiary : scheme.error,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            p.periode,
                                            style: M3Theme.monoStyle(
                                              ctx,
                                              fontSize: 14.5,
                                              color: isSelected ? scheme.onPrimaryContainer : scheme.onSurface,
                                            ),
                                          ),
                                          if (p.isAktif) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: scheme.primary,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                'AKTIF',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: scheme.onPrimary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (p.catatan != null && p.catatan!.isNotEmpty)
                                        Text(
                                          p.catatan!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                                        ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: p.isOpen ? scheme.tertiaryContainer : scheme.errorContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    p.isOpen ? 'DIBUKA' : 'DITUTUP',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: p.isOpen
                                          ? scheme.onTertiaryContainer
                                          : scheme.onErrorContainer,
                                    ),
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
              ],
            ),
          ),
        );
      },
    );

    if (chosen != null && chosen != data.periode && mounted) {
      final ok = await ref.read(caterDataProvider.notifier).pullFromServer(periode: chosen);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Berpindah ke periode pencatatan $chosen.'
                : 'Gagal memuat periode $chosen: ${ref.read(caterDataProvider).syncError ?? "Offline"}',
          ),
        ),
      );
    }
  }

  /// Modal Sinkronisasi SQLite — 100% sesuai Mockup Sinkronisasi SQLite
  void _openSqliteSyncSheet(CaterDataState data) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final pendingData = data.pendingQueue.where((e) => e.dataSyncStatus != 'synced').length;
        final failedPhotos = data.pendingQueue.where((e) => e.photoSyncStatus == 'failed').length;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sinkronisasi SQLite',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Penyimpanan Sementara Offline',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),

                // Status Penyimpanan Lokal (Kotak Amber & Merah Muda persis Mockup)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Status Penyimpanan Lokal', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: M3Theme.warningBg(ctx),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    '$pendingData Data',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: M3Theme.warningFg(ctx),
                                    ),
                                  ),
                                  Text(
                                    'Menunggu Sinkron',
                                    style: TextStyle(fontSize: 11, color: M3Theme.warningFg(ctx)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: scheme.errorContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    '$failedPhotos Foto',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onErrorContainer,
                                    ),
                                  ),
                                  Text(
                                    'Gagal Unggah',
                                    style: TextStyle(fontSize: 11, color: scheme.onErrorContainer),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Data disimpan sementara di penyimpanan lokal perangkat sebelum disinkronkan ke server pusat.',
                        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                const Text('Antrean Sinkronisasi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                const SizedBox(height: 8),
                if (data.pendingQueue.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: scheme.onTertiaryContainer, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Semua data sudah tersinkron dengan server.',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: scheme.onTertiaryContainer),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...data.pendingQueue.take(5).map((item) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item.nomorIdPelanggan} • ${item.namaPelanggan}',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  Text(
                                    'Catat Meter: ${item.stanKini} m³ (${item.periode})',
                                    style: M3Theme.monoStyle(ctx, fontSize: 11.5, fontWeight: FontWeight.w400, color: scheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: M3Theme.warningBg(ctx),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Menunggu',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: M3Theme.warningFg(ctx)),
                              ),
                            ),
                          ],
                        ),
                      )),
                const SizedBox(height: 14),

                FilledButton.icon(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    final ok = await ref.read(caterDataProvider.notifier).pullFromServer(periode: data.periode);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ok ? 'Sinkronisasi server selesai.' : 'Gagal terhubung ke server.'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Sinkronkan Sekarang'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.logout_rounded, color: Theme.of(ctx).colorScheme.error),
        title: const Text('Keluar dari Akun?'),
        content: const Text('Sesi token Cater di perangkat ini akan dicabut. Pastikan catatan lapangan sudah tersinkron.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await ref.read(caterAuthProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(caterAuthProvider);
    final data = ref.watch(caterDataProvider);
    final themeMode = ref.watch(themeModeProvider);
    final scheme = Theme.of(context).colorScheme;

    final jalur = auth.user?.jalurPenugasan.isNotEmpty == true
        ? auth.user!.jalurPenugasan.first
        : null;
    final jalurTitle = jalur != null ? 'Jalur ${jalur.kodeJalur}' : 'Jalur Penugasan';
    final jalurSub = jalur?.namaJalur ?? 'Desa Tanjung Makmur';

    final String appBarTitle;
    final String appBarSub;
    switch (_selectedTab) {
      case 0:
        appBarTitle = jalurTitle;
        appBarSub = '$jalurSub • ${data.periode}';
        break;
      case 1:
        appBarTitle = 'Catat Meter Cepat';
        appBarSub = 'Pelanggan belum terbaca • Periode ${data.periode}';
        break;
      case 2:
        appBarTitle = 'Setoran Tunai';
        appBarSub = 'Periode: ${data.periode}';
        break;
      default:
        appBarTitle = 'Akun Petugas';
        appBarSub = 'Unit Teknis Lapangan';
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(appBarTitle),
            Text(
              appBarSub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sinkronkan dengan Server',
            onPressed: data.isSyncing
                ? null
                : () async {
                    final ok = await ref
                        .read(caterDataProvider.notifier)
                        .pullFromServer(periode: data.periode);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Sinkronisasi periode ${ref.read(caterDataProvider).periode} selesai (${ref.read(caterDataProvider).customers.length} pelanggan).'
                              : 'Gagal sinkron: ${ref.read(caterDataProvider).syncError ?? "Mode offline"}',
                        ),
                      ),
                    );
                  },
            icon: data.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
          ),
          IconButton(
            tooltip: 'Mode Terang / Gelap',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              themeMode == ThemeMode.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
        ],
      ),
      body: switch (_selectedTab) {
        0 => _buildJalurTab(context, data, onlyUnrecorded: false),
        1 => _buildJalurTab(context, data, onlyUnrecorded: true),
        2 => _buildSetoranTab(context, data),
        _ => _buildAkunTab(context, auth, data, themeMode),
      },
      // 4-Tab Bottom Navigation Bar Persis Mockup (Jalur, Catat, Setoran, Akun)
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedTab,
          onDestinationSelected: (idx) => setState(() => _selectedTab = idx),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.people_outline_rounded),
              selectedIcon: Icon(Icons.people_rounded),
              label: 'Jalur',
            ),
            NavigationDestination(
              icon: Icon(Icons.edit_note_outlined),
              selectedIcon: Icon(Icons.edit_note_rounded),
              label: 'Catat',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: 'Setoran',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Akun',
            ),
          ],
        ),
      ),
    );
  }

  /// TAB 0 (Jalur) & TAB 1 (Catat Cepat) — Unified Sticky Control Card + List
  Widget _buildJalurTab(BuildContext context, CaterDataState data, {required bool onlyUnrecorded}) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = _applyFilters(data.customers, onlyUnrecorded: onlyUnrecorded);
    final total = data.customers.length;
    final recorded = data.recordedCount;
    final remaining = total - recorded;
    final progress = total > 0 ? recorded / total : 0.0;
    final isOffline = data.syncError != null || data.pendingQueue.isNotEmpty;

    return Column(
      children: [
        // ── SINGLE UNIFIED STICKY CONTROL CARD (Status + Periode + Progres + Search + Filter) ──
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Baris 1: Status Pill (Online HTTPS / Offline - SQLite) + Pemilih Periode
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _openSqliteSyncSheet(data),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: isOffline ? M3Theme.warningBg(context) : scheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: isOffline ? M3Theme.warningFg(context) : scheme.tertiary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isOffline ? 'Offline - SQLite (${data.pendingQueue.length})' : 'Online HTTPS',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isOffline ? M3Theme.warningFg(context) : scheme.onTertiaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    // Pemilih Periode (bisa pindah ke bulan depan/belakang yang dibuka Admin)
                    Material(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _showPeriodPicker(data),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                data.isPeriodeOpen
                                    ? Icons.calendar_today_rounded
                                    : Icons.lock_clock_rounded,
                                size: 13,
                                color: data.isPeriodeOpen ? scheme.onPrimaryContainer : scheme.error,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                data.periode,
                                style: M3Theme.monoStyle(
                                  context,
                                  fontSize: 12,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: scheme.onPrimaryContainer,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Baris 2: Progress Box (Persis Mockup: "18 / 45 Pelanggan Terbaca")
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$recorded / $total Pelanggan Terbaca',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          Text(
                            '$remaining Belum Terbaca',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          color: scheme.primary,
                          backgroundColor: scheme.outlineVariant,
                        ),
                      ),
                    ],
                  ),
                ),

                if (!data.isPeriodeOpen) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lock_clock_rounded, size: 15, color: scheme.onErrorContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Periode ${data.periode} ditutup Admin. Pilih periode lain yang dibuka.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 10),

                // Baris 3: Search Bar
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  style: TextStyle(color: scheme.onSurface, fontSize: 13.5),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    hintText: 'Cari nama atau ID pelanggan...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          )
                        : null,
                  ),
                ),

                if (!onlyUnrecorded) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip(context, 'semua', 'Semua ($total)'),
                        const SizedBox(width: 6),
                        _buildFilterChip(context, 'belum', 'Belum ($remaining)'),
                        const SizedBox(width: 6),
                        _buildFilterChip(context, 'sudah', 'Terbaca ($recorded)'),
                        const SizedBox(width: 6),
                        _buildFilterChip(context, 'tunggakan', 'Tunggakan'),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        // ── SCROLLABLE DAFTAR PELANGGAN ──
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref.read(caterDataProvider.notifier).pullFromServer(periode: data.periode),
            child: filtered.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Icon(Icons.water_drop_outlined, size: 40, color: scheme.onSurfaceVariant),
                              const SizedBox(height: 8),
                              Text(
                                onlyUnrecorded && total > 0
                                    ? 'Semua pelanggan pada periode ${data.periode} sudah tercatat!'
                                    : (data.customers.isEmpty
                                        ? 'Belum ada data jalur. Tarik ke bawah atau tekan ikon Sync.'
                                        : 'Tidak ada pelanggan cocok dengan pencarian.'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final customer = filtered[idx];
                      return _CustomerCard(
                        customer: customer,
                        onTap: () => context.push('/reading', extra: customer),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  /// TAB 2: SETORAN TUNAI (100% Persis Mockup Menu Setoran — data pembayaran penuh di Iterasi 2)
  Widget _buildSetoranTab(BuildContext context, CaterDataState data) {
    final scheme = Theme.of(context).colorScheme;
    final recordedCustomers = data.customers.where((c) => c.sudahDicatatPeriodeIni).toList();
    final totalTagihanTerbit = recordedCustomers.fold<int>(
      0,
      (sum, c) => sum + (c.catatanPeriodeIni?.totalTagihan ?? 0),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Tunai Diterima',
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                Text(
                  BillingCalculator.formatRupiah(0),
                  style: M3Theme.monoStyle(context, fontSize: 26, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: M3Theme.warningBg(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 14, color: M3Theme.warningFg(context)),
                      const SizedBox(width: 6),
                      Text(
                        'Belum Disetor ke Bendahara',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: M3Theme.warningFg(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 16, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${recordedCustomers.length} tagihan terbit periode ${data.periode} (${BillingCalculator.formatRupiah(totalTagihanTerbit)})',
                        style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: scheme.onPrimaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pencatatan pembayaran tunai lapangan terkunci & verifikasi setoran Bendahara akan diaktifkan penuh pada Iterasi 2.',
                  style: TextStyle(fontSize: 12.5, color: scheme.onPrimaryContainer),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        const Text('Riwayat Pencatatan Terbaru', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 10),

        if (recordedCustomers.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Belum ada catatan meter pada periode ${data.periode}.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else
          ...recordedCustomers.take(15).map((c) {
            final rec = c.catatanPeriodeIni;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  onTap: () => context.push('/reading', extra: c),
                  title: Text(
                    '${c.nomorIdPelanggan} • ${c.namaLengkap}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    c.alamat,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        BillingCalculator.formatRupiah(rec?.totalTagihan ?? 0),
                        style: M3Theme.monoStyle(context, fontSize: 13),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_rounded, size: 10, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 3),
                            Text('Terkunci', style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  /// TAB 3: AKUN PETUGAS (100% Persis Mockup Akun Petugas)
  Widget _buildAkunTab(
    BuildContext context,
    CaterAuthState auth,
    CaterDataState data,
    ThemeMode themeMode,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final user = auth.user;
    final baseUrl = ref.read(localCacheProvider).readBaseUrl() ?? ApiConfig.defaultBaseUrl;
    final initials = (user?.name ?? 'C')
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e[0].toUpperCase())
        .join();
    final jalur = user?.jalurPenugasan.isNotEmpty == true ? user!.jalurPenugasan.first : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Kartu Profil (Persis Mockup Akun Petugas)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: Text(
                    initials.isEmpty ? 'C' : initials,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name ?? 'Petugas Cater',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Cater • Unit Teknis (Peran Tunggal)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Kartu Jalur Penugasan & Status Perangkat (Persis Mockup)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Jalur Penugasan', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text(
                  jalur != null
                      ? 'Jalur ${jalur.kodeJalur} (${jalur.namaJalur}) • ${data.customers.length} Pelanggan'
                      : 'Belum ditugaskan',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const Divider(height: 22),
                Text('Status Perangkat', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: data.syncError == null ? scheme.tertiary : M3Theme.warningFg(context),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      data.syncError == null ? 'Online (HTTPS)' : 'Mode Offline Lokal',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: data.syncError == null ? scheme.tertiary : M3Theme.warningFg(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  baseUrl,
                  style: M3Theme.monoStyle(context, fontSize: 11.5, fontWeight: FontWeight.w400, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Daftar Menu Akun (Persis Mockup + Mode Malam)
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.sync_rounded, color: scheme.primary),
                title: const Text('Sinkronisasi Offline SQLite', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text('${data.pendingQueue.length} antrean tertunda', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openSqliteSyncSheet(data),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: Icon(
                  themeMode == ThemeMode.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  color: scheme.primary,
                ),
                title: const Text('Mode Malam (Dark Mode)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                  themeMode == ThemeMode.dark ? 'Aktif' : 'Nonaktif (Tema Terang)',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                value: themeMode == ThemeMode.dark,
                onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.print_outlined, color: scheme.primary),
                title: const Text('Uji Struk Thermal 58mm', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  final sample = ref.read(printerServiceProvider).buildReceiptText(
                        nomorIdPelanggan: '010001',
                        namaPelanggan: 'Contoh Pelanggan',
                        periode: data.periode,
                        stanLalu: 100,
                        stanKini: 112,
                        pemakaianM3: 12,
                        biayaPemakaian: 30000,
                        biayaAbodemen: 5000,
                        totalTagihan: 35000,
                        statusTagihan: 'BELUM BAYAR',
                        namaCater: user?.name ?? 'Cater',
                      );
                  ref.read(printerServiceProvider).printOrSimulate(context, receiptText: sample);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.info_outline_rounded, color: scheme.onSurfaceVariant),
                title: const Text('Tentang Aplikasi (v0.1.0)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text('KP-SPAMS Tirta Tama • @${user?.username ?? '-'}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        OutlinedButton(
          onPressed: _confirmLogout,
          style: OutlinedButton.styleFrom(
            foregroundColor: scheme.error,
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: const Text('Keluar Akun'),
        ),
      ],
    );
  }

  Widget _buildFilterChip(BuildContext context, String key, String label) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _filter == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: scheme.primaryContainer,
      backgroundColor: scheme.surfaceContainerLow,
      side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant),
      onSelected: (_) => setState(() => _filter = key),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  final CustomerItem customer;
  final VoidCallback onTap;

  const _CustomerCard({required this.customer, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rec = customer.catatanPeriodeIni;
    final laporan = rec?.laporanSalahCatat;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${customer.nomorIdPelanggan} • ${customer.namaLengkap}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: customer.sudahDicatatPeriodeIni
                                ? scheme.tertiaryContainer
                                : scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            customer.sudahDicatatPeriodeIni ? 'Terbaca' : 'Belum Terbaca',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: customer.sudahDicatatPeriodeIni
                                  ? scheme.onTertiaryContainer
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      customer.alamat,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          customer.sudahDicatatPeriodeIni && rec != null
                              ? '${rec.stanLalu} m³ → ${rec.stanKini} m³ (${rec.pemakaianM3} m³)'
                              : '${customer.stanLalu} m³ • ${customer.namaGolongan}',
                          style: M3Theme.monoStyle(
                            context,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: customer.sudahDicatatPeriodeIni ? scheme.tertiary : scheme.onSurfaceVariant,
                          ),
                        ),
                        if (laporan != null && laporan.status == 'menunggu')
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: M3Theme.warningBg(context),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Laporan Koreksi',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: M3Theme.warningFg(context),
                              ),
                            ),
                          ),
                        if (customer.jumlahTunggakan > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Tunggakan ${BillingCalculator.formatRupiah(customer.totalTunggakan)}',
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
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
