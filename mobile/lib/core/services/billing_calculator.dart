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

  static final NumberFormat _decimal = NumberFormat.decimalPattern('id_ID');

  static String formatRupiah(int amount) => _rupiah.format(amount);

  static String formatNumber(int value) => _decimal.format(value);

  static const List<String> _bulanIndo = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static const List<String> _bulanSingkat = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  /// Mengubah '2027-01' menjadi 'Januari 2027 (2027-01)' atau 'Januari 2027' / 'Jan 2027'.
  static String formatPeriode(
    String periode, {
    bool includeCode = true,
    bool shortMonth = false,
  }) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(periode.trim());
    if (match == null) return periode;
    final year = match.group(1)!;
    final month = int.tryParse(match.group(2)!) ?? 0;
    if (month < 1 || month > 12) return periode;
    final name = shortMonth ? _bulanSingkat[month - 1] : _bulanIndo[month - 1];
    return includeCode ? '$name $year ($periode)' : '$name $year';
  }

  static String monthNameShort(int month) {
    if (month < 1 || month > 12) return '-';
    return _bulanSingkat[month - 1];
  }

  static String monthNameFull(int month) {
    if (month < 1 || month > 12) return '-';
    return _bulanIndo[month - 1];
  }

  /// Format ISO-8601 timestamp menjadi '28 Des 2026 • 14:35 WIB' atau '28 Des 2026'.
  static String formatDateTime(String? rawIso, {bool withTime = true}) {
    if (rawIso == null || rawIso.trim().isEmpty) return '-';
    final parsed = DateTime.tryParse(rawIso.trim());
    if (parsed == null) return rawIso;
    final local = parsed.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mon = _bulanSingkat[local.month - 1];
    final yyyy = local.year;
    if (!withTime) return '$dd $mon $yyyy';
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$dd $mon $yyyy • $hh:$mm WIB';
  }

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
