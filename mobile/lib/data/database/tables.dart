import 'package:drift/drift.dart';

/// Tabel Users (lokal)
class Users extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 255)();
  TextColumn get username => text().withLength(min: 3, max: 100).unique()();
  TextColumn get passwordHash => text().named('password_hash')();
  IntColumn get areaId => integer().named('area_id').nullable().references(Areas, #id)();
  DateTimeColumn get createdAt =>
      dateTime().named('created_at').withDefault(currentDateAndTime)();
}

/// Tabel Roles
class Roles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get roleName =>
      text().named('role_name').withLength(min: 1, max: 50).unique()();
}

/// Tabel Penghubung User-Role (Many-to-Many)
class UserRoles extends Table {
  IntColumn get userId => integer().named('user_id').references(Users, #id)();
  IntColumn get roleId => integer().named('role_id').references(Roles, #id)();

  @override
  Set<Column> get primaryKey => {userId, roleId};
}

/// Tabel Area
class Areas extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 255)();
  TextColumn get description => text().nullable()();
}

/// Tabel Golongan Pelanggan (Customer Categories)
class CustomerCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  RealColumn get ratePerM3 => real().named('rate_per_m3')();
  RealColumn get maintenanceFee => real().named('maintenance_fee')();
  RealColumn get adminFee => real().named('admin_fee')();
  DateTimeColumn get updatedAt =>
      dateTime().named('updated_at').withDefault(currentDateAndTime)();
}

/// Tabel Pelanggan
class Customers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get userId =>
      integer().named('user_id').nullable().references(Users, #id)();
  TextColumn get customerNumber =>
      text().named('customer_number').withLength(min: 1, max: 20).unique()();
  TextColumn get name => text().withLength(min: 1, max: 255)();
  TextColumn get address => text()();
  IntColumn get areaId =>
      integer().named('area_id').references(Areas, #id)();
  IntColumn get categoryId =>
      integer().named('category_id').references(CustomerCategories, #id)();
  TextColumn get status =>
      text().withDefault(const Constant('aktif'))();
  TextColumn get phoneNumber => text().named('phone_number').nullable()();
  DateTimeColumn get createdAt =>
      dateTime().named('created_at').withDefault(currentDateAndTime)();
}

/// Tabel Pencatatan Meter
class MeterReadings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get customerId =>
      integer().named('customer_id').references(Customers, #id)();
  IntColumn get caterId =>
      integer().named('cater_id').references(Users, #id)();
  DateTimeColumn get readingDate => dateTime().named('reading_date')();
  RealColumn get previousValue => real().named('previous_value')();
  RealColumn get currentValue => real().named('current_value')();
  RealColumn get usageM3 => real().named('usage_m3')();
  TextColumn get photoUrl => text().named('photo_url').nullable()();
  TextColumn get readingStatus =>
      text().named('reading_status').withDefault(const Constant('active'))();
  BoolColumn get isSynced =>
      boolean().named('is_synced').withDefault(const Constant(false))();
  DateTimeColumn get offlineCreatedAt =>
      dateTime().named('offline_created_at').nullable()();
}

/// Tabel Tagihan
class Bills extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get customerId =>
      integer().named('customer_id').references(Customers, #id)();
  IntColumn get meterReadingId =>
      integer().named('meter_reading_id').references(MeterReadings, #id)();
  TextColumn get billPeriod =>
      text().named('bill_period').withLength(min: 7, max: 7)(); // MM-YYYY
  RealColumn get amount => real()();
  RealColumn get adminFee => real().named('admin_fee')();
  RealColumn get maintenanceFee => real().named('maintenance_fee')();
  RealColumn get totalAmount => real().named('total_amount')();
  TextColumn get status =>
      text().withDefault(const Constant('draft'))();
  DateTimeColumn get createdAt =>
      dateTime().named('created_at').withDefault(currentDateAndTime)();
}

/// Tabel Pembayaran
class Payments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get billId =>
      integer().named('bill_id').references(Bills, #id)();
  DateTimeColumn get paymentDate => dateTime().named('payment_date')();
  TextColumn get paymentMethod =>
      text().named('payment_method').withDefault(const Constant('cash'))();
  RealColumn get amountPaid => real().named('amount_paid')();
  IntColumn get receivedBy =>
      integer().named('received_by').references(Users, #id)();
  TextColumn get receiptNumber =>
      text().named('receipt_number').withLength(min: 1, max: 50).unique()();
}

/// Tabel Saldo Kas Virtual Mitra Loket
class MitraBalances extends Table {
  IntColumn get userId =>
      integer().named('user_id').references(Users, #id)();
  RealColumn get balance =>
      real().withDefault(const Constant(0.0))();
  BoolColumn get isLimitActive =>
      boolean().named('is_limit_active').withDefault(const Constant(false))();
  RealColumn get maxDebtLimit =>
      real().named('max_debt_limit').withDefault(const Constant(0.0))();
  DateTimeColumn get lastUpdated =>
      dateTime().named('last_updated').withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {userId};
}

/// Tabel Setoran Kas
class Settlements extends Table {
  IntColumn get id => integer().autoIncrement()();
  
  @ReferenceName('mitraSettlements')
  IntColumn get mitraId =>
      integer().named('mitra_id').references(Users, #id)();

  @ReferenceName('adminSettlements')
  IntColumn get adminId =>
      integer().named('admin_id').nullable().references(Users, #id)();
  RealColumn get amountPaid => real().named('amount_paid')();
  DateTimeColumn get settlementDate => dateTime().named('settlement_date')();
  TextColumn get status =>
      text().withDefault(const Constant('pending'))();
  TextColumn get receiptNumber =>
      text().named('receipt_number').nullable().unique()();
}

/// Tabel Pengaturan Sistem
class SystemSettings extends Table {
  IntColumn get id => integer().autoIncrement()();
  BoolColumn get enableOcr =>
      boolean().named('enable_ocr').withDefault(const Constant(false))();
  BoolColumn get requireMeterPhoto =>
      boolean().named('require_meter_photo').withDefault(const Constant(true))();
  BoolColumn get enableAutoBilling =>
      boolean().named('enable_auto_billing').withDefault(const Constant(false))();
  TextColumn get openPeriods =>
      text().named('open_periods').nullable()();
  DateTimeColumn get updatedAt =>
      dateTime().named('updated_at').withDefault(currentDateAndTime)();
}

/// Tabel Antrean Sinkronisasi (Hanya Lokal)
class SyncQueues extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get targetTable => text().named('table_name')();
  TextColumn get recordId => text().named('record_id')();
  TextColumn get action => text()(); // INSERT / UPDATE
  TextColumn get payload => text()(); // JSON string
  DateTimeColumn get createdAt =>
      dateTime().named('created_at').withDefault(currentDateAndTime)();
  TextColumn get status =>
      text().withDefault(const Constant('pending'))();
}
