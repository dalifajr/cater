import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/billing_calculator.dart';
import '../../../core/services/file_export_helper.dart';
import '../../../core/theme/m3_theme.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/role_charts.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../providers/cater_providers.dart';

/// 1. Kelola Master Pelanggan (CRUD + Auto ID 6 Digit + Filter Tanggal Bergabung)
class AdminPelangganScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const AdminPelangganScreen({super.key, this.embedded = false});

  @override
  ConsumerState<AdminPelangganScreen> createState() =>
      _AdminPelangganScreenState();
}

class _AdminPelangganScreenState extends ConsumerState<AdminPelangganScreen> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  int _total = 0;
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _jalurs = const [];
  List<Map<String, dynamic>> _golongans = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/admin/pelanggan',
            queryParameters: _searchCtrl.text.trim().isNotEmpty
                ? {'q': _searchCtrl.text.trim()}
                : null,
          );
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _total = (data['total'] as num? ?? 0).toInt();
        _items = _mapList(data['items']);
        _jalurs = _mapList(data['jalurs']);
        _golongans = _mapList(data['golongans']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) => ((raw as List?) ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  Future<void> _openCreateDialog() async {
    if (_jalurs.isEmpty || _golongans.isEmpty) return;
    int jalurId = (_jalurs.first['id'] as num).toInt();
    int golId = (_golongans.first['id'] as num).toInt();
    final namaCtrl = TextEditingController();
    final alamatCtrl = TextEditingController();
    final telpCtrl = TextEditingController();
    final stanCtrl = TextEditingController(text: '0');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Tambah Pelanggan Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: jalurId,
                  decoration: const InputDecoration(labelText: 'Jalur Operasional'),
                  items: _jalurs
                      .map((j) => DropdownMenuItem(
                            value: (j['id'] as num).toInt(),
                            child: Text('${j['kode_jalur']} - ${j['nama_jalur']}'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setD(() => jalurId = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: golId,
                  decoration: const InputDecoration(labelText: 'Golongan Tarif'),
                  items: _golongans
                      .map((g) => DropdownMenuItem(
                            value: (g['id'] as num).toInt(),
                            child: Text(g['nama_golongan'].toString()),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setD(() => golId = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: namaCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: alamatCtrl,
                  decoration: const InputDecoration(labelText: 'Alamat Lengkap'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: telpCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Nomor WhatsApp / Telepon'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: stanCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Stan Awal Meter (m³)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                if (namaCtrl.text.trim().isEmpty || alamatCtrl.text.trim().isEmpty) {
                  AppToast.warning(ctx, 'Nama dan alamat wajib diisi.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Simpan (Auto ID 6 Digit)'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/pelanggan',
        data: {
          'jalur_id': jalurId,
          'golongan_id': golId,
          'nama_lengkap': namaCtrl.text.trim(),
          'alamat': alamatCtrl.text.trim(),
          'nomor_telepon': telpCtrl.text.trim(),
          'stan_awal': int.tryParse(stanCtrl.text.trim()) ?? 0,
        },
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Pelanggan ditambahkan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Master Pelanggan',
      subtitle: '$_total pelanggan terdaftar',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.person_add_alt_1_rounded,
          tooltip: 'Tambah Pelanggan',
          onPressed: _openCreateDialog,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      headerContent: TextField(
        controller: _searchCtrl,
        onSubmitted: (_) => _load(),
        decoration: InputDecoration(
          hintText: 'Cari ID 6 digit, nama, atau alamat...',
          filled: true,
          fillColor: scheme.surfaceContainerLowest,
          prefixIcon: const Icon(Icons.search_rounded),
          isDense: true,
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _items.length,
                itemBuilder: (context, idx) {
                  final p = _items[idx];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        '${p['nomor_id_pelanggan']} • ${p['nama_lengkap']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${p['nama_jalur']} • ${p['nama_golongan']} • Gabung: ${p['tanggal_bergabung'] ?? '-'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.8),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/admin/pelanggan/${p['id']}'),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// Detail Pelanggan Admin (Grafik Air + Edit / Hapus)
class AdminPelangganDetailScreen extends ConsumerStatefulWidget {
  final int pelangganId;

  const AdminPelangganDetailScreen({super.key, required this.pelangganId});

  @override
  ConsumerState<AdminPelangganDetailScreen> createState() =>
      _AdminPelangganDetailScreenState();
}

class _AdminPelangganDetailScreenState
    extends ConsumerState<AdminPelangganDetailScreen> {
  bool _loading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .getJson('/api/v1/admin/pelanggan/${widget.pelangganId}');
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(res['data'] as Map);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = _data?['pelanggan'] is Map
        ? Map<String, dynamic>.from(_data!['pelanggan'] as Map)
        : <String, dynamic>{};
    final usage = ((_data?['usage_chart'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final tagihan = ((_data?['tagihan'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return SkyHorizonPageShell(
      title: p.isNotEmpty ? (p['nama_lengkap'] ?? 'Detail Pelanggan').toString() : 'Detail Pelanggan',
      subtitle: p.isNotEmpty ? 'ID ${p['nomor_id_pelanggan']} • ${p['nama_jalur'] ?? '-'}' : null,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  SkyKeyValueCard(
                    title: 'Informasi Pelanggan',
                    trailing: SkyStatusPill(status: p['status']?.toString()),
                    items: [
                      SkyKeyValueItem(
                        label: 'ID Pelanggan',
                        value: (p['nomor_id_pelanggan'] ?? '-').toString(),
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Nama Lengkap',
                        value: (p['nama_lengkap'] ?? '-').toString(),
                      ),
                      SkyKeyValueItem(
                        label: 'Alamat',
                        value: (p['alamat'] ?? '-').toString(),
                      ),
                      SkyKeyValueItem(
                        label: 'Nomor Telepon',
                        value: (p['nomor_telepon'] ?? '-').toString(),
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Jalur / Golongan',
                        value: '${p['nama_jalur'] ?? '-'} • ${p['nama_golongan'] ?? '-'}',
                      ),
                      SkyKeyValueItem(
                        label: 'Stan Awal',
                        value: '${p['stan_awal'] ?? 0} m³',
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Tanggal Bergabung',
                        value: (p['tanggal_bergabung'] ?? '-').toString(),
                      ),
                    ],
                  ),
                  if (usage.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Grafik Pemakaian Air (m³)',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 10),
                            WaterBarChart(
                              labels: usage.map((u) => u['periode'].toString()).toList(),
                              values: usage
                                  .map((u) => (u['pemakaian_m3'] as num? ?? 0).toInt())
                                  .toList(),
                              unitSuffix: 'm³',
                              height: 150,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (tagihan.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'Riwayat Pencatatan & Tagihan',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    ...tagihan.map((t) {
                      final resolvedPhoto = ref
                          .read(apiClientProvider)
                          .resolveMediaUrl(t['photo_url']?.toString());
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      BillingCalculator.formatPeriode(t['periode'].toString()),
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  SkyStatusPill(status: t['status']?.toString()),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Pemakaian ${t['pemakaian_m3'] ?? 0} m³',
                                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                                    ),
                                  ),
                                  Text(
                                    BillingCalculator.formatRupiah(
                                      (t['total_tagihan'] as num? ?? 0).toInt(),
                                    ),
                                    style: M3Theme.monoStyle(
                                      context,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                              if (resolvedPhoto != null) ...[
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: () => SkyPhotoLightbox.show(
                                    context,
                                    imageUrl: resolvedPhoto,
                                    title: 'Foto Meter • ${BillingCalculator.formatPeriode(t['periode'].toString(), includeCode: false)}',
                                    subtitle: '${p['nomor_id_pelanggan']} • ${p['nama_lengkap']}',
                                  ),
                                  icon: const Icon(Icons.photo_camera_outlined, size: 16),
                                  label: const Text('Lihat Foto Meter'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
    );
  }
}

/// 2. Manajemen Pengguna & MULTI-ROLE (Ceklis 1 atau Lebih Peran per Akun, misal Gunadi = Pimpinan + Bendahara)
class AdminUsersScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const AdminUsersScreen({super.key, this.embedded = false});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _users = const [];
  List<Map<String, dynamic>> _roles = const [];
  List<Map<String, dynamic>> _jalurs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/users');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _users = _mapList(data['users']);
        _roles = _mapList(data['roles']);
        _jalurs = _mapList(data['jalurs']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) => ((raw as List?) ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  Future<void> _openUserDialog({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final userCtrl = TextEditingController(text: existing?['username']?.toString() ?? '');
    final emailCtrl = TextEditingController(text: existing?['email']?.toString() ?? '');
    final passCtrl = TextEditingController();
    final selectedRoleIds = <int>{
      if (existing != null)
        ...((existing['role_ids'] as List?) ?? const []).map((e) => (e as num).toInt())
      else if (_roles.isNotEmpty)
        (_roles.first['id'] as num).toInt(),
    };
    bool isActive = existing?['is_active'] != false;
    int? initialJalurId;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isEdit ? 'Edit Akun & Multi-Role' : 'Tambah Akun Pengurus'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(labelText: 'Username Login'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: isEdit ? 'Kata Sandi Baru (kosongkan jika tetap)' : 'Kata Sandi (min 8 karakter)',
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Pilih Peran (bisa lebih dari 1 untuk Multi-Role):',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _roles.map((r) {
                    final rId = (r['id'] as num).toInt();
                    final selected = selectedRoleIds.contains(rId);
                    return FilterChip(
                      label: Text((r['label'] ?? r['name']).toString(), style: const TextStyle(fontSize: 11.5)),
                      selected: selected,
                      onSelected: (v) {
                        setD(() {
                          if (v) {
                            selectedRoleIds.add(rId);
                          } else if (selectedRoleIds.length > 1) {
                            selectedRoleIds.remove(rId);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                if (!isEdit && _jalurs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: initialJalurId,
                    decoration: const InputDecoration(labelText: 'Jalur Awal (opsional jika Cater)'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Belum Ditugaskan')),
                      ..._jalurs.map((j) => DropdownMenuItem(
                            value: (j['id'] as num).toInt(),
                            child: Text('${j['kode_jalur']} - ${j['nama_jalur']}'),
                          )),
                    ],
                    onChanged: (v) => setD(() => initialJalurId = v),
                  ),
                ],
                if (isEdit) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Status Akun Aktif'),
                    value: isActive,
                    onChanged: (v) => setD(() => isActive = v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty || userCtrl.text.trim().isEmpty) {
                  AppToast.warning(ctx, 'Nama dan username wajib diisi.');
                  return;
                }
                if (selectedRoleIds.isEmpty) {
                  AppToast.warning(ctx, 'Pilih minimal 1 peran.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final body = <String, dynamic>{
        'name': nameCtrl.text.trim(),
        'username': userCtrl.text.trim(),
        'email': emailCtrl.text.trim(),
        'role_ids': selectedRoleIds.toList(),
        'is_active': isActive,
        if (passCtrl.text.isNotEmpty) 'password': passCtrl.text,
        if (!isEdit && initialJalurId != null) 'jalur_id': initialJalurId,
      };
      final res = isEdit
          ? await ref
              .read(apiClientProvider)
              .putJson('/api/v1/admin/users/${existing['id']}', data: body)
          : await ref.read(apiClientProvider).postJson('/api/v1/admin/users', data: body);
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Akun disimpan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Pengguna & Multi-Role',
      subtitle: '${_users.length} akun pengurus aktif & nonaktif',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.person_add_alt_1_rounded,
          tooltip: 'Tambah Akun Pengurus',
          onPressed: () => _openUserDialog(),
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _users.length,
                itemBuilder: (context, idx) {
                  final u = _users[idx];
                  final roles = ((u['role_labels'] as List?) ?? const [])
                      .map((e) => e.toString())
                      .toList();
                  final active = u['is_active'] == true;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${u['name']} (@${u['username']})',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      (u['email'] ?? '-').toString(),
                                      style: TextStyle(
                                        fontSize: 11.8,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Edit & Atur Multi-Role',
                                onPressed: () => _openUserDialog(existing: u),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ...roles.map((r) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      r,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onPrimaryContainer,
                                      ),
                                    ),
                                  )),
                              SkyStatusPill(status: active ? 'aktif' : 'nonaktif'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// 3. Kelola Periode Pencatatan
class AdminPeriodeScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const AdminPeriodeScreen({super.key, this.embedded = false});

  @override
  ConsumerState<AdminPeriodeScreen> createState() => _AdminPeriodeScreenState();
}

class _AdminPeriodeScreenState extends ConsumerState<AdminPeriodeScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/periode');
      if (!mounted) return;
      setState(() {
        _items = ((res['data'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _createPeriode() async {
    final now = DateTime.now();
    final ctrl = TextEditingController(
      text: '${now.year}-${now.month.toString().padLeft(2, '0')}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buka Periode Pencatatan Baru'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Format YYYY-MM (contoh: 2027-02)',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Buat')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/periode',
        data: {'periode': ctrl.text.trim(), 'set_aktif': true},
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Periode dibuat.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _action(String path) async {
    try {
      final res = await ref.read(apiClientProvider).postJson(path);
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Berhasil.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SkyHorizonPageShell(
      title: 'Periode Pencatatan',
      subtitle: 'Buka, tutup, dan tetapkan periode aktif',
      embedded: widget.embedded,
      actions: [
        SkyHeaderIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Buat Periode Baru',
          onPressed: _createPeriode,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: _items.length,
                itemBuilder: (context, idx) {
                  final p = _items[idx];
                  final isAktif = p['is_aktif'] == true;
                  final isOpen = p['is_open'] == true;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  BillingCalculator.formatPeriode(p['periode'].toString()),
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              if (isAktif) ...[
                                const SkyStatusPill(status: 'aktif', labelOverride: 'Periode Aktif'),
                                const SizedBox(width: 6),
                              ],
                              SkyStatusPill(status: p['status']?.toString()),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Tercatat: ${p['tercatat_count']} pelanggan',
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (!isAktif)
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        _action('/api/v1/admin/periode/${p['id']}/activate'),
                                    child: const Text('Jadikan Aktif'),
                                  ),
                                ),
                              if (!isAktif) const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.tonal(
                                  onPressed: () =>
                                      _action('/api/v1/admin/periode/${p['id']}/toggle'),
                                  child: Text(isOpen ? 'Tutup Periode' : 'Buka Kembali'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// 4. Kelola Jalur & Penugasan Cater
class AdminJalurScreen extends ConsumerStatefulWidget {
  const AdminJalurScreen({super.key});

  @override
  ConsumerState<AdminJalurScreen> createState() => _AdminJalurScreenState();
}

class _AdminJalurScreenState extends ConsumerState<AdminJalurScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _jalurs = const [];
  List<Map<String, dynamic>> _caters = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/jalur');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _jalurs = ((data['jalurs'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _caters = ((data['caters'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _assignCater(Map<String, dynamic> jalur) async {
    if (_caters.isEmpty) {
      AppToast.warning(context, 'Belum ada pengguna dengan peran Cater.');
      return;
    }
    int selectedId = (jalur['cater_id'] as num?)?.toInt() ?? (_caters.first['id'] as num).toInt();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Tugaskan Cater • ${jalur['nama_jalur']}'),
          content: DropdownButtonFormField<int>(
            initialValue: _caters.any((c) => (c['id'] as num).toInt() == selectedId)
                ? selectedId
                : (_caters.first['id'] as num).toInt(),
            items: _caters
                .map((c) => DropdownMenuItem(
                      value: (c['id'] as num).toInt(),
                      child: Text('${c['name']} (@${c['username']})'),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) setD(() => selectedId = v);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tugaskan')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/jalur/${jalur['id']}/assign',
        data: {'user_id': selectedId},
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Penugasan disimpan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return SkyHorizonPageShell(
      title: 'Jalur & Penugasan Cater',
      subtitle: '${_jalurs.length} jalur operasional aktif',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: _jalurs.length,
                itemBuilder: (context, idx) {
                  final j = _jalurs[idx];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(
                        'Jalur ${j['kode_jalur']} • ${j['nama_jalur']}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '${j['pelanggan_count']} pelanggan • Petugas: ${j['cater_name'] ?? "Belum ditugaskan"}',
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () => _assignCater(j),
                        child: const Text('Atur Cater'),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// 5. Usulan Tarif Admin
class AdminTarifScreen extends ConsumerStatefulWidget {
  const AdminTarifScreen({super.key});

  @override
  ConsumerState<AdminTarifScreen> createState() => _AdminTarifScreenState();
}

class _AdminTarifScreenState extends ConsumerState<AdminTarifScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _tarifs = const [];
  List<Map<String, dynamic>> _golongans = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/tarif');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _tarifs = ((data['tarifs'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _golongans = ((data['golongans'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _proposeDialog() async {
    if (_golongans.isEmpty) return;
    int golId = (_golongans.first['id'] as num).toInt();
    final tarifCtrl = TextEditingController(text: '3000');
    final abodemenCtrl = TextEditingController(text: '5000');
    final noteCtrl = TextEditingController();
    final nextMonth = DateTime.now().add(const Duration(days: 30));
    final dateStr =
        '${nextMonth.year}-${nextMonth.month.toString().padLeft(2, '0')}-01';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Ajukan Usulan Tarif Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: golId,
                  decoration: const InputDecoration(labelText: 'Golongan'),
                  items: _golongans
                      .map((g) => DropdownMenuItem(
                            value: (g['id'] as num).toInt(),
                            child: Text(g['nama_golongan'].toString()),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setD(() => golId = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tarifCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tarif per m³ (Rp)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: abodemenCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Abodemen Tetap (Rp)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Catatan Usulan'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ajukan ke Pimpinan')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/tarif/propose',
        data: {
          'golongan_id': golId,
          'tarif_per_m3': int.tryParse(tarifCtrl.text.trim()) ?? 2500,
          'biaya_abodemen': int.tryParse(abodemenCtrl.text.trim()) ?? 5000,
          'berlaku_mulai': dateStr,
          'catatan_persetujuan': noteCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Usulan tarif dikirim.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return SkyHorizonPageShell(
      title: 'Usulan Versi Tarif',
      subtitle: 'Ajukan pembaruan tarif golongan ke Pimpinan',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Ajukan Tarif Baru',
          onPressed: _proposeDialog,
        ),
        const SizedBox(width: 6),
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: _tarifs.length,
                itemBuilder: (context, idx) {
                  final t = _tarifs[idx];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${t['nama_golongan']} • v${t['nomor_versi']}',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              SkyStatusPill(status: t['status']?.toString()),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${BillingCalculator.formatRupiah((t['tarif_per_m3'] as num).toInt())}/m³ • Abodemen ${BillingCalculator.formatRupiah((t['biaya_abodemen'] as num).toInt())}',
                            style: TextStyle(
                              fontSize: 12.2,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// 6. Tinjau Laporan Salah Catat (Verifikasi Admin -> Teruskan ke Pimpinan)
class AdminKoreksiScreen extends ConsumerStatefulWidget {
  const AdminKoreksiScreen({super.key});

  @override
  ConsumerState<AdminKoreksiScreen> createState() => _AdminKoreksiScreenState();
}

class _AdminKoreksiScreenState extends ConsumerState<AdminKoreksiScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/koreksi');
      if (!mounted) return;
      setState(() {
        _items = ((res['data'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _forward(Map<String, dynamic> k, String aksi) async {
    final reading = k['reading'] is Map
        ? Map<String, dynamic>.from(k['reading'] as Map)
        : <String, dynamic>{};
    final stanCtrl = TextEditingController(
      text: ((k['nilai_sesudah'] is Map ? k['nilai_sesudah']['stan_kini_usulan'] : null) ??
              reading['stan_kini'] ??
              '')
          .toString(),
    );
    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(aksi == 'koreksi' ? 'Teruskan Rekomendasi Koreksi' : 'Teruskan Rekomendasi Tolak'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (aksi == 'koreksi')
              TextField(
                controller: stanCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Rekomendasi Stan Kini Baru (m³)'),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Catatan Verifikasi Admin'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kirim ke Pimpinan')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(apiClientProvider).postJson(
        '/api/v1/admin/koreksi/${k['id']}/resolve',
        data: {
          'aksi': aksi,
          if (aksi == 'koreksi') 'stan_kini_baru': int.tryParse(stanCtrl.text.trim()) ?? 0,
          'catatan_admin': noteCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Diteruskan ke Pimpinan.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return SkyHorizonPageShell(
      title: 'Laporan Salah Catat',
      subtitle: 'Verifikasi laporan Cater & teruskan ke Pimpinan',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: const [
                        Card(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Belum ada laporan salah catat meter.'),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      itemCount: _items.length,
                      itemBuilder: (context, idx) {
                        final k = _items[idx];
                        final r = k['reading'] is Map
                            ? Map<String, dynamic>.from(k['reading'] as Map)
                            : <String, dynamic>{};
                        final waiting = k['status'] == 'menunggu';
                        final resolvedPhoto = ref
                            .read(apiClientProvider)
                            .resolveMediaUrl(r['photo_url']?.toString());
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${r['nomor_id_pelanggan'] ?? '-'} • ${r['nama_pelanggan'] ?? '-'}',
                                        style: const TextStyle(fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    SkyStatusPill(status: k['status']?.toString()),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Stan tercatat: ${r['stan_lalu'] ?? 0} -> ${r['stan_kini'] ?? 0} • Pelapor: ${k['pemohon_name']}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                const SizedBox(height: 4),
                                Text((k['alasan_koreksi'] ?? '-').toString()),
                                if (resolvedPhoto != null) ...[
                                  const SizedBox(height: 8),
                                  OutlinedButton.icon(
                                    onPressed: () => SkyPhotoLightbox.show(
                                      context,
                                      imageUrl: resolvedPhoto,
                                      title: 'Foto Meter • ${r['nomor_id_pelanggan'] ?? '-'}',
                                      subtitle: (r['nama_pelanggan'] ?? '').toString(),
                                    ),
                                    icon: const Icon(Icons.photo_camera_outlined, size: 16),
                                    label: const Text('Lihat Foto Meter'),
                                  ),
                                ],
                                if (waiting) ...[
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: () => _forward(k, 'koreksi'),
                                          child: const Text('Teruskan Koreksi'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () => _forward(k, 'tolak'),
                                          child: const Text('Rekomendasi Tolak'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

/// 7. Kesehatan Sistem VPS & Backup Database untuk Admin
class AdminSistemScreen extends ConsumerStatefulWidget {
  const AdminSistemScreen({super.key});

  @override
  ConsumerState<AdminSistemScreen> createState() => _AdminSistemScreenState();
}

class _AdminSistemScreenState extends ConsumerState<AdminSistemScreen> {
  bool _loading = true;
  bool _busy = false;
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _backups = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson('/api/v1/admin/sistem');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _stats = Map<String, dynamic>.from(data['stats'] as Map);
        _backups = ((data['backups'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _runPost(String path) async {
    setState(() => _busy = true);
    try {
      final res = await ref.read(apiClientProvider).postJson(path);
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Berhasil.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteBackup(String filename) async {
    try {
      final res = await ref
          .read(apiClientProvider)
          .deleteJson('/api/v1/admin/sistem/backup/$filename');
      if (!mounted) return;
      AppToast.success(context, (res['message'] ?? 'Backup dihapus.').toString());
      await _load();
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final counts = _stats['counts'] is Map
        ? Map<String, dynamic>.from(_stats['counts'] as Map)
        : <String, dynamic>{};
    final diskPct = ((_stats['disk_used_pct'] as num? ?? 0).toDouble() / 100.0).clamp(0.0, 1.0);

    return SkyHorizonPageShell(
      title: 'Sistem & Backup VPS',
      subtitle: 'Status server, penyimpanan & arsip basis data',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang',
          loading: _loading,
          onPressed: _load,
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  SkyKeyValueCard(
                    title: 'Status Server VPS & Database',
                    trailing: SkyStatusPill(
                      status: (_stats['db_status']?.toString().toLowerCase() == 'ok' ||
                              _stats['db_status']?.toString().toLowerCase() == 'terhubung')
                          ? 'aktif'
                          : 'pending',
                      labelOverride: (_stats['db_status'] ?? 'OK').toString(),
                    ),
                    items: [
                      SkyKeyValueItem(
                        label: 'Runtime Server',
                        value: 'Laravel ${_stats['laravel_version'] ?? '-'} • PHP ${_stats['php_version'] ?? '-'}',
                      ),
                      SkyKeyValueItem(
                        label: 'Basis Data',
                        value: '${_stats['db_connection'] ?? '-'} (${_stats['db_latency_ms'] ?? 0} ms)',
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Foto Meter',
                        value: '${_stats['photo_files'] ?? 0} berkas (${_stats['photo_mb'] ?? 0} MB)',
                        mono: true,
                      ),
                      SkyKeyValueItem(
                        label: 'Total Data',
                        value: '${counts['pelanggan'] ?? 0} plg • ${counts['tagihan'] ?? 0} tagihan • ${counts['audit_logs'] ?? 0} audit',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Kapasitas Penyimpanan VPS',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(
                                '${_stats['disk_used_pct'] ?? 0}% terpakai',
                                style: M3Theme.monoStyle(
                                  context,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: diskPct > 0.85 ? scheme.error : scheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: diskPct,
                              minHeight: 8,
                              color: diskPct > 0.85 ? scheme.error : scheme.primary,
                              backgroundColor: scheme.surfaceContainerHighest,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tersisa ${_stats['disk_free_gb'] ?? 0} GB dari ${_stats['disk_total_gb'] ?? 0} GB',
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _runPost('/api/v1/admin/sistem/backup'),
                                  icon: const Icon(Icons.backup_rounded, size: 17),
                                  label: const Text('Buat Backup DB'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _runPost('/api/v1/admin/sistem/clear-cache'),
                                  icon: const Icon(Icons.cleaning_services_outlined, size: 17),
                                  label: const Text('Bersihkan Cache'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Arsip Backup Database (${_backups.length})',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ..._backups.map((b) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                            b['name'].toString(),
                            style: M3Theme.monoStyle(context, fontSize: 12),
                          ),
                          subtitle: Text('${b['size_kb']} KB • ${b['modified_at']} • ${b['source']}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Unduh & Bagikan',
                                onPressed: () => FileExportHelper.downloadAndShare(
                                  context,
                                  api: ref.read(apiClientProvider),
                                  endpoint: '/api/v1/admin/sistem/backup/${b['name']}/download',
                                  filename: b['name'].toString(),
                                  mimeType: 'application/gzip',
                                ),
                                icon: const Icon(Icons.download_rounded),
                              ),
                              if (b['deletable'] == true)
                                IconButton(
                                  tooltip: 'Hapus',
                                  onPressed: () => _deleteBackup(b['name'].toString()),
                                  icon: const Icon(Icons.delete_outline_rounded),
                                ),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
            ),
    );
  }
}
