import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/water_ui_widgets.dart';
import '../../providers/cater_providers.dart';

/// ── Laman Detail Kelompok Pengelola (Kop Surat PDF & Excel Dinamis + Wilayah Indonesia + Logo KP) ──
class AdminOrgProfileScreen extends ConsumerStatefulWidget {
  const AdminOrgProfileScreen({super.key});

  @override
  ConsumerState<AdminOrgProfileScreen> createState() =>
      _AdminOrgProfileScreenState();
}

class _AdminOrgProfileScreenState extends ConsumerState<AdminOrgProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _postalCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _uploadingLogo = false;
  bool _loadingRegion = false;

  String? _provinceId;
  String _provinceName = '';
  String? _regencyId;
  String _regencyName = '';
  String? _districtId;
  String _districtName = '';
  String? _villageId;
  String _villageName = '';

  String _logoMode = 'preset';
  String _logoPreset = 'tirta-tama-default.png';
  bool _hasUploadedLogo = false;
  String _logoUrl = '';
  List<Map<String, dynamic>> _presetLogos = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _postalCtrl.dispose();
    super.dispose();
  }

  void _applyPayload(Map<String, dynamic> data) {
    _nameCtrl.text = (data['org_name'] ?? 'KP-SPAMS Tirta Tama').toString();
    _addressCtrl.text = (data['org_address'] ?? '').toString();
    _postalCtrl.text = (data['org_postal_code'] ?? '').toString();
    _provinceId = data['org_province_id']?.toString();
    _provinceName = (data['org_province'] ?? '').toString();
    _regencyId = data['org_regency_id']?.toString();
    _regencyName = (data['org_regency'] ?? '').toString();
    _districtId = data['org_district_id']?.toString();
    _districtName = (data['org_district'] ?? '').toString();
    _villageId = data['org_village_id']?.toString();
    _villageName = (data['org_village'] ?? '').toString();
    _logoMode = (data['org_logo_mode'] ?? 'preset').toString();
    _logoPreset = (data['org_logo_preset'] ?? 'tirta-tama-default.png').toString();
    _hasUploadedLogo = data['org_logo_has_upload'] == true;
    _logoUrl = (data['org_logo_url'] ?? '').toString();
    _presetLogos = ((data['preset_logos'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiClientProvider).getJson('/api/v1/admin/org-profile');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (!mounted) return;
      setState(() {
        _applyPayload(data);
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
    if (_nameCtrl.text.trim().isEmpty) {
      AppToast.warning(context, 'Nama kelompok pengelola wajib diisi.');
      return;
    }
    setState(() => _saving = true);
    try {
      final res = await ref.read(apiClientProvider).putJson(
        '/api/v1/admin/org-profile',
        data: {
          'org_name': _nameCtrl.text.trim(),
          'org_address': _addressCtrl.text.trim(),
          'org_province': _provinceName,
          'org_province_id': _provinceId,
          'org_regency': _regencyName,
          'org_regency_id': _regencyId,
          'org_district': _districtName,
          'org_district_id': _districtId,
          'org_village': _villageName,
          'org_village_id': _villageId,
          'org_postal_code': _postalCtrl.text.trim(),
          'org_logo_mode': _logoMode,
          'org_logo_preset': _logoPreset,
        },
      );
      if (res['data'] is Map && mounted) {
        setState(() {
          _applyPayload(Map<String, dynamic>.from(res['data'] as Map));
        });
      }
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Detail kelompok pengelola berhasil disimpan.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickAndUploadLogo() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 90,
    );
    if (picked == null) return;

    setState(() => _uploadingLogo = true);
    try {
      final bytes = await picked.readAsBytes();
      final res = await ref.read(apiClientProvider).uploadOrgLogo(
            bytes: bytes,
            filename: picked.name.isNotEmpty ? picked.name : 'kp_logo.png',
          );
      if (res['data'] is Map && mounted) {
        setState(() {
          _applyPayload(Map<String, dynamic>.from(res['data'] as Map));
        });
      }
      if (!mounted) return;
      AppToast.success(
        context,
        (res['message'] ?? 'Logo kustom berhasil diunggah.').toString(),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<List<Map<String, String>>> _fetchRegion(String endpoint) async {
    setState(() => _loadingRegion = true);
    try {
      final res = await ref.read(apiClientProvider).getJson(endpoint);
      final list = ((res['data'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => {
                'id': (e['id'] ?? '').toString(),
                'name': (e['name'] ?? '').toString(),
                if (e['postal_code'] != null)
                  'postal_code': e['postal_code'].toString(),
              })
          .where((e) => e['id']!.isNotEmpty && e['name']!.isNotEmpty)
          .toList();
      if (list.isEmpty && mounted) {
        AppToast.warning(context, 'Daftar wilayah kosong atau gagal dimuat.');
      }
      return list;
    } catch (e) {
      if (mounted) AppToast.error(context, e.toString());
      return const [];
    } finally {
      if (mounted) setState(() => _loadingRegion = false);
    }
  }

  Future<void> _pickProvince() async {
    final list = await _fetchRegion('/api/v1/admin/wilayah/provinces');
    if (!mounted || list.isEmpty) return;
    final picked = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.map_outlined,
      title: 'Pilih Provinsi',
      subtitle: 'Data wilayah resmi Indonesia (38 provinsi)',
      searchable: true,
      searchHint: 'Cari provinsi...',
      selectedValue: _provinceId,
      options: list
          .map((e) => SkySelectorOption(value: e['id']!, label: e['name']!))
          .toList(),
    );
    if (picked == null) return;
    final row = list.firstWhere((e) => e['id'] == picked);
    setState(() {
      if (_provinceId != picked) {
        _regencyId = null;
        _regencyName = '';
        _districtId = null;
        _districtName = '';
        _villageId = null;
        _villageName = '';
      }
      _provinceId = picked;
      _provinceName = row['name']!;
    });
  }

  Future<void> _pickRegency() async {
    if (_provinceId == null || _provinceId!.isEmpty) {
      AppToast.warning(context, 'Pilih provinsi terlebih dahulu.');
      return;
    }
    final list = await _fetchRegion('/api/v1/admin/wilayah/regencies/$_provinceId');
    if (!mounted || list.isEmpty) return;
    final picked = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.location_city_outlined,
      title: 'Pilih Kota / Kabupaten',
      subtitle: _provinceName,
      searchable: true,
      searchHint: 'Cari kota / kabupaten...',
      selectedValue: _regencyId,
      options: list
          .map((e) => SkySelectorOption(value: e['id']!, label: e['name']!))
          .toList(),
    );
    if (picked == null) return;
    final row = list.firstWhere((e) => e['id'] == picked);
    setState(() {
      if (_regencyId != picked) {
        _districtId = null;
        _districtName = '';
        _villageId = null;
        _villageName = '';
      }
      _regencyId = picked;
      _regencyName = row['name']!;
    });
  }

  Future<void> _pickDistrict() async {
    if (_regencyId == null || _regencyId!.isEmpty) {
      AppToast.warning(context, 'Pilih kota / kabupaten terlebih dahulu.');
      return;
    }
    final list = await _fetchRegion('/api/v1/admin/wilayah/districts/$_regencyId');
    if (!mounted || list.isEmpty) return;
    final picked = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.domain_outlined,
      title: 'Pilih Kecamatan',
      subtitle: _regencyName,
      searchable: true,
      searchHint: 'Cari kecamatan...',
      selectedValue: _districtId,
      options: list
          .map((e) => SkySelectorOption(value: e['id']!, label: e['name']!))
          .toList(),
    );
    if (picked == null) return;
    final row = list.firstWhere((e) => e['id'] == picked);
    setState(() {
      if (_districtId != picked) {
        _villageId = null;
        _villageName = '';
      }
      _districtId = picked;
      _districtName = row['name']!;
    });
  }

  Future<void> _pickVillage() async {
    if (_districtId == null || _districtId!.isEmpty) {
      AppToast.warning(context, 'Pilih kecamatan terlebih dahulu.');
      return;
    }
    final list = await _fetchRegion('/api/v1/admin/wilayah/villages/$_districtId');
    if (!mounted || list.isEmpty) return;
    final picked = await SkySelectorSheet.show<String>(
      context,
      icon: Icons.holiday_village_outlined,
      title: 'Pilih Desa / Kelurahan',
      subtitle: _districtName,
      searchable: true,
      searchHint: 'Cari desa / kelurahan...',
      selectedValue: _villageId,
      options: list
          .map((e) => SkySelectorOption(value: e['id']!, label: e['name']!))
          .toList(),
    );
    if (picked == null) return;
    final row = list.firstWhere((e) => e['id'] == picked);
    setState(() {
      _villageId = picked;
      _villageName = row['name']!;
      final autoPostal = row['postal_code'];
      if (autoPostal != null && autoPostal.isNotEmpty) {
        _postalCtrl.text = autoPostal;
      }
    });
  }

  String _activePreviewLogoUrl() {
    if (_logoMode == 'upload' && _hasUploadedLogo && _logoUrl.isNotEmpty) {
      return _logoUrl;
    }
    final found = _presetLogos.where((p) => p['id'] == _logoPreset).firstOrNull;
    if (found != null && (found['url'] ?? '').toString().isNotEmpty) {
      return found['url'].toString();
    }
    return _logoUrl;
  }

  Widget _regionField({
    required IconData icon,
    required String label,
    required String value,
    required String hint,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _loadingRegion ? null : onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 19),
          suffixIcon: _loadingRegion
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : const Icon(Icons.keyboard_arrow_down_rounded),
        ),
        child: Text(
          value.trim().isEmpty ? hint : value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: value.trim().isEmpty ? FontWeight.w400 : FontWeight.w600,
            color: value.trim().isEmpty
                ? scheme.onSurfaceVariant
                : scheme.onSurface,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final previewLogo = _activePreviewLogoUrl();
    final villageClean = _villageName
        .replaceFirst(RegExp(r'^(Desa|Kelurahan|Kel\.)\s+', caseSensitive: false), '')
        .trim();
    final districtClean = _districtName
        .replaceFirst(RegExp(r'^(Kecamatan|Kec\.)\s+', caseSensitive: false), '')
        .trim();
    final lineDesaKec = [
      if (villageClean.isNotEmpty) 'DESA $villageClean',
      if (districtClean.isNotEmpty) 'KECAMATAN $districtClean',
    ].join(' ').toUpperCase();
    final lineKabProv = [
      if (_regencyName.trim().isNotEmpty) _regencyName.trim(),
      if (_provinceName.trim().isNotEmpty) _provinceName.trim(),
    ].join(' - ').toUpperCase();
    final lineAlamat = [
      if (_addressCtrl.text.trim().isNotEmpty) _addressCtrl.text.trim(),
      if (villageClean.isNotEmpty) 'Desa $villageClean',
      if (districtClean.isNotEmpty) 'Kec. $districtClean',
      if (_postalCtrl.text.trim().isNotEmpty) 'Kode Pos ${_postalCtrl.text.trim()}',
    ].join('  ');

    return SkyHorizonPageShell(
      title: 'Detail Kelompok Pengelola',
      subtitle: 'Identitas KP, alamat wilayah & logo kop surat PDF/Excel',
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
                // ── 1. Pratinjau Kop Surat Langsung ──
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.article_outlined, size: 17, color: scheme.primary),
                            const SizedBox(width: 6),
                            const Text(
                              'Pratinjau Kop Surat Dokumen',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: previewLogo.isNotEmpty
                                        ? Image.network(
                                            previewLogo,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, _, _) => const Icon(
                                              Icons.water_drop_rounded,
                                              color: Color(0xFF0959B8),
                                            ),
                                          )
                                        : const Icon(
                                            Icons.water_drop_rounded,
                                            color: Color(0xFF0959B8),
                                          ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        const Text(
                                          'KELOMPOK PENGELOLA SARANA PRASARANA AIR MINUM & SANITASI',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 6.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.black87,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          _nameCtrl.text.trim().isEmpty
                                              ? 'KP-SPAMS TIRTA TAMA'
                                              : _nameCtrl.text.trim().toUpperCase(),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.black,
                                          ),
                                        ),
                                        if (lineDesaKec.isNotEmpty)
                                          Text(
                                            lineDesaKec,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 7,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black87,
                                            ),
                                          ),
                                        if (lineKabProv.isNotEmpty)
                                          Text(
                                            lineKabProv,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 6.8,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black87,
                                            ),
                                          ),
                                        if (lineAlamat.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            lineAlamat,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 6.2,
                                              color: Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Container(height: 1, color: Colors.black),
                              const SizedBox(height: 2),
                              Container(height: 2.2, color: Colors.black),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── 2. Pilihan Logo (6 Preset Bebas Hak Cipta + Unggah Kustom) ──
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Logo Kelompok Pengelola',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Pilih logo bebas hak cipta atau unggah logo KP sendiri (PNG/JPG/WebP, maks 2 MB).',
                          style: TextStyle(fontSize: 11.6, color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _presetLogos.length,
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                            childAspectRatio: 0.92,
                          ),
                          itemBuilder: (_, idx) {
                            final p = _presetLogos[idx];
                            final id = (p['id'] ?? '').toString();
                            final label = (p['label'] ?? '').toString();
                            final url = (p['url'] ?? '').toString();
                            final selected = _logoMode == 'preset' && _logoPreset == id;
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => setState(() {
                                _logoMode = 'preset';
                                _logoPreset = id;
                              }),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? scheme.primaryContainer
                                      : scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected
                                        ? scheme.primary
                                        : scheme.outlineVariant,
                                    width: selected ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Image.network(
                                        url,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, _, _) =>
                                            const Icon(Icons.water_drop_outlined),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 10.2,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: selected
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _uploadingLogo ? null : _pickAndUploadLogo,
                          icon: _uploadingLogo
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.upload_rounded, size: 18),
                          label: Text(
                            _logoMode == 'upload' && _hasUploadedLogo
                                ? 'Ganti Logo Kustom (Aktif)'
                                : 'Unggah Logo Sendiri',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── 3. Identitas & Dropdown Alamat Indonesia ──
                Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Identitas & Alamat KP-SPAMS',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _nameCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Nama KP',
                            hintText: 'Contoh: KP-SPAMS Tirta Tama',
                            prefixIcon: Icon(Icons.badge_outlined, size: 19),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _addressCtrl,
                          onChanged: (_) => setState(() {}),
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Alamat (Jalan / Blok / RT / RW)',
                            hintText: 'Contoh: Jl. Blok H RT003/RW004',
                            prefixIcon: Icon(Icons.home_outlined, size: 19),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _regionField(
                          icon: Icons.map_outlined,
                          label: 'Provinsi',
                          value: _provinceName,
                          hint: 'Pilih provinsi...',
                          onTap: _pickProvince,
                        ),
                        const SizedBox(height: 10),
                        _regionField(
                          icon: Icons.location_city_outlined,
                          label: 'Kota / Kabupaten',
                          value: _regencyName,
                          hint: 'Pilih kota / kabupaten...',
                          onTap: _pickRegency,
                        ),
                        const SizedBox(height: 10),
                        _regionField(
                          icon: Icons.domain_outlined,
                          label: 'Kecamatan',
                          value: _districtName,
                          hint: 'Pilih kecamatan...',
                          onTap: _pickDistrict,
                        ),
                        const SizedBox(height: 10),
                        _regionField(
                          icon: Icons.holiday_village_outlined,
                          label: 'Desa / Kelurahan',
                          value: _villageName,
                          hint: 'Pilih desa / kelurahan...',
                          onTap: _pickVillage,
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _postalCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: TextInputType.number,
                          maxLength: 5,
                          decoration: const InputDecoration(
                            labelText: 'Kode Pos',
                            hintText: 'Contoh: 32191',
                            prefixIcon: Icon(Icons.markunread_mailbox_outlined, size: 19),
                            counterText: '',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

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
                  label: const Text('Simpan Detail Kelompok Pengelola'),
                ),
              ],
            ),
    );
  }
}
