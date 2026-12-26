import '../../data/models/models.dart';

/// Kontrak repositori untuk mengelola saldo virtual & setoran kas mitra loket
abstract class MitraRepository {
  /// Mendapatkan data saldo virtual mitra loket berdasarkan User ID
  Future<MitraBalanceModel?> getMitraBalance(int userId);

  /// Mendapatkan daftar saldo semua mitra loket
  Future<List<MitraBalanceModel>> getAllMitraBalances();

  /// Mengubah konfigurasi limit kredit minus mitra loket secara individu (Eksklusif Admin)
  Future<void> updateMitraLimit({
    required int userId,
    required bool isLimitActive,
    required double maxDebtLimit,
  });

  /// Mengajukan setoran kas ke Admin/Bendahara oleh Mitra Loket
  Future<int> submitSettlement({
    required int mitraId,
    required double amountPaid,
  });

  /// Menyetujui setoran kas mitra oleh Admin/Bendahara
  /// Memotong jumlah hutang kas pada saldo virtual mitra
  Future<void> approveSettlement({
    required int settlementId,
    required int adminId,
  });

  /// Mendapatkan histori setoran untuk mitra tertentu
  Future<List<SettlementModel>> getSettlementsForMitra(int mitraId);

  /// Mendapatkan seluruh daftar setoran kas (Admin/Bendahara)
  Future<List<SettlementModel>> getAllSettlements();
}
