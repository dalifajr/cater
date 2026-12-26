import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import '../../../core/providers/database_provider.dart';
import '../../../data/database/app_database.dart';

class AreaManageScreen extends ConsumerStatefulWidget {
  const AreaManageScreen({super.key});

  @override
  ConsumerState<AreaManageScreen> createState() => _AreaManageScreenState();
}

class _AreaManageScreenState extends ConsumerState<AreaManageScreen> {
  List<Area> _areas = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAreas();
  }

  Future<void> _loadAreas() async {
    setState(() => _isLoading = true);
    final db = ref.read(databaseProvider);
    final list = await db.select(db.areas).get();
    if (mounted) {
      setState(() {
        _areas = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveArea({Area? existingArea}) async {
    final nameController = TextEditingController(text: existingArea?.name);
    final descController = TextEditingController(text: existingArea?.description);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existingArea == null ? 'Tambah Wilayah / Area' : 'Edit Wilayah / Area'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Nama Area *'),
                validator: (v) => v == null || v.trim().isEmpty ? 'Nama area wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: descController,
                decoration: const InputDecoration(labelText: 'Deskripsi / Keterangan'),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final db = ref.read(databaseProvider);
              final syncRepo = ref.read(syncRepositoryProvider);

              final name = nameController.text.trim();
              final desc = descController.text.trim();

              if (existingArea == null) {
                // Insert
                final newId = await db.into(db.areas).insert(
                  AreasCompanion.insert(
                    name: name,
                    description: desc.isNotEmpty ? Value(desc) : const Value.absent(),
                  ),
                );

                await syncRepo.queueSync(
                  tableName: 'areas',
                  recordId: newId.toString(),
                  action: 'INSERT',
                  payload: {'id': newId, 'name': name, 'description': desc},
                );
              } else {
                // Update
                await (db.update(db.areas)..where((a) => a.id.equals(existingArea.id))).write(
                  AreasCompanion(
                    name: Value(name),
                    description: Value(desc.isNotEmpty ? desc : null),
                  ),
                );

                await syncRepo.queueSync(
                  tableName: 'areas',
                  recordId: existingArea.id.toString(),
                  action: 'UPDATE',
                  payload: {'id': existingArea.id, 'name': name, 'description': desc},
                );
              }

              if (mounted) {
                Navigator.pop(context);
                _loadAreas();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(existingArea == null ? 'Area berhasil ditambahkan' : 'Area berhasil diperbarui'),
                    backgroundColor: Colors.green,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteArea(Area area) async {
    final db = ref.read(databaseProvider);

    // Cek relasi pelanggan
    final countCustomers = await (db.select(db.customers)..where((c) => c.areaId.equals(area.id))).get();
    if (countCustomers.isNotEmpty) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            icon: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 40),
            title: const Text('Tidak Dapat Menghapus'),
            content: Text(
              'Area "${area.name}" tidak dapat dihapus karena masih digunakan oleh ${countCustomers.length} pelanggan.\n\n'
              'Silakan pindahkan pelanggan tersebut ke area lain terlebih dahulu.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Mengerti'),
              ),
            ],
          ),
        );
      }
      return;
    }

    // Cek relasi petugas (caterer)
    final countUsers = await (db.select(db.users)..where((u) => u.areaId.equals(area.id))).get();
    if (countUsers.isNotEmpty) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            icon: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 40),
            title: const Text('Tidak Dapat Menghapus'),
            content: Text(
              'Area "${area.name}" tidak dapat dihapus karena ditugaskan kepada petugas:\n'
              '${countUsers.map((u) => u.name).join(", ")}.\n\n'
              'Silakan ubah area tugas petugas terlebih dahulu.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Mengerti'),
              ),
            ],
          ),
        );
      }
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Area?'),
        content: Text('Apakah Anda yakin ingin menghapus area "${area.name}"? Tindakan ini bersifat permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await (db.delete(db.areas)..where((a) => a.id.equals(area.id))).go();
      final syncRepo = ref.read(syncRepositoryProvider);
      await syncRepo.queueSync(
        tableName: 'areas',
        recordId: area.id.toString(),
        action: 'DELETE',
        payload: {'id': area.id},
      );

      _loadAreas();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Area berhasil dihapus'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Area / Wilayah'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _areas.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.map_rounded, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text('Belum ada data area.', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: () => _saveArea(),
                        icon: const Icon(Icons.add),
                        label: const Text('Tambah Area Pertama'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _areas.length,
                  itemBuilder: (context, index) {
                    final area = _areas[index];
                    return Card(
                      elevation: 1,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.blue.shade50,
                          child: Icon(Icons.location_on_rounded, color: Colors.blue.shade700),
                        ),
                        title: Text(area.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(area.description ?? 'Tidak ada deskripsi'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                              onPressed: () => _saveArea(existingArea: area),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                              onPressed: () => _deleteArea(area),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _saveArea(),
        backgroundColor: Colors.blue.shade700,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }
}
