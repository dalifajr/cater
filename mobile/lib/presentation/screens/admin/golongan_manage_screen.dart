import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:drift/drift.dart' hide Column;
import '../../../core/providers/database_provider.dart';
import '../../../data/database/app_database.dart';

class GolonganManageScreen extends ConsumerStatefulWidget {
  const GolonganManageScreen({super.key});

  @override
  ConsumerState<GolonganManageScreen> createState() => _GolonganManageScreenState();
}

class _GolonganManageScreenState extends ConsumerState<GolonganManageScreen> {
  List<CustomerCategory> _categories = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() => _isLoading = true);
    final db = ref.read(databaseProvider);
    final list = await db.select(db.customerCategories).get();
    if (mounted) {
      setState(() {
        _categories = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveCategory({CustomerCategory? existingCategory}) async {
    final nameController = TextEditingController(text: existingCategory?.name);
    final rateController = TextEditingController(
        text: existingCategory != null ? existingCategory.ratePerM3.toStringAsFixed(0) : '');
    final adminController = TextEditingController(
        text: existingCategory != null ? existingCategory.adminFee.toStringAsFixed(0) : '');
    final maintController = TextEditingController(
        text: existingCategory != null ? existingCategory.maintenanceFee.toStringAsFixed(0) : '');
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existingCategory == null ? 'Tambah Golongan Tarif' : 'Edit Golongan Tarif'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Nama Golongan * (misal: Rumah Tangga)'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Nama golongan wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: rateController,
                  decoration: const InputDecoration(labelText: 'Tarif per m³ (Rp) *'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Tarif wajib diisi';
                    if (double.tryParse(v) == null) return 'Harus berupa angka';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: adminController,
                  decoration: const InputDecoration(labelText: 'Biaya Administrasi bulanan (Rp) *'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Biaya admin wajib diisi';
                    if (double.tryParse(v) == null) return 'Harus berupa angka';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: maintController,
                  decoration: const InputDecoration(labelText: 'Biaya Pemeliharaan bulanan (Rp) *'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Biaya pemeliharaan wajib diisi';
                    if (double.tryParse(v) == null) return 'Harus berupa angka';
                    return null;
                  },
                ),
              ],
            ),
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
              final rate = double.parse(rateController.text);
              final admin = double.parse(adminController.text);
              final maint = double.parse(maintController.text);

              if (existingCategory == null) {
                // Insert
                final newId = await db.into(db.customerCategories).insert(
                  CustomerCategoriesCompanion.insert(
                    name: name,
                    ratePerM3: rate,
                    adminFee: admin,
                    maintenanceFee: maint,
                    updatedAt: Value(DateTime.now()),
                  ),
                );

                await syncRepo.queueSync(
                  tableName: 'customer_categories',
                  recordId: newId.toString(),
                  action: 'INSERT',
                  payload: {
                    'id': newId,
                    'name': name,
                    'rate_per_m3': rate,
                    'admin_fee': admin,
                    'maintenance_fee': maint,
                    'updated_at': DateTime.now().toIso8601String(),
                  },
                );
              } else {
                // Update
                await (db.update(db.customerCategories)..where((c) => c.id.equals(existingCategory.id))).write(
                  CustomerCategoriesCompanion(
                    name: Value(name),
                    ratePerM3: Value(rate),
                    adminFee: Value(admin),
                    maintenanceFee: Value(maint),
                    updatedAt: Value(DateTime.now()),
                  ),
                );

                await syncRepo.queueSync(
                  tableName: 'customer_categories',
                  recordId: existingCategory.id.toString(),
                  action: 'UPDATE',
                  payload: {
                    'id': existingCategory.id,
                    'name': name,
                    'rate_per_m3': rate,
                    'admin_fee': admin,
                    'maintenance_fee': maint,
                    'updated_at': DateTime.now().toIso8601String(),
                  },
                );
              }

              if (mounted) {
                Navigator.pop(context);
                _loadCategories();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(existingCategory == null
                        ? 'Golongan tarif berhasil ditambahkan'
                        : 'Golongan tarif berhasil diperbarui'),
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

  Future<void> _deleteCategory(CustomerCategory category) async {
    final db = ref.read(databaseProvider);

    // Cek relasi pelanggan
    final count = await (db.select(db.customers)..where((c) => c.categoryId.equals(category.id))).get();
    if (count.isNotEmpty) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            icon: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 40),
            title: const Text('Tidak Dapat Menghapus'),
            content: Text(
              'Golongan tarif "${category.name}" tidak dapat dihapus karena masih digunakan oleh ${count.length} pelanggan.\n\n'
              'Silakan ubah golongan tarif pelanggan tersebut terlebih dahulu.',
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
        title: const Text('Hapus Golongan Tarif?'),
        content: Text('Apakah Anda yakin ingin menghapus golongan tarif "${category.name}"? Tindakan ini bersifat permanen.'),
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
      await (db.delete(db.customerCategories)..where((c) => c.id.equals(category.id))).go();
      final syncRepo = ref.read(syncRepositoryProvider);
      await syncRepo.queueSync(
        tableName: 'customer_categories',
        recordId: category.id.toString(),
        action: 'DELETE',
        payload: {'id': category.id},
      );

      _loadCategories();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Golongan tarif berhasil dihapus'),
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
    final currencyFormatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Golongan Tarif'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _categories.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.layers_clear_rounded, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text('Belum ada data golongan tarif.', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: () => _saveCategory(),
                        icon: const Icon(Icons.add),
                        label: const Text('Tambah Golongan Pertama'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _categories.length,
                  itemBuilder: (context, index) {
                    final cat = _categories[index];
                    return Card(
                      elevation: 1,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.amber.shade50,
                            child: Icon(Icons.payments_rounded, color: Colors.amber.shade800),
                          ),
                          title: Text(cat.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Text(
                              'Tarif Air: ${currencyFormatter.format(cat.ratePerM3)}/m³\n'
                              'Admin: ${currencyFormatter.format(cat.adminFee)} • Pemeliharaan: ${currencyFormatter.format(cat.maintenanceFee)}',
                              style: const TextStyle(height: 1.3),
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                                onPressed: () => _saveCategory(existingCategory: cat),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                                onPressed: () => _deleteCategory(cat),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _saveCategory(),
        backgroundColor: Colors.blue.shade700,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }
}
