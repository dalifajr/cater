import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drift/drift.dart' hide Column;
import '../../core/providers/auth_state_provider.dart';
import '../../core/providers/database_provider.dart';
import '../../core/services/printer_service.dart';
import '../../core/services/whatsapp_service.dart';
import '../../data/models/models.dart';

/// Dashboard utama untuk Mitra Loket Pembayaran - Desain Premium Seragam
class MitraDashboard extends ConsumerStatefulWidget {
  const MitraDashboard({super.key});

  @override
  ConsumerState<MitraDashboard> createState() => _MitraDashboardState();
}

class _MitraDashboardState extends ConsumerState<MitraDashboard> {
  String _currentView = 'menu'; // 'menu', 'payment', 'settlement'
  MitraBalanceModel? _mitraBalance;
  bool _isLoadingBalance = true;

  // Variabel untuk Pencarian Pelanggan & Pembayaran
  final _searchController = TextEditingController();
  CustomerModel? _searchedCustomer;
  List<BillModel> _customerBills = [];
  bool _isSearching = false;
  String? _searchError;

  // Form Setoran
  final _settleAmountController = TextEditingController();
  final _settleFormKey = GlobalKey<FormState>();

  final currencyFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _loadMitraBalance();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _settleAmountController.dispose();
    super.dispose();
  }

  Future<void> _loadMitraBalance() async {
    final authState = ref.read(authStateProvider);
    if (authState.user == null) return;

    setState(() => _isLoadingBalance = true);
    final repo = ref.read(mitraRepositoryProvider);
    
    var balance = await repo.getMitraBalance(authState.user!.id);
    if (balance == null) {
      await repo.updateMitraLimit(
        userId: authState.user!.id,
        isLimitActive: true,
        maxDebtLimit: 500000.0,
      );
      balance = await repo.getMitraBalance(authState.user!.id);
    }

    if (mounted) {
      setState(() {
        _mitraBalance = balance;
        _isLoadingBalance = false;
      });
    }
  }

  Future<void> _searchCustomer() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isSearching = true;
      _searchedCustomer = null;
      _customerBills = [];
      _searchError = null;
    });

    final db = ref.read(databaseProvider);
    
    final customerRow = await (db.select(db.customers)
          ..where((c) => c.customerNumber.equals(query)))
        .getSingleOrNull();

    if (customerRow == null) {
      setState(() {
        _isSearching = false;
        _searchError = 'Nomor pelanggan tidak ditemukan.';
      });
      return;
    }

    final billRows = await (db.select(db.bills)
          ..where((b) => (b.customerId.equals(customerRow.id)) & (b.status.equals('unpaid'))))
        .get();

    setState(() {
      _isSearching = false;
      _searchedCustomer = CustomerModel(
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
      _customerBills = billRows.map((r) => BillModel(
        id: r.id,
        customerId: r.customerId,
        meterReadingId: r.meterReadingId,
        billPeriod: r.billPeriod,
        amount: r.amount,
        adminFee: r.adminFee,
        maintenanceFee: r.maintenanceFee,
        totalAmount: r.totalAmount,
        status: r.status,
        createdAt: r.createdAt,
      )).toList();
    });
  }

  Future<void> _processPayment(int billId, double totalAmount) async {
    final authState = ref.read(authStateProvider);
    if (authState.user == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final paymentRepo = ref.read(paymentRepositoryProvider);
      final billRepo = ref.read(billRepositoryProvider);

      final paymentId = await paymentRepo.processPayment(
        billId: billId,
        amountPaid: totalAmount,
        receivedBy: authState.user!.id,
      );

      final payment = await paymentRepo.getPaymentById(paymentId);
      final bill = await billRepo.getBillById(billId);

      await _loadMitraBalance();
      await _searchCustomer();

      if (mounted) {
        Navigator.pop(context); // close loader
        showDialog(
          context: context,
          builder: (context) {
            final theme = Theme.of(context);
            return AlertDialog(
              icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 48),
              title: const Text('Pembayaran Sukses'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Status tagihan diperbarui menjadi Lunas (Paid) dan kas virtual Anda telah didebet.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () async {
                      if (payment != null && bill != null && _searchedCustomer != null) {
                        final printer = ref.read(printerServiceProvider);
                        final connected = await printer.isConnected();
                        if (!connected) {
                          final devices = await printer.getPairedDevices();
                          if (devices.isNotEmpty) {
                            await printer.connect(devices.first.macAdress);
                          }
                        }
                        final success = await printer.printReceipt(
                          customer: _searchedCustomer!,
                          bill: bill,
                          payment: payment,
                          collectorName: authState.user?.name ?? 'Petugas',
                        );
                        if (!success && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Koneksi printer Bluetooth gagal. Menampilkan simulasi struk...')),
                          );
                          printer.showSimulatedReceiptDialog(
                            context,
                            customer: _searchedCustomer!,
                            bill: bill,
                            payment: payment,
                            collectorName: authState.user?.name ?? 'Petugas',
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.print_rounded),
                    label: const Text('Cetak Struk (Bluetooth)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      if (payment != null && bill != null && _searchedCustomer != null) {
                        ref.read(printerServiceProvider).showSimulatedReceiptDialog(
                          context,
                          customer: _searchedCustomer!,
                          bill: bill,
                          payment: payment,
                          collectorName: authState.user?.name ?? 'Petugas',
                        );
                      }
                    },
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: const Text('Lihat Simulasi Struk'),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () {
                      if (payment != null && bill != null && _searchedCustomer != null) {
                        final wa = ref.read(whatsappServiceProvider);
                        final msg = wa.formatPaymentMessage(
                          customer: _searchedCustomer!,
                          bill: bill,
                          payment: payment,
                        );
                        wa.sendWhatsAppMessage(
                          phone: _searchedCustomer!.phoneNumber ?? '',
                          message: msg,
                        );
                      }
                    },
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Kirim Struk via WA'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Selesai'),
                ),
              ],
            );
          },
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loader
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            icon: const Icon(Icons.error_outline_rounded, color: Colors.red, size: 48),
            title: const Text('Transaksi Ditolak'),
            content: Text(e.toString().replaceAll('Exception: ', '')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup'),
              ),
            ],
          ),
        );
      }
    }
  }

  Future<void> _submitSettlement() async {
    if (!_settleFormKey.currentState!.validate()) return;

    final authState = ref.read(authStateProvider);
    if (authState.user == null) return;

    final amount = double.parse(_settleAmountController.text);
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final repo = ref.read(mitraRepositoryProvider);
      await repo.submitSettlement(
        mitraId: authState.user!.id,
        amountPaid: amount,
      );

      _settleAmountController.clear();
      await _loadMitraBalance();

      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pengajuan setoran kas berhasil diajukan ke Bendahara'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengajukan setoran: ${e.toString()}'),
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
    final double virtualBalance = _mitraBalance?.balance ?? 0.0;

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
                        child: const Icon(Icons.storefront_rounded, color: Colors.white),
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
                            'v. 0.1.0+1 | 🏢 ${authState.user?.name ?? "Mitra"}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Peran: ${authState.activeRole?.roleName.toUpperCase() ?? "MITRA LOKET"}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      GestureDetector(
                        onTap: () {
                          _loadMitraBalance();
                          if (_searchedCustomer != null) {
                            _searchCustomer();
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
              child: _isLoadingBalance
                  ? const Center(child: CircularProgressIndicator())
                  : _currentView == 'menu'
                      ? _buildMenuView(theme)
                      : _currentView == 'payment'
                          ? _buildPaymentTab(theme, virtualBalance)
                          : _buildSettlementTab(theme, virtualBalance),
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
              colors: [Color(0xFF00695C), Color(0xFF004D40)],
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
                        Icon(Icons.home_rounded, color: _currentView == 'menu' ? const Color(0xFF00695C) : Colors.grey),
                        Text('Home', style: TextStyle(color: _currentView == 'menu' ? const Color(0xFF00695C) : Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _currentView = 'payment'),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.payments_rounded, color: _currentView == 'payment' ? const Color(0xFF00695C) : Colors.grey),
                        Text('Bayar', style: TextStyle(color: _currentView == 'payment' ? const Color(0xFF00695C) : Colors.grey, fontSize: 10)),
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
            'Halaman Akses Loket',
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
                title: 'Terima Bayar',
                icon: Icons.payments_rounded,
                color: const Color(0xFF00695C), // Teal
                onTap: () => setState(() => _currentView = 'payment'),
              ),
              _buildGridCard(
                number: '2',
                title: 'Setoran Kas',
                icon: Icons.account_balance_rounded,
                color: const Color(0xFF283593), // Indigo
                onTap: () => setState(() => _currentView = 'settlement'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentTab(ThemeData theme, double virtualBalance) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: virtualBalance < 0 ? Colors.red.withOpacity(0.08) : theme.colorScheme.primaryContainer.withOpacity(0.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: virtualBalance < 0 ? Colors.red.withOpacity(0.3) : theme.colorScheme.primary.withOpacity(0.2),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.wallet_rounded, 
                    color: virtualBalance < 0 ? Colors.red : theme.colorScheme.primary, 
                    size: 32,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Saldo Kas Terhutang', style: TextStyle(fontSize: 12)),
                        Text(
                          currencyFormatter.format(virtualBalance),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: virtualBalance < 0 ? Colors.red : theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_mitraBalance?.isLimitActive ?? false)
                    Text(
                      'Limit: -${currencyFormatter.format(_mitraBalance!.maxDebtLimit)}',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Nomor Pelanggan (Contoh: 100001)',
                    prefixIcon: const Icon(Icons.search_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onSubmitted: (_) => _searchCustomer(),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: _searchCustomer,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Cari'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_isSearching)
            const Center(child: CircularProgressIndicator())
          else if (_searchError != null)
            Center(child: Text(_searchError!, style: TextStyle(color: theme.colorScheme.error)))
          else if (_searchedCustomer != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _searchedCustomer!.name,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text('Nopel: ${_searchedCustomer!.customerNumber}'),
                        Text('Alamat: ${_searchedCustomer!.address}'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Tagihan Belum Lunas',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (_customerBills.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: Text('Pelanggan tidak memiliki tagihan aktif/belum lunas.')),
                  )
                else
                  ..._customerBills.map((bill) {
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: ListTile(
                        title: Text('Periode: ${bill.billPeriod}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          'Air: ${currencyFormatter.format(bill.amount)}\n'
                          'Admin: ${currencyFormatter.format(bill.adminFee)} • Pemeliharaan: ${currencyFormatter.format(bill.maintenanceFee)}',
                        ),
                        trailing: ElevatedButton(
                          onPressed: () => _processPayment(bill.id, bill.totalAmount),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text('Bayar ${currencyFormatter.format(bill.totalAmount)}'),
                        ),
                      ),
                    );
                  }).toList(),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildSettlementTab(ThemeData theme, double virtualBalance) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _settleFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(Icons.account_balance_wallet_rounded, size: 48, color: theme.colorScheme.primary),
                    const SizedBox(height: 12),
                    const Text('Pengajuan Rekonsiliasi Kas / Setoran', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text(
                      'Gunakan modul ini untuk menyetorkan kas fisik yang Anda pegang ke Bendahara KPSPAMS. '
                      'Setelah Bendahara menyetujui setoran Anda, saldo virtual terhutang Anda akan berkurang.',
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _settleAmountController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Jumlah Uang Disetorkan (Rp)',
                prefixText: 'Rp ',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Harap masukkan jumlah setoran';
                }
                final numVal = double.tryParse(value);
                if (numVal == null || numVal <= 0) {
                  return 'Jumlah setoran tidak valid';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _submitSettlement,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Kirim Pengajuan Setoran'),
            ),
          ],
        ),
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
