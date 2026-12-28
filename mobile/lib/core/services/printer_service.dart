import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../theme/m3_theme.dart';
import '../widgets/app_toast.dart';
import '../widgets/water_ui_widgets.dart';
import 'billing_calculator.dart';

/// Layanan Cetak Struk Bluetooth Thermal (58mm) dengan fallback Simulasi Struk Monospace.
class PrinterService {
  Future<bool> isBluetoothAvailable() async {
    if (kIsWeb) return false;
    try {
      return await PrintBluetoothThermal.bluetoothEnabled;
    } catch (_) {
      return false;
    }
  }

  String buildReceiptText({
    required String nomorIdPelanggan,
    required String namaPelanggan,
    required String periode,
    required int stanLalu,
    required int stanKini,
    required int pemakaianM3,
    required int biayaPemakaian,
    required int biayaAbodemen,
    required int totalTagihan,
    required String statusTagihan,
    required String namaCater,
  }) {
    final buf = StringBuffer()
      ..writeln('================================')
      ..writeln('      KP-SPAMS TIRTA TAMA       ')
      ..writeln('   Desa Tanjung Makmur - OKU    ')
      ..writeln('================================')
      ..writeln('Periode   : $periode')
      ..writeln('ID Plg    : $nomorIdPelanggan')
      ..writeln('Nama      : $namaPelanggan')
      ..writeln('--------------------------------')
      ..writeln('Stan Lalu : $stanLalu m3')
      ..writeln('Stan Kini : $stanKini m3')
      ..writeln('Pemakaian : $pemakaianM3 m3')
      ..writeln('--------------------------------')
      ..writeln('Biaya Air : ${BillingCalculator.formatRupiah(biayaPemakaian)}')
      ..writeln('Abodemen  : ${BillingCalculator.formatRupiah(biayaAbodemen)}')
      ..writeln('TOTAL     : ${BillingCalculator.formatRupiah(totalTagihan)}')
      ..writeln('Status    : $statusTagihan')
      ..writeln('--------------------------------')
      ..writeln('Petugas   : $namaCater')
      ..writeln('Terima kasih telah membayar tepat')
      ..writeln('waktu. Simpan struk ini.')
      ..writeln('================================');
    return buf.toString();
  }

  /// Struk Pemberitahuan Tagihan Tunggakan Gabungan Multi-Bulan (58mm).
  String buildArrearsNoticeText({
    required String nomorIdPelanggan,
    required String namaPelanggan,
    required String alamat,
    required List<({String periode, int stanLalu, int stanKini, int pemakaianM3, int totalTagihan})> bills,
    required String namaCater,
    String? tanggalCetak,
  }) {
    final total = bills.fold<int>(0, (s, b) => s + b.totalTagihan);
    final buf = StringBuffer()
      ..writeln('================================')
      ..writeln('      KP-SPAMS TIRTA TAMA       ')
      ..writeln('   Desa Tanjung Makmur - OKU    ')
      ..writeln('================================')
      ..writeln('    TAGIHAN TUNGGAKAN AIR       ')
      ..writeln('--------------------------------')
      ..writeln('ID Plg  : $nomorIdPelanggan')
      ..writeln('Nama    : $namaPelanggan')
      ..writeln('Alamat  : $alamat')
      ..writeln('Cetak   : ${tanggalCetak ?? BillingCalculator.formatDateTime(DateTime.now().toIso8601String())}')
      ..writeln('--------------------------------');
    for (final b in bills) {
      buf
        ..writeln('${BillingCalculator.formatPeriode(b.periode, includeCode: false, shortMonth: true)} (${b.stanLalu}->${b.stanKini}, ${b.pemakaianM3} m3)')
        ..writeln('  Tagihan : ${BillingCalculator.formatRupiah(b.totalTagihan)}');
    }
    buf
      ..writeln('--------------------------------')
      ..writeln('Jumlah  : ${bills.length} Bulan')
      ..writeln('TOTAL   : ${BillingCalculator.formatRupiah(total)}')
      ..writeln('Status  : BELUM BAYAR')
      ..writeln('--------------------------------')
      ..writeln('Petugas : $namaCater')
      ..writeln('Mohon segera melunasi tagihan   ')
      ..writeln('via Petugas, Bendahara, atau    ')
      ..writeln('Portal Online Tirta Tama.       ')
      ..writeln('================================');
    return buf.toString();
  }

  /// Struk Bukti Pembayaran Lunas Multi-Bulan Sekaligus (58mm).
  String buildBatchPaymentReceiptText({
    required String nomorIdPelanggan,
    required String namaPelanggan,
    required List<({String periode, String nomorBukti, int pemakaianM3, int nominalBayar})> payments,
    required String tanggalBayar,
    required String namaCater,
  }) {
    final total = payments.fold<int>(0, (s, p) => s + p.nominalBayar);
    final buf = StringBuffer()
      ..writeln('================================')
      ..writeln('      KP-SPAMS TIRTA TAMA       ')
      ..writeln('   Desa Tanjung Makmur - OKU    ')
      ..writeln('================================')
      ..writeln('   BUKTI PELUNASAN MULTI-BULAN  ')
      ..writeln('--------------------------------')
      ..writeln('ID Plg  : $nomorIdPelanggan')
      ..writeln('Nama    : $namaPelanggan')
      ..writeln('Bayar   : ${BillingCalculator.formatDateTime(tanggalBayar)}')
      ..writeln('--------------------------------');
    for (final p in payments) {
      buf
        ..writeln('${BillingCalculator.formatPeriode(p.periode, includeCode: false, shortMonth: true)} (${p.pemakaianM3} m3)')
        ..writeln('  ${p.nomorBukti}')
        ..writeln('  Nominal : ${BillingCalculator.formatRupiah(p.nominalBayar)}');
    }
    buf
      ..writeln('--------------------------------')
      ..writeln('Jumlah  : ${payments.length} Bulan')
      ..writeln('TOTAL   : ${BillingCalculator.formatRupiah(total)}')
      ..writeln('Status  : LUNAS (TUNAI PETUGAS)')
      ..writeln('Petugas : $namaCater')
      ..writeln('Terima kasih telah membayar     ')
      ..writeln('tagihan air bersih tepat waktu. ')
      ..writeln('================================');
    return buf.toString();
  }

  /// Mencetak via Bluetooth Thermal jika tersambung, atau menampilkan simulasi struk monospace.
  Future<void> printOrSimulate(
    BuildContext context, {
    required String receiptText,
  }) async {
    bool printed = false;
    if (!kIsWeb) {
      try {
        final connected = await PrintBluetoothThermal.connectionStatus;
        if (connected) {
          printed = await PrintBluetoothThermal.writeString(
            printText: PrintTextSize(size: 1, text: '$receiptText\n\n'),
          );
        }
      } catch (_) {
        printed = false;
      }
    }

    if (!context.mounted) return;
    if (printed) {
      AppToast.success(context, 'Struk berhasil dicetak ke Printer Thermal Bluetooth.');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Center(
          child: WaterDialogIconBadge(icon: Icons.receipt_long_rounded),
        ),
        title: const Text('Pratinjau Struk (58mm)'),
        content: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Theme.of(ctx).colorScheme.outlineVariant),
            ),
            child: SelectableText(
              receiptText,
              style: M3Theme.monoStyle(ctx, fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}
