import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/billing_calculator.dart';
import '../../../core/theme/m3_theme.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../providers/cater_providers.dart';

String _formatIsoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// ── Laman Penuh Tambah / Edit Pelanggan (Admin maupun Cater sesuai hak akses) ──
class CustomerFormScreen extends ConsumerStatefulWidget {
  final int? pelangganId;
  final Map<String, dynamic>? initialData;
  final bool caterScope;
  final bool bendaharaScope;

  const CustomerFormScreen({
    super.key,
    this.pelangganId,
    this.initialData,
    this.caterScope = false,
    this.bendaharaScope = false,
  });

  bool get isEdit => pelangganId != null;

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _namaCtrl = TextEditingController();
  final _alamatCtrl = TextEditingController();
  final _telpCtrl = TextEditingController();
  final _meterCtrl = TextEditingController();
  final _stanCtrl = TextEditingController(text: '0');

  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _jalurs = const [];
  List<Map<String, dynamic>> _golongans = const [];
  int? _jalurId;
  int? _golonganId;
  String _status = 'aktif';
  DateTime _tanggalBergabung = DateTime.now();
  String? _nextNumberPreview;
  String? _existingNomorId;
  String? _existingJalurLabel;

  @override
  void initState() {
    super.initState();
    _initLoad();
  }

  @override
  void dispose() {
    _namaCtrl.dispose();
    _alamatCtrl.dispose();
    _telpCtrl.dispose();
    _meterCtrl.dispose();
    _stanCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _initLoad() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(apiClientProvider);
      if (widget.caterScope) {
        final res = await api.getJson('/api/v1/cater/customers/form-meta');
        final data = Map<String, dynamic>.from(res['data'] as Map);
        _jalurs = _mapList(data['jalurs']);
        _golongans = _mapList(data['golongans']);
        if (data['next_number'] is Map) {
          _nextNumberPreview =
              data['next_number']['nomor_id_pelanggan']?.toString();
        }
      } else if (widget.bendaharaScope) {
        final res = await api.getJson('/api/v1/bendahara/pelanggan/form-meta');
        final data = Map<String, dynamic>.from(res['data'] as Map);
        _jalurs = _mapList(data['jalurs']);
        _golongans = _mapList(data['golongans']);
      } else {
        final res = await api.getJson('/api/v1/admin/pelanggan');
        final data = Map<String, dynamic>.from(res['data'] as Map);
        _jalurs = _mapList(data['jalurs']);
        _golongans = _mapList(data['golongans']);
      }

      Map<String, dynamic>? existing = widget.initialData;
      if (widget.isEdit && existing == null && !widget.caterScope) {
        final detailEndpoint = widget.bendaharaScope
            ? '/api/v1/bendahara/pelanggan/${widget.pelangganId}'
            : '/api/v1/admin/pelanggan/${widget.pelangganId}';
        final detailRes = await api.getJson(detailEndpoint);
        final d = Map<String, dynamic>.from(detailRes['data'] as Map);
        if (d['pelanggan'] is Map) {
          existing = Map<String, dynamic>.from(d['pelanggan'] as Map);
        }
      }

      if (existing != null) {
        _existingNomorId = existing['nomor_id_pelanggan']?.toString();
        _existingJalurLabel = existing['nama_jalur']?.toString();
        _namaCtrl.text = (existing['nama_lengkap'] ?? '').toString();
        _alamatCtrl.text = (existing['alamat'] ?? '').toString();
        _telpCtrl.text = (existing['nomor_telepon'] ?? '').toString();
        _meterCtrl.text = (existing['nomor_meter'] ?? '').toString();
        _stanCtrl.text = (existing['stan_awal'] ?? 0).toString();
        _jalurId = (existing['jalur_id'] as num?)?.toInt();
        _golonganId = (existing['golongan_id'] as num?)?.toInt();
        final st = (existing['status'] ?? 'aktif').toString();
        if (['aktif', 'nonaktif', 'putus_sementara'].contains(st)) {
          _status = st;
        }
        final tgl = existing['tanggal_bergabung']?.toString();
        if (tgl != null && tgl.isNotEmpty) {
          final parsed = DateTime.tryParse(tgl);
          if (parsed != null) _tanggalBergabung = parsed;
        }
      }

      _jalurId ??=
          _jalurs.isNotEmpty ? (_jalurs.first['id'] as num).toInt() : null;
      _golonganId ??= _golongans.isNotEmpty
          ? (_golongans.first['id'] as num).toInt()
          : null;

      if (!widget.isEdit && _jalurId != null) {
        await _fetchPreviewNumber(_jalurId!);
      }

      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _fetchPreviewNumber(int jalurId) async {
    try {
      final api = ref.read(apiClientProvider);
      if (widget.caterScope) {
        final res = await api.getJson(
          '/api/v1/cater/customers/form-meta',
          queryParameters: {'jalur_id': jalurId},
        );
        final next = res['data']?['next_number'];
        if (next is Map && mounted) {
          setState(() {
            _nextNumberPreview = next['nomor_id_pelanggan']?.toString();
          });
        }
      } else {
        final res = await api.getJson(
          '/api/v1/admin/pelanggan/next-number',
          queryParameters: {'jalur_id': jalurId},
        );
        final data = res['data'];
        if (data is Map && mounted) {
          setState(() {
            _nextNumberPreview = data['nomor_id_pelanggan']?.toString();
          });
        }
      }
    } catch (_) {
      // Preview nomor bersifat informatif; simpan tetap menghasilkan nomor atomik di server.
    }
  }

  Future<void> _pickTanggalBergabung() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggalBergabung,
      firstDate: DateTime(2015, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Pilih Tanggal Bergabung Pelanggan',
    );
    if (picked != null && mounted) {
      setState(() => _tanggalBergabung = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!widget.isEdit && _jalurId == null) {
      AppToast.warning(context, 'Pilih jalur operasional terlebih dahulu.');
      return;
    }
    if (_golonganId == null) {
      AppToast.warning(context, 'Pilih golongan tarif terlebih dahulu.');
      return;
    }

    setState(() => _saving = true);
    try {
      final api = ref.read(apiClientProvider);
      final body = <String, dynamic>{
        if (!widget.isEdit) 'jalur_id': _jalurId,
        'golongan_id': _golonganId,
        'nama_lengkap': _namaCtrl.text.trim(),
        'alamat': _alamatCtrl.text.trim(),
        'nomor_telepon': _telpCtrl.text.trim(),
        'nomor_meter': _meterCtrl.text.trim(),
        'stan_awal': int.tryParse(_stanCtrl.text.trim()) ?? 0,
        'tanggal_bergabung': _formatIsoDate(_tanggalBergabung),
        if (widget.isEdit) 'status': _status,
      };

      final Map<String, dynamic> res;
      if (widget.caterScope) {
        res = widget.isEdit
            ? await api.putJson(
                '/api/v1/cater/customers/${widget.pelangganId}',
                data: body,
              )
            : await api.postJson('/api/v1/cater/customers', data: body);
      } else if (widget.bendaharaScope) {
        res = await api.putJson(
          '/api/v1/bendahara/pelanggan/${widget.pelangganId}',
          data: body,
        );
      } else {
        res = widget.isEdit
            ? await api.putJson(
                '/api/v1/admin/pelanggan/${widget.pelangganId}',
                data: body,
              )
            : await api.postJson('/api/v1/admin/pelanggan', data: body);
      }

      if (widget.caterScope) {
        await ref.read(caterDataProvider.notifier).pullFromServer();
      }
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Data pelanggan berhasil disimpan.').toString(),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = widget.isEdit
        ? 'Edit Pelanggan'
        : (widget.caterScope
            ? 'Tambah Pelanggan Jalur'
            : 'Tambah Pelanggan Baru');
    final subtitle = widget.isEdit
        ? 'ID ${_existingNomorId ?? widget.pelangganId}'
        : '2 digit kode jalur + 4 digit acak unik (anti-tebak)';

    return SkyHorizonPageShell(
      title: title,
      subtitle: subtitle,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  if (!widget.isEdit && _nextNumberPreview != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.confirmation_number_outlined,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pratinjau ID Pelanggan Otomatis',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                                Text(
                                  _nextNumberPreview!,
                                  style: M3Theme.monoStyle(
                                    context,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Identitas & Wilayah',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (!widget.isEdit) ...[
                            DropdownButtonFormField<int>(
                              initialValue: _jalurs.any(
                                      (j) => (j['id'] as num).toInt() == _jalurId)
                                  ? _jalurId
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Jalur Operasional',
                                prefixIcon: Icon(Icons.alt_route_rounded),
                              ),
                              items: _jalurs
                                  .map((j) => DropdownMenuItem(
                                        value: (j['id'] as num).toInt(),
                                        child: Text(
                                          '${j['kode_jalur']} - ${j['nama_jalur']}',
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _jalurId = v);
                                  _fetchPreviewNumber(v);
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                          ] else if (_existingJalurLabel != null) ...[
                            InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Jalur Operasional (Terkunci oleh ID)',
                                prefixIcon: Icon(Icons.alt_route_rounded),
                              ),
                              child: Text(_existingJalurLabel!),
                            ),
                            const SizedBox(height: 12),
                          ],
                          DropdownButtonFormField<int>(
                            initialValue: _golongans.any((g) =>
                                    (g['id'] as num).toInt() == _golonganId)
                                ? _golonganId
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Golongan Tarif',
                              prefixIcon: Icon(Icons.category_outlined),
                            ),
                            items: _golongans
                                .map((g) => DropdownMenuItem(
                                      value: (g['id'] as num).toInt(),
                                      child: Text(g['nama_golongan'].toString()),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _golonganId = v);
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _namaCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Nama Lengkap Pelanggan',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Nama lengkap wajib diisi.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _alamatCtrl,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Alamat Lengkap / RT-RW',
                              prefixIcon: Icon(Icons.home_outlined),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Alamat lengkap wajib diisi.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _telpCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Nomor WhatsApp / Telepon (Opsional)',
                              prefixIcon: Icon(Icons.phone_outlined),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Data Meter & Keanggotaan',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _meterCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nomor Seri Meter (Opsional)',
                              prefixIcon: Icon(Icons.speed_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _stanCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Stan Awal Meter (m³)',
                              prefixIcon: Icon(Icons.water_drop_outlined),
                            ),
                            validator: (v) {
                              final parsed = int.tryParse((v ?? '').trim());
                              if (parsed == null || parsed < 0) {
                                return 'Masukkan angka stan awal yang valid (>= 0).';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _pickTanggalBergabung,
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Tanggal Bergabung',
                                prefixIcon: Icon(Icons.calendar_today_rounded),
                                suffixIcon: Icon(Icons.edit_calendar_rounded),
                              ),
                              child: Text(
                                _formatIsoDate(_tanggalBergabung),
                                style: M3Theme.monoStyle(
                                  context,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          if (widget.isEdit) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _status,
                              decoration: const InputDecoration(
                                labelText: 'Status Pelanggan',
                                prefixIcon: Icon(Icons.toggle_on_outlined),
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 'aktif', child: Text('Aktif')),
                                DropdownMenuItem(
                                    value: 'nonaktif', child: Text('Nonaktif')),
                                DropdownMenuItem(
                                  value: 'putus_sementara',
                                  child: Text('Putus Sementara'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _status = v);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _saving ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded),
                    label: Text(
                      widget.isEdit
                          ? 'Simpan Perubahan Pelanggan'
                          : 'Simpan Pelanggan Baru',
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// ── Laman Penuh Konfirmasi Hapus / Nonaktifkan Pelanggan (Tanpa Popup) ──
class CustomerDeleteScreen extends ConsumerStatefulWidget {
  final int pelangganId;
  final bool bendaharaScope;

  const CustomerDeleteScreen({
    super.key,
    required this.pelangganId,
    this.bendaharaScope = false,
  });

  @override
  ConsumerState<CustomerDeleteScreen> createState() =>
      _CustomerDeleteScreenState();
}

class _CustomerDeleteScreenState extends ConsumerState<CustomerDeleteScreen> {
  bool _loading = true;
  bool _busy = false;
  Map<String, dynamic> _pelanggan = const {};

  String get _endpoint => widget.bendaharaScope
      ? '/api/v1/bendahara/pelanggan/${widget.pelangganId}'
      : '/api/v1/admin/pelanggan/${widget.pelangganId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(_endpoint);
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _pelanggan = data['pelanggan'] is Map
            ? Map<String, dynamic>.from(data['pelanggan'] as Map)
            : const {};
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _deletePermanently() async {
    setState(() => _busy = true);
    try {
      final res = await ref.read(apiClientProvider).deleteJson(_endpoint);
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Pelanggan berhasil dihapus.').toString(),
      );
      Navigator.of(context).pop('deleted');
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deactivateInstead() async {
    setState(() => _busy = true);
    try {
      final res = await ref.read(apiClientProvider).putJson(
        _endpoint,
        data: {
          'golongan_id': (_pelanggan['golongan_id'] as num?)?.toInt() ?? 1,
          'nama_lengkap': (_pelanggan['nama_lengkap'] ?? '').toString(),
          'alamat': (_pelanggan['alamat'] ?? '').toString(),
          'nomor_telepon': (_pelanggan['nomor_telepon'] ?? '').toString(),
          'nomor_meter': (_pelanggan['nomor_meter'] ?? '').toString(),
          'stan_awal': (_pelanggan['stan_awal'] as num?)?.toInt() ?? 0,
          'status': 'nonaktif',
          if (_pelanggan['tanggal_bergabung'] != null)
            'tanggal_bergabung': _pelanggan['tanggal_bergabung'].toString(),
        },
      );
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Pelanggan berhasil dinonaktifkan.').toString(),
      );
      Navigator.of(context).pop('deactivated');
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasHistory = _pelanggan['has_history'] == true;

    return SkyHorizonPageShell(
      title: 'Hapus Pelanggan',
      subtitle: _pelanggan.isNotEmpty
          ? 'ID ${_pelanggan['nomor_id_pelanggan']} • ${_pelanggan['nama_lengkap']}'
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: hasHistory
                        ? M3Theme.warningBg(context)
                        : scheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        hasHistory
                            ? Icons.history_rounded
                            : Icons.warning_amber_rounded,
                        color: hasHistory
                            ? M3Theme.warningFg(context)
                            : scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          hasHistory
                              ? 'Pelanggan ini sudah memiliki riwayat pencatatan meter atau tagihan sehingga tidak dapat dihapus permanen demi keutuhan audit keuangan. Anda dapat menonaktifkan status pelanggan agar tidak ditagih pada periode berikutnya.'
                              : 'Tindakan ini akan menghapus data pelanggan secara permanen dari basis data dan tidak dapat dibatalkan.',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: hasHistory
                                ? M3Theme.warningFg(context)
                                : scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SkyKeyValueCard(
                  title: 'Ringkasan Pelanggan',
                  trailing:
                      SkyStatusPill(status: _pelanggan['status']?.toString()),
                  items: [
                    SkyKeyValueItem(
                      label: 'ID Pelanggan',
                      value: (_pelanggan['nomor_id_pelanggan'] ?? '-').toString(),
                      mono: true,
                    ),
                    SkyKeyValueItem(
                      label: 'Nama Lengkap',
                      value: (_pelanggan['nama_lengkap'] ?? '-').toString(),
                    ),
                    SkyKeyValueItem(
                      label: 'Jalur / Golongan',
                      value:
                          '${_pelanggan['nama_jalur'] ?? '-'} • ${_pelanggan['nama_golongan'] ?? '-'}',
                    ),
                    SkyKeyValueItem(
                      label: 'Alamat',
                      value: (_pelanggan['alamat'] ?? '-').toString(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (hasHistory)
                  FilledButton.icon(
                    onPressed: _busy ? null : _deactivateInstead,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    icon: const Icon(Icons.block_rounded),
                    label: const Text('Nonaktifkan Pelanggan'),
                  )
                else
                  FilledButton.icon(
                    onPressed: _busy ? null : _deletePermanently,
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    icon: const Icon(Icons.delete_forever_rounded),
                    label: const Text('Hapus Pelanggan Permanen'),
                  ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  child: const Text('Batal & Kembali'),
                ),
              ],
            ),
    );
  }
}

/// ── Laman Penuh Tambah / Edit Pengguna & Multi-Role (Menggantikan Popup) ──
class AdminUserFormScreen extends ConsumerStatefulWidget {
  final int? userId;
  final Map<String, dynamic>? existingUser;

  const AdminUserFormScreen({
    super.key,
    this.userId,
    this.existingUser,
  });

  bool get isEdit => userId != null || existingUser != null;

  @override
  ConsumerState<AdminUserFormScreen> createState() =>
      _AdminUserFormScreenState();
}

class _AdminUserFormScreenState extends ConsumerState<AdminUserFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _isActive = true;
  int? _targetUserId;
  int? _initialJalurId;
  List<Map<String, dynamic>> _roles = const [];
  List<Map<String, dynamic>> _jalurs = const [];
  final Set<int> _selectedRoleIds = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _userCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  bool get _hasCaterRoleSelected {
    for (final r in _roles) {
      final id = (r['id'] as num).toInt();
      if (_selectedRoleIds.contains(id) &&
          r['name']?.toString().toLowerCase() == 'cater') {
        return true;
      }
    }
    return false;
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).getJson('/api/v1/admin/users');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      _roles = _mapList(data['roles']);
      _jalurs = _mapList(data['jalurs']);

      Map<String, dynamic>? existing = widget.existingUser;
      final idToFind = widget.userId ?? (existing?['id'] as num?)?.toInt();
      if (idToFind != null && existing == null) {
        final users = _mapList(data['users']);
        for (final u in users) {
          if ((u['id'] as num).toInt() == idToFind) {
            existing = u;
            break;
          }
        }
      }

      if (existing != null) {
        _targetUserId = (existing['id'] as num).toInt();
        _nameCtrl.text = (existing['name'] ?? '').toString();
        _userCtrl.text = (existing['username'] ?? '').toString();
        _emailCtrl.text = (existing['email'] ?? '').toString();
        _phoneCtrl.text = (existing['phone'] ?? '').toString();
        _isActive = existing['is_active'] != false;
        _selectedRoleIds
          ..clear()
          ..addAll(((existing['role_ids'] as List?) ?? const [])
              .map((e) => (e as num).toInt()));
      } else if (_roles.isNotEmpty) {
        _selectedRoleIds.add((_roles.first['id'] as num).toInt());
      }

      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedRoleIds.isEmpty) {
      AppToast.warning(context, 'Pilih minimal 1 peran untuk akun pengurus.');
      return;
    }

    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        'username': _userCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'role_ids': _selectedRoleIds.toList(),
        'is_active': _isActive,
        if (_passCtrl.text.isNotEmpty) 'password': _passCtrl.text,
        if (!widget.isEdit && _hasCaterRoleSelected && _initialJalurId != null)
          'jalur_id': _initialJalurId,
      };
      final api = ref.read(apiClientProvider);
      final res = widget.isEdit
          ? await api.putJson('/api/v1/admin/users/$_targetUserId', data: body)
          : await api.postJson('/api/v1/admin/users', data: body);
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Akun pengurus berhasil disimpan.').toString(),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteUser() async {
    if (_targetUserId == null) return;
    setState(() => _saving = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .deleteJson('/api/v1/admin/users/$_targetUserId');
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Akun berhasil dihapus.').toString(),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentUserId = ref.read(caterAuthProvider).user?.id;
    final isSelf = _targetUserId != null && _targetUserId == currentUserId;

    return SkyHorizonPageShell(
      title: widget.isEdit ? 'Edit Pengguna' : 'Tambah Pengguna',
      subtitle: widget.isEdit
          ? 'Perbarui profil, nomor telepon, peran, atau status aktif'
          : 'Buat akun pengurus baru (bisa login via username / no. telepon)',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Identitas Akun',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _nameCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Nama Lengkap',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Nama lengkap wajib diisi.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _userCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Username Login',
                              prefixIcon: Icon(Icons.alternate_email_rounded),
                            ),
                            validator: (v) =>
                                (v == null || v.trim().length < 3)
                                    ? 'Username minimal 3 karakter.'
                                    : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Alamat Email',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            validator: (v) =>
                                (v == null || !v.contains('@'))
                                    ? 'Masukkan alamat email yang valid.'
                                    : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Nomor Telepon (untuk Login)',
                              hintText: '08xxxxxxxxxx',
                              prefixIcon: Icon(Icons.phone_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _passCtrl,
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: widget.isEdit
                                  ? 'Kata Sandi Baru (kosongkan jika tetap)'
                                  : 'Kata Sandi (min. 8 karakter)',
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                            ),
                            validator: (v) {
                              if (!widget.isEdit &&
                                  (v == null || v.length < 8)) {
                                return 'Kata sandi minimal 8 karakter.';
                              }
                              if (widget.isEdit &&
                                  v != null &&
                                  v.isNotEmpty &&
                                  v.length < 8) {
                                return 'Kata sandi baru minimal 8 karakter.';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Hak Akses & Peran (Multi-Role)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Pilih satu atau lebih peran yang dimiliki pengurus ini.',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _roles.map((r) {
                              final rId = (r['id'] as num).toInt();
                              final selected = _selectedRoleIds.contains(rId);
                              return FilterChip(
                                label: Text(
                                  (r['label'] ?? r['name']).toString(),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                selected: selected,
                                onSelected: (v) {
                                  setState(() {
                                    if (v) {
                                      _selectedRoleIds.add(rId);
                                    } else if (_selectedRoleIds.length > 1) {
                                      _selectedRoleIds.remove(rId);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          if (!widget.isEdit &&
                              _hasCaterRoleSelected &&
                              _jalurs.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<int?>(
                              initialValue: _initialJalurId,
                              decoration: const InputDecoration(
                                labelText: 'Jalur Penugasan Awal (Cater)',
                                prefixIcon: Icon(Icons.alt_route_rounded),
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('Belum Ditugaskan'),
                                ),
                                ..._jalurs.map((j) => DropdownMenuItem(
                                      value: (j['id'] as num).toInt(),
                                      child: Text(
                                        '${j['kode_jalur']} - ${j['nama_jalur']}',
                                      ),
                                    )),
                              ],
                              onChanged: (v) =>
                                  setState(() => _initialJalurId = v),
                            ),
                          ],
                          if (widget.isEdit) ...[
                            const SizedBox(height: 10),
                            const Divider(height: 1),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Status Akun Aktif',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                isSelf
                                    ? 'Akun sendiri tidak dapat dinonaktifkan'
                                    : 'Nonaktifkan untuk mencabut akses login sementara',
                                style: const TextStyle(fontSize: 11.8),
                              ),
                              value: _isActive,
                              onChanged: isSelf
                                  ? null
                                  : (v) => setState(() => _isActive = v),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _saving ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    icon: const Icon(Icons.save_rounded),
                    label: Text(
                      widget.isEdit
                          ? 'Simpan Perubahan Akun'
                          : 'Buat Akun Pengurus',
                    ),
                  ),
                  if (widget.isEdit && !isSelf) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _deleteUser,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                        side: BorderSide(color: scheme.error),
                        minimumSize: const Size(double.infinity, 48),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Hapus Akun (Jika Tanpa Riwayat)'),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// ── Laman Konfigurasi Sistem Admin (Tarif Opsional, Auto Periode, Hak Akses Cater, TTD PDF & Akses Menu QRIS Listener) ──
class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() =>
      _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _requireTarifApproval = false;
  bool _autoPeriodRollover = true;
  bool _caterCustomerWriteEnabled = false;
  bool _paymentGatewayEnabled = true;
  bool _skipSetoranApproval = false;
  bool _requireMeterPhoto = true;
  int _dueDateDay = 25;
  int _dueDateMonthOffset = 0;
  String _meterUnit = 'm3';
  int? _ttdPimpinanUserId;
  int? _ttdBendaharaUserId;
  Map<String, dynamic> _gateway = const {};
  Map<String, dynamic> _orgProfile = const {};
  List<Map<String, dynamic>> _pimpinanCandidates = const [];
  List<Map<String, dynamic>> _bendaharaCandidates = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).getJson('/api/v1/admin/settings');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      final gw = data['gateway'] is Map
          ? Map<String, dynamic>.from(data['gateway'] as Map)
          : const <String, dynamic>{};
      final org = data['org_profile'] is Map
          ? Map<String, dynamic>.from(data['org_profile'] as Map)
          : const <String, dynamic>{};
      setState(() {
        _requireTarifApproval = data['require_tarif_approval'] == true;
        _autoPeriodRollover = data['auto_period_rollover'] != false;
        _caterCustomerWriteEnabled =
            data['cater_customer_write_enabled'] == true;
        _paymentGatewayEnabled = data['payment_gateway_enabled'] != false;
        _skipSetoranApproval = data['skip_setoran_approval'] == true;
        _requireMeterPhoto = data['require_meter_photo'] != false;
        _dueDateDay = ((data['due_date_day'] as num?)?.toInt() ?? 25).clamp(1, 31);
        _dueDateMonthOffset = ((data['due_date_month_offset'] as num?)?.toInt() ?? 0) == 1 ? 1 : 0;
        _meterUnit = (data['meter_unit'] ?? 'm3').toString() == 'liter' ? 'liter' : 'm3';
        _gateway = gw;
        _orgProfile = org;
        _ttdPimpinanUserId = (data['ttd_pimpinan_user_id'] as num?)?.toInt();
        _ttdBendaharaUserId = (data['ttd_bendahara_user_id'] as num?)?.toInt();
        _pimpinanCandidates = _mapList(data['pimpinan_candidates']);
        _bendaharaCandidates = _mapList(data['bendahara_candidates']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final res = await ref.read(apiClientProvider).putJson(
        '/api/v1/admin/settings',
        data: {
          'require_tarif_approval': _requireTarifApproval,
          'auto_period_rollover': _autoPeriodRollover,
          'cater_customer_write_enabled': _caterCustomerWriteEnabled,
          'payment_gateway_enabled': _paymentGatewayEnabled,
          'skip_setoran_approval': _skipSetoranApproval,
          'require_meter_photo': _requireMeterPhoto,
          'due_date_day': _dueDateDay,
          'due_date_month_offset': _dueDateMonthOffset,
          'meter_unit': _meterUnit,
          'ttd_pimpinan_user_id': _ttdPimpinanUserId,
          'ttd_bendahara_user_id': _ttdBendaharaUserId,
        },
      );
      if (res['data'] is Map && res['data']['gateway'] is Map) {
        setState(() {
          _gateway = Map<String, dynamic>.from(res['data']['gateway'] as Map);
        });
      }
      await ref.read(caterAuthProvider.notifier).refreshUser();
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Konfigurasi sistem disimpan.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final qrisConfigured = _gateway['qris_configured'] == true;
    final listenerConnected = _gateway['listener_connected'] == true;
    final merchantName = (_gateway['merchant_name'] ?? '').toString();

    return SkyHorizonPageShell(
      title: 'Konfigurasi Sistem',
      subtitle: 'Tarif, periode, QRIS Cashless, setoran & TTD PDF',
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
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                // Menu Khusus Konfigurasi QRIS Statis & Android Listener
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      await context.push('/admin/settings/qris-listener');
                      if (mounted) await _load();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.qr_code_scanner_rounded,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'QRIS Statis & Android Listener',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  !_paymentGatewayEnabled
                                      ? 'Gateway Cashless sedang dinonaktifkan'
                                      : (qrisConfigured && merchantName.isNotEmpty
                                          ? '$merchantName • ${listenerConnected ? 'Listener Terhubung' : 'Menunggu Listener'}'
                                          : 'Unggah gambar QRIS, atur Shared Secret & uji webhook'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.8,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    SkyStatusPill(
                                      status: !_paymentGatewayEnabled
                                          ? 'nonaktif'
                                          : (qrisConfigured ? 'aktif' : 'pending'),
                                      labelOverride: !_paymentGatewayEnabled
                                          ? 'Nonaktif'
                                          : (qrisConfigured
                                              ? 'QRIS Siap'
                                              : 'Belum Diunggah'),
                                    ),
                                    if (_paymentGatewayEnabled)
                                      SkyStatusPill(
                                        status: listenerConnected
                                            ? 'lunas'
                                            : 'menunggu',
                                        labelOverride: listenerConnected
                                            ? 'Listener Aktif'
                                            : 'Belum Terhubung',
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Menu Khusus Detail Kelompok Pengelola & Kop Surat PDF/Excel (card berhandle seragam)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      await context.push('/admin/settings/org-profile');
                      if (mounted) await _load();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.apartment_rounded,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Detail Kelompok Pengelola',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${(_orgProfile['org_name'] ?? 'KP-SPAMS Tirta Tama')} • ${(_orgProfile['org_village'] ?? 'Tanjung Makmur')}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.8,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    SkyStatusPill(
                                      status: 'aktif',
                                      labelOverride: _orgProfile['org_logo_mode'] == 'upload'
                                          ? 'Logo Kustom'
                                          : 'Logo Preset',
                                    ),
                                    const SkyStatusPill(
                                      status: 'lunas',
                                      labelOverride: 'Kop PDF & Excel',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: Icon(
                          Icons.edit_attributes_outlined,
                          color: scheme.primary,
                        ),
                        title: const Text(
                          'Ubah Nominal Setoran Tanpa ACC Pimpinan',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          _skipSetoranApproval
                              ? 'Aktif: Bendahara/Admin dapat langsung mengoreksi nominal setoran Cater.'
                              : 'Nonaktif: Koreksi setoran butuh ACC Pimpinan (kecuali akun Admin+Pimpinan).',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _skipSetoranApproval,
                        onChanged: (v) =>
                            setState(() => _skipSetoranApproval = v),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.price_change_outlined,
                          color: scheme.primary,
                        ),
                        title: const Text(
                          'Persetujuan Tarif oleh Pimpinan',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          _requireTarifApproval
                              ? 'Aktif: Perubahan tarif dari Admin harus menunggu ACC Pimpinan.'
                              : 'Nonaktif: Admin menetapkan tarif dasar langsung aktif berlaku.',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _requireTarifApproval,
                        onChanged: (v) =>
                            setState(() => _requireTarifApproval = v),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.autorenew_rounded,
                          color: scheme.primary,
                        ),
                        title: const Text(
                          'Periode Pencatatan Otomatis',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          _autoPeriodRollover
                              ? 'Aktif: Periode baru dibuka otomatis setiap pergantian bulan kalender.'
                              : 'Nonaktif: Periode pencatatan baru hanya dibuka manual oleh Admin.',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _autoPeriodRollover,
                        onChanged: (v) =>
                            setState(() => _autoPeriodRollover = v),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.camera_alt_outlined,
                          color: scheme.primary,
                        ),
                        title: const Text(
                          'Wajib Foto Stan Meter saat Cater',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          _requireMeterPhoto
                              ? 'Aktif: Petugas Cater wajib mengambil foto meter sebelum menyimpan.'
                              : 'Nonaktif: Foto meter menjadi opsional saat pencatatan di lapangan.',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _requireMeterPhoto,
                        onChanged: (v) =>
                            setState(() => _requireMeterPhoto = v),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.edit_note_rounded,
                          color: scheme.primary,
                        ),
                        title: const Text(
                          'Hak Ubah Pelanggan oleh Cater',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          _caterCustomerWriteEnabled
                              ? 'Mode Read/Write: Cater dapat menambah & mengubah pelanggan di jalur tugasnya.'
                              : 'Mode Read-Only: Cater hanya melihat data pelanggan (default aman).',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _caterCustomerWriteEnabled,
                        onChanged: (v) =>
                            setState(() => _caterCustomerWriteEnabled = v),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Jatuh Tempo Pembayaran & Satuan Meter',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Berlaku otomatis untuk tagihan baru dan tampilan pencatatan meter.',
                          style: TextStyle(
                            fontSize: 11.8,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: DropdownButtonFormField<int>(
                                initialValue: _dueDateDay,
                                decoration: const InputDecoration(
                                  labelText: 'Tanggal',
                                  prefixIcon: Icon(Icons.event_outlined),
                                ),
                                items: List.generate(31, (i) => i + 1)
                                    .map((d) => DropdownMenuItem(
                                          value: d,
                                          child: Text('Tgl $d'),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _dueDateDay = v);
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<int>(
                                initialValue: _dueDateMonthOffset,
                                decoration: const InputDecoration(
                                  labelText: 'Bulan Jatuh Tempo',
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 0,
                                    child: Text('Bulan Ini'),
                                  ),
                                  DropdownMenuItem(
                                    value: 1,
                                    child: Text('Bulan Berikutnya'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _dueDateMonthOffset = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Contoh: Tagihan Januari → jatuh tempo tanggal $_dueDateDay ${_dueDateMonthOffset == 0 ? 'Januari' : 'Februari'}.',
                            style: TextStyle(
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _meterUnit,
                          decoration: const InputDecoration(
                            labelText: 'Satuan Catat Meter',
                            prefixIcon: Icon(Icons.water_drop_outlined),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'm3',
                              child: Text('Meter Kubik (m³)'),
                            ),
                            DropdownMenuItem(
                              value: 'liter',
                              child: Text('Liter (L)'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _meterUnit = v);
                          },
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Penanda Tangan Bawaan Dokumen PDF',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Atur nama default yang tampil pada kolom tanda tangan jika terdapat akun berperan ganda.',
                          style: TextStyle(
                            fontSize: 11.8,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_pimpinanCandidates.isNotEmpty) ...[
                          DropdownButtonFormField<int?>(
                            initialValue: _pimpinanCandidates.any((u) =>
                                    (u['id'] as num).toInt() ==
                                    _ttdPimpinanUserId)
                                ? _ttdPimpinanUserId
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'TTD Ketua (Pimpinan)',
                              prefixIcon: Icon(Icons.workspace_premium_outlined),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Otomatis (Pimpinan pertama)'),
                              ),
                              ..._pimpinanCandidates.map((u) => DropdownMenuItem(
                                    value: (u['id'] as num).toInt(),
                                    child: Text('${u['name']} (@${u['username']})'),
                                  )),
                            ],
                            onChanged: (v) =>
                                setState(() => _ttdPimpinanUserId = v),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (_bendaharaCandidates.isNotEmpty)
                          DropdownButtonFormField<int?>(
                            initialValue: _bendaharaCandidates.any((u) =>
                                    (u['id'] as num).toInt() ==
                                    _ttdBendaharaUserId)
                                ? _ttdBendaharaUserId
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'TTD Bendahara',
                              prefixIcon:
                                  Icon(Icons.account_balance_wallet_outlined),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Otomatis (Bendahara pertama)'),
                              ),
                              ..._bendaharaCandidates.map((u) => DropdownMenuItem(
                                    value: (u['id'] as num).toInt(),
                                    child: Text('${u['name']} (@${u['username']})'),
                                  )),
                            ],
                            onChanged: (v) =>
                                setState(() => _ttdBendaharaUserId = v),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: const Text('Simpan Konfigurasi Sistem'),
                ),
              ],
            ),
    );
  }
}

/// ── Laman Khusus Konfigurasi QRIS Statis & Android Notification Listener ──
class AdminQrisListenerConfigScreen extends ConsumerStatefulWidget {
  const AdminQrisListenerConfigScreen({super.key});

  @override
  ConsumerState<AdminQrisListenerConfigScreen> createState() =>
      _AdminQrisListenerConfigScreenState();
}

class _AdminQrisListenerConfigScreenState
    extends ConsumerState<AdminQrisListenerConfigScreen> {
  final _secretCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _uploadingQris = false;
  bool _testingWebhook = false;
  bool _paymentGatewayEnabled = true;
  int _qrisExpiryMinutes = 30;
  Map<String, dynamic> _gateway = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _secretCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).getJson('/api/v1/admin/settings');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      final gw = data['gateway'] is Map
          ? Map<String, dynamic>.from(data['gateway'] as Map)
          : const <String, dynamic>{};
      setState(() {
        _paymentGatewayEnabled = data['payment_gateway_enabled'] != false;
        _qrisExpiryMinutes =
            (gw['expiry_minutes'] as num? ?? 30).toInt().clamp(5, 180);
        _gateway = gw;
        _secretCtrl.text = (gw['listener_secret'] ?? '').toString();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.error(context, e.toString());
      }
    }
  }

  Future<void> _save() async {
    final customSecret = _secretCtrl.text.trim();
    if (_paymentGatewayEnabled &&
        customSecret.isNotEmpty &&
        customSecret.length < 4) {
      AppToast.warning(
        context,
        'Shared Secret minimal 4 karakter.',
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final res = await ref.read(apiClientProvider).putJson(
        '/api/v1/admin/settings',
        data: {
          'payment_gateway_enabled': _paymentGatewayEnabled,
          'qris_expiry_minutes': _qrisExpiryMinutes,
          if (customSecret.isNotEmpty) 'android_listener_secret': customSecret,
        },
      );
      if (res['data'] is Map && res['data']['gateway'] is Map) {
        final gw = Map<String, dynamic>.from(res['data']['gateway'] as Map);
        setState(() {
          _gateway = gw;
          _secretCtrl.text = (gw['listener_secret'] ?? '').toString();
        });
      }
      await ref.read(caterAuthProvider.notifier).refreshUser();
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Konfigurasi QRIS & Listener disimpan.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadQrisImage(ImageSource source) async {
    if (_uploadingQris) return;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1400,
    );
    if (picked == null || !mounted) return;

    setState(() => _uploadingQris = true);
    try {
      final bytes = await picked.readAsBytes();
      final res = await ref.read(apiClientProvider).uploadQrisImage(
            bytes: bytes,
            filename: picked.name.isNotEmpty ? picked.name : 'qris_statis.png',
          );
      if (!mounted) return;
      if (res['data'] is Map && res['data']['gateway'] is Map) {
        final gw = Map<String, dynamic>.from(res['data']['gateway'] as Map);
        setState(() {
          _gateway = gw;
          if (_secretCtrl.text.trim().isEmpty) {
            _secretCtrl.text = (gw['listener_secret'] ?? '').toString();
          }
        });
      }
      AppToast.success(
        context,
        (res['message'] ?? 'QRIS statis berhasil diekstrak.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _uploadingQris = false);
    }
  }

  Future<void> _regenerateSecret() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buat Secret Acak Baru?'),
        content: const Text(
          'Secret lama akan diganti dengan kode acak baru dan status koneksi listener di-reset hingga aplikasi listener menghubungi ulang SiTirta.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Buat Acak'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      final res = await ref.read(apiClientProvider).regenerateListenerSecret();
      if (!mounted) return;
      if (res['data'] is Map && res['data']['gateway'] is Map) {
        final gw = Map<String, dynamic>.from(res['data']['gateway'] as Map);
        setState(() {
          _gateway = gw;
          _secretCtrl.text = (gw['listener_secret'] ?? '').toString();
        });
      }
      AppToast.success(
        context,
        (res['message'] ?? 'Secret berhasil diperbarui.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    }
  }

  Future<void> _testWebhook() async {
    if (_testingWebhook) return;
    setState(() => _testingWebhook = true);
    try {
      final res =
          await ref.read(apiClientProvider).testAndroidListenerWebhook();
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Uji webhook berhasil.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _testingWebhook = false);
    }
  }

  Future<void> _copyValue(String label, String value) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    AppToast.success(context, '$label berhasil disalin.');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final qrisConfigured = _gateway['qris_configured'] == true;
    final merchantName = (_gateway['merchant_name'] ?? '').toString();
    final merchantCity = (_gateway['merchant_city'] ?? '').toString();
    final webhookUrl = (_gateway['webhook_url'] ?? '').toString();
    final listenerConnected = _gateway['listener_connected'] == true;
    final listenerLastPing = (_gateway['listener_last_ping_at'] ?? '').toString();
    final listenerLastApp = (_gateway['listener_last_app'] ?? '').toString();

    return SkyHorizonPageShell(
      title: 'QRIS & Android Listener',
      subtitle: 'Ekstraksi QRIS statis, secret webhook & status koneksi',
      actions: [
        SkyHeaderIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Muat Ulang Status',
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
                  Card(
                    child: SwitchListTile(
                      secondary: Icon(
                        Icons.qr_code_2_rounded,
                        color: scheme.primary,
                      ),
                      title: const Text(
                        'Aktifkan Pembayaran Cashless (QRIS)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        _paymentGatewayEnabled
                            ? 'Aktif: Pembayaran QRIS Cashless tampil di Aplikasi Cater & Portal Pelanggan.'
                            : 'Nonaktif: Seluruh tombol Cashless disembunyikan dan pembayaran dikhususkan tunai.',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: _paymentGatewayEnabled,
                      onChanged: (v) =>
                          setState(() => _paymentGatewayEnabled = v),
                    ),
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
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Gambar QRIS Statis',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Unggah gambar QRIS statis Anda. Server otomatis mengekstrak EMVCo payload & menghasilkan QRIS dinamis + kode unik.',
                                      style: TextStyle(
                                        fontSize: 11.6,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SkyStatusPill(
                                status: qrisConfigured ? 'aktif' : 'pending',
                                labelOverride: qrisConfigured
                                    ? 'QRIS Siap'
                                    : 'Belum Diunggah',
                              ),
                            ],
                          ),
                          if (qrisConfigured) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: scheme.tertiaryContainer
                                    .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.storefront_rounded,
                                    size: 18,
                                    color: scheme.onTertiaryContainer,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      merchantCity.isNotEmpty
                                          ? '$merchantName • $merchantCity'
                                          : merchantName,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onTertiaryContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: _uploadingQris
                                      ? null
                                      : () =>
                                          _uploadQrisImage(ImageSource.gallery),
                                  icon: _uploadingQris
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.upload_file_rounded,
                                          size: 18,
                                        ),
                                  label: Text(
                                    qrisConfigured
                                        ? 'Ganti Gambar QRIS'
                                        : 'Unggah Gambar QRIS',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: _uploadingQris
                                    ? null
                                    : () =>
                                        _uploadQrisImage(ImageSource.camera),
                                icon: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 18,
                                ),
                                label: const Text('Kamera'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            initialValue: const [15, 30, 45, 60]
                                    .contains(_qrisExpiryMinutes)
                                ? _qrisExpiryMinutes
                                : 30,
                            decoration: const InputDecoration(
                              labelText: 'Masa Berlaku Kode Unik QRIS',
                              prefixIcon: Icon(Icons.timer_outlined),
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 15, child: Text('15 Menit')),
                              DropdownMenuItem(
                                  value: 30, child: Text('30 Menit (Standar)')),
                              DropdownMenuItem(
                                  value: 45, child: Text('45 Menit')),
                              DropdownMenuItem(
                                  value: 60, child: Text('60 Menit')),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _qrisExpiryMinutes = v);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Integrasi Android Notification Listener',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Salin Endpoint & samakan Shared Secret pada aplikasi Notification Listener, lalu tekan Test Koneksi.',
                            style: TextStyle(
                              fontSize: 11.6,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (webhookUrl.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _copyableInfoRow(
                              context,
                              label: 'Webhook URL (POST)',
                              value: webhookUrl,
                              onCopy: () =>
                                  _copyValue('Webhook URL', webhookUrl),
                            ),
                          ],
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _secretCtrl,
                            style: M3Theme.monoStyle(
                              context,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: InputDecoration(
                              labelText:
                                  'Shared Secret / X-Listener-Secret (Custom)',
                              hintText:
                                  'Samakan dengan Shared Secret di aplikasi Listener...',
                              prefixIcon:
                                  const Icon(Icons.key_rounded, size: 19),
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Salin Secret',
                                    onPressed: () => _copyValue(
                                      'Listener Secret',
                                      _secretCtrl.text.trim(),
                                    ),
                                    icon:
                                        const Icon(Icons.copy_rounded, size: 18),
                                  ),
                                  IconButton(
                                    tooltip: 'Buat Secret Acak',
                                    onPressed: _regenerateSecret,
                                    icon: const Icon(
                                      Icons.autorenew_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: listenerConnected
                                  ? scheme.tertiaryContainer
                                      .withValues(alpha: 0.5)
                                  : M3Theme.warningBg(context),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  listenerConnected
                                      ? Icons.link_rounded
                                      : Icons.link_off_rounded,
                                  size: 18,
                                  color: listenerConnected
                                      ? scheme.onTertiaryContainer
                                      : M3Theme.warningFg(context),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    listenerConnected
                                        ? 'Notif Listener terhubung${listenerLastApp.isNotEmpty ? ' ($listenerLastApp)' : ''} • ${BillingCalculator.formatDateTime(listenerLastPing)}'
                                        : 'Belum ada komunikasi dari aplikasi Notification Listener. Hubungkan aplikasi listener ke URL & Secret di atas agar Uji Webhook aktif.',
                                    style: TextStyle(
                                      fontSize: 11.4,
                                      fontWeight: FontWeight.w600,
                                      color: listenerConnected
                                          ? scheme.onTertiaryContainer
                                          : M3Theme.warningFg(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: (!listenerConnected || _testingWebhook)
                                ? null
                                : _testWebhook,
                            icon: _testingWebhook
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.sensors_rounded,
                                    size: 17,
                                  ),
                            label: Text(
                              listenerConnected
                                  ? 'Uji Webhook Listener'
                                  : 'Uji Webhook (Menunggu Koneksi Listener)',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded),
                    label: const Text('Simpan Konfigurasi QRIS & Listener'),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _copyableInfoRow(
    BuildContext context, {
    required String label,
    required String value,
    required VoidCallback onCopy,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.8,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: M3Theme.monoStyle(
                    context,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Salin $label',
            onPressed: onCopy,
            icon: const Icon(Icons.copy_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}
