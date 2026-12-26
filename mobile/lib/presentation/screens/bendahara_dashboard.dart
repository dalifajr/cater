import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/providers/auth_state_provider.dart';
import '../../core/providers/database_provider.dart';
import '../../core/services/report_service.dart';
import '../../data/models/models.dart';

/// Dashboard utama untuk Bendahara / Keuangan - Desain Premium Seragam
class BendaharaDashboard extends ConsumerStatefulWidget {
  const BendaharaDashboard({super.key});

  @override
  ConsumerState<BendaharaDashboard> createState() => _BendaharaDashboardState();
}

class _BendaharaDashboardState extends ConsumerState<BendaharaDashboard> {
  String _currentView = 'menu'; // 'menu', 'verification', 'history'
  List<SettlementModel> _settlements = [];
  bool _isLoadingSettlements = true;

  final currencyFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _loadSettlements();
  }

  Future<void> _loadSettlements() async {
    setState(() => _isLoadingSettlements = true);
    final repo = ref.read(mitraRepositoryProvider);
    final list = await repo.getAllSettlements();
    if (mounted) {
      setState(() {
        _settlements = list;
        _isLoadingSettlements = false;
      });
    }
  }

  Future<void> _approveSettlement(int id) async {
    final authState = ref.read(authStateProvider);
    if (authState.user == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final repo = ref.read(mitraRepositoryProvider);
      await repo.approveSettlement(
        settlementId: id,
        adminId: authState.user!.id,
      );
      await _loadSettlements();

      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Setoran kas berhasil disetujui & saldo mitra diperbarui'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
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

    // Hitung total setoran terverifikasi
    final double totalApproved = _settlements
        .where((s) => s.status == 'approved')
        .fold(0.0, (sum, s) => sum + s.amountPaid);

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
                        child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white),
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
                            'v. 0.1.0+1 | 💳 ${authState.user?.name ?? "Bendahara"}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Peran: ${authState.activeRole?.roleName.toUpperCase() ?? "BENDAHARA"}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      GestureDetector(
                        onTap: _loadSettlements,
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
                  : _currentView == 'verification'
                      ? _buildVerificationTab(theme)
                      : _buildHistoryTab(theme, totalApproved),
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
              colors: [Color(0xFF283593), Color(0xFF1A237E)],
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
                        Icon(Icons.home_rounded, color: _currentView == 'menu' ? const Color(0xFF283593) : Colors.grey),
                        Text('Home', style: TextStyle(color: _currentView == 'menu' ? const Color(0xFF283593) : Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _currentView = 'verification'),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.checklist_rtl_rounded, color: _currentView == 'verification' ? const Color(0xFF283593) : Colors.grey),
                        Text('Verifikasi', style: TextStyle(color: _currentView == 'verification' ? const Color(0xFF283593) : Colors.grey, fontSize: 10)),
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
            'Halaman Akses Bendahara',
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
                title: 'Verifikasi Setoran',
                icon: Icons.checklist_rtl_rounded,
                color: const Color(0xFF283593), // Indigo
                onTap: () => setState(() => _currentView = 'verification'),
              ),
              _buildGridCard(
                number: '2',
                title: 'Kas & Laporan',
                icon: Icons.account_balance_wallet_rounded,
                color: const Color(0xFF00695C), // Teal
                onTap: () => setState(() => _currentView = 'history'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationTab(ThemeData theme) {
    if (_isLoadingSettlements) {
      return const Center(child: CircularProgressIndicator());
    }

    final pendingSettlements = _settlements.where((s) => s.status == 'pending').toList();

    if (pendingSettlements.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline_rounded, size: 64, color: theme.colorScheme.primary.withOpacity(0.5)),
            const SizedBox(height: 16),
            Text('Semua setoran kas sudah terverifikasi!', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Tidak ada pengajuan setoran kas pending saat ini.', style: theme.textTheme.bodySmall),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: pendingSettlements.length,
      itemBuilder: (context, index) {
        final item = pendingSettlements[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Pengajuan Setoran Kas',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Pending',
                        style: TextStyle(color: Colors.amber, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  currencyFormatter.format(item.amountPaid),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Diajukan oleh Mitra ID: ${item.mitraId}',
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  'Tanggal: ${item.settlementDate.day}/${item.settlementDate.month}/${item.settlementDate.year}',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {},
                      child: const Text('Tolak'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => _approveSettlement(item.id),
                      style: ElevatedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Setujui & Cairkan'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHistoryTab(ThemeData theme, double totalApproved) {
    final approvedSettlements = _settlements.where((s) => s.status == 'approved').toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: theme.colorScheme.secondaryContainer,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Total Setoran Diterima (Kas KPSPAMS)', style: TextStyle(fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  Text(
                    currencyFormatter.format(totalApproved),
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Berdasarkan ${approvedSettlements.length} transaksi setoran disetujui.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _downloadReport(theme),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Unduh Laporan Keuangan (PDF)'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Histori Setoran Masuk',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: approvedSettlements.isEmpty
                ? const Center(child: Text('Belum ada histori setoran kas yang lunas.'))
                : ListView.builder(
                    itemCount: approvedSettlements.length,
                    itemBuilder: (context, index) {
                      final item = approvedSettlements[index];
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.check_rounded, color: Colors.green),
                          ),
                          title: Text(currencyFormatter.format(item.amountPaid), style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Struk: ${item.receiptNumber ?? ''} • Mitra: ${item.mitraId}'),
                          trailing: Text(
                            '${item.settlementDate.day}/${item.settlementDate.month}',
                            style: theme.textTheme.bodySmall,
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

  Future<void> _downloadReport(ThemeData theme) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final db = ref.read(databaseProvider);
      final allBills = await db.select(db.bills).get();
      final allPayments = await db.select(db.payments).get();
      final allCustomers = await db.select(db.customers).get();

      String period = '${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().year}';
      if (allBills.isNotEmpty) {
        period = allBills.first.billPeriod;
      }

      final billModels = allBills.map((b) => BillModel(
        id: b.id,
        customerId: b.customerId,
        meterReadingId: b.meterReadingId,
        billPeriod: b.billPeriod,
        amount: b.amount,
        adminFee: b.adminFee,
        maintenanceFee: b.maintenanceFee,
        totalAmount: b.totalAmount,
        status: b.status,
        createdAt: b.createdAt,
      )).toList();

      final paymentModels = allPayments.map((p) => PaymentModel(
        id: p.id,
        billId: p.billId,
        paymentDate: p.paymentDate,
        paymentMethod: p.paymentMethod,
        amountPaid: p.amountPaid,
        receivedBy: p.receivedBy,
        receiptNumber: p.receiptNumber,
      )).toList();

      final customerModels = allCustomers.map((c) => CustomerModel(
        id: c.id,
        userId: c.userId,
        customerNumber: c.customerNumber,
        name: c.name,
        address: c.address,
        areaId: c.areaId,
        categoryId: c.categoryId,
        status: c.status,
        phoneNumber: c.phoneNumber,
        createdAt: c.createdAt,
      )).toList();

      if (mounted) Navigator.pop(context); // close loader

      final reportService = ref.read(reportServiceProvider);
      await reportService.generateMonthlyReportPdf(
        period: period,
        bills: billModels,
        payments: paymentModels,
        customers: customerModels,
      );

    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat laporan: $e'), backgroundColor: Colors.red),
        );
      }
    }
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
