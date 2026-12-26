import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/auth_state_provider.dart';
import '../../../core/utils/hash_util.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/models.dart';

class UserManageScreen extends ConsumerStatefulWidget {
  const UserManageScreen({super.key});

  @override
  ConsumerState<UserManageScreen> createState() => _UserManageScreenState();
}

class _UserManageScreenState extends ConsumerState<UserManageScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // State Pengguna
  List<User> _users = [];
  Map<int, List<String>> _userRolesMap = {};
  bool _isLoadingUsers = true;

  // State Pelanggan
  List<Customer> _customers = [];
  Map<int, String> _areasMap = {};
  Map<int, String> _categoriesMap = {};
  bool _isLoadingCustomers = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadUsers();
    _loadCustomers();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // --- LOGIKA PENGGUNA ---

  Future<void> _loadUsers() async {
    setState(() => _isLoadingUsers = true);
    final db = ref.read(databaseProvider);

    // Load users
    final usersList = await db.select(db.users).get();

    // Load roles for each user
    final Map<int, List<String>> userRoles = {};
    for (final u in usersList) {
      final query = db.select(db.userRoles).join([
        innerJoin(db.roles, db.roles.id.equalsExp(db.userRoles.roleId)),
      ])..where(db.userRoles.userId.equals(u.id));

      final rows = await query.get();
      userRoles[u.id] = rows.map((r) => r.readTable(db.roles).roleName).toList();
    }

    // Load areas lookup map for display
    final areasList = await db.select(db.areas).get();
    final Map<int, String> areaLookup = {for (var a in areasList) a.id: a.name};

    if (mounted) {
      setState(() {
        _users = usersList;
        _userRolesMap = userRoles;
        _areasMap = areaLookup;
        _isLoadingUsers = false;
      });
    }
  }

  Future<void> _saveUser({User? existingUser}) async {
    final db = ref.read(databaseProvider);
    final syncRepo = ref.read(syncRepositoryProvider);

    final nameController = TextEditingController(text: existingUser?.name);
    final usernameController = TextEditingController(text: existingUser?.username);
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    // Load roles list from DB
    final allRoles = await db.select(db.roles).get();
    // Load areas list for catering assignment
    final allAreas = await db.select(db.areas).get();

    // Roles selection state
    List<int> selectedRoleIds = [];
    int? selectedAreaId = existingUser?.areaId;

    if (existingUser != null) {
      final curRoles = await (db.select(db.userRoles)..where((ur) => ur.userId.equals(existingUser.id))).get();
      selectedRoleIds = curRoles.map((ur) => ur.roleId).toList();
    }

    if (mounted) {
      showDialog(
        context: context,
        builder: (context) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final isCaterSelected = selectedRoleIds.any((id) {
                final role = allRoles.firstWhere((r) => r.id == id);
                return role.roleName.toLowerCase() == 'cater';
              });

              return AlertDialog(
                title: Text(existingUser == null ? 'Tambah Pengguna' : 'Edit Pengguna'),
                content: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: nameController,
                          decoration: const InputDecoration(labelText: 'Nama Lengkap *'),
                          validator: (v) => v == null || v.trim().isEmpty ? 'Nama wajib diisi' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: usernameController,
                          decoration: const InputDecoration(labelText: 'Username *'),
                          validator: (v) => v == null || v.trim().length < 3 ? 'Username minimal 3 karakter' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: passwordController,
                          decoration: InputDecoration(
                            labelText: existingUser == null ? 'Password *' : 'Password Baru (kosongkan jika tidak diubah)',
                          ),
                          obscureText: true,
                          validator: (v) {
                            if (existingUser == null && (v == null || v.isEmpty)) {
                              return 'Password wajib diisi';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        const Text('Hak Akses / Peran *', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        ...allRoles.map((role) {
                          final isChecked = selectedRoleIds.contains(role.id);
                          return CheckboxListTile(
                            title: Text(role.roleName.toUpperCase()),
                            value: isChecked,
                            dense: true,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (val) {
                              setDialogState(() {
                                if (val == true) {
                                  selectedRoleIds.add(role.id);
                                } else {
                                  selectedRoleIds.remove(role.id);
                                }
                              });
                            },
                          );
                        }),
                        if (isCaterSelected) ...[
                          const SizedBox(height: 12),
                          const Text('Wilayah Tugas (Khusus Caterer) *', style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<int>(
                            value: selectedAreaId,
                            decoration: const InputDecoration(labelText: 'Pilih Area'),
                            items: allAreas.map((area) {
                              return DropdownMenuItem<int>(
                                value: area.id,
                                child: Text(area.name),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setDialogState(() {
                                selectedAreaId = val;
                              });
                            },
                            validator: (val) {
                              if (isCaterSelected && val == null) {
                                return 'Harap tentukan wilayah tugas caterer';
                              }
                              return null;
                            },
                          ),
                        ],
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
                      if (selectedRoleIds.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Pilih minimal 1 peran/role!'), backgroundColor: Colors.red),
                        );
                        return;
                      }

                      final name = nameController.text.trim();
                      final username = usernameController.text.trim();
                      final password = passwordController.text;

                      int userId;
                      if (existingUser == null) {
                        // Insert user
                        final passHash = HashUtil.hashPassword(password);
                        userId = await db.into(db.users).insert(
                          UsersCompanion.insert(
                            name: name,
                            username: username,
                            passwordHash: passHash,
                            areaId: Value(selectedAreaId),
                          ),
                        );

                        await syncRepo.queueSync(
                          tableName: 'users',
                          recordId: userId.toString(),
                          action: 'INSERT',
                          payload: {
                            'id': userId,
                            'name': name,
                            'username': username,
                            'password_hash': passHash,
                            'area_id': selectedAreaId,
                            'created_at': DateTime.now().toIso8601String(),
                          },
                        );
                      } else {
                        // Update user
                        userId = existingUser.id;
                        final passHash = password.isNotEmpty ? HashUtil.hashPassword(password) : existingUser.passwordHash;
                        
                        await (db.update(db.users)..where((u) => u.id.equals(userId))).write(
                          UsersCompanion(
                            name: Value(name),
                            username: Value(username),
                            passwordHash: Value(passHash),
                            areaId: Value(selectedAreaId),
                          ),
                        );

                        await syncRepo.queueSync(
                          tableName: 'users',
                          recordId: userId.toString(),
                          action: 'UPDATE',
                          payload: {
                            'id': userId,
                            'name': name,
                            'username': username,
                            'password_hash': passHash,
                            'area_id': selectedAreaId,
                          },
                        );
                      }

                      // Update user roles
                      // Delete old
                      await (db.delete(db.userRoles)..where((ur) => ur.userId.equals(userId))).go();
                      // Insert new
                      for (final roleId in selectedRoleIds) {
                        await db.into(db.userRoles).insert(
                          UserRolesCompanion.insert(userId: userId, roleId: roleId),
                        );
                      }

                      final currentUserId = ref.read(authStateProvider).user?.id;
                      if (userId == currentUserId) {
                        await ref.read(authStateProvider.notifier).refreshUserRoles();
                      }

                      if (mounted) {
                        Navigator.pop(context);
                        _loadUsers();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(existingUser == null ? 'Pengguna ditambahkan' : 'Pengguna diperbarui'),
                            backgroundColor: Colors.green,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                    child: const Text('Simpan'),
                  ),
                ],
              );
            },
          );
        },
      );
    }
  }

  Future<void> _deleteUser(User user) async {
    final db = ref.read(databaseProvider);

    // Cek jika user ini sedang login / admin default
    if (user.username == 'admin') {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 40),
          title: const Text('Tolak Aksi'),
          content: const Text('Default user "admin" tidak dapat dihapus untuk keamanan sistem.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
          ],
        ),
      );
      return;
    }

    // Cek jika user terikat dengan pelanggan (customers)
    final checkCustomers = await (db.select(db.customers)..where((c) => c.userId.equals(user.id))).get();
    if (checkCustomers.isNotEmpty) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 40),
          title: const Text('Tidak Dapat Menghapus'),
          content: Text(
            'Pengguna "${user.name}" terikat dengan ${checkCustomers.length} pelanggan.\n\n'
            'Silakan lepas keterikatan akun pelanggan terlebih dahulu.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
          ],
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Pengguna?'),
        content: Text('Apakah Anda yakin ingin menghapus pengguna "${user.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // Hapus roles
      await (db.delete(db.userRoles)..where((ur) => ur.userId.equals(user.id))).go();
      // Hapus user
      await (db.delete(db.users)..where((u) => u.id.equals(user.id))).go();

      final syncRepo = ref.read(syncRepositoryProvider);
      await syncRepo.queueSync(
        tableName: 'users',
        recordId: user.id.toString(),
        action: 'DELETE',
        payload: {'id': user.id},
      );

      _loadUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengguna berhasil dihapus'), backgroundColor: Colors.green),
        );
      }
    }
  }

  // --- LOGIKA PELANGGAN ---

  Future<void> _loadCustomers() async {
    setState(() => _isLoadingCustomers = true);
    final db = ref.read(databaseProvider);

    final list = await db.select(db.customers).get();
    final areas = await db.select(db.areas).get();
    final categories = await db.select(db.customerCategories).get();

    final Map<int, String> areaLookup = {for (var a in areas) a.id: a.name};
    final Map<int, String> catLookup = {for (var c in categories) c.id: c.name};

    if (mounted) {
      setState(() {
        _customers = list;
        _areasMap = areaLookup;
        _categoriesMap = catLookup;
        _isLoadingCustomers = false;
      });
    }
  }

  Future<void> _saveCustomer({Customer? existingCustomer}) async {
    final db = ref.read(databaseProvider);
    final custRepo = ref.read(customerRepositoryProvider);

    final nameController = TextEditingController(text: existingCustomer?.name);
    final addressController = TextEditingController(text: existingCustomer?.address);
    final phoneController = TextEditingController(text: existingCustomer?.phoneNumber);
    final numberController = TextEditingController(text: existingCustomer?.customerNumber);
    final formKey = GlobalKey<FormState>();

    final allAreas = await db.select(db.areas).get();
    final allCategories = await db.select(db.customerCategories).get();
    final allUsers = await db.select(db.users).get();

    if (allAreas.isEmpty || allCategories.isEmpty) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Data Belum Lengkap'),
            content: const Text('Harap tambahkan Area dan Golongan Tarif terlebih dahulu sebelum menambahkan pelanggan!'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
            ],
          ),
        );
      }
      return;
    }

    int? selectedAreaId = existingCustomer?.areaId ?? allAreas.first.id;
    int? selectedCategoryId = existingCustomer?.categoryId ?? allCategories.first.id;
    int? selectedUserId = existingCustomer?.userId;
    String selectedStatus = existingCustomer?.status ?? 'aktif';

    if (mounted) {
      showDialog(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(existingCustomer == null ? 'Tambah Pelanggan' : 'Edit Pelanggan'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Nama Pelanggan *'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Nama wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: numberController,
                      decoration: const InputDecoration(
                        labelText: 'No. Pelanggan (Kosongkan untuk auto-generate)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: addressController,
                      decoration: const InputDecoration(labelText: 'Alamat *'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Alamat wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: phoneController,
                      decoration: const InputDecoration(labelText: 'No. HP / WA (Opsional)'),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: selectedAreaId,
                      decoration: const InputDecoration(labelText: 'Area / Wilayah *'),
                      items: allAreas.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                      onChanged: (val) => setDialogState(() => selectedAreaId = val),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: selectedCategoryId,
                      decoration: const InputDecoration(labelText: 'Golongan Tarif *'),
                      items: allCategories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                      onChanged: (val) => setDialogState(() => selectedCategoryId = val),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int?>(
                      value: selectedUserId,
                      decoration: const InputDecoration(labelText: 'Akun Pengguna Aplikasi (Opsional)'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Tidak ditautkan')),
                        ...allUsers.map((u) => DropdownMenuItem(value: u.id, child: Text(u.name))),
                      ],
                      onChanged: (val) => setDialogState(() => selectedUserId = val),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedStatus,
                      decoration: const InputDecoration(labelText: 'Status Pelanggan'),
                      items: const [
                        DropdownMenuItem(value: 'aktif', child: Text('Aktif')),
                        DropdownMenuItem(value: 'nonaktif', child: Text('Nonaktif')),
                      ],
                      onChanged: (val) => setDialogState(() => selectedStatus = val ?? 'aktif'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
              ElevatedButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final name = nameController.text.trim();
                  final address = addressController.text.trim();
                  final phone = phoneController.text.trim();
                  String custNum = numberController.text.trim();

                  if (existingCustomer == null) {
                    final cust = CustomerModel(
                      id: 0,
                      name: name,
                      address: address,
                      customerNumber: custNum,
                      phoneNumber: phone.isNotEmpty ? phone : null,
                      areaId: selectedAreaId!,
                      categoryId: selectedCategoryId!,
                      userId: selectedUserId,
                      status: selectedStatus,
                      createdAt: DateTime.now(),
                    );
                    await custRepo.addCustomer(cust);
                  } else {
                    if (custNum.isEmpty) {
                      custNum = existingCustomer.customerNumber;
                    }
                    final cust = CustomerModel(
                      id: existingCustomer.id,
                      name: name,
                      address: address,
                      customerNumber: custNum,
                      phoneNumber: phone.isNotEmpty ? phone : null,
                      areaId: selectedAreaId!,
                      categoryId: selectedCategoryId!,
                      userId: selectedUserId,
                      status: selectedStatus,
                      createdAt: existingCustomer.createdAt,
                    );
                    await custRepo.updateCustomer(cust);
                  }

                  if (mounted) {
                    Navigator.pop(context);
                    _loadCustomers();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(existingCustomer == null ? 'Pelanggan berhasil ditambahkan' : 'Pelanggan berhasil diperbarui'),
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
        ),
      );
    }
  }

  Future<void> _deleteCustomer(Customer customer) async {
    final db = ref.read(databaseProvider);
    final syncRepo = ref.read(syncRepositoryProvider);

    // Cek jika pelanggan memiliki pencatatan meter
    final readingsCount = await (db.select(db.meterReadings)..where((m) => m.customerId.equals(customer.id))).get();
    if (readingsCount.isNotEmpty) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 40),
          title: const Text('Tidak Dapat Menghapus'),
          content: Text(
            'Pelanggan "${customer.name}" tidak dapat dihapus karena sudah memiliki ${readingsCount.length} riwayat pencatatan meter.\n\n'
            'Silakan nonaktifkan status pelanggan saja jika tidak aktif lagi.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
          ],
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Pelanggan?'),
        content: Text('Apakah Anda yakin ingin menghapus pelanggan "${customer.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await (db.delete(db.customers)..where((c) => c.id.equals(customer.id))).go();
      await syncRepo.queueSync(
        tableName: 'customers',
        recordId: customer.id.toString(),
        action: 'DELETE',
        payload: {'id': customer.id},
      );

      _loadCustomers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pelanggan berhasil dihapus'), backgroundColor: Colors.green),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Pengguna & Pelanggan'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(icon: Icon(Icons.people_outline_rounded), text: 'Pengguna Aplikasi'),
            Tab(icon: Icon(Icons.assignment_ind_outlined), text: 'Pelanggan Air'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildUsersTab(),
          _buildCustomersTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          if (_tabController.index == 0) {
            _saveUser();
          } else {
            _saveCustomer();
          }
        },
        backgroundColor: Colors.blue.shade700,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildUsersTab() {
    if (_isLoadingUsers) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_users.isEmpty) {
      return const Center(child: Text('Belum ada data pengguna aplikasi.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _users.length,
      itemBuilder: (context, index) {
        final u = _users[index];
        final roles = _userRolesMap[u.id] ?? [];
        final areaName = u.areaId != null ? _areasMap[u.areaId] ?? 'Area ${u.areaId}' : null;

        return Card(
          elevation: 1,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.green.shade50,
              child: Icon(Icons.person_rounded, color: Colors.green.shade700),
            ),
            title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('@${u.username}'),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  children: roles.map((r) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        r.toUpperCase(),
                        style: TextStyle(color: Colors.blue.shade800, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    );
                  }).toList(),
                ),
                if (areaName != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Tugas: $areaName',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 11, fontStyle: FontStyle.italic),
                  ),
                ],
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                  onPressed: () => _saveUser(existingUser: u),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                  onPressed: () => _deleteUser(u),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCustomersTab() {
    if (_isLoadingCustomers) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_customers.isEmpty) {
      return const Center(child: Text('Belum ada data pelanggan air.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _customers.length,
      itemBuilder: (context, index) {
        final c = _customers[index];
        final areaName = _areasMap[c.areaId] ?? 'Area ${c.areaId}';
        final catName = _categoriesMap[c.categoryId] ?? 'Golongan ${c.categoryId}';
        final isAktif = c.status.toLowerCase() == 'aktif';

        return Card(
          elevation: 1,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: isAktif ? Colors.blue.shade50 : Colors.red.shade50,
              child: Icon(
                isAktif ? Icons.water_drop_rounded : Icons.water_drop_outlined,
                color: isAktif ? Colors.blue.shade700 : Colors.red.shade700,
              ),
            ),
            title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No: ${c.customerNumber} • Telp: ${c.phoneNumber ?? '-'}'),
                Text('Alamat: ${c.address}'),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(6)),
                      child: Text(areaName, style: TextStyle(color: Colors.grey.shade800, fontSize: 10)),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(6)),
                      child: Text(catName, style: TextStyle(color: Colors.amber.shade800, fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isAktif ? Colors.green.shade50 : Colors.red.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        c.status.toUpperCase(),
                        style: TextStyle(
                          color: isAktif ? Colors.green.shade800 : Colors.red.shade800,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                  onPressed: () => _saveCustomer(existingCustomer: c),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                  onPressed: () => _deleteCustomer(c),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
