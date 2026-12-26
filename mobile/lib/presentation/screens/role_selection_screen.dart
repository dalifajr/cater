import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_state_provider.dart';

/// Layar pemilihan role aktif jika user menyandang peran ganda
class RoleSelectionScreen extends ConsumerWidget {
  const RoleSelectionScreen({super.key});

  IconData _getRoleIcon(String roleName) {
    switch (roleName.toLowerCase()) {
      case 'admin':
        return Icons.admin_panel_settings_rounded;
      case 'bendahara':
        return Icons.account_balance_wallet_rounded;
      case 'mitra_loket':
        return Icons.storefront_rounded;
      case 'cater':
        return Icons.edit_road_rounded;
      default:
        return Icons.person_rounded;
    }
  }

  String _getRoleDisplayName(String roleName) {
    switch (roleName.toLowerCase()) {
      case 'admin':
        return 'Administrator';
      case 'bendahara':
        return 'Bendahara / Keuangan';
      case 'mitra_loket':
        return 'Mitra Loket Pembayaran';
      case 'cater':
        return 'Petugas Catat Meter (Cater)';
      case 'pelanggan':
        return 'Pelanggan';
      default:
        return roleName;
    }
  }

  String _getRoleDescription(String roleName) {
    switch (roleName.toLowerCase()) {
      case 'admin':
        return 'Kelola master data, tarif golongan, pembatalan tagihan, dan setelan sistem global.';
      case 'bendahara':
        return 'Periksa laporan keuangan bulanan, terima setoran kas, dan verifikasi rekonsiliasi.';
      case 'mitra_loket':
        return 'Lakukan pelunasan tagihan pelanggan secara tunai, cetak struk, dan setor uang kas.';
      case 'cater':
        return 'Catat angka stan meter di lapangan secara offline/online, scan OCR, dan terbitkan tagihan.';
      case 'pelanggan':
        return 'Lihat histori pemakaian air bulanan dan cek status tagihan Anda.';
      default:
        return 'Akses modul aplikasi.';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilih Peran Anda'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Logout',
            onPressed: () => ref.read(authStateProvider.notifier).logout(),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Halo, ${authState.user?.name ?? ''}!',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Akun Anda memiliki beberapa akses peran sekaligus. Silakan pilih dashboard peran yang ingin Anda gunakan sekarang:',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),

                // List Peran
                ...authState.roles.map((role) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: theme.colorScheme.outline.withOpacity(0.1),
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          ref.read(authStateProvider.notifier).switchActiveRole(role);
                          // Navigasi langsung ke dashboard yang sesuai
                          final name = role.roleName.toLowerCase();
                          if (name == 'admin') context.go('/admin');
                          if (name == 'bendahara') context.go('/bendahara');
                          if (name == 'cater') context.go('/cater');
                          if (name == 'mitra_loket') context.go('/mitra_loket');
                          if (name == 'pelanggan') context.go('/pelanggan');
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              // Ikon Peran
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer.withOpacity(0.5),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Icon(
                                  _getRoleIcon(role.roleName),
                                  size: 32,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 16),

                              // Info Peran
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _getRoleDisplayName(role.roleName),
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _getRoleDescription(role.roleName),
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 16,
                                color: theme.colorScheme.onSurfaceVariant.withOpacity(0.5),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
