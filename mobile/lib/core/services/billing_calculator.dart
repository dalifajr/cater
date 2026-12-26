import 'package:intl/intl.dart';

/// Pure-Dart Billing & Validation Engine (100% sinkron dengan BillingService Laravel).
/// Aturan baku: total = (pemakaian_m3 * tarif_per_m3) + biaya_abodemen (default Rp 5.000) + biaya_admin - subsidi.
class BillingCalculation {
  final int pemakaianM3;
  final int biayaPemakaian;
  final int biayaAbodemen;
  final int biayaAdmin;
  final int subsidi;
  final int totalTagihan;

  const BillingCalculation({
    required this.pemakaianM3,
    required this.biayaPemakaian,
    required this.biayaAbodemen,
    required this.biayaAdmin,
    required this.subsidi,
    required this.totalTagihan,
  });
}

class BillingCalculator {
  BillingCalculator._();

  static final NumberFormat _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static String formatRupiah(int amount) => _rupiah.format(amount);

  static bool isValidCustomerId(String id) => RegExp(r'^\d{6}$').hasMatch(id);

  static bool isMeterDecreased({required int stanLalu, required int stanKini}) {
    return stanKini < stanLalu;
  }

  static BillingCalculation calculate({
    required int stanLalu,
    required int stanKini,
    required int tarifPerM3,
    int biayaAbodemen = 5000,
    int biayaAdmin = 0,
    int subsidi = 0,
    String tipePembacaan = 'normal',
  }) {
    final int usage;
    if (stanKini < stanLalu) {
      usage = tipePembacaan == 'pergantian_meter' ? stanKini : 0;
    } else {
      usage = stanKini - stanLalu;
    }

    final biayaPemakaian = usage * tarifPerM3;
    final rawTotal = biayaPemakaian + biayaAbodemen + biayaAdmin - subsidi;
    final total = rawTotal < 0 ? 0 : rawTotal;

    return BillingCalculation(
      pemakaianM3: usage,
      biayaPemakaian: biayaPemakaian,
      biayaAbodemen: biayaAbodemen,
      biayaAdmin: biayaAdmin,
      subsidi: subsidi,
      totalTagihan: total,
    );
  }
}
