import 'package:drift/drift.dart';
import '../../domain/repositories/bill_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi BillRepository untuk manajemen tagihan pelanggan
class BillRepositoryImpl implements BillRepository {
  final AppDatabase _db;
  final SyncRepository _syncRepo;

  BillRepositoryImpl(this._db, this._syncRepo);

  @override
  Future<List<BillModel>> getBillsForCustomer(int customerId) async {
    final query = _db.select(_db.bills)
      ..where((b) => b.customerId.equals(customerId))
      ..orderBy([(b) => OrderingTerm.desc(b.createdAt)]);
    final rows = await query.get();
    return rows.map((r) => _mapToModel(r)).toList();
  }

  @override
  Future<BillModel?> getBillById(int id) async {
    final row = await (_db.select(_db.bills)..where((b) => b.id.equals(id))).getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  @override
  Future<BillModel?> getBillForReading(int readingId) async {
    final row = await (_db.select(_db.bills)..where((b) => b.meterReadingId.equals(readingId))).getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  @override
  Future<int> generateBill({required int readingId, required bool autoPublish}) async {
    // 1. Dapatkan data pencatatan meter
    final reading = await (_db.select(_db.meterReadings)..where((r) => r.id.equals(readingId))).getSingleOrNull();
    if (reading == null) throw Exception('Pencatatan meter tidak ditemukan');

    // 2. Dapatkan data pelanggan
    final customer = await (_db.select(_db.customers)..where((c) => c.id.equals(reading.customerId))).getSingleOrNull();
    if (customer == null) throw Exception('Pelanggan tidak ditemukan');

    // 3. Dapatkan data golongan tarif
    final category = await (_db.select(_db.customerCategories)..where((cat) => cat.id.equals(customer.categoryId))).getSingleOrNull();
    if (category == null) throw Exception('Golongan pelanggan tidak ditemukan');

    // 4. Hitung rincian pemakaian & nominal rupiah
    final double usage = reading.currentValue - reading.previousValue;
    final double amount = usage * category.ratePerM3;
    final double adminFee = category.adminFee;
    final double maintenanceFee = category.maintenanceFee;
    final double totalAmount = amount + adminFee + maintenanceFee;

    // Tentukan periode tagihan (Format: MM-YYYY) berdasarkan tanggal pencatatan
    final period = '${reading.readingDate.month.toString().padLeft(2, '0')}-${reading.readingDate.year}';

    // Cegah duplikasi tagihan untuk pelanggan yang sama pada periode yang sama
    final existingBill = await (_db.select(_db.bills)
          ..where((b) => b.customerId.equals(customer.id) & b.billPeriod.equals(period) & b.status.equals('canceled').not()))
        .getSingleOrNull();

    if (existingBill != null) {
      throw Exception('Tagihan untuk periode $period sudah diterbitkan sebelumnya');
    }

    final billStatus = autoPublish ? 'unpaid' : 'draft';

    // 5. Simpan tagihan baru ke database lokal
    final insertedId = await _db.into(_db.bills).insert(
          BillsCompanion.insert(
            customerId: customer.id,
            meterReadingId: readingId,
            billPeriod: period,
            amount: amount,
            adminFee: adminFee,
            maintenanceFee: maintenanceFee,
            totalAmount: totalAmount,
            status: Value(billStatus),
            createdAt: Value(DateTime.now()),
          ),
        );

    // Kirim data ke antrean sinkronisasi
    final localBill = await getBillById(insertedId);
    if (localBill != null) {
      await _syncRepo.queueSync(
        tableName: 'bills',
        recordId: insertedId.toString(),
        action: 'INSERT',
        payload: localBill.toJson(),
      );
    }

    return insertedId;
  }

  @override
  Future<void> updateBillStatus(int billId, String status) async {
    await (_db.update(_db.bills)..where((b) => b.id.equals(billId))).write(
      BillsCompanion(status: Value(status)),
    );

    // Kirim status terbaru ke antrean sinkronisasi
    final localBill = await getBillById(billId);
    if (localBill != null) {
      await _syncRepo.queueSync(
        tableName: 'bills',
        recordId: billId.toString(),
        action: 'UPDATE',
        payload: localBill.toJson(),
      );
    }
  }

  @override
  Future<void> cancelBill(int billId) async {
    final bill = await (_db.select(_db.bills)..where((b) => b.id.equals(billId))).getSingleOrNull();
    if (bill == null) return;

    await _db.transaction(() async {
      // 1. Update status tagihan menjadi canceled
      await (_db.update(_db.bills)..where((b) => b.id.equals(billId))).write(
        const BillsCompanion(status: Value('canceled')),
      );

      // 2. Update status pencatatan meter terkait menjadi canceled
      await (_db.update(_db.meterReadings)..where((r) => r.id.equals(bill.meterReadingId))).write(
        const MeterReadingsCompanion(readingStatus: Value('canceled')),
      );
    });

    // 3. Masukkan tagihan terupdate ke antrean sinkronisasi
    final updatedBill = await getBillById(billId);
    if (updatedBill != null) {
      await _syncRepo.queueSync(
        tableName: 'bills',
        recordId: billId.toString(),
        action: 'UPDATE',
        payload: updatedBill.toJson(),
      );
    }

    // 4. Masukkan pencatatan meter terupdate ke antrean sinkronisasi
    final readingRow = await (_db.select(_db.meterReadings)..where((r) => r.id.equals(bill.meterReadingId))).getSingleOrNull();
    if (readingRow != null) {
      await _syncRepo.queueSync(
        tableName: 'meter_readings',
        recordId: bill.meterReadingId.toString(),
        action: 'UPDATE',
        payload: {
          'id': readingRow.id,
          'customer_id': readingRow.customerId,
          'cater_id': readingRow.caterId,
          'reading_date': readingRow.readingDate.toIso8601String(),
          'previous_value': readingRow.previousValue,
          'current_value': readingRow.currentValue,
          'usage_m3': readingRow.usageM3,
          'photo_url': readingRow.photoUrl,
          'reading_status': readingRow.readingStatus,
        },
      );
    }
  }

  BillModel _mapToModel(Bill row) {
    return BillModel(
      id: row.id,
      customerId: row.customerId,
      meterReadingId: row.meterReadingId,
      billPeriod: row.billPeriod,
      amount: row.amount,
      adminFee: row.adminFee,
      maintenanceFee: row.maintenanceFee,
      totalAmount: row.totalAmount,
      status: row.status,
      createdAt: row.createdAt,
    );
  }
}
