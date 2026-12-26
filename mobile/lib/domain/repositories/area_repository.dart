import '../../data/models/models.dart';

/// Kontrak repositori untuk mengelola wilayah (area) distribusi air
abstract class AreaRepository {
  /// Mendapatkan daftar semua wilayah
  Future<List<AreaModel>> getAreas();

  /// Menambah wilayah baru
  Future<void> addArea(AreaModel area);
}
