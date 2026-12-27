import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/api_config.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/theme/m3_theme.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

class CaterHomeScreen extends ConsumerStatefulWidget {
  const CaterHomeScreen({super.key});

  @override
  ConsumerState<CaterHomeScreen> createState() => _CaterHomeScreenState();
}

class _CaterHomeScreenState extends ConsumerState<CaterHomeScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _filter = 'semua'; // semua | belum | sudah | tunggakan
  int _selectedTab = 0; // 0 = Cater, 1 = Profil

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

  List<CustomerItem> _applyFilters(List<CustomerItem> all) {
    return all.where((c) {
      if (_filter == 'belum' && c.sudahDicatatPeriodeIni) return false;
      if (_filter == 'sudah' && !c.sudahDicatatPeriodeIni) return false;
      if (_filter == 'tunggakan' && c.jumlahTunggakan == 0) return false;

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
                        color: isSelected ? scheme.secondaryContainer : scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.of(ctx).pop(p.periode),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Icon(
                                  p.isOpen ? Icons.lock_open_rounded : Icons.lock_rounded,
                                  size: 20,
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
                                              fontSize: 15,
                                              color: isSelected
                                                  ? scheme.onSecondaryContainer
                                                  : scheme.onSurface,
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

    final jalurLabel = auth.user?.jalurPenugasan.isNotEmpty == true
        ? 'Jalur ${auth.user!.jalurPenugasan.first.kodeJalur}'
        : 'Jalur Penugasan';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_selectedTab == 0 ? (auth.user?.name ?? 'Petugas Cater') : 'Profil Petugas Cater'),
            Text(
              _selectedTab == 0
                  ? '$jalurLabel • Periode ${data.periode} (${data.isPeriodeOpen ? "Dibuka" : "Ditutup"})'
                  : 'KP-SPAMS Tirta Tama • Unit Teknis',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tarik Data Server (Pull-Sync)',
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
            tooltip: 'Ganti Tema Terang/Gelap',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              themeMode == ThemeMode.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
        ],
      ),
      body: _selectedTab == 0
          ? _buildCaterTab(context, data)
          : _buildProfilTab(context, auth, data, themeMode),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (idx) => setState(() => _selectedTab = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.water_drop_outlined),
            selectedIcon: Icon(Icons.water_drop_rounded),
            label: 'Cater',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  /// TAB 1: CATER — Unified Sticky Control Card (Progress + Periode + Search + Filter) + ListView
  Widget _buildCaterTab(BuildContext context, CaterDataState data) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = _applyFilters(data.customers);
    final total = data.customers.length;
    final recorded = data.recordedCount;
    final progress = total > 0 ? recorded / total : 0.0;

    return Column(
      children: [
        // ── SINGLE UNIFIED STICKY CARD (Progres + Pilih Periode + Pencarian + Filter) ──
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
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Baris 1: Progres + Pemilih Periode Pencatatan
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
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
                                  'Progres Pencatatan',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$recorded / $total pelanggan tercatat',
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Pemilih Periode (bisa ganti ke bulan depan/belakang yang dibuka Admin)
                          Material(
                            color: scheme.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(999),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => _showPeriodPicker(data),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      data.isPeriodeOpen
                                          ? Icons.calendar_month_rounded
                                          : Icons.lock_clock_rounded,
                                      size: 15,
                                      color: data.isPeriodeOpen ? scheme.primary : scheme.error,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      data.periode,
                                      style: M3Theme.monoStyle(
                                        context,
                                        fontSize: 12,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 16,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          color: scheme.primary,
                          backgroundColor: scheme.onPrimaryContainer.withValues(alpha: 0.2),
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
                        Icon(Icons.lock_clock_rounded, size: 16, color: scheme.onErrorContainer),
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

                if (data.pendingQueue.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.cloud_off_rounded, size: 15, color: scheme.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${data.pendingQueue.length} catatan menunggu sinkronisasi offline.',
                            style: TextStyle(fontSize: 11.5, color: scheme.onSurface),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 10),

                // Baris 2: Bar Pencarian (Pill)
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  style: TextStyle(color: scheme.onSurface, fontSize: 13.5),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    hintText: 'Cari ID 6 digit (010001), nama, atau blok...',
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
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: scheme.outlineVariant),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // Baris 3: Filter Chips (100% Kontras Light & Dark)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(context, 'semua', 'Semua ($total)'),
                      const SizedBox(width: 6),
                      _buildFilterChip(context, 'belum', 'Belum (${total - recorded})'),
                      const SizedBox(width: 6),
                      _buildFilterChip(context, 'sudah', 'Sudah ($recorded)'),
                      const SizedBox(width: 6),
                      _buildFilterChip(context, 'tunggakan', 'Tunggakan'),
                    ],
                  ),
                ),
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
                                data.customers.isEmpty
                                    ? 'Belum ada data jalur. Tarik ke bawah atau tekan ikon Sync.'
                                    : 'Tidak ada pelanggan yang cocok dengan filter.',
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

  /// TAB 2: PROFIL PETUGAS CATER
  Widget _buildProfilTab(
    BuildContext context,
    CaterAuthState auth,
    CaterDataState data,
    ThemeMode themeMode,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final user = auth.user;
    final baseUrl = ref.read(localCacheProvider).readBaseUrl() ?? ApiConfig.defaultBaseUrl;
    final initial = (user?.name.isNotEmpty == true ? user!.name[0] : 'C').toUpperCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // Kartu Identitas Petugas
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                child: Text(
                  initial,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.name ?? 'Petugas Cater',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      '@${user?.username ?? '-'} • ${user?.roleLabel ?? 'Unit Teknis'}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Kartu Penugasan Jalur
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Jalur Penugasan Aktif',
                  style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurface),
                ),
                const SizedBox(height: 10),
                if (user == null || user.jalurPenugasan.isEmpty)
                  Text('Belum ada jalur ditugaskan.', style: TextStyle(color: scheme.onSurfaceVariant))
                else
                  ...user.jalurPenugasan.map(
                    (j) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Jalur ${j.kodeJalur}',
                              style: M3Theme.monoStyle(
                                context,
                                fontSize: 12,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              j.namaJalur,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total Pelanggan Jalur', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    Text(
                      '${data.customers.length} pelanggan',
                      style: M3Theme.monoStyle(context, fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Antrean Offline', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    Text(
                      '${data.pendingQueue.length} tertunda',
                      style: M3Theme.monoStyle(
                        context,
                        fontSize: 13,
                        color: data.pendingQueue.isEmpty ? scheme.tertiary : scheme.error,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Kartu Pengaturan & Utilitas
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: Icon(
                  themeMode == ThemeMode.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  color: scheme.primary,
                ),
                title: const Text('Mode Malam (Dark Theme)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                  themeMode == ThemeMode.dark ? 'Aktif — nyaman di kondisi redup' : 'Nonaktif — tema terang',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                value: themeMode == ThemeMode.dark,
                onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.cloud_done_outlined, color: scheme.primary),
                title: const Text('Server API Aktif', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                  baseUrl,
                  style: M3Theme.monoStyle(context, fontSize: 11.5, fontWeight: FontWeight.w400, color: scheme.onSurfaceVariant),
                ),
                trailing: IconButton(
                  tooltip: 'Sinkronkan Sekarang',
                  onPressed: data.isSyncing
                      ? null
                      : () => ref.read(caterDataProvider.notifier).pullFromServer(periode: data.periode),
                  icon: const Icon(Icons.sync_rounded),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.print_outlined, color: scheme.primary),
                title: const Text('Uji Pratinjau Struk 58mm', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                  'Bluetooth Thermal / Simulasi Monospace',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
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
            ],
          ),
        ),
        const SizedBox(height: 18),

        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.errorContainer,
            foregroundColor: scheme.onErrorContainer,
          ),
          onPressed: _confirmLogout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Keluar dari Akun Cater'),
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
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
        ),
      ),
      selected: selected,
      showCheckmark: true,
      checkmarkColor: scheme.onSecondaryContainer,
      selectedColor: scheme.secondaryContainer,
      backgroundColor: scheme.surfaceContainer,
      side: BorderSide(color: selected ? Colors.transparent : scheme.outlineVariant),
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
    final laporan = customer.catatanPeriodeIni?.laporanSalahCatat;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            customer.nomorIdPelanggan,
                            style: M3Theme.monoStyle(
                              context,
                              fontSize: 13,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        if (customer.sudahDicatatPeriodeIni)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.lock_rounded, size: 12, color: scheme.onTertiaryContainer),
                                const SizedBox(width: 4),
                                Text(
                                  'Tercatat • Terkunci',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onTertiaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (laporan != null && laporan.status == 'menunggu')
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.flag_rounded, size: 12, color: scheme.onSecondaryContainer),
                                const SizedBox(width: 4),
                                Text(
                                  'Laporan Koreksi',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSecondaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (customer.jumlahTunggakan > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Tunggakan ${BillingCalculator.formatRupiah(customer.totalTunggakan)}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: scheme.onErrorContainer,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      customer.namaLengkap,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: scheme.onSurface),
                    ),
                    Text(
                      customer.alamat,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      customer.sudahDicatatPeriodeIni && customer.catatanPeriodeIni != null
                          ? 'Stan: ${customer.catatanPeriodeIni!.stanLalu} → ${customer.catatanPeriodeIni!.stanKini} m³ (${customer.catatanPeriodeIni!.pemakaianM3} m³) • ${BillingCalculator.formatRupiah(customer.catatanPeriodeIni!.totalTagihan)}'
                          : 'Stan Lalu: ${customer.stanLalu} m³ • ${customer.namaGolongan}',
                      style: M3Theme.monoStyle(
                        context,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: customer.sudahDicatatPeriodeIni ? scheme.tertiary : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
