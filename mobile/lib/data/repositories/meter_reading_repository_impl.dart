import 'package:drift/drift.dart';
import '../../domain/repositories/meter_reading_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi MeterReadingRepository untuk pengelolaan pencatatan meter
class MeterReadingRepositoryImpl implements MeterReadingRepository {
  final AppDatabase _db;
  final SyncRepository _syncRepo;

  MeterReadingRepositoryImpl(this._db, this._syncRepo);

  @override
  Future<List<MeterReadingModel>> getReadingsForCustomer(int customerId) async {
    final query = _db.select(_db.meterReadings)
      ..where((r) => r.customerId.equals(customerId))
      ..orderBy([(r) => OrderingTerm.desc(r.readingDate)]);
    final rows = await query.get();
    return rows.map((r) => _mapToModel(r)).toList();
  }

  @override
  Future<MeterReadingModel?> getLastReadingForCustomer(int customerId) async {
    final query = _db.select(_db.meterReadings)
      ..where((r) => r.customerId.equals(customerId) & r.readingStatus.equals('active'))
      ..orderBy([(r) => OrderingTerm.desc(r.readingDate)])
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  @override
  Future<int> recordReading(MeterReadingModel reading) async {
    // Hitung pemakaian secara otomatis (Stan Kini - Stan Lalu)
    final double usage = reading.currentValue - reading.previousValue;

    // Simpan ke database lokal
    final insertedId = await _db.into(_db.meterReadings).insert(
          MeterReadingsCompanion.insert(
            customerId: reading.customerId,
            caterId: reading.caterId,
            readingDate: reading.readingDate,
            previousValue: reading.previousValue,
            currentValue: reading.currentValue,
            usageM3: usage,
            photoUrl: Value(reading.photoUrl),
            readingStatus: Value(reading.readingStatus),
            isSynced: const Value(false),
            offlineCreatedAt: Value(DateTime.now()),
          ),
        );

    // Kirim data ke antrean sinkronisasi
    final localReading = await _getReadingById(insertedId);
    if (localReading != null) {
      await _syncRepo.queueSync(
        tableName: 'meter_readings',
        recordId: insertedId.toString(),
        action: 'INSERT',
        payload: localReading.toJson(),
      );
    }

    return insertedId;
  }

  @override
  Future<void> cancelReading(int readingId) async {
    // 1. Batalkan pencatatan meter lokal
    await (_db.update(_db.meterReadings)..where((r) => r.id.equals(readingId))).write(
      const MeterReadingsCompanion(
        readingStatus: Value('canceled'),
      ),
    );

    // 2. Batalkan tagihan (bills) terkait secara kaskade jika ada
    final associatedBills = await (_db.select(_db.bills)
          ..where((b) => b.meterReadingId.equals(readingId)))
        .get();

    for (final bill in associatedBills) {
      await (_db.update(_db.bills)..where((b) => b.id.equals(bill.id))).write(
        const BillsCompanion(status: Value('canceled')),
      );

      // Kirim pembaruan status tagihan ke antrean sinkronisasi
      await _syncRepo.queueSync(
        tableName: 'bills',
        recordId: bill.id.toString(),
        action: 'UPDATE',
        payload: {
          'id': bill.id,
          'customer_id': bill.customerId,
          'meter_reading_id': bill.meterReadingId,
          'bill_period': bill.billPeriod,
          'amount': bill.amount,
          'admin_fee': bill.adminFee,
          'maintenance_fee': bill.maintenanceFee,
          'total_amount': bill.totalAmount,
          'status': 'canceled',
        },
      );
    }

    // 3. Kirim pembaruan status pencatatan ke antrean sinkronisasi
    final updatedReading = await _getReadingById(readingId);
    if (updatedReading != null) {
      await _syncRepo.queueSync(
        tableName: 'meter_readings',
        recordId: readingId.toString(),
        action: 'UPDATE',
        payload: updatedReading.toJson(),
      );
    }
  }

  Future<MeterReadingModel?> _getReadingById(int id) async {
    final row = await (_db.select(_db.meterReadings)..where((r) => r.id.equals(id)))
        .getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  MeterReadingModel _mapToModel(MeterReading row) {
    return MeterReadingModel(
      id: row.id,
      customerId: row.customerId,
      caterId: row.caterId,
      readingDate: row.readingDate,
      previousValue: row.previousValue,
      currentValue: row.currentValue,
      usageM3: row.usageM3,
      photoUrl: row.photoUrl,
      readingStatus: row.readingStatus,
      isSynced: row.isSynced,
      offlineCreatedAt: row.offlineCreatedAt,
    );
  }
}
