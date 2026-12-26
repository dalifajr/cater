import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../../data/models/models.dart';

/// Layanan Cetak Bluetooth Thermal & Simulasi Struk Pembayaran
class PrinterService {
  /// Mendapatkan daftar printer bluetooth yang dipasangkan (paired devices)
  Future<List<BluetoothInfo>> getPairedDevices() async {
    try {
      final bool isBluetoothEnabled = await PrintBluetoothThermal.bluetoothEnabled;
      if (!isBluetoothEnabled) {
        return [];
      }
      final List<BluetoothInfo> devices = await PrintBluetoothThermal.pairedBluetooths;
      return devices;
    } catch (e) {
      return [];
    }
  }

  /// Menghubungkan ke printer bluetooth menggunakan alamat MAC
  Future<bool> connect(String macAddress) async {
    try {
      return await PrintBluetoothThermal.connect(macPrinterAddress: macAddress);
    } catch (e) {
      return false;
    }
  }

  /// Memutus koneksi dari printer
  Future<bool> disconnect() async {
    try {
      return await PrintBluetoothThermal.disconnect;
    } catch (e) {
      return false;
    }
  }

  /// Memeriksa status koneksi printer
  Future<bool> isConnected() async {
    try {
      return await PrintBluetoothThermal.connectionStatus;
    } catch (e) {
      return false;
    }
  }

  /// Membuat teks struk transaksi pembayaran dengan format rapi (lebar 32 karakter untuk kertas 58mm)
  String generateReceiptText({
    required CustomerModel customer,
    required BillModel bill,
    required PaymentModel payment,
    required String collectorName,
    String categoryName = 'Rumah Tangga',
  }) {
    final buffer = StringBuffer();
    final String separator = '=' * 32;
    final String dashSeparator = '-' * 32;

    // Header KPSPAMS
    buffer.writeln('     KPSPAMS TIRTA TAMA     ');
    buffer.writeln('   Desa Tirta Tama, Jateng  ');
    buffer.writeln('      STRUK PEMBAYARAN      ');
    buffer.writeln(separator);

    // Detail Transaksi
    buffer.writeln('No. Struk: ${payment.receiptNumber.substring(0, 16)}...');
    buffer.writeln('Tanggal  : ${payment.paymentDate.day.toString().padLeft(2, '0')}-${payment.paymentDate.month.toString().padLeft(2, '0')}-${payment.paymentDate.year} ${payment.paymentDate.hour.toString().padLeft(2, '0')}:${payment.paymentDate.minute.toString().padLeft(2, '0')}');
    buffer.writeln('Petugas  : $collectorName');
    buffer.writeln(dashSeparator);

    // Detail Pelanggan
    buffer.writeln('Nopel    : ${customer.customerNumber}');
    buffer.writeln('Nama     : ${customer.name}');
    buffer.writeln('Alamat   : ${customer.address}');
    buffer.writeln('Golongan : $categoryName');
    buffer.writeln('Periode  : ${bill.billPeriod}');
    buffer.writeln(dashSeparator);

    // Perhitungan
    final double usage = bill.totalAmount - bill.adminFee - bill.maintenanceFee;
    
    // Rincian Biaya
    buffer.writeln('Biaya Air  : Rp ${usage.toStringAsFixed(0)}');
    buffer.writeln('Biaya Admin: Rp ${bill.adminFee.toStringAsFixed(0)}');
    buffer.writeln('Pemelihar. : Rp ${bill.maintenanceFee.toStringAsFixed(0)}');
    buffer.writeln(dashSeparator);
    buffer.writeln('TOTAL      : Rp ${bill.totalAmount.toStringAsFixed(0)}');
    buffer.writeln('STATUS     : LUNAS (CASH)');
    buffer.writeln(separator);
    
    // Footer
    buffer.writeln('       Terima Kasih         ');
    buffer.writeln('  Bayarlah Rekening Air Anda ');
    buffer.writeln('      Tepat Waktu           ');
    buffer.writeln('\n\n\n'); // Spacing kosong untuk feed kertas

    return buffer.toString();
  }

  /// Mencetak teks struk ke printer Bluetooth yang sedang terhubung
  Future<bool> printReceipt({
    required CustomerModel customer,
    required BillModel bill,
    required PaymentModel payment,
    required String collectorName,
    String categoryName = 'Rumah Tangga',
  }) async {
    try {
      final connected = await isConnected();
      if (!connected) return false;

      final receiptText = generateReceiptText(
        customer: customer,
        bill: bill,
        payment: payment,
        collectorName: collectorName,
        categoryName: categoryName,
      );

      // Gunakan writeString untuk mencetak ke printer thermal bluetooth
      final success = await PrintBluetoothThermal.writeString(
        printText: PrintTextSize(size: 1, text: receiptText),
      );
      return success;
    } catch (e) {
      return false;
    }
  }

  /// Menampilkan dialog simulasi struk di layar jika tidak ada printer fisik terhubung
  void showSimulatedReceiptDialog(
    BuildContext context, {
    required CustomerModel customer,
    required BillModel bill,
    required PaymentModel payment,
    required String collectorName,
    String categoryName = 'Rumah Tangga',
  }) {
    final receiptText = generateReceiptText(
      customer: customer,
      bill: bill,
      payment: payment,
      collectorName: collectorName,
      categoryName: categoryName,
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: const [
            Icon(Icons.receipt_long_rounded, color: Colors.blue),
            SizedBox(width: 10),
            Text('Simulasi Struk Belanja'),
          ],
        ),
        content: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(8),
          ),
          child: SingleChildScrollView(
            child: Text(
              receiptText,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                color: Colors.black,
              ),
            ),
          ),
        ),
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

/// Provider Riverpod untuk PrinterService
final printerServiceProvider = Provider<PrinterService>((ref) {
  return PrinterService();
});
