import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drift/drift.dart' hide Column;
import '../../core/providers/auth_state_provider.dart';
import '../../core/providers/database_provider.dart';
import '../../data/database/app_database.dart';
import '../../data/models/models.dart';

/// Dashboard utama untuk Pelanggan (Customer) - Desain Premium Seragam
class PelangganDashboard extends ConsumerStatefulWidget {
  const PelangganDashboard({super.key});

  @override
  ConsumerState<PelangganDashboard> createState() => _PelangganDashboardState();
}

class _PelangganDashboardState extends ConsumerState<PelangganDashboard> {
  String _currentView = 'menu'; // 'menu', 'bills', 'history'
  CustomerModel? _customerProfile;
  List<BillModel> _bills = [];
  List<MeterReadingModel> _readings = [];
  bool _isLoading = true;

  final currencyFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _loadCustomerData();
  }

  Future<void> _loadCustomerData() async {
    final authState = ref.read(authStateProvider);
    if (authState.user == null) return;

    setState(() => _isLoading = true);
    final db = ref.read(databaseProvider);
    final customerRepo = ref.read(customerRepositoryProvider);
    final billRepo = ref.read(billRepositoryProvider);
    final readingRepo = ref.read(meterReadingRepositoryProvider);

    final customerRow = await (db.select(db.customers)
          ..where((c) => c.userId.equals(authState.user!.id)))
        .getSingleOrNull();

    if (customerRow == null) {
      await (db.update(db.customers)..where((c) => c.id.equals(1))).write(
        CustomersCompanion(userId: Value(authState.user!.id)),
      );
      _customerProfile = await customerRepo.getCustomerById(1);
    } else {
      _customerProfile = CustomerModel(
        id: customerRow.id,
        userId: customerRow.userId,
        customerNumber: customerRow.customerNumber,
        name: customerRow.name,
        address: customerRow.address,
        areaId: customerRow.areaId,
        categoryId: customerRow.categoryId,
        status: customerRow.status,
        phoneNumber: customerRow.phoneNumber,
        createdAt: customerRow.createdAt,
      );
    }

    if (_customerProfile != null) {
      _bills = await billRepo.getBillsForCustomer(_customerProfile!.id);
      _readings = await readingRepo.getReadingsForCustomer(_customerProfile!.id);
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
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
            if (_customerProfile != null) ...[
              const Divider(),
              Text('No. Pelanggan: ${_customerProfile!.customerNumber}'),
              Text('Alamat: ${_customerProfile!.address}'),
              Text('Status Pelanggan: ${_customerProfile!.status.toUpperCase()}'),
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
                        child: const Icon(Icons.person_rounded, color: Colors.white),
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
                            'v. 0.1.0+1 | 👤 ${authState.user?.name ?? "Pelanggan"}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _customerProfile != null
                                ? 'No. Pelanggan: ${_customerProfile!.customerNumber}'
                                : 'Peran: PELANGGAN',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      GestureDetector(
                        onTap: _loadCustomerData,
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
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _customerProfile == null
                      ? const Center(child: Text('Profil pelanggan Anda belum terdaftar di sistem.'))
                      : _currentView == 'menu'
                          ? _buildMenuView(theme)
                          : _currentView == 'bills'
                              ? _buildBillsList(theme)
                              : _buildUsageList(theme),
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
              colors: [Color(0xFF0284C7), Color(0xFF007ACC)],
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
                        Icon(Icons.home_rounded, color: _currentView == 'menu' ? const Color(0xFF0284C7) : Colors.grey),
                        Text('Home', style: TextStyle(color: _currentView == 'menu' ? const Color(0xFF0284C7) : Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _currentView = 'bills'),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.receipt_rounded, color: _currentView == 'bills' ? const Color(0xFF0284C7) : Colors.grey),
                        Text('Tagihan', style: TextStyle(color: _currentView == 'bills' ? const Color(0xFF0284C7) : Colors.grey, fontSize: 10)),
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
          // Profile Summary card
          Card(
            color: theme.colorScheme.primaryContainer.withOpacity(0.4),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _customerProfile!.name,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text('Alamat: ${_customerProfile!.address}', style: theme.textTheme.bodyMedium),
                  Text('No. Handphone: ${_customerProfile!.phoneNumber ?? "-"}', style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Halaman Akses Pelanggan',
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
                title: 'Tagihan Bulanan',
                icon: Icons.receipt_long_rounded,
                color: const Color(0xFF1976D2), // Blue
                onTap: () => setState(() => _currentView = 'bills'),
              ),
              _buildGridCard(
                number: '2',
                title: 'Histori Pemakaian',
                icon: Icons.water_drop_rounded,
                color: const Color(0xFF00ACC1), // Cyan
                onTap: () => setState(() => _currentView = 'history'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBillsList(ThemeData theme) {
    if (_bills.isEmpty) {
      return const Center(child: Text('Belum ada histori tagihan air.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _bills.length,
      itemBuilder: (context, index) {
        final bill = _bills[index];
        final isPaid = bill.status == 'paid';
        final isCanceled = bill.status == 'canceled';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ListTile(
            title: Text('Periode: ${bill.billPeriod}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('Total Tagihan: ${currencyFormatter.format(bill.totalAmount)}'),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isPaid
                    ? Colors.green.withOpacity(0.15)
                    : isCanceled
                        ? Colors.red.withOpacity(0.15)
                        : Colors.orange.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isPaid
                    ? 'Lunas'
                    : isCanceled
                        ? 'Batal'
                        : 'Belum Bayar',
                style: TextStyle(
                  color: isPaid
                      ? Colors.green
                      : isCanceled
                          ? Colors.red
                          : Colors.orange,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildUsageList(ThemeData theme) {
    if (_readings.isEmpty) {
      return const Center(child: Text('Belum ada histori pencatatan meter air.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _readings.length,
      itemBuilder: (context, index) {
        final reading = _readings[index];
        final isCanceled = reading.readingStatus == 'canceled';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: isCanceled ? theme.colorScheme.errorContainer : theme.colorScheme.primaryContainer,
              child: Icon(
                isCanceled ? Icons.cancel_rounded : Icons.water_drop_rounded,
                color: isCanceled ? theme.colorScheme.error : theme.colorScheme.primary,
              ),
            ),
            title: Text(
              'Stan Meter: ${reading.currentValue} m³',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                decoration: isCanceled ? TextDecoration.lineThrough : null,
              ),
            ),
            subtitle: Text('Pemakaian: ${reading.usageM3} m³ (Stan Lalu: ${reading.previousValue})'),
            trailing: Text(
              '${reading.readingDate.day}/${reading.readingDate.month}/${reading.readingDate.year}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        );
      },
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
