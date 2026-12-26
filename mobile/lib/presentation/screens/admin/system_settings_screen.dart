import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/database_provider.dart';
import '../../../data/models/models.dart';

class SystemSettingsScreen extends ConsumerStatefulWidget {
  const SystemSettingsScreen({super.key});

  @override
  ConsumerState<SystemSettingsScreen> createState() => _SystemSettingsScreenState();
}

class _SystemSettingsScreenState extends ConsumerState<SystemSettingsScreen> {
  SystemSettingModel? _settings;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() => _isLoading = true);
    final repo = ref.read(systemSettingRepositoryProvider);
    final settings = await repo.getSettings();
    if (mounted) {
      setState(() {
        _settings = settings;
        _isLoading = false;
      });
    }
  }

  Future<void> _updateSetting(String type, bool value) async {
    if (_settings == null) return;

    SystemSettingModel newSettings;
    switch (type) {
      case 'ocr':
        newSettings = _settings!.copyWith(enableOcr: value);
        break;
      case 'photo':
        newSettings = _settings!.copyWith(requireMeterPhoto: value);
        break;
      case 'auto_billing':
        newSettings = _settings!.copyWith(enableAutoBilling: value);
        break;
      default:
        return;
    }

    final repo = ref.read(systemSettingRepositoryProvider);
    await repo.updateSettings(newSettings);
    setState(() {
      _settings = newSettings;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pengaturan sistem berhasil diperbarui'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Setelan Sistem'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                      children: [
                        SwitchListTile(
                          secondary: Icon(Icons.document_scanner_rounded, color: Colors.blue.shade700),
                          title: const Text('Aktifkan Scan Meter OCR'),
                          subtitle: const Text('Membaca angka stan meter otomatis dari foto meteran via Google ML Kit.'),
                          value: _settings?.enableOcr ?? false,
                          onChanged: (val) => _updateSetting('ocr', val),
                        ),
                        const Divider(),
                        SwitchListTile(
                          secondary: Icon(Icons.camera_alt_rounded, color: Colors.blue.shade700),
                          title: const Text('Wajib Unggah Foto Meteran'),
                          subtitle: const Text('Petugas cater wajib mengambil foto meteran fisik sebelum menyimpan data.'),
                          value: _settings?.requireMeterPhoto ?? true,
                          onChanged: (val) => _updateSetting('photo', val),
                        ),
                        const Divider(),
                        SwitchListTile(
                          secondary: Icon(Icons.bolt_rounded, color: Colors.blue.shade700),
                          title: const Text('Penerbitan Tagihan Otomatis'),
                          subtitle: const Text('Tagihan langsung terbit otomatis tanpa review manual petugas cater.'),
                          value: _settings?.enableAutoBilling ?? false,
                          onChanged: (val) => _updateSetting('auto_billing', val),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
