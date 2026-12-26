import 'package:drift/drift.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi CustomerRepository dengan dukungan penomoran otomatis & offline-first
class CustomerRepositoryImpl implements CustomerRepository {
  final AppDatabase _db;
  final SyncRepository _syncRepo;

  CustomerRepositoryImpl(this._db, this._syncRepo);

  @override
  Future<List<CustomerModel>> getCustomersByArea(int areaId) async {
    final query = _db.select(_db.customers)..where((c) => c.areaId.equals(areaId));
    final rows = await query.get();
    return rows.map((r) => _mapToModel(r)).toList();
  }

  @override
  Future<CustomerModel?> getCustomerById(int id) async {
    final row = await (_db.select(_db.customers)..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  @override
  Future<String> generateNextCustomerNumber() async {
    // Cari nomor pelanggan numerik tertinggi di database lokal
    final query = _db.select(_db.customers);
    final rows = await query.get();
    if (rows.isEmpty) {
      return '100001';
    }

    int maxNum = 100000;
    for (final row in rows) {
      final numVal = int.tryParse(row.customerNumber);
      if (numVal != null && numVal > maxNum) {
        maxNum = numVal;
      }
    }
    return (maxNum + 1).toString();
  }

  @override
  Future<void> addCustomer(CustomerModel customer) async {
    String custNum = customer.customerNumber;
    if (custNum.trim().isEmpty) {
      custNum = await generateNextCustomerNumber();
    }

    // Insert ke SQLite lokal
    final insertedId = await _db.into(_db.customers).insert(
          CustomersCompanion.insert(
            userId: Value(customer.userId),
            customerNumber: custNum,
            name: customer.name,
            address: customer.address,
            areaId: customer.areaId,
            categoryId: customer.categoryId,
            status: Value(customer.status),
            phoneNumber: Value(customer.phoneNumber),
            createdAt: Value(customer.createdAt ?? DateTime.now()),
          ),
        );

    // Ambil record yang baru saja diinsert untuk dikirim ke antrean sinkronisasi
    final localCustomer = await getCustomerById(insertedId);
    if (localCustomer != null) {
      await _syncRepo.queueSync(
        tableName: 'customers',
        recordId: insertedId.toString(),
        action: 'INSERT',
        payload: localCustomer.toJson(),
      );
    }
  }

  @override
  Future<void> updateCustomer(CustomerModel customer) async {
    await (_db.update(_db.customers)..where((c) => c.id.equals(customer.id))).write(
      CustomersCompanion(
        userId: Value(customer.userId),
        name: Value(customer.name),
        address: Value(customer.address),
        areaId: Value(customer.areaId),
        categoryId: Value(customer.categoryId),
        status: Value(customer.status),
        phoneNumber: Value(customer.phoneNumber),
      ),
    );

    // Dapatkan data terbaru pasca update untuk antrean sinkronisasi
    final updatedCustomer = await getCustomerById(customer.id);
    if (updatedCustomer != null) {
      await _syncRepo.queueSync(
        tableName: 'customers',
        recordId: customer.id.toString(),
        action: 'UPDATE',
        payload: updatedCustomer.toJson(),
      );
    }
  }

  CustomerModel _mapToModel(Customer row) {
    return CustomerModel(
      id: row.id,
      userId: row.userId,
      customerNumber: row.customerNumber,
      name: row.name,
      address: row.address,
      areaId: row.areaId,
      categoryId: row.categoryId,
      status: row.status,
      phoneNumber: row.phoneNumber,
      createdAt: row.createdAt,
    );
  }
}
