import 'package:drift/drift.dart';
import '../../domain/repositories/payment_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi PaymentRepository untuk pemrosesan pembayaran & manajemen saldo mitra
class PaymentRepositoryImpl implements PaymentRepository {
  final AppDatabase _db;
  final SyncRepository _syncRepo;

  PaymentRepositoryImpl(this._db, this._syncRepo);

  @override
  Future<List<PaymentModel>> getPayments() async {
    final query = _db.select(_db.payments)..orderBy([(p) => OrderingTerm.desc(p.paymentDate)]);
    final rows = await query.get();
    return rows.map((r) => _mapToModel(r)).toList();
  }

  @override
  Future<PaymentModel?> getPaymentById(int id) async {
    final row = await (_db.select(_db.payments)..where((p) => p.id.equals(id))).getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  @override
  Future<PaymentModel?> getPaymentForBill(int billId) async {
    final row = await (_db.select(_db.payments)..where((p) => p.billId.equals(billId))).getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  @override
  Future<int> processPayment({
    required int billId,
    required double amountPaid,
    required int receivedBy,
  }) async {
    // 1. Dapatkan data tagihan (bill)
    final bill = await (_db.select(_db.bills)..where((b) => b.id.equals(billId))).getSingleOrNull();
    if (bill == null) throw Exception('Tagihan tidak ditemukan');
    if (bill.status == 'paid') throw Exception('Tagihan sudah lunas sebelumnya');
    if (bill.status == 'canceled') throw Exception('Tagihan telah dibatalkan');

    // 2. Periksa saldo kas virtual mitra loket (jika ada)
    final mitraBalance = await (_db.select(_db.mitraBalances)..where((m) => m.userId.equals(receivedBy))).getSingleOrNull();
    double newBalance = 0.0;
    
    if (mitraBalance != null) {
      newBalance = mitraBalance.balance - amountPaid; // Saldo berkurang/minus karena memegang uang kas (berhutang ke kas pusat)
      
      // Jika limit kredit minus aktif, periksa apakah melebihi batas limit
      if (mitraBalance.isLimitActive) {
        // newBalance bernilai negatif. Jika newBalance lebih kecil dari -maxDebtLimit, berarti melebihi batas limit minus.
        if (newBalance < -mitraBalance.maxDebtLimit) {
          throw Exception(
            'Batas limit kredit minus mitra terlampaui!\n'
            'Saldo saat ini: Rp ${mitraBalance.balance.toStringAsFixed(0)}\n'
            'Jumlah tagihan: Rp ${amountPaid.toStringAsFixed(0)}\n'
            'Batas limit kredit: Rp -${mitraBalance.maxDebtLimit.toStringAsFixed(0)}.\n'
            'Silakan lakukan setoran kas ke Admin/Bendahara terlebih dahulu.'
          );
        }
      }
    }

    // 3. Hasilkan nomor struk pembayaran unik (RC-TIMESTAMP-BILLID)
    final receiptNum = 'RC-${DateTime.now().millisecondsSinceEpoch}-$billId';

    // 4. Jalankan transaksi database lokal
    final insertedId = await _db.transaction(() async {
      // a. Insert record pembayaran
      final paymentId = await _db.into(_db.payments).insert(
            PaymentsCompanion.insert(
              billId: billId,
              paymentDate: DateTime.now(),
              paymentMethod: const Value('cash'),
              amountPaid: amountPaid,
              receivedBy: receivedBy,
              receiptNumber: receiptNum,
            ),
          );

      // b. Update status tagihan menjadi lunas (paid)
      await (_db.update(_db.bills)..where((b) => b.id.equals(billId))).write(
        const BillsCompanion(status: Value('paid')),
      );

      // c. Update saldo kas virtual mitra loket
      if (mitraBalance != null) {
        await (_db.update(_db.mitraBalances)..where((m) => m.userId.equals(receivedBy))).write(
          MitraBalancesCompanion(
            balance: Value(newBalance),
            lastUpdated: Value(DateTime.now()),
          ),
        );
      }

      return paymentId;
    });

    // 5. Kirim pembaruan data ke antrean sinkronisasi
    final localPayment = await getPaymentById(insertedId);
    if (localPayment != null) {
      // Sync pembayaran
      await _syncRepo.queueSync(
        tableName: 'payments',
        recordId: insertedId.toString(),
        action: 'INSERT',
        payload: localPayment.toJson(),
      );

      // Sync tagihan terupdate
      final updatedBill = await (_db.select(_db.bills)..where((b) => b.id.equals(billId))).getSingleOrNull();
      if (updatedBill != null) {
        await _syncRepo.queueSync(
          tableName: 'bills',
          recordId: billId.toString(),
          action: 'UPDATE',
          payload: {
            'id': updatedBill.id,
            'customer_id': updatedBill.customerId,
            'meter_reading_id': updatedBill.meterReadingId,
            'bill_period': updatedBill.billPeriod,
            'amount': updatedBill.amount,
            'admin_fee': updatedBill.adminFee,
            'maintenance_fee': updatedBill.maintenanceFee,
            'total_amount': updatedBill.totalAmount,
            'status': updatedBill.status,
          },
        );
      }

      // Sync saldo virtual terupdate
      if (mitraBalance != null) {
        await _syncRepo.queueSync(
          tableName: 'mitra_balances',
          recordId: receivedBy.toString(),
          action: 'UPDATE',
          payload: {
            'user_id': receivedBy,
            'balance': newBalance,
            'is_limit_active': mitraBalance.isLimitActive,
            'max_debt_limit': mitraBalance.maxDebtLimit,
            'last_updated': DateTime.now().toIso8601String(),
          },
        );
      }
    }

    return insertedId;
  }

  PaymentModel _mapToModel(Payment row) {
    return PaymentModel(
      id: row.id,
      billId: row.billId,
      paymentDate: row.paymentDate,
      paymentMethod: row.paymentMethod,
      amountPaid: row.amountPaid,
      receivedBy: row.receivedBy,
      receiptNumber: row.receiptNumber,
    );
  }
}
