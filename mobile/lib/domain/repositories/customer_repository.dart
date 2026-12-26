import '../../data/models/models.dart';

/// Kontrak repositori untuk mengelola data pelanggan (offline-first)
abstract class CustomerRepository {
  /// Mendapatkan daftar pelanggan berdasarkan wilayah (area)
  Future<List<CustomerModel>> getCustomersByArea(int areaId);

  /// Mendapatkan detail pelanggan berdasarkan ID
  Future<CustomerModel?> getCustomerById(int id);

  /// Menambah pelanggan baru (jika customerNumber kosong, akan digenerate otomatis)
  Future<void> addCustomer(CustomerModel customer);

  /// Memperbarui data pelanggan
  Future<void> updateCustomer(CustomerModel customer);

  /// Menghasilkan nomor pelanggan unik (murni angka) secara berurutan
  Future<String> generateNextCustomerNumber();
}
