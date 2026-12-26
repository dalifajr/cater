/// Konstanta aplikasi KPSPAMS Tirta Tama
class AppConstants {
  AppConstants._();

  static const String appName = 'KPSPAMS Tirta Tama';
  static const String appVersion = '0.1.0';

  // Role identifiers
  static const String roleAdmin = 'admin';
  static const String roleBendahara = 'bendahara';
  static const String roleMitraLoket = 'mitra_loket';
  static const String roleCater = 'cater';
  static const String rolePelanggan = 'pelanggan';

  // Bill status
  static const String billDraft = 'draft';
  static const String billUnpaid = 'unpaid';
  static const String billPaid = 'paid';
  static const String billCanceled = 'canceled';

  // Payment method
  static const String paymentCash = 'cash';

  // Meter reading status
  static const String readingActive = 'active';
  static const String readingCanceled = 'canceled';

  // Customer status
  static const String customerActive = 'aktif';
  static const String customerInactive = 'nonaktif';

  // Sync queue
  static const String syncPending = 'pending';
  static const String syncFailed = 'failed';
  static const String syncSynced = 'synced';

  // Settlement status
  static const String settlementPending = 'pending';
  static const String settlementApproved = 'approved';

  // Sync actions
  static const String actionInsert = 'INSERT';
  static const String actionUpdate = 'UPDATE';
}
