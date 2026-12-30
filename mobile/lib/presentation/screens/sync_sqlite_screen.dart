import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/theme/m3_theme.dart';
import '../../core/widgets/app_toast.dart';
import '../providers/cater_providers.dart';

/// Laman Penuh Sinkronisasi Offline SQLite (menggantikan modal bottom sheet).
class SyncSqliteScreen extends ConsumerWidget {
  const SyncSqliteScreen({super.key});

  Future<void> _runSync(BuildContext context, WidgetRef ref, String periode) async {
    final ok = await ref.read(caterDataProvider.notifier).pullFromServer(periode: periode);
    if (!context.mounted) return;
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
  }

  String _formatLastSynced(String? raw) {
    if (raw == null || raw.isEmpty) return 'Belum pernah disinkronkan';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    final mo = local.month.toString().padLeft(2, '0');
    return '$dd/$mo/${local.year} • $hh:$mm WIB';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final data = ref.watch(caterDataProvider);
    final cache = ref.watch(localCacheProvider);

    final pendingData = data.pendingQueue.where((e) => e.dataSyncStatus != 'synced').length;
    final failedPhotos = data.pendingQueue.where((e) => e.photoSyncStatus == 'failed').length;
    final isOffline = !data.isOnline;

    final Color statusBg;
    final Color statusFg;
    final String statusLabel;
    if (data.isSyncing) {
      statusBg = scheme.primaryContainer;
      statusFg = scheme.onPrimaryContainer;
      statusLabel = 'Sedang Sinkronisasi...';
    } else if (isOffline) {
      statusBg = M3Theme.warningBg(context);
      statusFg = M3Theme.warningFg(context);
      statusLabel = 'Offline';
    } else {
      statusBg = scheme.tertiaryContainer;
      statusFg = scheme.onTertiaryContainer;
      statusLabel = 'Online';
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sinkronisasi SQLite',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Text(
              'Penyimpanan Sementara Offline',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.84),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: FilledButton.icon(
            onPressed: data.isSyncing ? null : () => _runSync(context, ref, data.periode),
            icon: data.isSyncing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onPrimary),
                  )
                : const Icon(Icons.sync_rounded),
            label: Text(data.isSyncing ? 'Menyinkronkan...' : 'Sinkronkan Sekarang'),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _runSync(context, ref, data.periode),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            // Kartu Status Penyimpanan Lokal & Koneksi
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Status Penyimpanan Lokal',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(color: statusFg, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                statusLabel,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: statusFg),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: M3Theme.warningBg(context),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '$pendingData Data',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: M3Theme.warningFg(context),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Menunggu Sinkron',
                                  style: TextStyle(fontSize: 11.5, color: M3Theme.warningFg(context)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '$failedPhotos Foto',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: scheme.onErrorContainer,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Gagal Unggah',
                                  style: TextStyle(fontSize: 11.5, color: scheme.onErrorContainer),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(Icons.storage_rounded, size: 14, color: scheme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Penyimpanan: ${cache.storageEngineLabel}',
                            style: M3Theme.monoStyle(
                              context,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 14, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Sinkron terakhir: ${_formatLastSynced(data.lastSyncAt)}',
                            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Data pencatatan meter & foto disimpan sementara di perangkat saat sinyal lemah, lalu otomatis dikirim ke server pusat saat koneksi tersedia.',
                      style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Antrean Sinkronisasi',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                Text(
                  '${data.pendingQueue.length} Item',
                  style: M3Theme.monoStyle(context, fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (data.pendingQueue.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.check_circle_rounded, color: scheme.onTertiaryContainer, size: 26),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Semua Data Tersinkron',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tidak ada antrean pencatatan meter atau foto tertunda di penyimpanan lokal.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...data.pendingQueue.map((item) {
                final isPhotoOnly = item.dataSyncStatus == 'synced' && item.photoSyncStatus == 'failed';
                final hasPhoto = item.photoBase64 != null && item.photoBase64!.isNotEmpty;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isPhotoOnly ? scheme.errorContainer : M3Theme.warningBg(context),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              isPhotoOnly ? Icons.broken_image_outlined : Icons.cloud_upload_outlined,
                              size: 20,
                              color: isPhotoOnly ? scheme.onErrorContainer : M3Theme.warningFg(context),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item.nomorIdPelanggan} • ${item.namaPelanggan}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Stan: ${item.stanKini} m³ • ${BillingCalculator.formatPeriode(item.periode, includeCode: false, shortMonth: true)}',
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                if (hasPhoto)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Row(
                                      children: [
                                        Icon(Icons.photo_camera_outlined, size: 12, color: scheme.primary),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Termasuk lampiran foto meter',
                                          style: TextStyle(fontSize: 11, color: scheme.primary),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (item.lastError != null && item.lastError!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      item.lastError!,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, color: scheme.error),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isPhotoOnly ? scheme.errorContainer : M3Theme.warningBg(context),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isPhotoOnly ? 'Foto Gagal' : 'Menunggu',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isPhotoOnly ? scheme.onErrorContainer : M3Theme.warningFg(context),
                                  ),
                                ),
                              ),
                              if (item.retryCount > 0) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Retry ${item.retryCount}×',
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 10,
                                    color: scheme.onSurfaceVariant,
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
              }),

            if (data.syncLogs.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Riwayat Sinkronisasi SQLite',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  Text(
                    '${data.syncLogs.length} Log',
                    style: M3Theme.monoStyle(context, fontSize: 11.5, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < data.syncLogs.take(6).length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Builder(
                        builder: (context) {
                          final log = data.syncLogs[i];
                          final hasFail = log.failedCount > 0;
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              hasFail ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
                              size: 18,
                              color: hasFail ? M3Theme.warningFg(context) : scheme.tertiary,
                            ),
                            title: Text(
                              log.message,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              _formatLastSynced(log.createdAt),
                              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
