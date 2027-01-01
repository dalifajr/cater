import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/services/app_update_service.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/water_ui_widgets.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

/// Tab Akun Terpadu untuk seluruh peran SiTirta (Cater, Bendahara, Admin, Pimpinan, & Multi-Role).
/// Header profil bersifat sticky (diam di atas) dengan fitur ubah/hapus foto profil.
class AccountTabView extends ConsumerStatefulWidget {
  final CaterUser user;

  const AccountTabView({super.key, required this.user});

  @override
  ConsumerState<AccountTabView> createState() => _AccountTabViewState();
}

class _AccountTabViewState extends ConsumerState<AccountTabView> {
  bool _uploadingAvatar = false;
  bool _returningToAdmin = false;

  Future<void> _returnToOriginalAccount() async {
    setState(() => _returningToAdmin = true);
    try {
      final msg = await ref.read(caterAuthProvider.notifier).stopImpersonate();
      if (!mounted) return;
      AppToast.success(context, msg);
      context.go('/home');
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _returningToAdmin = false);
    }
  }

  Future<void> _openAvatarSheet() async {
    final user = ref.read(caterAuthProvider).user ?? widget.user;
    final hasAvatar = user.avatarUrl != null && user.avatarUrl!.trim().isNotEmpty;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const WaterModalSheetHeader(
                icon: Icons.account_circle_rounded,
                title: 'Foto Profil Pengurus',
                subtitle: 'Pilih foto dari galeri atau ambil langsung dari kamera.',
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pilih dari Galeri'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Ambil Foto Kamera'),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              if (hasAvatar)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: Theme.of(ctx).colorScheme.error,
                  ),
                  title: Text(
                    'Hapus Foto Profil',
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                  ),
                  onTap: () => Navigator.pop(ctx, 'delete'),
                ),
            ],
          ),
        ),
      ),
    );

    if (action == null || !mounted) return;
    if (action == 'delete') {
      await _deleteAvatar();
      return;
    }

    final source =
        action == 'camera' ? ImageSource.camera : ImageSource.gallery;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 720,
      maxHeight: 720,
      imageQuality: 82,
    );
    if (picked == null || !mounted) return;

    setState(() => _uploadingAvatar = true);
    try {
      final bytes = await picked.readAsBytes();
      final res = await ref.read(apiClientProvider).uploadProfilePhoto(
            bytes: bytes,
            filename: picked.name.isNotEmpty ? picked.name : 'avatar.jpg',
          );
      final data = res['data'] is Map
          ? Map<String, dynamic>.from(res['data'] as Map)
          : const <String, dynamic>{};
      final rawUrl = data['avatar_url']?.toString();
      final latestUser = ref.read(caterAuthProvider).user ?? widget.user;
      await ref.read(caterAuthProvider.notifier).updateCachedUser(
            latestUser.copyWith(avatarUrl: rawUrl),
          );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Foto profil berhasil diperbarui.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _deleteAvatar() async {
    setState(() => _uploadingAvatar = true);
    try {
      final res = await ref.read(apiClientProvider).deleteProfilePhoto();
      final latestUser = ref.read(caterAuthProvider).user ?? widget.user;
      await ref.read(caterAuthProvider.notifier).updateCachedUser(
            latestUser.copyWith(clearAvatar: true),
          );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Foto profil dihapus.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _openChangePasswordDialog() async {
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confCtrl = TextEditingController();
    bool obscureCur = true;
    bool obscureNew = true;
    bool obscureConf = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Ubah Kata Sandi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: curCtrl,
                  obscureText: obscureCur,
                  decoration: InputDecoration(
                    labelText: 'Kata Sandi Lama',
                    suffixIcon: IconButton(
                      tooltip: obscureCur ? 'Lihat sandi' : 'Sembunyikan sandi',
                      onPressed: () => setD(() => obscureCur = !obscureCur),
                      icon: Icon(
                        obscureCur
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: newCtrl,
                  obscureText: obscureNew,
                  decoration: InputDecoration(
                    labelText: 'Kata Sandi Baru (min. 8 karakter)',
                    suffixIcon: IconButton(
                      tooltip: obscureNew ? 'Lihat sandi' : 'Sembunyikan sandi',
                      onPressed: () => setD(() => obscureNew = !obscureNew),
                      icon: Icon(
                        obscureNew
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: confCtrl,
                  obscureText: obscureConf,
                  decoration: InputDecoration(
                    labelText: 'Konfirmasi Sandi Baru',
                    suffixIcon: IconButton(
                      tooltip: obscureConf ? 'Lihat sandi' : 'Sembunyikan sandi',
                      onPressed: () => setD(() => obscureConf = !obscureConf),
                      icon: Icon(
                        obscureConf
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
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
      ),
    );
    final curPass = curCtrl.text;
    final newPass = newCtrl.text;
    final confPass = confCtrl.text;
    curCtrl.dispose();
    newCtrl.dispose();
    confCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      final res = await ref.read(apiClientProvider).changePassword(
            currentPassword: curPass,
            newPassword: newPass,
            confirmation: confPass,
          );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Kata sandi berhasil diperbarui.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _confirmLogout() async {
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = ref.watch(caterAuthProvider).user ?? widget.user;
    final themeMode = ref.watch(themeModeProvider);
    final dataState = ref.watch(caterDataProvider);
    final api = ref.read(apiClientProvider);
    final topInset = MediaQuery.of(context).padding.top;
    final roleLabels = user.effectiveRoleLabels;
    final isOffline = user.isCater && !dataState.isOnline;
    final pendingSync = dataState.pendingQueue.length;
    final resolvedAvatar = api.resolveMediaUrl(user.avatarUrl);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sticky Profile Header (diam di atas saat list di-scroll)
          SkyHorizonHeader(
            roundedBottom: true,
            padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkyHorizonTopBar(
                  title: 'Akun & Pengaturan',
                  subtitle: user.isImpersonating
                      ? 'Login sebagai @${user.username} • Tap kembali untuk Admin'
                      : 'Profil pengurus & preferensi aplikasi SiTirta',
                  actions: [
                    if (user.isImpersonating)
                      SkyHeaderIconButton(
                        icon: Icons.keyboard_return_rounded,
                        tooltip: 'Kembali ke Akun Asli',
                        loading: _returningToAdmin,
                        onPressed: _returnToOriginalAccount,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _uploadingAvatar
                        ? Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            padding: const EdgeInsets.all(16),
                            child: const CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : SkyUserAvatar(
                            name: user.name,
                            avatarUrl: resolvedAvatar,
                            size: 58,
                            showEditBadge: true,
                            onTap: _openAvatarSheet,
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
                            '@${user.username} • Tap foto untuk ubah',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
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

          // Scrollable Body
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                if (user.isImpersonating) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: scheme.tertiary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.supervised_user_circle_rounded,
                              color: scheme.onTertiaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Mode Login Sebagai (${user.impersonatedBy?['name'] ?? 'Admin'})',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                  color: scheme.onTertiaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Anda sedang mengakses aplikasi sebagai ${user.name} (@${user.username}). Tekan tombol di bawah untuk kembali ke akun Admin asli.',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onTertiaryContainer,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: _returningToAdmin
                              ? null
                              : _returnToOriginalAccount,
                          icon: _returningToAdmin
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.keyboard_return_rounded),
                          label: const Text('Kembali ke Akun Asli'),
                        ),
                      ],
                    ),
                  ),
                ],
                SkyKeyValueCard(
                  title: 'Status & Penugasan',
                  trailing: SkyStatusPill(
                    status: isOffline ? 'pending' : 'aktif',
                    labelOverride: isOffline ? 'Offline' : 'Online',
                  ),
                  items: [
                    if (user.phone != null && user.phone!.trim().isNotEmpty)
                      SkyKeyValueItem(
                        label: 'Nomor Telepon',
                        value: user.phone!,
                        mono: true,
                      ),
                    SkyKeyValueItem(
                      label: 'Mode Peran',
                      value: user.isMultiRole
                          ? 'Multi-Role (${roleLabels.length} peran)'
                          : (roleLabels.isNotEmpty
                              ? roleLabels.first
                              : user.roleLabel),
                    ),
                    if (user.canOperateCater)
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
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.photo_camera_front_outlined,
                            color: scheme.primary),
                        title: const Text(
                          'Foto Profil',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: Text(
                          resolvedAvatar != null
                              ? 'Foto profil terpasang (tap untuk ganti/hapus)'
                              : 'Tambahkan foto profil pengurus',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _uploadingAvatar ? null : _openAvatarSheet,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: Icon(
                          themeMode == ThemeMode.dark
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
                          color: scheme.primary,
                        ),
                        title: const Text(
                          'Mode Gelap',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Beralih tema Light / Dark Sky Horizon',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: themeMode == ThemeMode.dark,
                        onChanged: (_) =>
                            ref.read(themeModeProvider.notifier).toggle(),
                      ),
                      if (user.isCater) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading:
                              Icon(Icons.sync_rounded, color: scheme.primary),
                          title: const Text(
                            'Sinkronisasi Offline SQLite',
                            style: TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14),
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
                          leading: Icon(Icons.print_outlined,
                              color: scheme.primary),
                          title: const Text(
                            'Printer Bluetooth Thermal 58mm',
                            style: TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14),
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
                        leading: Icon(Icons.lock_reset_rounded,
                            color: scheme.primary),
                        title: const Text(
                          'Ubah Kata Sandi',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Perbarui keamanan akses akun pengurus',
                          style: TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _openChangePasswordDialog,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.system_update_rounded,
                            color: scheme.primary),
                        title: const Text(
                          'Pembaruan Aplikasi (OTA)',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: Text(
                          'SiTirta ${AppUpdateService.currentVersionLabel}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          AppToast.info(
                              context, 'Memeriksa rilis terbaru SiTirta...');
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
                  onPressed: _confirmLogout,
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
        ],
      ),
    );
  }
}
