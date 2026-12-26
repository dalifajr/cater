import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ref.read(caterDataProvider).customers.isEmpty) {
        ref.read(caterDataProvider.notifier).pullFromServer();
      }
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

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(caterAuthProvider);
    final data = ref.watch(caterDataProvider);
    final themeMode = ref.watch(themeModeProvider);
    final scheme = Theme.of(context).colorScheme;
    final filtered = _applyFilters(data.customers);

    final total = data.customers.length;
    final recorded = data.recordedCount;
    final progress = total > 0 ? recorded / total : 0.0;
    final jalurLabel = auth.user?.jalurPenugasan.isNotEmpty == true
        ? 'Jalur ${auth.user!.jalurPenugasan.first.kodeJalur}'
        : 'Jalur Penugasan';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(auth.user?.name ?? 'Petugas Cater'),
            Text(
              '$jalurLabel • Periode ${data.periode} (${data.isPeriodeOpen ? "Dibuka" : "Ditutup"})',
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
                    final ok = await ref.read(caterDataProvider.notifier).pullFromServer();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Sinkronisasi jalur selesai (${ref.read(caterDataProvider).customers.length} pelanggan).'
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
              themeMode == ThemeMode.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Keluar',
            onPressed: () => ref.read(caterAuthProvider.notifier).logout(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(caterDataProvider.notifier).pullFromServer(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (!data.isPeriodeOpen) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lock_clock_rounded, color: scheme.onErrorContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Periode pencatatan ${data.periode} sedang DITUTUP oleh Admin. Input angka meter baru dikunci sementara.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // Progress Card Flat Material You M3
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Progres Pencatatan Bulan Ini',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      Text(
                        '$recorded / $total',
                        style: M3Theme.monoStyle(
                          context,
                          fontSize: 15,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: scheme.surface.withValues(alpha: 0.4),
                    ),
                  ),
                  if (data.pendingQueue.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.cloud_off_rounded, size: 16, color: scheme.error),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${data.pendingQueue.length} catatan menunggu sinkronisasi offline.',
                              style: TextStyle(fontSize: 12, color: scheme.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Search Pill Bar
            TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: 'Cari ID 6 digit (010001), nama, atau blok...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        icon: const Icon(Icons.close_rounded),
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

            // Filter Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('semua', 'Semua ($total)'),
                  const SizedBox(width: 8),
                  _buildFilterChip('belum', 'Belum Dicatat (${total - recorded})'),
                  const SizedBox(width: 8),
                  _buildFilterChip('sudah', 'Sudah Dicatat ($recorded)'),
                  const SizedBox(width: 8),
                  _buildFilterChip('tunggakan', 'Ada Tunggakan'),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (filtered.isEmpty)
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
              )
            else
              ...filtered.map((customer) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CustomerCard(
                      customer: customer,
                      onTap: () => context.push('/reading', extra: customer),
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == key,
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
                    Row(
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
                        const SizedBox(width: 8),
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
                        if (customer.jumlahTunggakan > 0) ...[
                          const SizedBox(width: 6),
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
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      customer.namaLengkap,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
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
