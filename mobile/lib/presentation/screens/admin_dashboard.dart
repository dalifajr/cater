import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:url_launcher/url_launcher.dart';
import '../../core/providers/auth_state_provider.dart';

import 'admin/user_manage_screen.dart';
import 'admin/area_manage_screen.dart';
import 'admin/golongan_manage_screen.dart';
import 'admin/data_meter_manage_screen.dart';
import 'admin/system_settings_screen.dart';
import 'cater_dashboard.dart';
import 'mitra_dashboard.dart';
import 'bendahara_dashboard.dart';

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  @override
  void initState() {
    super.initState();
  }

  Future<void> _launchUrlHelper(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFBAE6FD), // Light blue background matching mockup
      body: SafeArea(
        child: Column(
          children: [
            // ── HEADER SECTION (Vibrant Bright Blue) ──
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0284C7), Color(0xFF0EA5E9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: Colors.white.withOpacity(0.2),
                            child: const Icon(Icons.water_drop_rounded, color: Colors.white, size: 24),
                          ),
                          const SizedBox(width: 12),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'TIRTA TAMA',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  letterSpacing: 1,
                                ),
                              ),
                              Text(
                                'Tanjung Makmur',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: Colors.white.withOpacity(0.2),
                        child: const Icon(Icons.admin_panel_settings, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'v. 0.1.0+1 | 👑 ${authState.user?.name ?? "Admin"}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${authState.user?.username ?? "admin"}@gmail.com',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      GestureDetector(
                        onTap: () => setState(() {}),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── BODY SECTION ──
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Halaman Akses Admin',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Grid of functional cards (5 active cards matching mockup style)
                    GridView.count(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 1.3,
                      children: [
                        // Card 1: Catat Meter (Orange Card)
                        _buildGridCard(
                          number: '1',
                          title: 'Catat Meter',
                          icon: Icons.speed_rounded,
                          color: const Color(0xFFEF6C00), // Orange
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const CaterDashboard()),
                          ).then((_) => setState(() {})),
                        ),
                        // Card 2: Pengguna (Green Card)
                        _buildGridCard(
                          number: '2',
                          title: 'Pengguna',
                          icon: Icons.person_rounded,
                          color: const Color(0xFF2E7D32), // Green
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const UserManageScreen()),
                          ).then((_) => setState(() {})),
                        ),
                        // Card 3: Loket Pembayaran (Teal Card)
                        _buildGridCard(
                          number: '3',
                          title: 'Loket Pembayaran',
                          icon: Icons.point_of_sale_rounded,
                          color: const Color(0xFF00695C), // Teal
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const MitraDashboard()),
                          ).then((_) => setState(() {})),
                        ),
                        // Card 4: Area (Medium Blue Card)
                        _buildGridCard(
                          number: '4',
                          title: 'Area',
                          icon: Icons.grid_view_rounded,
                          color: const Color(0xFF1976D2), // Blue
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const AreaManageScreen()),
                          ).then((_) => setState(() {})),
                        ),
                        // Card 5: Golongan (Gray Card)
                        _buildGridCard(
                          number: '5',
                          title: 'Golongan',
                          icon: Icons.layers_rounded,
                          color: const Color(0xFF616161), // Gray
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const GolonganManageScreen()),
                          ).then((_) => setState(() {})),
                        ),
                        // Card 6: Data Meter (Cyan Card)
                        _buildGridCard(
                          number: '6',
                          title: 'Data Meter',
                          icon: Icons.speed_rounded,
                          color: const Color(0xFF00ACC1), // Cyan
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const DataMeterManageScreen()),
                          ).then((_) => setState(() {})),
                        ),
                        // Card 7: Setting (Purple Card)
                        _buildGridCard(
                          number: '7',
                          title: 'Setting',
                          icon: Icons.settings_rounded,
                          color: const Color(0xFF7B1FA2), // Purple
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const SystemSettingsScreen()),
                          ).then((_) => setState(() {})),
                        ),
                        // Card 8: Konfirmasi Setoran (Indigo Card)
                        _buildGridCard(
                          number: '8',
                          title: 'Konfirmasi Setoran',
                          icon: Icons.account_balance_wallet_rounded,
                          color: const Color(0xFF283593), // Indigo
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const BendaharaDashboard()),
                          ).then((_) => setState(() {})),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),

      // ── BOTTOM FLOATING ACTION BUTTON ──
      floatingActionButton: FloatingActionButton(
        onPressed: () {},
        shape: const CircleBorder(),
        elevation: 4,
        child: Container(
          width: 60,
          height: 60,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [Color(0xFF004D40), Color(0xFF0284C7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Icon(Icons.apps_rounded, color: Colors.white, size: 28),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,

      // ── SUPPORT PANEL & NAVIGATION ──
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Support Panel (WhatsApp and Telegram)
          Container(
            color: const Color(0xFF0284C7),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // WhatsApp
                GestureDetector(
                  onTap: () => _launchUrlHelper('https://wa.me/6282269245660'),
                  child: Row(
                    children: [
                      const Icon(Icons.phone_rounded, color: Colors.white, size: 16),
                      const SizedBox(width: 6),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Whatsapp (Bantuan)',
                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '0822 6924 5660',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Telegram
                GestureDetector(
                  onTap: () => _launchUrlHelper('https://t.me/kpspams_tirtatama'),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: const [
                          Text(
                            'Group Diskusi PAMS',
                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Telegram',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ],
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.telegram_rounded, color: Colors.white, size: 20),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Bottom Navigation Bar
          BottomAppBar(
            notchMargin: 6.0,
            shape: const CircularNotchedRectangle(),
            color: Colors.white,
            padding: EdgeInsets.zero,
            child: SizedBox(
              height: 56,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // Home
                  InkWell(
                    onTap: () {},
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.home_rounded, color: Color(0xFF0284C7)),
                        Text('Home', style: TextStyle(color: Color(0xFF0284C7), fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  // Catat Meter (Redirect to Data Meter)
                  InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DataMeterManageScreen()),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.speed_rounded, color: Colors.grey),
                        Text('Catat Meter', style: TextStyle(color: Colors.grey, fontSize: 10)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 40), // Spacer for Floating Action Button
                  // Profile
                  InkWell(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Profil Pengguna'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Nama: ${authState.user?.name ?? "Administrator"}'),
                              Text('Username: @${authState.user?.username ?? "admin"}'),
                              Text('Role: ${authState.activeRole?.roleName.toUpperCase() ?? "ADMIN"}'),
                            ],
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
                          ],
                        ),
                      );
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.person_rounded, color: Colors.grey),
                        Text('Profile', style: TextStyle(color: Colors.grey, fontSize: 10)),
                      ],
                    ),
                  ),
                  // Logout
                  InkWell(
                    onTap: () => ref.read(authStateProvider.notifier).logout(),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.exit_to_app_rounded, color: Colors.grey),
                        Text('Logout', style: TextStyle(color: Colors.grey, fontSize: 10)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridCard({
    required String number,
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 6,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              top: 10,
              left: 12,
              child: Text(
                number,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.3),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: Colors.white, size: 36),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
