import 'package:drift/drift.dart';
import '../../domain/repositories/mitra_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi MitraRepository untuk saldo virtual dan setoran
class MitraRepositoryImpl implements MitraRepository {
  final AppDatabase _db;
  final SyncRepository _syncRepo;

  MitraRepositoryImpl(this._db, this._syncRepo);

  @override
  Future<MitraBalanceModel?> getMitraBalance(int userId) async {
    final row = await (_db.select(_db.mitraBalances)..where((m) => m.userId.equals(userId))).getSingleOrNull();
    return row != null ? _mapBalanceToModel(row) : null;
  }

  @override
  Future<List<MitraBalanceModel>> getAllMitraBalances() async {
    final rows = await _db.select(_db.mitraBalances).get();
    return rows.map((r) => _mapBalanceToModel(r)).toList();
  }

  @override
  Future<void> updateMitraLimit({
    required int userId,
    required bool isLimitActive,
    required double maxDebtLimit,
  }) async {
    // Cari apakah sudah ada data saldo mitra
    final existing = await getMitraBalance(userId);
    
    if (existing == null) {
      // Buat baru jika belum ada
      await _db.into(_db.mitraBalances).insert(
            MitraBalancesCompanion.insert(
              userId: Value(userId),
              balance: const Value(0.0),
              isLimitActive: Value(isLimitActive),
              maxDebtLimit: Value(maxDebtLimit),
              lastUpdated: Value(DateTime.now()),
            ),
          );
    } else {
      // Update jika sudah ada
      await (_db.update(_db.mitraBalances)..where((m) => m.userId.equals(userId))).write(
        MitraBalancesCompanion(
          isLimitActive: Value(isLimitActive),
          maxDebtLimit: Value(maxDebtLimit),
          lastUpdated: Value(DateTime.now()),
        ),
      );
    }

    final updated = await getMitraBalance(userId);
    if (updated != null) {
      await _syncRepo.queueSync(
        tableName: 'mitra_balances',
        recordId: userId.toString(),
        action: 'UPDATE',
        payload: updated.toJson(),
      );
    }
  }

  @override
  Future<int> submitSettlement({
    required int mitraId,
    required double amountPaid,
  }) async {
    final insertedId = await _db.into(_db.settlements).insert(
          SettlementsCompanion.insert(
            mitraId: mitraId,
            amountPaid: amountPaid,
            settlementDate: DateTime.now(),
            status: const Value('pending'),
          ),
        );

    final localSettlement = await _getSettlementById(insertedId);
    if (localSettlement != null) {
      await _syncRepo.queueSync(
        tableName: 'settlements',
        recordId: insertedId.toString(),
        action: 'INSERT',
        payload: localSettlement.toJson(),
      );
    }

    return insertedId;
  }

  @override
  Future<void> approveSettlement({
    required int settlementId,
    required int adminId,
  }) async {
    final settlement = await _db.transaction(() async {
      // 1. Dapatkan data setoran
      final setl = await (_db.select(_db.settlements)..where((s) => s.id.equals(settlementId))).getSingleOrNull();
      if (setl == null) throw Exception('Setoran tidak ditemukan');
      if (setl.status == 'approved') throw Exception('Setoran sudah diverifikasi sebelumnya');

      final receiptNum = 'SET-${DateTime.now().millisecondsSinceEpoch}-$settlementId';

      // 2. Update status setoran menjadi approved
      await (_db.update(_db.settlements)..where((s) => s.id.equals(settlementId))).write(
        SettlementsCompanion(
          adminId: Value(adminId),
          status: const Value('approved'),
          receiptNumber: Value(receiptNum),
        ),
      );

      // 3. Update saldo virtual mitra (menambahkan saldo/mengurangi hutang kas)
      final mitraBal = await (_db.select(_db.mitraBalances)..where((m) => m.userId.equals(setl.mitraId))).getSingleOrNull();
      if (mitraBal != null) {
        final double updatedBalance = mitraBal.balance + setl.amountPaid;
        await (_db.update(_db.mitraBalances)..where((m) => m.userId.equals(setl.mitraId))).write(
          MitraBalancesCompanion(
            balance: Value(updatedBalance),
            lastUpdated: Value(DateTime.now()),
          ),
        );
      }

      return setl;
    });

    // 4. Kirim pembaruan data ke antrean sinkronisasi
    final localSettlement = await _getSettlementById(settlementId);
    if (localSettlement != null) {
      // Sync setoran terupdate
      await _syncRepo.queueSync(
        tableName: 'settlements',
        recordId: settlementId.toString(),
        action: 'UPDATE',
        payload: localSettlement.toJson(),
      );

      // Sync saldo virtual terupdate
      final updatedBal = await getMitraBalance(settlement.mitraId);
      if (updatedBal != null) {
        await _syncRepo.queueSync(
          tableName: 'mitra_balances',
          recordId: settlement.mitraId.toString(),
          action: 'UPDATE',
          payload: updatedBal.toJson(),
        );
      }
    }
  }

  @override
  Future<List<SettlementModel>> getSettlementsForMitra(int mitraId) async {
    final query = _db.select(_db.settlements)
      ..where((s) => s.mitraId.equals(mitraId))
      ..orderBy([(s) => OrderingTerm.desc(s.settlementDate)]);
    final rows = await query.get();
    return rows.map((r) => _mapSettlementToModel(r)).toList();
  }

  @override
  Future<List<SettlementModel>> getAllSettlements() async {
    final query = _db.select(_db.settlements)..orderBy([(s) => OrderingTerm.desc(s.settlementDate)]);
    final rows = await query.get();
    return rows.map((r) => _mapSettlementToModel(r)).toList();
  }

  Future<SettlementModel?> _getSettlementById(int id) async {
    final row = await (_db.select(_db.settlements)..where((s) => s.id.equals(id))).getSingleOrNull();
    return row != null ? _mapSettlementToModel(row) : null;
  }

  MitraBalanceModel _mapBalanceToModel(MitraBalance row) {
    return MitraBalanceModel(
      userId: row.userId,
      balance: row.balance,
      isLimitActive: row.isLimitActive,
      maxDebtLimit: row.maxDebtLimit,
      lastUpdated: row.lastUpdated,
    );
  }

  SettlementModel _mapSettlementToModel(Settlement row) {
    return SettlementModel(
      id: row.id,
      mitraId: row.mitraId,
      adminId: row.adminId,
      amountPaid: row.amountPaid,
      settlementDate: row.settlementDate,
      status: row.status,
      receiptNumber: row.receiptNumber,
    );
  }
}
