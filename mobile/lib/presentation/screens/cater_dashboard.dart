import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/providers/auth_state_provider.dart';
import '../../core/providers/database_provider.dart';
import '../../data/models/models.dart';

/// Dashboard utama untuk Petugas Catat Meter (Cater) - Desain Premium Seragam
class CaterDashboard extends ConsumerStatefulWidget {
  const CaterDashboard({super.key});

  @override
  ConsumerState<CaterDashboard> createState() => _CaterDashboardState();
}

class _CaterDashboardState extends ConsumerState<CaterDashboard> {
  String _currentView = 'menu'; // 'menu', 'cater_list'
  List<AreaModel> _areas = [];
  AreaModel? _selectedArea;
  List<CustomerModel> _customers = [];
  bool _isLoadingAreas = true;
  bool _isLoadingCustomers = false;
  SystemSettingModel? _settings;

  @override
  void initState() {
    super.initState();
    _loadAreas();
  }

  Future<void> _loadAreas() async {
    setState(() => _isLoadingAreas = true);
    final repo = ref.read(areaRepositoryProvider);
    final settingsRepo = ref.read(systemSettingRepositoryProvider);
    final authState = ref.read(authStateProvider);

    _settings = await settingsRepo.getSettings();
    
    var list = await repo.getAreas();
    if (list.isEmpty) {
      await repo.addArea(const AreaModel(id: 1, name: 'Area A - Pusat Kota', description: 'Kecamatan Tirta A'));
      await repo.addArea(const AreaModel(id: 2, name: 'Area B - Perumahan', description: 'Kecamatan Tirta B'));
      list = await repo.getAreas();
    }

    // Filter berdasarkan wilayah tugas petugas (caterer)
    if (authState.user?.areaId != null) {
      list = list.where((a) => a.id == authState.user!.areaId).toList();
    }

    if (mounted) {
      setState(() {
        _areas = list;
        _selectedArea = list.isNotEmpty ? list.first : null;
        _isLoadingAreas = false;
      });
      if (_selectedArea != null) {
        _loadCustomers(_selectedArea!.id);
      }
    }
  }

  Future<void> _loadCustomers(int areaId) async {
    setState(() => _isLoadingCustomers = true);
    final repo = ref.read(customerRepositoryProvider);
    
    var list = await repo.getCustomersByArea(areaId);
    
    if (list.isEmpty && areaId == 1) {
      await repo.addCustomer(const CustomerModel(
        id: 1,
        customerNumber: '100001',
        name: 'Pak Ahmad',
        address: 'Jl. Merdeka No. 12',
        areaId: 1,
        categoryId: 1,
        status: 'aktif',
        phoneNumber: '08123456789',
      ));
      await repo.addCustomer(const CustomerModel(
        id: 2,
        customerNumber: '100002',
        name: 'Ibu Budi',
        address: 'Jl. Kamboja No. 5',
        areaId: 1,
        categoryId: 1,
        status: 'aktif',
        phoneNumber: '08522334455',
      ));
      list = await repo.getCustomersByArea(areaId);
    }

    if (mounted) {
      setState(() {
        _customers = list;
        _isLoadingCustomers = false;
      });
    }
  }

  Future<void> _launchUrlHelper(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  void _showProfileDialog(BuildContext context, AuthState authState) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Profil Pengguna'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nama: ${authState.user?.name ?? ""}'),
            Text('Username: @${authState.user?.username ?? ""}'),
            Text('Peran Aktif: ${authState.activeRole?.roleName.toUpperCase() ?? ""}'),
            if (authState.roles.length > 1) ...[
              const Divider(height: 24),
              const Text('Ganti Peran:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: authState.roles.map((role) {
                  final isCurrent = role.id == authState.activeRole?.id;
                  return ChoiceChip(
                    label: Text(role.roleName.toUpperCase()),
                    selected: isCurrent,
                    onSelected: isCurrent ? null : (selected) {
                      if (selected) {
                        ref.read(authStateProvider.notifier).switchActiveRole(role);
                        Navigator.pop(context);
                        context.go('/role_selection');
                      }
                    },
                  );
                }).toList(),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: const Color(0xFFBAE6FD), // Light blue background
      body: SafeArea(
        child: Column(
          children: [
            // ── HEADER SECTION (Vibrant Bright Blue Gradient) ──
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
                          if (_currentView != 'menu')
                            IconButton(
                              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                              onPressed: () => setState(() => _currentView = 'menu'),
                            ),
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: Colors.white.withOpacity(0.2),
                            child: const Icon(Icons.water_drop_rounded, color: Colors.white, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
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
                        child: const Icon(Icons.edit_road_rounded, color: Colors.white),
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
                            'v. 0.1.0+1 | ⚡ ${authState.user?.name ?? "Caterer"}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Peran: ${authState.activeRole?.roleName.toUpperCase() ?? "CATER"}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      GestureDetector(
                        onTap: () {
                          if (_currentView == 'cater_list') {
                            if (_selectedArea != null) {
                              _loadCustomers(_selectedArea!.id);
                            }
                          } else {
                            _loadAreas();
                          }
                        },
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
              child: _currentView == 'menu'
                  ? _buildMenuView(theme)
                  : _buildCaterListView(theme),
            ),
          ],
        ),
      ),

      // ── BOTTOM FLOATING ACTION BUTTON ──
      floatingActionButton: FloatingActionButton(
        onPressed: () => setState(() => _currentView = 'menu'),
        shape: const CircleBorder(),
        elevation: 4,
        child: Container(
          width: 60,
          height: 60,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [Color(0xFFEF6C00), Color(0xFFE65100)],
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
          // Support Panel
          Container(
            color: const Color(0xFF0284C7),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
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
                  InkWell(
                    onTap: () => setState(() => _currentView = 'menu'),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.home_rounded, color: _currentView == 'menu' ? const Color(0xFFEF6C00) : Colors.grey),
                        Text('Home', style: TextStyle(color: _currentView == 'menu' ? const Color(0xFFEF6C00) : Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _currentView = 'cater_list'),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.speed_rounded, color: _currentView == 'cater_list' ? const Color(0xFFEF6C00) : Colors.grey),
                        Text('Catat Meter', style: TextStyle(color: _currentView == 'cater_list' ? const Color(0xFFEF6C00) : Colors.grey, fontSize: 10)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 40),
                  InkWell(
                    onTap: () => _showProfileDialog(context, authState),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.person_rounded, color: Colors.grey),
                        Text('Profile', style: TextStyle(color: Colors.grey, fontSize: 10)),
                      ],
                    ),
                  ),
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

  Widget _buildMenuView(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Halaman Akses Cater',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.3,
            children: [
              _buildGridCard(
                number: '1',
                title: 'Catat Meter',
                icon: Icons.speed_rounded,
                color: const Color(0xFFEF6C00), // Orange
                onTap: () => setState(() => _currentView = 'cater_list'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCaterListView(ThemeData theme) {
    if (_isLoadingAreas) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_settings?.openPeriods?.split(',').where((e) => e.trim().isNotEmpty).isEmpty ?? true) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 64),
              const SizedBox(height: 16),
              const Text(
                'Pencatatan Ditangguhkan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Bulan pencatatan belum dibuka oleh Admin.\nSilakan hubungi Admin untuk membuka bulan pencatatan baru.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.4),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<AreaModel>(
                  value: _selectedArea,
                  isExpanded: true,
                  hint: const Text('Pilih Wilayah Catat Meter'),
                  items: _areas.map((area) {
                    return DropdownMenuItem<AreaModel>(
                      value: area,
                      child: Text(area.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    );
                  }).toList(),
                  onChanged: (area) {
                    if (area != null) {
                      setState(() {
                        _selectedArea = area;
                      });
                      _loadCustomers(area.id);
                    }
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Daftar Pelanggan (${_customers.length})',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
                onPressed: () {
                  if (_selectedArea != null) {
                    _loadCustomers(_selectedArea!.id);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isLoadingCustomers
                ? const Center(child: CircularProgressIndicator())
                : _customers.isEmpty
                    ? const Center(child: Text('Tidak ada pelanggan di wilayah ini.'))
                    : ListView.builder(
                        itemCount: _customers.length,
                        itemBuilder: (context, index) {
                          final customer = _customers[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: theme.colorScheme.primaryContainer,
                                child: Text(customer.name.substring(0, 1).toUpperCase()),
                              ),
                              title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('${customer.customerNumber} • ${customer.address}'),
                              trailing: ElevatedButton(
                                onPressed: () {
                                  context.push('/cater/reading', extra: customer);
                                },
                                style: ElevatedButton.styleFrom(
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                child: const Text('Catat'),
                              ),
                            ),
                          );
                        },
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
