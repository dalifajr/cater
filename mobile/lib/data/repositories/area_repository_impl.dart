import 'package:drift/drift.dart';
import '../../domain/repositories/area_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../database/app_database.dart';
import '../models/models.dart';

/// Implementasi AreaRepository untuk manajemen wilayah operasional
class AreaRepositoryImpl implements AreaRepository {
  final AppDatabase _db;
  final SyncRepository _syncRepo;

  AreaRepositoryImpl(this._db, this._syncRepo);

  @override
  Future<List<AreaModel>> getAreas() async {
    final rows = await _db.select(_db.areas).get();
    return rows.map((r) => _mapToModel(r)).toList();
  }

  @override
  Future<void> addArea(AreaModel area) async {
    final insertedId = await _db.into(_db.areas).insert(
          AreasCompanion.insert(
            name: area.name,
            description: Value(area.description),
          ),
        );

    final localArea = await _getAreaById(insertedId);
    if (localArea != null) {
      await _syncRepo.queueSync(
        tableName: 'areas',
        recordId: insertedId.toString(),
        action: 'INSERT',
        payload: localArea.toJson(),
      );
    }
  }

  Future<AreaModel?> _getAreaById(int id) async {
    final row = await (_db.select(_db.areas)..where((a) => a.id.equals(id))).getSingleOrNull();
    return row != null ? _mapToModel(row) : null;
  }

  AreaModel _mapToModel(Area row) {
    return AreaModel(
      id: row.id,
      name: row.name,
      description: row.description,
    );
  }
}
