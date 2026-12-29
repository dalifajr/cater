import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../../data/services/local_cache_service.dart';
import '../theme/m3_theme.dart';
import '../widgets/app_toast.dart';
import '../widgets/water_ui_widgets.dart';
import 'billing_calculator.dart';

/// Layanan Cetak Struk Bluetooth Thermal (58mm) Nyata dengan:
/// - Permintaan izin runtime Bluetooth Android 12+ via MethodChannel native
/// - Pemindaian & koneksi ke printer Bluetooth terpasangkan (paired)
/// - Penyimpanan printer terakhir + auto-reconnect otomatis sebelum mencetak
/// - Encoder byte ESC/POS standar 58mm (kompatibel EPPOS, RPP02N, Panda, Zjiang, Xprinter, VSC)
class PrinterService {
  static const MethodChannel _btChannel =
      MethodChannel('com.tirtatama.kpspams/bluetooth_helper');

  final LocalCacheService? _cache;

  PrinterService({LocalCacheService? cache}) : _cache = cache;

  String? get savedPrinterName => _cache?.readSavedPrinterName();
  String? get savedPrinterMac => _cache?.readSavedPrinterMac();

  Future<bool> hasBluetoothPermission() async {
    if (kIsWeb) return false;
    try {
      final nativeOk =
          await _btChannel.invokeMethod<bool>('hasBluetoothPermissions');
      if (nativeOk == true) return true;
    } catch (_) {}
    try {
      return await PrintBluetoothThermal.isPermissionBluetoothGranted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestBluetoothPermission() async {
    if (kIsWeb) return false;
    try {
      final granted =
          await _btChannel.invokeMethod<bool>('requestBluetoothPermissions');
      if (granted == true) return true;
    } catch (_) {}
    return hasBluetoothPermission();
  }

  Future<void> openBluetoothSettings() async {
    if (kIsWeb) return;
    try {
      await _btChannel.invokeMethod<bool>('openBluetoothSettings');
    } catch (_) {}
  }

  Future<bool> isBluetoothAvailable() async {
    if (kIsWeb) return false;
    try {
      return await PrintBluetoothThermal.bluetoothEnabled;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isConnected() async {
    if (kIsWeb) return false;
    try {
      return await PrintBluetoothThermal.connectionStatus;
    } catch (_) {
      return false;
    }
  }

  Future<List<BluetoothInfo>> getPairedPrinters() async {
    if (kIsWeb) return const [];
    final perm = await hasBluetoothPermission();
    if (!perm) {
      final granted = await requestBluetoothPermission();
      if (!granted) return const [];
    }
    try {
      final list = await PrintBluetoothThermal.pairedBluetooths;
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<({bool ok, String? error})> connectPrinter({
    required String name,
    required String mac,
  }) async {
    if (kIsWeb) {
      return (ok: false, error: 'Bluetooth tidak didukung pada mode browser web.');
    }

    final permOk = await requestBluetoothPermission();
    if (!permOk) {
      return (
        ok: false,
        error: 'Izin Bluetooth ditolak. Izinkan akses Perangkat Terdekat untuk menyambungkan printer.',
      );
    }

    final btEnabled = await isBluetoothAvailable();
    if (!btEnabled) {
      return (
        ok: false,
        error: 'Bluetooth perangkat masih nonaktif. Aktifkan Bluetooth terlebih dahulu.',
      );
    }

    try {
      // Putuskan koneksi socket lama (jika ada) agar reconnect ke perangkat baru bersih
      final alreadyConnected = await isConnected();
      if (alreadyConnected) {
        await PrintBluetoothThermal.disconnect;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }

      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
      if (ok) {
        await _cache?.savePrinter(name: name, mac: mac);
        return (ok: true, error: null);
      }
      return (
        ok: false,
        error: 'Gagal tersambung ke "$name" ($mac). Pastikan printer menyala & berada dekat perangkat.',
      );
    } catch (e) {
      return (ok: false, error: 'Kesalahan koneksi Bluetooth: $e');
    }
  }

  Future<bool> disconnectPrinter({bool forgetSaved = false}) async {
    if (forgetSaved) {
      await _cache?.clearSavedPrinter();
    }
    if (kIsWeb) return true;
    try {
      return await PrintBluetoothThermal.disconnect;
    } catch (_) {
      return false;
    }
  }

  /// Sanitasi teks ke ASCII bersih 58mm agar tidak muncul simbol aneh pada printer thermal generik.
  static String sanitizeForThermal(String input) {
    return input
        .replaceAll('³', '3')
        .replaceAll('²', '2')
        .replaceAll('→', '->')
        .replaceAll('←', '<-')
        .replaceAll('•', '-')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('×', 'x')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
  }

  /// Mengonversi teks struk menjadi perintah byte ESC/POS standar 58mm (32 karakter/baris).
  static List<int> encodeEscPosBytes(String receiptText) {
    final bytes = <int>[
      // ESC @ — Reset & inisialisasi printer thermal
      0x1B, 0x40,
      // ESC a 0 — Rata kiri (teks 32 kolom sudah terformat rapi)
      0x1B, 0x61, 0x00,
      // ESC ! 0 — Font A standar (32 karakter pada kertas 58mm)
      0x1B, 0x21, 0x00,
    ];

    final clean = sanitizeForThermal(receiptText);
    final lines = clean.split('\n');

    for (final line in lines) {
      final isBoldLine = line.contains('KP-SPAMS TIRTA TAMA') ||
          line.startsWith('TOTAL') ||
          line.contains('TAGIHAN TUNGGAKAN AIR') ||
          line.contains('BUKTI PELUNASAN');

      if (isBoldLine) {
        bytes.addAll([0x1B, 0x45, 0x01]); // Bold ON
      }

      // Encode Latin-1 / ASCII aman (karakter di luar 0x20..0x7E diganti spasi)
      final encoded = latin1.encode(
        line.replaceAll(RegExp(r'[^\x20-\x7E]'), ' '),
      );
      bytes.addAll(encoded);
      bytes.add(0x0A); // LF

      if (isBoldLine) {
        bytes.addAll([0x1B, 0x45, 0x00]); // Bold OFF
      }
    }

    // Feed 3 baris agar kertas keluar melewati pisau sobek + perintah partial cut (diabaikan printer non-cutter)
    bytes.addAll([0x0A, 0x0A, 0x0A, 0x1D, 0x56, 0x42, 0x00]);
    return bytes;
  }

  /// Mencetak langsung ke printer Bluetooth Thermal 58mm (auto-reconnect jika MAC printer tersimpan).
  Future<({bool ok, String? printerName, String? error})> printRawReceipt(
    String receiptText,
  ) async {
    if (kIsWeb) {
      return (
        ok: false,
        printerName: null,
        error: 'Cetak Bluetooth hanya tersedia pada aplikasi Android.',
      );
    }

    final permOk = await requestBluetoothPermission();
    if (!permOk) {
      return (
        ok: false,
        printerName: null,
        error: 'Izin Bluetooth belum diberikan.',
      );
    }

    final btEnabled = await isBluetoothAvailable();
    if (!btEnabled) {
      return (
        ok: false,
        printerName: null,
        error: 'Bluetooth perangkat dalam keadaan mati.',
      );
    }

    var connected = await isConnected();
    final savedMac = savedPrinterMac;
    final savedName = savedPrinterName;

    // Auto-reconnect ke printer terakhir bila belum tersambung
    if (!connected && savedMac != null && savedMac.isNotEmpty) {
      try {
        connected = await PrintBluetoothThermal.connect(
          macPrinterAddress: savedMac,
        );
      } catch (_) {
        connected = false;
      }
    }

    if (!connected) {
      return (
        ok: false,
        printerName: savedName,
        error: savedMac != null
            ? 'Tidak dapat menyambung ulang ke "${savedName ?? savedMac}". Pastikan printer menyala.'
            : 'Belum ada printer Bluetooth Thermal yang disambungkan.',
      );
    }

    try {
      final escPos = encodeEscPosBytes(receiptText);
      var written = await PrintBluetoothThermal.writeBytes(escPos);
      if (!written) {
        // Fallback sekali jika socket sebelumnya sempat terputus di sisi printer
        await PrintBluetoothThermal.disconnect;
        if (savedMac != null && savedMac.isNotEmpty) {
          final reconnected = await PrintBluetoothThermal.connect(
            macPrinterAddress: savedMac,
          );
          if (reconnected) {
            written = await PrintBluetoothThermal.writeBytes(escPos);
          }
        }
      }

      if (written) {
        return (
          ok: true,
          printerName: savedName ?? 'Printer Thermal 58mm',
          error: null,
        );
      }
      return (
        ok: false,
        printerName: savedName,
        error: 'Gagal mengirim data ke printer. Periksa kertas & daya printer.',
      );
    } catch (e) {
      return (
        ok: false,
        printerName: savedName,
        error: 'Gagal mencetak: $e',
      );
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

  /// Mencetak via Printer Bluetooth Thermal 58mm (auto-reconnect jika tersimpan),
  /// atau menampilkan pratinjau struk + tombol langsung untuk menyambungkan printer Bluetooth.
  Future<void> printOrSimulate(
    BuildContext context, {
    required String receiptText,
  }) async {
    String? statusReason;
    if (!kIsWeb) {
      final res = await printRawReceipt(receiptText);
      if (!context.mounted) return;
      if (res.ok) {
        AppToast.success(
          context,
          'Struk berhasil dicetak ke ${res.printerName ?? "Printer Thermal"}.',
        );
        return;
      }
      statusReason = res.error;
    }

    if (!context.mounted) return;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: const Center(
            child: WaterDialogIconBadge(icon: Icons.print_rounded),
          ),
          title: const Text('Pratinjau Struk (58mm)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (statusReason != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: M3Theme.warningBg(ctx),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.bluetooth_disabled_rounded,
                          size: 16,
                          color: M3Theme.warningFg(ctx),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            statusReason,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: M3Theme.warningFg(ctx),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: SelectableText(
                    receiptText,
                    style: M3Theme.monoStyle(ctx, fontSize: 11.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('close'),
              child: const Text('Tutup'),
            ),
            if (!kIsWeb)
              FilledButton.icon(
                onPressed: () => Navigator.of(ctx).pop('connect'),
                icon: const Icon(Icons.bluetooth_searching_rounded, size: 18),
                label: const Text('Sambungkan Printer'),
              ),
          ],
        );
      },
    );

    if (action == 'connect' && context.mounted) {
      context.push('/printer', extra: receiptText);
    }
  }
}
