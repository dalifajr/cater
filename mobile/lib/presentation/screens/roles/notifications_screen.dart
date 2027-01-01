import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/billing_calculator.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../providers/cater_providers.dart';

/// Pusat Notifikasi Lintas Peran (Admin, Bendahara, Pimpinan, Cater).
class NotificationsScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const NotificationsScreen({super.key, this.embedded = false});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _loading = true;
  String? _error;
  int _unreadCount = 0;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/notifications');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      final rawItems = ((data['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _unreadCount = (data['unread_count'] as num? ?? 0).toInt();
        _items = rawItems;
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

  Future<void> _markAllRead() async {
    try {
      await ref.read(apiClientProvider).postJson('/api/v1/notifications/read-all');
      if (!mounted) return;
      AppToast.success(context, 'Semua notifikasi ditandai sudah dibaca.');
      ref.read(caterAuthProvider.notifier).refreshUser();
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  String? _resolveTargetRoute(Map<String, dynamic> item) {
    final serverRoute = (item['target_route'] ?? '').toString().trim();
    if (serverRoute.isNotEmpty && serverRoute.startsWith('/')) {
      return serverRoute;
    }

    final user = ref.read(caterAuthProvider).user;
    final data = item['data'] is Map
        ? Map<String, dynamic>.from(item['data'] as Map)
        : const <String, dynamic>{};
    final typeStr =
        '${item['type'] ?? ''} ${item['category'] ?? ''} ${data['type'] ?? ''}'
            .toLowerCase();

    if (typeStr.contains('misread')) {
      if (user?.isAdmin == true) return '/admin/koreksi';
      if (user?.isPimpinan == true) return '/pimpinan/audit';
    }
    if (typeStr.contains('payment_error')) {
      if (user?.isBendahara == true) return '/bendahara/setoran';
      if (user?.isPimpinan == true) return '/pimpinan/audit';
    }
    if (typeStr.contains('setoran')) {
      final caterId = (data['cater_id'] as num?)?.toInt();
      if (user?.isBendahara == true && caterId != null && caterId > 0) {
        return '/bendahara/setoran/$caterId';
      }
      if (user?.isBendahara == true) return '/bendahara/setoran';
      if (user?.isPimpinan == true) return '/pimpinan/dashboard';
    }
    if (typeStr.contains('putus') || typeStr.contains('disconnect')) {
      if (user?.isPimpinan == true) return '/pimpinan/audit';
      if (user?.isBendahara == true) return '/bendahara/tunggakan';
    }
    if (typeStr.contains('tarif')) {
      if (user?.isPimpinan == true) return '/pimpinan/tarif';
      if (user?.isAdmin == true) return '/admin/tarif';
    }
    final pelangganId = (data['pelanggan_id'] as num?)?.toInt();
    if (pelangganId != null && pelangganId > 0) {
      if (user?.isAdmin == true) return '/admin/pelanggan/$pelangganId';
      if (user?.isBendahara == true) return '/bendahara/pelanggan/$pelangganId';
    }

    final actionUrl = (data['action_url'] ?? '').toString().trim();
    if (actionUrl.isNotEmpty && actionUrl.startsWith('/')) {
      return actionUrl;
    }
    return null;
  }

  Future<void> _onNotificationTap(Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    final wasUnread = item['read_at'] == null;
    if (wasUnread && id.isNotEmpty) {
      setState(() {
        item['read_at'] = DateTime.now().toIso8601String();
        _unreadCount = (_unreadCount - 1).clamp(0, 9999);
      });
      try {
        await ref.read(apiClientProvider).markNotificationRead(id);
        ref.read(caterAuthProvider.notifier).refreshUser();
      } catch (_) {
        // Tetap lanjutkan navigasi walau penandaan read gagal sementara
      }
    }

    if (!mounted) return;
    final targetRoute = _resolveTargetRoute(item);
    if (targetRoute != null) {
      await context.push(targetRoute);
      if (mounted) _load();
    } else {
      AppToast.info(
        context,
        (item['title'] ?? 'Detail notifikasi tidak memiliki halaman tujuan.')
            .toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SkyHorizonPageShell(
      title: 'Pusat Notifikasi',
      subtitle: _unreadCount > 0
          ? '$_unreadCount pemberitahuan belum dibaca'
          : 'Semua pemberitahuan sudah dibaca',
      embedded: widget.embedded,
      actions: [
        if (_unreadCount > 0)
          SkyHeaderIconButton(
            icon: Icons.done_all_rounded,
            tooltip: 'Tandai Semua Dibaca',
            onPressed: _markAllRead,
          ),
        if (_unreadCount > 0) const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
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
                            onPressed: _load,
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _items.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.notifications_none_rounded,
                                    size: 40,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Belum Ada Notifikasi',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Laporan koreksi, setoran, atau persetujuan tarif terbaru akan tampil di sini.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: _items.length,
                        itemBuilder: (context, idx) {
                          final item = _items[idx];
                          final unread = item['read_at'] == null;
                          final hasTarget = _resolveTargetRoute(item) != null;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            color: unread
                                ? scheme.primaryContainer.withValues(alpha: 0.35)
                                : scheme.surfaceContainerLow,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _onNotificationTap(item),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: unread
                                            ? scheme.primaryContainer
                                            : scheme.surfaceContainer,
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                      child: Icon(
                                        unread
                                            ? Icons.notifications_active_rounded
                                            : Icons.notifications_outlined,
                                        size: 20,
                                        color: unread
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            (item['title'] ?? 'Notifikasi')
                                                .toString(),
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: unread
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                            ),
                                          ),
                                          if ((item['message'] ?? '')
                                              .toString()
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              item['message'].toString(),
                                              style: TextStyle(
                                                fontSize: 12.2,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 5),
                                          Text(
                                            BillingCalculator.formatDateTime(
                                              item['created_at']?.toString(),
                                            ),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (hasTarget) ...[
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 20,
                                        color: unread
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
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
    );
  }
}

/// Modal Pencarian Cepat Global Pelanggan (terinspirasi Webpanel Quick Search).
Future<void> showGlobalQuickSearchSheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _QuickSearchSheet(),
  );
}

class _QuickSearchSheet extends ConsumerStatefulWidget {
  const _QuickSearchSheet();

  @override
  ConsumerState<_QuickSearchSheet> createState() => _QuickSearchSheetState();
}

class _QuickSearchSheetState extends ConsumerState<_QuickSearchSheet> {
  final _ctrl = TextEditingController();
  bool _loading = false;
  List<Map<String, dynamic>> _results = const [];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final trimmed = q.trim();
    if (trimmed.length < 2) {
      setState(() => _results = const []);
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/quick-search',
            queryParameters: {'q': trimmed},
          );
      final list = ((res['data'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = ref.read(caterAuthProvider).user;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const WaterModalSheetHeader(
              icon: Icons.search_rounded,
              title: 'Pencarian Cepat Pelanggan',
              subtitle: 'Cari berdasarkan ID 6 digit, nama, alamat, atau telepon',
            ),
            TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: 'Ketik minimal 2 karakter (misal: 010001)...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _ctrl.text.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _ctrl.clear();
                          setState(() => _results = const []);
                        },
                        icon: const Icon(Icons.close_rounded),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                      ? Center(
                          child: Text(
                            _ctrl.text.trim().length < 2
                                ? 'Ketik ID atau nama pelanggan untuk mencari.'
                                : 'Pelanggan tidak ditemukan.',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _results.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, idx) {
                            final item = _results[idx];
                            final id = (item['id'] as num).toInt();
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: scheme.primaryContainer,
                                  child: Text(
                                    (item['kode_jalur'] ?? '01').toString(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  '${item['nomor_id_pelanggan']} • ${item['nama_lengkap']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${item['nama_jalur']} • ${item['alamat']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.8),
                                ),
                                trailing: const Icon(Icons.chevron_right_rounded),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  if (user != null && user.isBendahara) {
                                    context.push('/bendahara/pelanggan/$id');
                                  } else if (user != null && user.isAdmin) {
                                    context.push('/admin/pelanggan/$id');
                                  }
                                },
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
