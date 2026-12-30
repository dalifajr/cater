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
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final body = RefreshIndicator(
      onRefresh: _load,
      child: Column(
        children: [
          SkyHorizonHeader(
            roundedBottom: true,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pusat Notifikasi',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _unreadCount > 0
                            ? '$_unreadCount pemberitahuan belum dibaca'
                            : 'Semua pemberitahuan sudah dibaca',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_unreadCount > 0)
                  FilledButton.icon(
                    onPressed: _markAllRead,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0959B8),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(Icons.done_all_rounded, size: 16),
                    label: const Text('Tandai Dibaca', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
          Expanded(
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
                            padding: const EdgeInsets.all(28),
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
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                color: unread
                                    ? scheme.primaryContainer.withValues(alpha: 0.35)
                                    : scheme.surfaceContainerLow,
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
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              (item['title'] ?? 'Notifikasi').toString(),
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: unread
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                            if ((item['message'] ?? '').toString().isNotEmpty) ...[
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
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifikasi', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
        ],
      ),
      body: body,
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
