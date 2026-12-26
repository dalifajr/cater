import '../../data/models/models.dart';

/// Kontrak repositori untuk pemrosesan pembayaran tagihan air
abstract class PaymentRepository {
  /// Mendapatkan daftar semua transaksi pembayaran
  Future<List<PaymentModel>> getPayments();

  /// Mendapatkan detail pembayaran berdasarkan ID
  Future<PaymentModel?> getPaymentById(int id);

  /// Mendapatkan detail pembayaran berdasarkan ID tagihan
  Future<PaymentModel?> getPaymentForBill(int billId);

  /// Memproses pembayaran tagihan air (kas tunai mitra loket)
  /// Menyertakan pemotongan saldo virtual mitra loket & validasi batas limit minus
  Future<int> processPayment({
    required int billId,
    required double amountPaid,
    required int receivedBy,
  });
}
