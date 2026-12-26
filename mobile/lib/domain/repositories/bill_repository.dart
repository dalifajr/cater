import '../../data/models/models.dart';

/// Kontrak repositori untuk tagihan air pelanggan
abstract class BillRepository {
  /// Mendapatkan daftar tagihan untuk pelanggan tertentu
  Future<List<BillModel>> getBillsForCustomer(int customerId);

  /// Mendapatkan tagihan berdasarkan ID
  Future<BillModel?> getBillById(int id);

  /// Mendapatkan tagihan yang dikaitkan dengan pencatatan meter tertentu
  Future<BillModel?> getBillForReading(int readingId);

  /// Menghasilkan tagihan baru dari pencatatan meter tertentu (menghitung tarif golongan)
  Future<int> generateBill({
    required int readingId,
    required bool autoPublish,
  });

  /// Memperbarui status tagihan (draft / unpaid / paid / canceled)
  Future<void> updateBillStatus(int billId, String status);

  /// Membatalkan tagihan (Eksklusif Admin)
  Future<void> cancelBill(int billId);
}
