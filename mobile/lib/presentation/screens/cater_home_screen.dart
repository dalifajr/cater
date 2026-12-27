import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/api_config.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/theme/m3_theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

/// Shell Utama Mobile Cater — 4 Tab Bottom Nav: Beranda, Catat, Setoran, Akun.
/// - Tab Beranda: Ringkasan informasi progres + daftar penugasan jalur (klik jalur -> langsung masuk tab Catat terfilter).
/// - Tab Catat: Single Sticky Control Card (Online/Offline + Multi-Periode + Filter Jalur + Progres + Pencarian + Filter Status).
/// - Tab Setoran: Ringkasan kas tunai & riwayat pencatatan terbaru.
/// - Tab Akun: Profil, daftar jalur operasional, Sinkronisasi SQLite, Mode Malam, Uji Struk 58mm, & Keluar.
class CaterHomeScreen extends ConsumerStatefulWidget {
  const CaterHomeScreen({super.key});

  @override
  ConsumerState<CaterHomeScreen> createState() => _CaterHomeScreenState();
}

class _CaterHomeScreenState extends ConsumerState<CaterHomeScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _filter = 'semua'; // semua | belum | sudah | tercatat_belum_bayar | tunggakan
  int? _selectedJalurId; // null = Semua Jalur
  int _setoranSubTab = 0; // 0 = Belum Disetor, 1 = Riwayat Setoran
  int _previousTab = 0;
  int _tabSlideDir = 1; // 1 = geser kanan, -1 = geser kiri
  AppUpdateInfo? _availableUpdate;
  bool _isCheckingUpdate = false;
  bool _autoPromptedUpdate = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(caterDataProvider.notifier).pullFromServer();
      ref.read(caterSetoranProvider.notifier).refresh();
      _checkForAppUpdate(silent: true);
    });
  }

  Future<void> _checkForAppUpdate({required bool silent}) async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);

    final result = await ref.read(appUpdateServiceProvider).checkForUpdate();
    if (!mounted) return;
    setState(() {
      _isCheckingUpdate = false;
      _availableUpdate = result.update;
    });

    if (result.update != null) {
      if (!silent || !_autoPromptedUpdate) {
        _autoPromptedUpdate = true;
        await AppUpdateService.showUpdateDialog(context, result.update!);
      }
      return;
    }

    if (!silent) {
      if (result.error != null) {
        AppToast.warning(context, result.error!);
      } else {
        AppToast.success(
          context,
          'Aplikasi sudah menggunakan versi terbaru (${AppUpdateService.currentVersionLabel}).',
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Gabungkan daftar jalur penugasan terbaru dari pullSync, profil login, atau pelanggan.
  List<JalurPenugasan> _resolveAssignedJalurs(CaterAuthState auth, CaterDataState data) {
    final map = <int, JalurPenugasan>{};
    for (final j in data.jalurPenugasan) {
      map[j.jalurId] = j;
    }
    if (map.isEmpty && auth.user != null) {
      for (final j in auth.user!.jalurPenugasan) {
        map[j.jalurId] = j;
      }
    }
    for (final c in data.customers) {
      map.putIfAbsent(
        c.jalurId,
        () => JalurPenugasan(
          jalurId: c.jalurId,
          kodeJalur: c.kodeJalur,
          namaJalur: c.namaJalur.isNotEmpty ? c.namaJalur : 'Kode ${c.kodeJalur}',
        ),
      );
    }
    final list = map.values.toList()..sort((a, b) => a.kodeJalur.compareTo(b.kodeJalur));
    return list;
  }

  List<CustomerItem> _customersInSelectedJalur(List<CustomerItem> all) {
    if (_selectedJalurId == null) return all;
    return all.where((c) => c.jalurId == _selectedJalurId).toList();
  }

  List<CustomerItem> _applyFilters(List<CustomerItem> scoped) {
    return scoped.where((c) {
      if (_filter == 'belum' && c.sudahDicatatPeriodeIni) return false;
      if (_filter == 'sudah' && !c.sudahDicatatPeriodeIni) return false;
      if (_filter == 'tercatat_belum_bayar' &&
          !(c.sudahDicatatPeriodeIni && c.catatanPeriodeIni?.statusTagihan == 'belum_bayar')) {
        return false;
      }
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

  void _openCatatWithFilter({int? jalurId, String statusFilter = 'semua'}) {
    setState(() {
      _selectedJalurId = jalurId;
      _filter = statusFilter;
    });
    ref.read(caterHomeTabProvider.notifier).state = 1;
  }

  Future<void> _showJalurPicker(CaterDataState data, List<JalurPenugasan> assignedJalurs) async {
    final chosen = await showModalBottomSheet<int?>(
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
                  'Filter Jalur Operasional',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pilih area jalur pencatatan meter yang ingin ditampilkan.',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      _jalurPickerTile(
                        ctx,
                        title: 'Semua Jalur',
                        subtitle: '${assignedJalurs.length} Area • ${data.customers.length} Pelanggan',
                        selected: _selectedJalurId == null,
                        onTap: () => Navigator.of(ctx).pop(-1),
                      ),
                      const SizedBox(height: 8),
                      ...assignedJalurs.map((j) {
                        final jCusts = data.customers.where((c) => c.jalurId == j.jalurId).toList();
                        final jRec = jCusts.where((c) => c.sudahDicatatPeriodeIni).length;
                        final heading = j.namaJalur.isNotEmpty ? j.namaJalur : 'Kode ${j.kodeJalur}';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _jalurPickerTile(
                            ctx,
                            title: heading,
                            subtitle: 'Kode ${j.kodeJalur} • $jRec/${jCusts.length} tercatat',
                            selected: _selectedJalurId == j.jalurId,
                            onTap: () => Navigator.of(ctx).pop(j.jalurId),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen != null && mounted) {
      setState(() => _selectedJalurId = chosen == -1 ? null : chosen);
    }
  }

  Widget _jalurPickerTile(
    BuildContext ctx, {
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(ctx).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                Icons.route_rounded,
                size: 18,
                color: selected ? scheme.onPrimaryContainer : scheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_rounded, size: 18, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPeriodPicker(CaterDataState data) async {
    final periods = data.availablePeriods;
    if (periods.isEmpty) {
      AppToast.info(context, 'Tekan ikon Sync untuk memuat daftar periode dari Admin.');
      return;
    }

    // Ekstrak daftar tahun unik dari seluruh periode (urut terbaru dulu)
    final years = periods
        .map((p) => p.periode.length >= 4 ? p.periode.substring(0, 4) : '')
        .where((y) => y.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));

    String? selectedYear; // null = Semua Tahun

    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filteredPeriods = selectedYear == null
                ? periods
                : periods.where((p) => p.periode.startsWith('$selectedYear-')).toList();

            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.78,
                ),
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
                      if (years.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'Semua (${periods.length})',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: selectedYear == null ? FontWeight.w700 : FontWeight.w500,
                                    color: selectedYear == null ? scheme.onPrimaryContainer : scheme.onSurface,
                                  ),
                                ),
                                selected: selectedYear == null,
                                showCheckmark: false,
                                selectedColor: scheme.primaryContainer,
                                backgroundColor: scheme.surfaceContainerLow,
                                side: BorderSide(
                                  color: selectedYear == null ? scheme.primary : scheme.outlineVariant,
                                ),
                                onSelected: (_) => setModalState(() => selectedYear = null),
                              ),
                              ...years.map((yr) {
                                final count = periods.where((p) => p.periode.startsWith('$yr-')).length;
                                final active = selectedYear == yr;
                                return Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      '$yr ($count)',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                        color: active ? scheme.onPrimaryContainer : scheme.onSurface,
                                      ),
                                    ),
                                    selected: active,
                                    showCheckmark: false,
                                    selectedColor: scheme.primaryContainer,
                                    backgroundColor: scheme.surfaceContainerLow,
                                    side: BorderSide(
                                      color: active ? scheme.primary : scheme.outlineVariant,
                                    ),
                                    onSelected: (_) => setModalState(() => selectedYear = yr),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: filteredPeriods.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final p = filteredPeriods[idx];
                            final isSelected = p.periode == data.periode;
                            final pTotal = p.totalPelanggan > 0 ? p.totalPelanggan : data.customers.length;
                            final pRecorded = isSelected ? data.recordedCount : p.sudahDicatat;
                            final pPaid = isSelected
                                ? data.customers.where((c) => c.sudahBayarPeriodeIni).length
                                : p.sudahBayar;
                            return Material(
                              color: isSelected ? scheme.primaryContainer : scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => Navigator.of(ctx).pop(p.periode),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            p.isOpen ? Icons.lock_open_rounded : Icons.lock_rounded,
                                            size: 18,
                                            color: p.isOpen ? scheme.tertiary : scheme.error,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        BillingCalculator.formatPeriode(p.periode),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 14,
                                                          fontWeight: FontWeight.w700,
                                                          color: isSelected ? scheme.onPrimaryContainer : scheme.onSurface,
                                                        ),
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
                                                Text(
                                                  (p.catatan != null && p.catatan!.isNotEmpty)
                                                      ? p.catatan!
                                                      : 'Jatuh tempo tgl ${p.jatuhTempoHari}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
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
                                      if (pTotal > 0) ...[
                                        const SizedBox(height: 10),
                                        _StackedCaterPayProgressBar(
                                          recorded: pRecorded,
                                          paid: pPaid,
                                          total: pTotal,
                                          height: 6,
                                          trackColor: isSelected
                                              ? scheme.onPrimaryContainer.withValues(alpha: 0.16)
                                              : scheme.outlineVariant,
                                        ),
                                        const SizedBox(height: 5),
                                        Row(
                                          children: [
                                            _ProgressLegendDot(
                                              color: scheme.primary,
                                              label: '$pRecorded/$pTotal Tercatat',
                                              textColor: isSelected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                                            ),
                                            const SizedBox(width: 12),
                                            _ProgressLegendDot(
                                              color: scheme.tertiary,
                                              label: '$pPaid Bayar',
                                              textColor: isSelected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                                            ),
                                          ],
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
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (chosen != null && chosen != data.periode && mounted) {
      final ok = await ref.read(caterDataProvider.notifier).pullFromServer(periode: chosen);
      if (!mounted) return;
      if (ok) {
        AppToast.success(context, 'Berpindah ke periode ${BillingCalculator.formatPeriode(chosen, includeCode: false)}.');
      } else {
        AppToast.error(
          context,
          'Gagal memuat periode $chosen: ${ref.read(caterDataProvider).syncError ?? "Offline"}',
        );
      }
    }
  }

  /// Modal Sinkronisasi SQLite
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
                  ...data.pendingQueue.take(5).map((item) {
                    final isPhotoOnly = item.dataSyncStatus == 'synced' && item.photoSyncStatus == 'failed';
                    return Container(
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
                                  'Catat Meter: ${item.stanKini} m³ (${BillingCalculator.formatPeriode(item.periode, includeCode: false, shortMonth: true)})',
                                  style: M3Theme.monoStyle(ctx, fontSize: 11.5, fontWeight: FontWeight.w400, color: scheme.onSurfaceVariant),
                                ),
                                if (item.lastError != null && item.lastError!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      item.lastError!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, color: scheme.error),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isPhotoOnly ? scheme.errorContainer : M3Theme.warningBg(ctx),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isPhotoOnly ? 'Foto Gagal' : 'Menunggu',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isPhotoOnly ? scheme.onErrorContainer : M3Theme.warningFg(ctx),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    final ok = await ref.read(caterDataProvider.notifier).pullFromServer(periode: data.periode);
                    if (!mounted) return;
                    final latest = ref.read(caterDataProvider);
                    if (!ok) {
                      AppToast.error(
                        context,
                        'Gagal terhubung ke server: ${latest.syncError ?? "Periksa koneksi internet"}',
                      );
                    } else if (latest.pendingQueue.isNotEmpty) {
                      AppToast.warning(
                        context,
                        'Tersinkron, tetapi ${latest.pendingQueue.length} item masih tertunda.',
                      );
                    } else if (latest.lastPushedCount > 0) {
                      AppToast.success(
                        context,
                        '${latest.lastPushedCount} data antrean berhasil dikirim & sinkronisasi selesai.',
                      );
                    } else {
                      AppToast.success(context, 'Sinkronisasi server selesai. Status: Online.');
                    }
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
    final selectedTab = ref.watch(caterHomeTabProvider);
    if (selectedTab != _previousTab) {
      _tabSlideDir = selectedTab > _previousTab ? 1 : -1;
      _previousTab = selectedTab;
    }
    final scheme = Theme.of(context).colorScheme;
    final assignedJalurs = _resolveAssignedJalurs(auth, data);

    // Pastikan _selectedJalurId tetap valid jika daftar jalur berubah setelah sync
    if (_selectedJalurId != null && !assignedJalurs.any((j) => j.jalurId == _selectedJalurId)) {
      _selectedJalurId = null;
    }

    final selectedJalurObj = _selectedJalurId != null
        ? assignedJalurs.where((j) => j.jalurId == _selectedJalurId).firstOrNull
        : null;

    final String appBarTitle;
    final String appBarSub;
    final periodeLabel = BillingCalculator.formatPeriode(data.periode, includeCode: false);
    switch (selectedTab) {
      case 0:
        appBarTitle = 'Beranda Cater';
        appBarSub = '${auth.user?.name ?? 'Petugas Lapangan'} • $periodeLabel';
        break;
      case 1:
        appBarTitle = selectedJalurObj != null
            ? (selectedJalurObj.namaJalur.isNotEmpty ? selectedJalurObj.namaJalur : 'Kode ${selectedJalurObj.kodeJalur}')
            : 'Catat Meter';
        appBarSub = selectedJalurObj != null
            ? 'Kode ${selectedJalurObj.kodeJalur} • $periodeLabel'
            : '${assignedJalurs.length} Jalur Penugasan • $periodeLabel';
        break;
      case 2:
        appBarTitle = 'Setoran Tunai';
        appBarSub = 'Periode: ${BillingCalculator.formatPeriode(data.periode)}';
        break;
      default:
        appBarTitle = 'Akun Petugas';
        appBarSub = 'Unit Teknis Lapangan';
    }

    return Scaffold(
      appBar: AppBar(
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.centerLeft,
            children: [
              ...previousChildren,
              ?currentChild,
            ],
          ),
          child: Column(
            key: ValueKey('appbar_${selectedTab}_$appBarTitle'),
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
                    final latest = ref.read(caterDataProvider);
                    if (!ok) {
                      AppToast.error(
                        context,
                        'Gagal sinkron: ${latest.syncError ?? "Mode offline"}',
                      );
                    } else if (latest.lastPushedCount > 0) {
                      AppToast.success(
                        context,
                        'Sinkronisasi selesai (${latest.lastPushedCount} data antrean terkirim, ${latest.customers.length} pelanggan).',
                      );
                    } else {
                      AppToast.success(
                        context,
                        'Sinkronisasi ${BillingCalculator.formatPeriode(latest.periode, includeCode: false)} selesai (${latest.customers.length} pelanggan).',
                      );
                    }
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
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => RotationTransition(
                turns: Tween<double>(begin: 0.75, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Icon(
                themeMode == ThemeMode.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                key: ValueKey(themeMode),
              ),
            ),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        reverseDuration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey('tab_$selectedTab');
          final beginOffset = Offset(isIncoming ? 0.055 * _tabSlideDir : -0.04 * _tabSlideDir, 0);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(begin: beginOffset, end: Offset.zero).animate(animation),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(
          key: ValueKey('tab_$selectedTab'),
          child: switch (selectedTab) {
            0 => _buildBerandaTab(context, auth, data, assignedJalurs),
            1 => _buildCatatTab(context, data, assignedJalurs),
            2 => _buildSetoranTab(context, data),
            _ => _buildAkunTab(context, auth, data, assignedJalurs, themeMode),
          },
        ),
      ),
      // 4-Tab Bottom Navigation Bar: Beranda, Catat, Setoran, Akun
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: selectedTab,
          onDestinationSelected: (idx) {
            ref.read(caterHomeTabProvider.notifier).state = idx;
            if (idx == 2) {
              ref.read(caterSetoranProvider.notifier).refresh(periode: data.periode);
            }
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Beranda',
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

  /// Badge status jaringan + antrean sinkronisasi yang akurat membedakan Offline vs Online + Antrean.
  Widget _buildConnectionBadge(BuildContext context, CaterDataState data, {required bool compact}) {
    final scheme = Theme.of(context).colorScheme;
    final pendingCount = data.pendingQueue.length;
    final isOffline = !data.isOnline;

    final Color bg;
    final Color dotColor;
    final Color fg;
    final String label;

    if (data.isSyncing) {
      bg = scheme.primaryContainer;
      dotColor = scheme.primary;
      fg = scheme.onPrimaryContainer;
      label = 'Sinkron...';
    } else if (isOffline) {
      bg = M3Theme.warningBg(context);
      dotColor = M3Theme.warningFg(context);
      fg = M3Theme.warningFg(context);
      label = compact
          ? (pendingCount > 0 ? 'Offline ($pendingCount)' : 'Offline')
          : (pendingCount > 0 ? 'Offline • SQLite ($pendingCount)' : 'Offline');
    } else if (pendingCount > 0) {
      bg = M3Theme.warningBg(context);
      dotColor = scheme.tertiary;
      fg = M3Theme.warningFg(context);
      label = compact ? 'Antrean ($pendingCount)' : 'Online • $pendingCount Antrean';
    } else {
      bg = scheme.tertiaryContainer;
      dotColor = scheme.tertiary;
      fg = scheme.onTertiaryContainer;
      label = compact ? 'Online' : 'Online HTTPS';
    }

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => _openSqliteSyncSheet(data),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 11, vertical: compact ? 5 : 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            SizedBox(width: compact ? 5 : 6),
            Text(
              label,
              style: TextStyle(
                fontSize: compact ? 11 : 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// TAB 0: BERANDA — Ringkasan Informasi & Daftar Penugasan Jalur
  Widget _buildBerandaTab(
    BuildContext context,
    CaterAuthState auth,
    CaterDataState data,
    List<JalurPenugasan> assignedJalurs,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final total = data.customers.length;
    final recorded = data.recordedCount;
    final paidCount = data.customers.where((c) => c.sudahBayarPeriodeIni).length;
    final remaining = total - recorded;
    final tunggakanCount = data.customers.where((c) => c.jumlahTunggakan > 0).length;
    final progress = total > 0 ? recorded / total : 0.0;
    final percentText = (progress * 100).toStringAsFixed(0);

    return RefreshIndicator(
      onRefresh: () => ref.read(caterDataProvider.notifier).pullFromServer(periode: data.periode),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          // Bar Status Koneksi + Pemilih Periode
          Row(
            children: [
              _buildConnectionBadge(context, data, compact: false),
              const Spacer(),
              Material(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _showPeriodPicker(data),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          data.isPeriodeOpen ? Icons.calendar_today_rounded : Icons.lock_clock_rounded,
                          size: 13,
                          color: data.isPeriodeOpen ? scheme.onPrimaryContainer : scheme.error,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          BillingCalculator.formatPeriode(data.periode, includeCode: false, shortMonth: true),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer),
                        ),
                        Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: scheme.onPrimaryContainer),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (!data.isPeriodeOpen) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_clock_rounded, size: 18, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Periode ${data.periode} sedang ditutup oleh Admin. Tap pemilih periode di atas untuk berpindah ke periode yang dibuka.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Kartu Progres Utama
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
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
                              'Halo, ${auth.user?.name ?? 'Petugas Cater'}',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Progres pencatatan & pembayaran ${BillingCalculator.formatPeriode(data.periode, includeCode: false)}',
                              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$percentText%',
                          style: M3Theme.monoStyle(context, fontSize: 13, color: scheme.onPrimaryContainer),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _StackedCaterPayProgressBar(
                    recorded: recorded,
                    paid: paidCount,
                    total: total,
                    height: 9,
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            _ProgressLegendDot(
                              color: scheme.primary,
                              label: '$recorded / $total Tercatat',
                              textColor: scheme.onSurface,
                              bold: true,
                            ),
                            _ProgressLegendDot(
                              color: scheme.tertiary,
                              label: '$paidCount Sudah Bayar',
                              textColor: scheme.tertiary,
                              bold: true,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '$remaining Tersisa',
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => _openCatatWithFilter(jalurId: null, statusFilter: 'belum'),
                    icon: const Icon(Icons.edit_note_rounded, size: 19),
                    label: const Text('Mulai Catat Meter'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Grid 2x2 Ringkasan Informasi (semua kartu bisa diklik langsung ke filter terkait)
          Row(
            children: [
              Expanded(
                child: _SummaryMiniCard(
                  label: 'Total Pelanggan',
                  value: '$total',
                  meta: '${assignedJalurs.length} Jalur Aktif',
                  icon: Icons.people_outline_rounded,
                  accentBg: scheme.primaryContainer,
                  accentFg: scheme.onPrimaryContainer,
                  onTap: () => _openCatatWithFilter(jalurId: null, statusFilter: 'semua'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryMiniCard(
                  label: 'Sudah Tercatat',
                  value: '$recorded',
                  meta: 'Terkunci periode ini',
                  icon: Icons.check_circle_outline_rounded,
                  accentBg: scheme.tertiaryContainer,
                  accentFg: scheme.onTertiaryContainer,
                  onTap: () => _openCatatWithFilter(jalurId: null, statusFilter: 'sudah'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _SummaryMiniCard(
                  label: 'Belum Tercatat',
                  value: '$remaining',
                  meta: 'Menunggu pencatatan',
                  icon: Icons.pending_actions_rounded,
                  accentBg: M3Theme.warningBg(context),
                  accentFg: M3Theme.warningFg(context),
                  onTap: () => _openCatatWithFilter(jalurId: null, statusFilter: 'belum'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryMiniCard(
                  label: 'Ada Tunggakan',
                  value: '$tunggakanCount',
                  meta: 'Pelanggan menunggak',
                  icon: Icons.receipt_long_outlined,
                  accentBg: scheme.errorContainer,
                  accentFg: scheme.onErrorContainer,
                  onTap: () => _openCatatWithFilter(jalurId: null, statusFilter: 'tunggakan'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Bagian Daftar Penugasan Jalur
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Daftar Penugasan Jalur',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              Text(
                '${assignedJalurs.length} Area',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (assignedJalurs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Belum ada jalur penugasan aktif. Tekan ikon Sync di kanan atas atau hubungi Admin Tata Usaha.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            )
          else
            ...assignedJalurs.map((jalur) {
              final jalurCustomers = data.customers.where((c) => c.jalurId == jalur.jalurId).toList();
              final jTotal = jalurCustomers.length;
              final jRecorded = jalurCustomers.where((c) => c.sudahDicatatPeriodeIni).length;
              final jPaid = jalurCustomers.where((c) => c.sudahBayarPeriodeIni).length;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _openCatatWithFilter(jalurId: jalur.jalurId, statusFilter: 'semua'),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  jalur.namaJalur.isNotEmpty ? jalur.namaJalur : 'Kode ${jalur.kodeJalur}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Kode ${jalur.kodeJalur}',
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 11,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(Icons.chevron_right_rounded, size: 20, color: scheme.onSurfaceVariant),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _StackedCaterPayProgressBar(
                            recorded: jRecorded,
                            paid: jPaid,
                            total: jTotal,
                            height: 7,
                          ),
                          const SizedBox(height: 7),
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 3,
                                  children: [
                                    _ProgressLegendDot(
                                      color: scheme.primary,
                                      label: '$jRecorded/$jTotal Tercatat',
                                      textColor: scheme.onSurfaceVariant,
                                    ),
                                    _ProgressLegendDot(
                                      color: scheme.tertiary,
                                      label: '$jPaid Bayar',
                                      textColor: scheme.tertiary,
                                      bold: true,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                'Tap untuk catat →',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  /// TAB 1: CATAT — Unified Sticky Control Card (dengan Filter Jalur Multi-Area + Status Filter)
  Widget _buildCatatTab(
    BuildContext context,
    CaterDataState data,
    List<JalurPenugasan> assignedJalurs,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final scoped = _customersInSelectedJalur(data.customers);
    final filtered = _applyFilters(scoped);
    final total = scoped.length;
    final recorded = scoped.where((c) => c.sudahDicatatPeriodeIni).length;
    final paidCount = scoped.where((c) => c.sudahBayarPeriodeIni).length;
    final recordedUnpaid = scoped
        .where((c) => c.sudahDicatatPeriodeIni && c.catatanPeriodeIni?.statusTagihan == 'belum_bayar')
        .length;
    final remaining = total - recorded;

    return Column(
      children: [
        // ── SINGLE UNIFIED STICKY CONTROL CARD ──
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
                // Baris 1: Status Pill | Filter Jalur (sebelah kanan) + Pemilih Periode
                Row(
                  children: [
                    _buildConnectionBadge(context, data, compact: true),
                    const Spacer(),
                    // Tombol Filter Jalur tepat di samping Filter Periode
                    if (assignedJalurs.isNotEmpty) ...[
                      Builder(builder: (context) {
                        final activeJalur = _selectedJalurId != null
                            ? assignedJalurs.where((j) => j.jalurId == _selectedJalurId).firstOrNull
                            : null;
                        final jalurLabel = activeJalur != null
                            ? (activeJalur.namaJalur.isNotEmpty ? activeJalur.namaJalur : 'Kode ${activeJalur.kodeJalur}')
                            : 'Semua Jalur';
                        return Material(
                          color: activeJalur != null ? scheme.primary : scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _showJalurPicker(data, assignedJalurs),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.route_rounded,
                                    size: 13,
                                    color: activeJalur != null ? scheme.onPrimary : scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    jalurLabel,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: activeJalur != null ? scheme.onPrimary : scheme.onSurface,
                                    ),
                                  ),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 15,
                                    color: activeJalur != null ? scheme.onPrimary : scheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(width: 6),
                    ],
                    Material(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _showPeriodPicker(data),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                data.isPeriodeOpen
                                    ? Icons.calendar_today_rounded
                                    : Icons.lock_clock_rounded,
                                size: 12.5,
                                color: data.isPeriodeOpen ? scheme.onPrimaryContainer : scheme.error,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                BillingCalculator.formatPeriode(data.periode, includeCode: false, shortMonth: true),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 15,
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

                // Baris 2: Progress Box Bertumpuk (Biru Tercatat + Hijau Sudah Bayar)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 2,
                              children: [
                                _ProgressLegendDot(
                                  color: scheme.primary,
                                  label: '$recorded / $total Tercatat',
                                  textColor: scheme.onSurface,
                                  bold: true,
                                ),
                                _ProgressLegendDot(
                                  color: scheme.tertiary,
                                  label: '$paidCount Bayar',
                                  textColor: scheme.tertiary,
                                  bold: true,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '$remaining Belum',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      _StackedCaterPayProgressBar(
                        recorded: recorded,
                        paid: paidCount,
                        total: total,
                        height: 8,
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
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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

                const SizedBox(height: 10),

                // Baris 4: Filter Status Pencatatan
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(context, 'semua', 'Semua ($total)'),
                      const SizedBox(width: 6),
                      _buildFilterChip(context, 'belum', 'Belum ($remaining)'),
                      const SizedBox(width: 6),
                      _buildFilterChip(context, 'sudah', 'Tercatat ($recorded)'),
                      const SizedBox(width: 6),
                      _buildFilterChip(
                        context,
                        'tercatat_belum_bayar',
                        'Tercatat, Belum Bayar ($recordedUnpaid)',
                      ),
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
                                    : 'Tidak ada pelanggan cocok dengan filter saat ini.',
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
                      final matchedJalur = assignedJalurs.where((j) => j.jalurId == customer.jalurId).firstOrNull;
                      final jalurName = customer.namaJalur.isNotEmpty
                          ? customer.namaJalur
                          : (matchedJalur != null && matchedJalur.namaJalur.isNotEmpty
                              ? matchedJalur.namaJalur
                              : 'Kode ${customer.kodeJalur}');
                      return _CustomerCard(
                        customer: customer,
                        jalurName: jalurName,
                        onTap: () => context.push('/reading', extra: customer),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  /// TAB 2: SETORAN TUNAI — 3 Metrik Sisa (Periode Ini, Sebelumnya, Total) + Belum Disetor + Riwayat Lintas Periode
  Widget _buildSetoranTab(BuildContext context, CaterDataState data) {
    final scheme = Theme.of(context).colorScheme;
    final setoranState = ref.watch(caterSetoranProvider);
    final overview = setoranState.overview;

    final totalSisa = overview?.totalSisaBelumDisetor ?? 0;
    final sisaIni = overview?.sisaPeriodeIni ?? 0;
    final sisaLalu = overview?.sisaPeriodeSebelumnya ?? 0;
    final hasTunggakanLama = overview?.hasTunggakanLama == true;
    final belumDisetor = overview?.belumDisetor ?? const <PendingCashPaymentItem>[];
    final riwayat = overview?.riwayatSetoran ?? const <SetoranHistoryItem>[];
    final rincianPeriode = (overview?.rincianPerPeriode ?? const <SetoranPeriodRow>[])
        .where((r) => r.sisaKewajiban > 0)
        .toList();

    return RefreshIndicator(
      onRefresh: () => ref.read(caterSetoranProvider.notifier).refresh(periode: data.periode),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (setoranState.isLoading && overview == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),

          if (setoranState.error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Gagal memuat ringkasan setoran: ${setoranState.error}',
                style: TextStyle(fontSize: 12, color: scheme.onErrorContainer),
              ),
            ),

          // Kartu Utama 3 Metrik Sisa Setoran (Total, Periode Ini, Periode Sebelumnya)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Sisa Belum Disetor',
                        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: totalSisa > 0 ? M3Theme.warningBg(context) : scheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              totalSisa > 0 ? Icons.lock_outline_rounded : Icons.check_circle_outline_rounded,
                              size: 13,
                              color: totalSisa > 0 ? M3Theme.warningFg(context) : scheme.onTertiaryContainer,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              totalSisa > 0 ? 'Belum Disetor' : 'Lunas / Nihil',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: totalSisa > 0 ? M3Theme.warningFg(context) : scheme.onTertiaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    BillingCalculator.formatRupiah(totalSisa),
                    style: M3Theme.monoStyle(context, fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),

                  // 2 Kotak Sejajar: Sisa Periode Ini vs Sisa Periode Sebelumnya
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Periode Ini (${overview?.periodeAktif ?? data.periode})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                BillingCalculator.formatRupiah(sisaIni),
                                style: M3Theme.monoStyle(context, fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: hasTunggakanLama ? scheme.errorContainer : scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Periode Sebelumnya',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: hasTunggakanLama ? scheme.onErrorContainer : scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                BillingCalculator.formatRupiah(sisaLalu),
                                style: M3Theme.monoStyle(
                                  context,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: hasTunggakanLama ? scheme.onErrorContainer : scheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (hasTunggakanLama) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, size: 17, color: scheme.onErrorContainer),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Ada sisa setoran sejak ${overview?.periodeTertuaMenunggak ?? '-'} sebesar ${BillingCalculator.formatRupiah(sisaLalu)}. Segera serahkan ke Bendahara.',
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Segmented Sub-Tab: Belum Disetor (per Periode) | Riwayat Setoran
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: Center(
                    child: Text(
                      'Belum Disetor (${rincianPeriode.length} Bln)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _setoranSubTab == 0 ? FontWeight.w700 : FontWeight.w500,
                        color: _setoranSubTab == 0 ? scheme.onPrimary : scheme.onSurface,
                      ),
                    ),
                  ),
                  selected: _setoranSubTab == 0,
                  showCheckmark: false,
                  selectedColor: scheme.primary,
                  backgroundColor: scheme.surfaceContainerLow,
                  side: BorderSide(color: _setoranSubTab == 0 ? scheme.primary : scheme.outlineVariant),
                  onSelected: (_) => setState(() => _setoranSubTab = 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: Center(
                    child: Text(
                      'Riwayat Setoran (${riwayat.length})',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _setoranSubTab == 1 ? FontWeight.w700 : FontWeight.w500,
                        color: _setoranSubTab == 1 ? scheme.onPrimary : scheme.onSurface,
                      ),
                    ),
                  ),
                  selected: _setoranSubTab == 1,
                  showCheckmark: false,
                  selectedColor: scheme.primary,
                  backgroundColor: scheme.surfaceContainerLow,
                  side: BorderSide(color: _setoranSubTab == 1 ? scheme.primary : scheme.outlineVariant),
                  onSelected: (_) => setState(() => _setoranSubTab = 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: _setoranSubTab == 0
                ? Column(
                    key: const ValueKey('setoran_sub_0'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (rincianPeriode.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(22),
                            child: Text(
                              'Tidak ada periode dengan sisa kas yang menunggu disetor ke Bendahara.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        ...rincianPeriode.map((row) {
                          final txInPeriod = belumDisetor.where((t) => t.periode == row.periode).toList();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _showUnpaidPeriodPaymentsSheet(row, txInPeriod),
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
                                                Text(
                                                  'Periode ${row.periode}',
                                                  style: M3Theme.monoStyle(context, fontSize: 14, fontWeight: FontWeight.w800),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                                  decoration: BoxDecoration(
                                                    color: row.isPeriodeSebelumnya
                                                        ? scheme.errorContainer
                                                        : M3Theme.warningBg(context),
                                                    borderRadius: BorderRadius.circular(999),
                                                  ),
                                                  child: Text(
                                                    row.status == 'parsial' ? 'Parsial' : 'Belum Disetor',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.w700,
                                                      color: row.isPeriodeSebelumnya
                                                          ? scheme.onErrorContainer
                                                          : M3Theme.warningFg(context),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${txInPeriod.length} pembayaran pelanggan • Disetor ${BillingCalculator.formatRupiah(row.totalSudahDisetor)} / ${BillingCalculator.formatRupiah(row.totalDiterimaCater)}',
                                              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            BillingCalculator.formatRupiah(row.sisaKewajiban),
                                            style: M3Theme.monoStyle(
                                              context,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: row.isPeriodeSebelumnya ? scheme.error : scheme.primary,
                                            ),
                                          ),
                                          Text(
                                            'Tap rincian →',
                                            style: TextStyle(fontSize: 10.5, color: scheme.primary, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                  )
                : Column(
                    key: const ValueKey('setoran_sub_1'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (riwayat.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(22),
                            child: Text(
                              'Belum ada riwayat setoran yang diverifikasi Bendahara.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        ...riwayat.map((st) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => _showSetoranDetailSheet(st),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              st.kodeSetoran,
                                              style: M3Theme.monoStyle(context, fontSize: 12.5, color: scheme.primary),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: st.status == 'masuk_kas'
                                                    ? scheme.tertiaryContainer
                                                    : M3Theme.warningBg(context),
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                st.status == 'masuk_kas' ? 'Masuk Kas' : 'Parsial',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: st.status == 'masuk_kas'
                                                      ? scheme.onTertiaryContainer
                                                      : M3Theme.warningFg(context),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              BillingCalculator.formatRupiah(st.nominalFisik),
                                              style: M3Theme.monoStyle(context, fontSize: 17, fontWeight: FontWeight.w800),
                                            ),
                                            Text(
                                              'Sisa: ${BillingCalculator.formatRupiah(st.sisaSesudahSetor)}',
                                              style: M3Theme.monoStyle(context, fontSize: 11.5, color: scheme.onSurfaceVariant),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          'Verifikator: ${st.bendaharaNama} • ${st.alokasi.length} periode teralokasi',
                                          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            )),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _showUnpaidPeriodPaymentsSheet(
    SetoranPeriodRow row,
    List<PendingCashPaymentItem> payments,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pembayaran Pelanggan • Periode ${row.periode}',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Diterima', style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                          Text(BillingCalculator.formatRupiah(row.totalDiterimaCater), style: M3Theme.monoStyle(ctx, fontSize: 12.5)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Disetor', style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                          Text(BillingCalculator.formatRupiah(row.totalSudahDisetor), style: M3Theme.monoStyle(ctx, fontSize: 12.5, color: scheme.tertiary)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Sisa', style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                          Text(BillingCalculator.formatRupiah(row.sisaKewajiban), style: M3Theme.monoStyle(ctx, fontSize: 13, color: scheme.error)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: payments.isEmpty
                      ? Center(
                          child: Text(
                            'Tidak ada transaksi pelanggan pada periode ini.',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: payments.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final tx = payments[i];
                            return Card(
                              child: ListTile(
                                title: Text(
                                  '${tx.nomorIdPelanggan} • ${tx.namaPelanggan}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                ),
                                subtitle: Text(
                                  tx.nomorBukti,
                                  style: M3Theme.monoStyle(ctx, fontSize: 11.5, fontWeight: FontWeight.w400, color: scheme.onSurfaceVariant),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      BillingCalculator.formatRupiah(tx.nominalBayar),
                                      style: M3Theme.monoStyle(ctx, fontSize: 13),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: M3Theme.warningBg(ctx),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.lock_rounded, size: 10, color: M3Theme.warningFg(ctx)),
                                          const SizedBox(width: 3),
                                          Text('Terkunci', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: M3Theme.warningFg(ctx))),
                                        ],
                                      ),
                                    ),
                                  ],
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
  }

  void _showSetoranDetailSheet(SetoranHistoryItem st) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(st.kodeSetoran, style: M3Theme.monoStyle(ctx, fontSize: 15, color: scheme.primary)),
                const SizedBox(height: 2),
                Text(
                  'Diverifikasi oleh ${st.bendaharaNama}',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Uang Fisik Disetor', style: TextStyle(fontWeight: FontWeight.w600)),
                    Text(BillingCalculator.formatRupiah(st.nominalFisik), style: M3Theme.monoStyle(ctx, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Sisa Sebelum → Sesudah', style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
                    Text(
                      '${BillingCalculator.formatRupiah(st.sisaSebelumSetor)} → ${BillingCalculator.formatRupiah(st.sisaSesudahSetor)}',
                      style: M3Theme.monoStyle(ctx, fontSize: 12),
                    ),
                  ],
                ),
                if (st.catatan != null && st.catatan!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Catatan: ${st.catatan}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                ],
                const SizedBox(height: 14),
                const Text('Alokasi FIFO per Periode', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                const SizedBox(height: 8),
                ...st.alokasi.map((a) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Periode ${a.periode} (${a.statusPeriodeSesudah.toUpperCase()})',
                            style: M3Theme.monoStyle(ctx, fontSize: 12.5, fontWeight: FontWeight.w500),
                          ),
                          Text(
                            BillingCalculator.formatRupiah(a.nominalDialokasikan),
                            style: M3Theme.monoStyle(ctx, fontSize: 13, color: scheme.tertiary),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
        );
      },
    );
  }

  /// TAB 3: AKUN PETUGAS
  Widget _buildAkunTab(
    BuildContext context,
    CaterAuthState auth,
    CaterDataState data,
    List<JalurPenugasan> assignedJalurs,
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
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
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Jalur Penugasan (${assignedJalurs.length} Area)', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 6),
                if (assignedJalurs.isEmpty)
                  const Text('Belum ditugaskan', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14))
                else
                  ...assignedJalurs.map((j) {
                    final count = data.customers.where((c) => c.jalurId == j.jalurId).length;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${j.namaJalur} (Kode ${j.kodeJalur}) — $count Pelanggan',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                    );
                  }),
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
                leading: Icon(Icons.system_update_rounded, color: scheme.primary),
                title: const Text('Pembaruan Aplikasi', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                  _availableUpdate != null
                      ? 'Versi baru ${_availableUpdate!.tagName} tersedia (${_availableUpdate!.formattedSize})'
                      : 'Terpasang ${AppUpdateService.currentVersionLabel} • Cek via GitHub Release',
                  style: TextStyle(
                    fontSize: 12,
                    color: _availableUpdate != null ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: _availableUpdate != null ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                trailing: _isCheckingUpdate
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _availableUpdate != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Update',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          )
                        : const Icon(Icons.chevron_right_rounded),
                onTap: _isCheckingUpdate ? null : () => _checkForAppUpdate(silent: false),
              ),
              const Divider(height: 1),
              ListTile(
                leading: ClipOval(
                  child: Image.asset(
                    'assets/images/logo_tirta_tama.png',
                    width: 28,
                    height: 28,
                    fit: BoxFit.cover,
                  ),
                ),
                title: Text(
                  'Tentang Aplikasi (${AppUpdateService.currentVersionLabel})',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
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
      visualDensity: VisualDensity.compact,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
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

class _StackedCaterPayProgressBar extends StatelessWidget {
  final int recorded;
  final int paid;
  final int total;
  final double height;
  final Color? trackColor;

  const _StackedCaterPayProgressBar({
    required this.recorded,
    required this.paid,
    required this.total,
    this.height = 8,
    this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final recRatio = total > 0 ? (recorded / total).clamp(0.0, 1.0) : 0.0;
    final paidRatio = total > 0 ? (paid / total).clamp(0.0, recRatio) : 0.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: trackColor ?? scheme.outlineVariant),
            // Lapisan 1 (Biru): Progres Tercatat (Cater)
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: recRatio),
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
              builder: (_, value, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value,
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
            // Lapisan 2 (Hijau bertumpuk di atas Biru): Progres Sudah Bayar
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: paidRatio),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              builder: (_, value, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value,
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.tertiary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressLegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final Color textColor;
  final bool bold;

  const _ProgressLegendDot({
    required this.color,
    required this.label,
    required this.textColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: textColor,
          ),
        ),
      ],
    );
  }
}

class _SummaryMiniCard extends StatelessWidget {
  final String label;
  final String value;
  final String meta;
  final IconData icon;
  final Color accentBg;
  final Color accentFg;
  final VoidCallback onTap;

  const _SummaryMiniCard({
    required this.label,
    required this.value,
    required this.meta,
    required this.icon,
    required this.accentBg,
    required this.accentFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accentBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 17, color: accentFg),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                style: M3Theme.monoStyle(context, fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  final CustomerItem customer;
  final String jalurName;
  final VoidCallback onTap;

  const _CustomerCard({
    required this.customer,
    required this.jalurName,
    required this.onTap,
  });

  static String _initialsFromName(String raw) {
    final words = raw
        .trim()
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[^a-zA-Z]'), ''))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'P';
    if (words.length == 1) {
      final w = words.first;
      return w.substring(0, w.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }

  static (Color bg, Color fg) _avatarTone(BuildContext context, String seed) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const lightPalette = [
      (Color(0xFFDBEAFE), Color(0xFF1D4ED8)), // Biru
      (Color(0xFFD1FAE5), Color(0xFF047857)), // Zamrud
      (Color(0xFFE0E7FF), Color(0xFF4338CA)), // Indigo
      (Color(0xFFCCFBF1), Color(0xFF0F766E)), // Teal
      (Color(0xFFF3E8FF), Color(0xFF7E22CE)), // Ungu
      (Color(0xFFE0F2FE), Color(0xFF0369A1)), // Langit
    ];
    const darkPalette = [
      (Color(0xFF1E3A5F), Color(0xFF93C5FD)),
      (Color(0xFF064E3B), Color(0xFF6EE7B7)),
      (Color(0xFF312E81), Color(0xFFA5B4FC)),
      (Color(0xFF134E4A), Color(0xFF5EEAD4)),
      (Color(0xFF3B0764), Color(0xFFD8B4FE)),
      (Color(0xFF0C4A6E), Color(0xFF7DD3FC)),
    ];
    final palette = isDark ? darkPalette : lightPalette;
    final idx = seed.codeUnits.fold<int>(0, (acc, u) => acc + u) % palette.length;
    return palette[idx];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rec = customer.catatanPeriodeIni;
    final laporan = rec?.laporanSalahCatat;
    final isRecordedUnpaid =
        customer.sudahDicatatPeriodeIni && rec?.statusTagihan == 'belum_bayar';
    final isRecordedPaid = customer.sudahDicatatPeriodeIni && !isRecordedUnpaid;

    final initials = _initialsFromName(customer.namaLengkap);
    final (avatarBg, avatarFg) = _avatarTone(context, customer.nomorIdPelanggan);

    final Color badgeBg;
    final Color badgeFg;
    final IconData badgeIcon;
    final String badgeTooltip;
    if (isRecordedPaid) {
      badgeBg = scheme.tertiaryContainer;
      badgeFg = scheme.onTertiaryContainer;
      badgeIcon = Icons.check_circle_rounded;
      badgeTooltip = 'Tercatat & Sudah Bayar';
    } else if (isRecordedUnpaid) {
      badgeBg = M3Theme.warningBg(context);
      badgeFg = M3Theme.warningFg(context);
      badgeIcon = Icons.payments_outlined;
      badgeTooltip = 'Tercatat, Belum Bayar';
    } else {
      badgeBg = scheme.surfaceContainer;
      badgeFg = scheme.onSurfaceVariant;
      badgeIcon = Icons.radio_button_unchecked_rounded;
      badgeTooltip = 'Belum Tercatat';
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar Inisial Nama Pelanggan
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: avatarBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: avatarFg,
                  ),
                ),
              ),
              const SizedBox(width: 12),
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
                        Tooltip(
                          message: badgeTooltip,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: badgeBg,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(badgeIcon, size: 16, color: badgeFg),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$jalurName • ${customer.alamat}',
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
