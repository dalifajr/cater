import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/api_config.dart';
import '../../core/services/app_update_service.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/water_ui_widgets.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

/// Tab Akun Terpadu untuk seluruh peran SiTirta (Cater, Bendahara, Admin, Pimpinan, & Multi-Role).
/// Menggantikan duplikasi tab Akun antara CaterHomeScreen & MultiRoleHomeScreen.
class AccountTabView extends ConsumerWidget {
  final CaterUser user;

  const AccountTabView({super.key, required this.user});

  static String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[^a-zA-Z]'), ''))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  Future<void> _openChangePasswordDialog(BuildContext context, WidgetRef ref) async {
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Kata Sandi'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: curCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata Sandi Lama'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata Sandi Baru (min. 8 karakter)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Konfirmasi Sandi Baru'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (newCtrl.text.length < 8) {
                AppToast.warning(ctx, 'Kata sandi baru minimal 8 karakter.');
                return;
              }
              if (newCtrl.text != confCtrl.text) {
                AppToast.warning(ctx, 'Konfirmasi kata sandi tidak cocok.');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final res = await ref.read(apiClientProvider).changePassword(
            currentPassword: curCtrl.text,
            newPassword: newCtrl.text,
            confirmation: confCtrl.text,
          );
      if (!context.mounted) return;
      AppToast.success(context, (res['message'] ?? 'Kata sandi berhasil diperbarui.').toString());
    } catch (e) {
      if (context.mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const WaterDialogIconBadge(icon: Icons.logout_rounded),
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Sesi Anda akan diakhiri di perangkat ini. Anda dapat masuk kembali kapan saja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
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
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final themeMode = ref.watch(themeModeProvider);
    final dataState = ref.watch(caterDataProvider);
    final baseUrl = ref.read(localCacheProvider).readBaseUrl() ?? ApiConfig.defaultBaseUrl;
    final topInset = MediaQuery.of(context).padding.top;
    final roleLabels = user.effectiveRoleLabels;
    final isOffline = user.isCater && !dataState.isOnline;
    final pendingSync = dataState.pendingQueue.length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          SkyHorizonHeader(
            padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SkyHorizonTopBar(
                  title: 'Akun & Pengaturan',
                  subtitle: 'Profil pengurus & preferensi aplikasi SiTirta',
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.20),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initials(user.name),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '@${user.username}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 6,
                            runSpacing: 5,
                            children: roleLabels
                                .map((lbl) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.20),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        lbl,
                                        style: const TextStyle(
                                          fontSize: 10.8,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SkyHorizonSheet(
            overlapTop: 22,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Info Koneksi Server & Jalur Penugasan
                  SkyKeyValueCard(
                    title: 'Status Koneksi & Penugasan',
                    trailing: SkyStatusPill(
                      status: isOffline ? 'pending' : 'aktif',
                      labelOverride: isOffline ? 'Offline' : 'Online',
                    ),
                    items: [
                      SkyKeyValueItem(
                        label: 'Server API',
                        value: baseUrl.replaceFirst(RegExp(r'^https?://'), ''),
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Mode Peran',
                        value: user.isMultiRole
                            ? 'Multi-Role (${roleLabels.length} peran)'
                            : (roleLabels.isNotEmpty ? roleLabels.first : user.roleLabel),
                      ),
                      if (user.isCater)
                        SkyKeyValueItem(
                          label: 'Jalur Penugasan',
                          value: user.jalurPenugasan.isEmpty
                              ? 'Belum ditugaskan'
                              : user.jalurPenugasan
                                  .map((j) =>
                                      '${j.namaJalur.isNotEmpty ? j.namaJalur : "Jalur ${j.kodeJalur}"} (${j.kodeJalur})')
                                  .join(', '),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Pengaturan Aplikasi & Perangkat
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          secondary: Icon(
                            themeMode == ThemeMode.dark
                                ? Icons.dark_mode_rounded
                                : Icons.light_mode_rounded,
                            color: scheme.primary,
                          ),
                          title: const Text(
                            'Mode Gelap',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: const Text(
                            'Beralih tema Light / Dark Sky Horizon',
                            style: TextStyle(fontSize: 12),
                          ),
                          value: themeMode == ThemeMode.dark,
                          onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
                        ),
                        if (user.isCater) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: Icon(Icons.sync_rounded, color: scheme.primary),
                            title: const Text(
                              'Sinkronisasi Offline SQLite',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                            ),
                            subtitle: Text(
                              pendingSync > 0
                                  ? '$pendingSync data menunggu diunggah ke server'
                                  : 'Semua catatan lokal sudah tersinkron',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: pendingSync > 0
                                ? Badge.count(
                                    count: pendingSync,
                                    child: const Icon(Icons.chevron_right_rounded),
                                  )
                                : const Icon(Icons.chevron_right_rounded),
                            onTap: () => context.push('/sync'),
                          ),
                        ],
                        if (user.isCater || user.isBendahara) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: Icon(Icons.print_outlined, color: scheme.primary),
                            title: const Text(
                              'Printer Bluetooth Thermal 58mm',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                            ),
                            subtitle: const Text(
                              'Hubungkan printer struk lapangan',
                              style: TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => context.push('/printer'),
                          ),
                        ],
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(Icons.lock_reset_rounded, color: scheme.primary),
                          title: const Text(
                            'Ubah Kata Sandi',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: const Text(
                            'Perbarui keamanan akses akun pengurus',
                            style: TextStyle(fontSize: 12),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _openChangePasswordDialog(context, ref),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(Icons.system_update_rounded, color: scheme.primary),
                          title: const Text(
                            'Pembaruan Aplikasi (OTA)',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Text(
                            'SiTirta ${AppUpdateService.currentVersionLabel}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () async {
                            AppToast.info(context, 'Memeriksa rilis terbaru SiTirta...');
                            final res = await ref
                                .read(appUpdateServiceProvider)
                                .checkForUpdate();
                            if (!context.mounted) return;
                            if (res.update != null) {
                              await AppUpdateService.showUpdateDialog(
                                context,
                                res.update!,
                              );
                            } else if (res.error != null) {
                              AppToast.warning(context, res.error!);
                            } else {
                              AppToast.success(
                                context,
                                'SiTirta sudah versi terbaru (${res.latestTag ?? AppUpdateService.currentVersionLabel}).',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  FilledButton.tonalIcon(
                    onPressed: () => _confirmLogout(context, ref),
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.errorContainer,
                      foregroundColor: scheme.onErrorContainer,
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Keluar dari Akun'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
