import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/providers/auth_state_provider.dart';
import '../../core/providers/database_provider.dart';
import '../../core/services/camera_service.dart';
import '../../core/services/ocr_service.dart';
import '../../core/services/printer_service.dart';
import '../../core/services/whatsapp_service.dart';
import '../../data/models/models.dart';

/// Form Pencatatan Stan Meter Pelanggan
class MeterReadingFormScreen extends ConsumerStatefulWidget {
  final CustomerModel customer;

  const MeterReadingFormScreen({
    super.key,
    required this.customer,
  });

  @override
  ConsumerState<MeterReadingFormScreen> createState() => _MeterReadingFormScreenState();
}

class _MeterReadingFormScreenState extends ConsumerState<MeterReadingFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentValueController = TextEditingController();

  // Settings & Last Reading State
  SystemSettingModel? _settings;
  MeterReadingModel? _lastReading;
  CustomerCategoryModel? _category;
  bool _isLoading = true;

  // Camera & OCR State
  String? _imagePath;
  bool _isProcessingOcr = false;

  // Workflow State
  int? _savedReadingId;
  int? _generatedBillId;
  bool _isBillPublished = false;
  bool _isPaymentCompleted = false;

  final currencyFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _currentValueController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    final db = ref.read(databaseProvider);
    final settingsRepo = ref.read(systemSettingRepositoryProvider);
    final readingRepo = ref.read(meterReadingRepositoryProvider);

    // 1. Ambil setelan sistem global
    _settings = await settingsRepo.getSettings();

    // 2. Ambil stan meter bulan lalu
    _lastReading = await readingRepo.getLastReadingForCustomer(widget.customer.id);

    // 3. Ambil golongan tarif air
    final categoryRow = await (db.select(db.customerCategories)
          ..where((c) => c.id.equals(widget.customer.categoryId)))
        .getSingleOrNull();

    if (categoryRow != null) {
      _category = CustomerCategoryModel(
        id: categoryRow.id,
        name: categoryRow.name,
        ratePerM3: categoryRow.ratePerM3,
        maintenanceFee: categoryRow.maintenanceFee,
        adminFee: categoryRow.adminFee,
        updatedAt: categoryRow.updatedAt,
      );
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _takePhoto() async {
    final camera = ref.read(cameraServiceProvider);
    final path = await camera.captureCompressedImage();
    if (path == null) return;

    setState(() {
      _imagePath = path;
    });

    // Jalankan OCR jika diaktifkan di setelan admin
    if (_settings?.enableOcr ?? false) {
      _runOcr(path);
    }
  }

  Future<void> _runOcr(String path) async {
    setState(() => _isProcessingOcr = true);
    final ocr = ref.read(ocrServiceProvider);
    final detectedValue = await ocr.detectMeterValue(path);

    setState(() => _isProcessingOcr = false);

    if (detectedValue != null && mounted) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.document_scanner_rounded, color: Colors.blue, size: 40),
          title: const Text('Angka Stan Terdeteksi'),
          content: Text(
            'OCR mendeteksi angka stan kini: $detectedValue.\n'
            'Apakah Anda ingin menggunakan angka ini?',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Koreksi Manual'),
            ),
            ElevatedButton(
              onPressed: () {
                _currentValueController.text = detectedValue;
                Navigator.pop(context);
              },
              child: const Text('Gunakan'),
            ),
          ],
        ),
      );
    }
  }

  double get _lastValue => _lastReading?.currentValue ?? 0.0;

  double get _usage {
    final curVal = double.tryParse(_currentValueController.text) ?? 0.0;
    final usage = curVal - _lastValue;
    return usage > 0 ? usage : 0.0;
  }

  double get _totalBillEstimation {
    if (_category == null) return 0.0;
    final usage = _usage;
    return (usage * _category!.ratePerM3) + _category!.adminFee + _category!.maintenanceFee;
  }

  Future<void> _saveReading() async {
    if (!_formKey.currentState!.validate()) return;
    if (_settings!.requireMeterPhoto && _imagePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Foto meteran wajib diambil sebelum menyimpan!'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final curVal = double.parse(_currentValueController.text);
    if (curVal < _lastValue) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Stan kini tidak boleh lebih kecil dari stan lalu ($_lastValue m³)!'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final readingRepo = ref.read(meterReadingRepositoryProvider);
      final billRepo = ref.read(billRepositoryProvider);
      final authState = ref.read(authStateProvider);

      // 1. Simpan pencatatan meter
      final readingId = await readingRepo.recordReading(MeterReadingModel(
        id: 0,
        customerId: widget.customer.id,
        caterId: authState.user?.id ?? 1,
        readingDate: DateTime.now(),
        previousValue: _lastValue,
        currentValue: curVal,
        usageM3: _usage,
        photoUrl: _imagePath,
      ));

      int? billId;
      // 2. Jika Auto-billing aktif, terbitkan tagihan langsung
      if (_settings!.enableAutoBilling) {
        billId = await billRepo.generateBill(
          readingId: readingId,
          autoPublish: true,
        );
      }

      setState(() {
        _savedReadingId = readingId;
        _generatedBillId = billId;
        _isBillPublished = _settings!.enableAutoBilling;
      });

      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stan meter air berhasil disimpan lokal & antrean sync didaftarkan'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _publishBill() async {
    if (_savedReadingId == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final billRepo = ref.read(billRepositoryProvider);
      
      // Hasilkan tagihan manual (publish status 'unpaid')
      final billId = await billRepo.generateBill(
        readingId: _savedReadingId!,
        autoPublish: true,
      );

      setState(() {
        _generatedBillId = billId;
        _isBillPublished = true;
      });

      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tagihan air berhasil diterbitkan!')),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menerbitkan tagihan: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _collectPayment() async {
    if (_generatedBillId == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final paymentRepo = ref.read(paymentRepositoryProvider);
      final billRepo = ref.read(billRepositoryProvider);
      final authState = ref.read(authStateProvider);

      final paymentId = await paymentRepo.processPayment(
        billId: _generatedBillId!,
        amountPaid: _totalBillEstimation,
        receivedBy: authState.user!.id,
      );

      final payment = await paymentRepo.getPaymentById(paymentId);
      final bill = await billRepo.getBillById(_generatedBillId!);

      setState(() {
        _isPaymentCompleted = true;
      });

      if (mounted) {
        Navigator.pop(context); // close loader
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            final theme = Theme.of(context);
            return AlertDialog(
              icon: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 48),
              title: const Text('Pembayaran Sukses'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Pembayaran Tunai berhasil diterima! Status tagihan lunas dan saldo virtual Anda dipotong.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () async {
                      if (payment != null && bill != null) {
                        final printer = ref.read(printerServiceProvider);
                        final connected = await printer.isConnected();
                        if (!connected) {
                          final devices = await printer.getPairedDevices();
                          if (devices.isNotEmpty) {
                            await printer.connect(devices.first.macAdress);
                          }
                        }
                      final success = await printer.printReceipt(
                        customer: widget.customer,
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
                          customer: widget.customer,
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
                    if (payment != null && bill != null) {
                      ref.read(printerServiceProvider).showSimulatedReceiptDialog(
                        context,
                        customer: widget.customer,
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
                    if (payment != null && bill != null) {
                      final wa = ref.read(whatsappServiceProvider);
                      final msg = wa.formatPaymentMessage(
                        customer: widget.customer,
                        bill: bill,
                        payment: payment,
                      );
                      wa.sendWhatsAppMessage(
                        phone: widget.customer.phoneNumber ?? '',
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
                onPressed: () {
                  Navigator.pop(context); // close alert dialog
                  context.pop();          // kembali ke dashboard
                },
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
            title: const Text('Pembayaran Gagal'),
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

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final theme = Theme.of(context);

    // Cek apakah petugas juga menyandang role loket pembayaran
    final isCollector = authState.roles.any((r) => r.roleName.toLowerCase() == 'mitra_loket');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catat Stan Air'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Customer Details Box
                    Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.customer.name,
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text('No. Pelanggan: ${widget.customer.customerNumber}'),
                            Text('Alamat: ${widget.customer.address}'),
                            Text('Golongan: ${_category?.name ?? ''}'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Kamera Container (Jika foto wajib atau diambil opsional)
                    GestureDetector(
                      onTap: _savedReadingId != null ? null : _takePhoto,
                      child: Container(
                        height: 200,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceVariant.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: theme.colorScheme.outline.withOpacity(0.2)),
                        ),
                        child: _imagePath == null
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.camera_alt_rounded, size: 48, color: theme.colorScheme.primary),
                                  const SizedBox(height: 8),
                                  Text(
                                    _settings!.requireMeterPhoto
                                        ? 'Wajib Ambil Foto Meteran'
                                        : 'Ambil Foto Meteran (Opsional)',
                                    style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(File(_imagePath!), fit: BoxFit.cover),
                                    if (_isProcessingOcr)
                                      Container(
                                        color: Colors.black45,
                                        child: const Center(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              CircularProgressIndicator(color: Colors.white),
                                              SizedBox(height: 12),
                                              Text('Menjalankan OCR lokal...', style: TextStyle(color: Colors.white)),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Meter Values Card
                    Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Stan Bulan Lalu:'),
                                Text('$_lastValue m³', style: const TextStyle(fontWeight: FontWeight.bold)),
                              ],
                            ),
                            const Divider(height: 24),
                            // Input Stan Kini
                            TextFormField(
                              controller: _currentValueController,
                              keyboardType: TextInputType.number,
                              enabled: _savedReadingId == null,
                              decoration: InputDecoration(
                                labelText: 'Stan Meteran Kini (m³)',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onChanged: (_) => setState(() {}),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Harap isi angka stan kini';
                                }
                                final numVal = double.tryParse(value);
                                if (numVal == null) {
                                  return 'Angka tidak valid';
                                }
                                return null;
                              },
                            ),
                            const Divider(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Pemakaian Air:'),
                                Text('${_usage.toStringAsFixed(1)} m³', style: const TextStyle(fontWeight: FontWeight.bold)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Estimasi Tagihan:'),
                                Text(
                                  currencyFormatter.format(_totalBillEstimation),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // DYNAMIC WORKFLOW BUTTONS
                    if (_savedReadingId == null) ...[
                      ElevatedButton(
                        onPressed: _saveReading,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Simpan Stan Meter'),
                      ),
                    ] else if (!_isBillPublished) ...[
                      // Tagihan belum diterbitkan (Auto-Billing mati)
                      ElevatedButton(
                        onPressed: _publishBill,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.colorScheme.tertiary,
                          foregroundColor: theme.colorScheme.onTertiary,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Terbitkan Tagihan Bulanan'),
                      ),
                    ] else if (isCollector && !_isPaymentCompleted) ...[
                      // Role Ganda (Cater + Loket) & Tagihan sudah terbit
                      ElevatedButton(
                        onPressed: _collectPayment,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Bayar Langsung (Terima Cash)'),
                      ),
                    ] else ...[
                      // Selesai
                      OutlinedButton(
                        onPressed: () => context.pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Kembali ke Dashboard'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
