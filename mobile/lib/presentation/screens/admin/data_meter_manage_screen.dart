import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:drift/drift.dart' hide Column;
import '../../../core/providers/database_provider.dart';
import '../../../core/services/whatsapp_service.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/models.dart';

class DataMeterManageScreen extends ConsumerStatefulWidget {
  const DataMeterManageScreen({super.key});

  @override
  ConsumerState<DataMeterManageScreen> createState() => _DataMeterManageScreenState();
}

class _DataMeterManageScreenState extends ConsumerState<DataMeterManageScreen> {
  String _currentView = 'months'; // 'months', 'areas', 'customers'
  String? _selectedPeriod;
  Area? _selectedArea;

  // State
  List<String> _periods = [];
  List<Map<String, dynamic>> _areaProgress = [];
  List<Map<String, dynamic>> _customerReadings = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPeriods();
  }

  // --- LOADER METHODS ---

  Future<void> _loadPeriods() async {
    setState(() => _isLoading = true);
    final db = ref.read(databaseProvider);
    final settingsRepo = ref.read(systemSettingRepositoryProvider);

    // Get open periods from settings
    final settings = await settingsRepo.getSettings();
    final openPeriods = settings?.openPeriods?.split(',').where((e) => e.trim().isNotEmpty).toList() ?? [];

    // Get periods that have bills
    final billRows = await db.select(db.bills).get();
    final billPeriods = billRows.map((b) => b.billPeriod).toSet().toList();

    // Merge
    final allPeriods = <String>{...openPeriods, ...billPeriods};
    final sortedPeriods = allPeriods.toList()
      ..sort((a, b) {
        final partsA = a.split('-');
        final partsB = b.split('-');
        if (partsA.length == 2 && partsB.length == 2) {
          final yearA = int.parse(partsA[1]);
          final yearB = int.parse(partsB[1]);
          if (yearA != yearB) return yearB.compareTo(yearA);
          final monthA = int.parse(partsA[0]);
          final monthB = int.parse(partsB[0]);
          return monthB.compareTo(monthA);
        }
        return b.compareTo(a);
      });

    if (mounted) {
      setState(() {
        _periods = sortedPeriods;
        _isLoading = false;
        _currentView = 'months';
      });
    }
  }

  Future<void> _addPeriod() async {
    final months = List.generate(12, (index) => (index + 1).toString().padLeft(2, '0'));
    final years = List.generate(10, (index) => (DateTime.now().year - 2 + index).toString());

    String selectedMonth = DateTime.now().month.toString().padLeft(2, '0');
    String selectedYear = DateTime.now().year.toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buka Bulan Pencatatan Baru'),
        content: StatefulBuilder(
          builder: (context, setDialogState) => Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: selectedMonth,
                  decoration: const InputDecoration(labelText: 'Bulan'),
                  items: months.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                  onChanged: (val) => setDialogState(() => selectedMonth = val!),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: selectedYear,
                  decoration: const InputDecoration(labelText: 'Tahun'),
                  items: years.map((y) => DropdownMenuItem(value: y, child: Text(y))).toList(),
                  onChanged: (val) => setDialogState(() => selectedYear = val!),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Buka'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final period = '$selectedMonth-$selectedYear';
      final settingsRepo = ref.read(systemSettingRepositoryProvider);
      final settings = await settingsRepo.getSettings();

      if (settings != null) {
        final currentOpen = settings.openPeriods?.split(',').where((e) => e.isNotEmpty).toList() ?? [];
        if (!currentOpen.contains(period)) {
          currentOpen.add(period);
          final updated = settings.copyWith(openPeriods: currentOpen.join(','));
          await settingsRepo.updateSettings(updated);

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Bulan pencatatan $period berhasil dibuka!'), backgroundColor: Colors.green),
            );
          }
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Bulan pencatatan $period sudah terbuka sebelumnya.'), backgroundColor: Colors.orange),
            );
          }
        }
      }
      _loadPeriods();
    }
  }

  Future<void> _loadAreasForPeriod(String period) async {
    setState(() => _isLoading = true);
    final db = ref.read(databaseProvider);

    // Get all areas
    final areasList = await db.select(db.areas).get();
    
    // Calculate progress for each area
    final List<Map<String, dynamic>> progressList = [];
    for (final area in areasList) {
      // Total customers in this area
      final totalCustomers = await (db.select(db.customers)
            ..where((c) => c.areaId.equals(area.id) & c.status.equals('aktif')))
          .get();

      // Recorded customers in this area for this period
      // Checked if customer has a bill for this period
      final recordedCountQuery = db.select(db.bills).join([
        innerJoin(db.customers, db.customers.id.equalsExp(db.bills.customerId)),
      ])
        ..where(db.customers.areaId.equals(area.id) & 
                db.bills.billPeriod.equals(period) & 
                db.bills.status.equals('canceled').not());
      
      final recordedRows = await recordedCountQuery.get();
      final recordedCount = recordedRows.length;

      progressList.add({
        'area': area,
        'total': totalCustomers.length,
        'recorded': recordedCount,
      });
    }

    if (mounted) {
      setState(() {
        _selectedPeriod = period;
        _areaProgress = progressList;
        _currentView = 'areas';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadCustomersForArea(Area area) async {
    setState(() => _isLoading = true);
    final db = ref.read(databaseProvider);

    // Get all customers in area
    final customersList = await (db.select(db.customers)
          ..where((c) => c.areaId.equals(area.id) & c.status.equals('aktif')))
        .get();

    // For each customer, load their reading and bill if exists
    final List<Map<String, dynamic>> readings = [];
    for (final customer in customersList) {
      // Find bill for customer and selected period
      final bill = await (db.select(db.bills)
            ..where((b) => b.customerId.equals(customer.id) & 
                           b.billPeriod.equals(_selectedPeriod!) & 
                           b.status.equals('canceled').not()))
          .getSingleOrNull();

      MeterReading? reading;
      if (bill != null) {
        reading = await (db.select(db.meterReadings)
              ..where((m) => m.id.equals(bill.meterReadingId)))
            .getSingleOrNull();
      }

      // Fetch category name
      final category = await (db.select(db.customerCategories)
            ..where((cat) => cat.id.equals(customer.categoryId)))
          .getSingleOrNull();

      readings.add({
        'customer': customer,
        'bill': bill,
        'reading': reading,
        'categoryName': category?.name ?? 'Umum',
      });
    }

    if (mounted) {
      setState(() {
        _selectedArea = area;
        _customerReadings = readings;
        _currentView = 'customers';
        _isLoading = false;
      });
    }
  }

  // --- ACTIONS ---

  Future<void> _cancelBilling(int billId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 40),
        title: const Text('Batalkan Penerbitan?'),
        content: const Text(
          'Apakah Anda yakin ingin membatalkan penerbitan tagihan & catat meter ini?\n\n'
          'Tindakan ini akan membatalkan status tagihan menjadi CANCELED.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isLoading = true);
      try {
        final billRepo = ref.read(billRepositoryProvider);
        await billRepo.cancelBill(billId);

        // Reload data
        await _loadCustomersForArea(_selectedArea!);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tagihan berhasil dibatalkan!'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal membatalkan tagihan: $e'), backgroundColor: Colors.red),
          );
        }
      }
      setState(() => _isLoading = false);
    }
  }

  void _showReadingDetails(Map<String, dynamic> item) {
    final customer = item['customer'] as Customer;
    final Bill? bill = item['bill'] as Bill?;
    final MeterReading? reading = item['reading'] as MeterReading?;
    final categoryName = item['categoryName'] as String;

    final currencyFormatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rincian Tagihan Air'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Nama: ${customer.name}', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('No. Pelanggan: ${customer.customerNumber}'),
              Text('Alamat: ${customer.address}'),
              Text('Golongan: $categoryName'),
              const Divider(height: 20),
              if (reading != null && bill != null) ...[
                Text('Bulan Catat: $_selectedPeriod', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Tanggal Catat: ${DateFormat('dd-MM-yyyy HH:mm').format(reading.readingDate)}'),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Stan Lalu: ${reading.previousValue} m³'),
                    Text('Stan Kini: ${reading.currentValue} m³'),
                  ],
                ),
                Text('Pemakaian: ${reading.usageM3} m³', style: const TextStyle(fontWeight: FontWeight.bold)),
                const Divider(height: 20),
                const Text('Biaya Perincian:', style: TextStyle(fontWeight: FontWeight.bold)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Biaya Pemakaian Air:'),
                    Text(currencyFormatter.format(bill.amount)),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Biaya Administrasi:'),
                    Text(currencyFormatter.format(bill.adminFee)),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Biaya Pemeliharaan:'),
                    Text(currencyFormatter.format(bill.maintenanceFee)),
                  ],
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('TOTAL TAGIHAN:', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text(currencyFormatter.format(bill.totalAmount),
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue.shade800)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Status Pembayaran:'),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: bill.status == 'paid' ? Colors.green.shade50 : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        bill.status == 'paid' ? 'LUNAS' : 'BELUM BAYAR',
                        style: TextStyle(
                          color: bill.status == 'paid' ? Colors.green.shade800 : Colors.orange.shade800,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const Text('Belum ada catatan meter untuk periode ini.', style: TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
        ],
      ),
    );
  }

  void _shareToWhatsApp(Map<String, dynamic> item) {
    final customer = item['customer'] as Customer;
    final Bill? bill = item['bill'] as Bill?;
    final categoryName = item['categoryName'] as String;

    if (bill == null) return;

    final customerModel = CustomerModel(
      id: customer.id,
      userId: customer.userId,
      customerNumber: customer.customerNumber,
      name: customer.name,
      address: customer.address,
      areaId: customer.areaId,
      categoryId: customer.categoryId,
      status: customer.status,
      phoneNumber: customer.phoneNumber,
    );

    final billModel = BillModel(
      id: bill.id,
      customerId: bill.customerId,
      meterReadingId: bill.meterReadingId,
      billPeriod: bill.billPeriod,
      amount: bill.amount,
      adminFee: bill.adminFee,
      maintenanceFee: bill.maintenanceFee,
      totalAmount: bill.totalAmount,
      status: bill.status,
      createdAt: bill.createdAt,
    );

    final wa = ref.read(whatsappServiceProvider);
    final msg = wa.formatBillMessage(customer: customerModel, bill: billModel, categoryName: categoryName);

    if (customer.phoneNumber != null && customer.phoneNumber!.isNotEmpty) {
      wa.sendWhatsAppMessage(phone: customer.phoneNumber!, message: msg);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor WA pelanggan tidak tersedia!'), backgroundColor: Colors.red),
      );
    }
  }

  // --- BUILD METHODS ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentView == 'months'
            ? 'Bulan Pencatatan'
            : _currentView == 'areas'
                ? 'Progress per Area'
                : 'Data Meter - ${_selectedArea?.name}'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        leading: _currentView == 'months'
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  if (_currentView == 'customers') {
                    _loadAreasForPeriod(_selectedPeriod!);
                  } else {
                    _loadPeriods();
                  }
                },
              ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _currentView == 'months'
              ? _buildMonthsView()
              : _currentView == 'areas'
                  ? _buildAreasView()
                  : _buildCustomersView(),
      floatingActionButton: _currentView == 'months'
          ? FloatingActionButton.extended(
              onPressed: _addPeriod,
              label: const Text('Buka Bulan Baru', style: TextStyle(color: Colors.white)),
              icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.white),
              backgroundColor: Colors.blue.shade700,
            )
          : null,
    );
  }

  Widget _buildMonthsView() {
    final theme = Theme.of(context);
    if (_periods.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.calendar_month_rounded, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text('Belum ada bulan pencatatan dibuka.', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('Ketuk tombol di bawah untuk membuka bulan pencatatan.'),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _periods.length,
      itemBuilder: (context, index) {
        final period = _periods[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.blue.shade50,
              child: Icon(Icons.calendar_month_rounded, color: Colors.blue.shade700),
            ),
            title: Text(period, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            subtitle: const Text('Ketuk untuk melihat progress per area'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _loadAreasForPeriod(period),
          ),
        );
      },
    );
  }

  Widget _buildAreasView() {
    if (_areaProgress.isEmpty) {
      return const Center(child: Text('Belum ada data area tersedia.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _areaProgress.length,
      itemBuilder: (context, index) {
        final item = _areaProgress[index];
        final Area area = item['area'] as Area;
        final int total = item['total'] as int;
        final int recorded = item['recorded'] as int;
        final double percentage = total > 0 ? (recorded / total) : 0.0;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(area.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    Text('$recorded / $total Pelanggan', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: percentage,
                    minHeight: 10,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      percentage == 1.0 ? Colors.green : Colors.blue.shade700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${(percentage * 100).toStringAsFixed(0)}% Selesai',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                    TextButton(
                      onPressed: () => _loadCustomersForArea(area),
                      child: const Text('Lihat Detail pelanggan'),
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

  Widget _buildCustomersView() {
    if (_customerReadings.isEmpty) {
      return const Center(child: Text('Tidak ada pelanggan terdaftar di area ini.'));
    }

    final currencyFormatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _customerReadings.length,
      itemBuilder: (context, index) {
        final item = _customerReadings[index];
        final Customer customer = item['customer'] as Customer;
        final Bill? bill = item['bill'] as Bill?;
        final MeterReading? reading = item['reading'] as MeterReading?;
        final bool isRecorded = bill != null;

        Color statusColor = Colors.grey;
        String statusLabel = 'Belum Dicatat';

        if (isRecorded) {
          switch (bill.status.toLowerCase()) {
            case 'paid':
              statusColor = Colors.green;
              statusLabel = 'LUNAS';
              break;
            case 'unpaid':
              statusColor = Colors.orange;
              statusLabel = 'BELUM BAYAR';
              break;
            case 'canceled':
              statusColor = Colors.red;
              statusLabel = 'DIBATALKAN';
              break;
            default:
              statusColor = Colors.blue;
              statusLabel = bill.status.toUpperCase();
          }
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        customer.name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                Text('No. Pelanggan: ${customer.customerNumber} • ${customer.address}',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                if (isRecorded && reading != null) ...[
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Stan: ${reading.previousValue} m³ ➔ ${reading.currentValue} m³',
                              style: const TextStyle(fontWeight: FontWeight.w500)),
                          Text('Volume: ${reading.usageM3} m³', style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Text(
                        currencyFormatter.format(bill.totalAmount),
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blue.shade700),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _showReadingDetails(item),
                        icon: const Icon(Icons.info_outline, size: 16),
                        label: const Text('Rincian'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _shareToWhatsApp(item),
                        icon: const Icon(Icons.share, size: 16),
                        label: const Text('WhatsApp'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (bill.status != 'canceled')
                        ElevatedButton.icon(
                          onPressed: () => _cancelBilling(bill.id),
                          icon: const Icon(Icons.cancel_outlined, size: 16, color: Colors.white),
                          label: const Text('Batalkan', style: TextStyle(color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
