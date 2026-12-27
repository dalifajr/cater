import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/m3_theme.dart';
import '../widgets/app_toast.dart';
import 'apk_installer.dart';

class AppUpdateInfo {
  final String tagName;
  final String version;
  final String title;
  final String releaseNotes;
  final String downloadUrl;
  final String assetName;
  final int assetSizeBytes;
  final String htmlUrl;
  final String? publishedAt;

  const AppUpdateInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.assetName,
    required this.assetSizeBytes,
    required this.htmlUrl,
    this.publishedAt,
  });

  String get formattedSize {
    if (assetSizeBytes <= 0) return '-';
    final mb = assetSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

/// Layanan Pembaruan Aplikasi Cater via GitHub Releases (dalifajr/cater-kpspams).
/// Mendukung perbandingan semver otomatis, unduhan langsung di dalam aplikasi dengan progress bar,
/// dan pemasangan APK langsung via Android FileProvider tanpa membuka browser.
class AppUpdateService {
  static const String githubRepo = 'dalifajr/cater-kpspams';

  /// Diisi otomatis oleh GitHub Actions via --dart-define=APP_VERSION=... & APP_BUILD_NUMBER=...
  static const String currentVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.2.0',
  );
  static const int currentBuildNumber = int.fromEnvironment(
    'APP_BUILD_NUMBER',
    defaultValue: 1,
  );

  static String get currentVersionLabel => 'v$currentVersion (build $currentBuildNumber)';

  final Dio _dio;

  AppUpdateService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
                headers: {
                  'Accept': 'application/vnd.github+json',
                },
              ),
            );

  /// Bersihkan awalan 'v' atau 'V' dan bandingkan 2 versi semver (contoh: '0.2.0' vs '0.2.25').
  static bool isNewerVersion(String current, String latest) {
    final curParts = _parseSemver(current);
    final latParts = _parseSemver(latest);
    final maxLen = curParts.length > latParts.length ? curParts.length : latParts.length;
    for (var i = 0; i < maxLen; i++) {
      final c = i < curParts.length ? curParts[i] : 0;
      final l = i < latParts.length ? latParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  static List<int> _parseSemver(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final core = cleaned.split(RegExp(r'[-+]')).first;
    final parts = core.split('.').map((p) => int.tryParse(p.trim()) ?? 0).toList();
    final buildMatch = RegExp(r'(?:\+|(?:-b|-build\.?))(\d+)$', caseSensitive: false).firstMatch(cleaned);
    if (buildMatch != null) {
      while (parts.length < 3) {
        parts.add(0);
      }
      parts.add(int.tryParse(buildMatch.group(1)!) ?? 0);
    }
    return parts;
  }

  /// Ambil rilis terbaru dari GitHub Releases. Mengembalikan [AppUpdateInfo] jika ada versi lebih baru,
  /// atau `null` jika sudah paling baru.
  Future<({AppUpdateInfo? update, String? latestTag, String? error})> checkForUpdate({
    String? overrideCurrentVersion,
  }) async {
    try {
      final res = await _dio.get('https://api.github.com/repos/$githubRepo/releases/latest');
      if (res.data is! Map) {
        return (update: null, latestTag: null, error: 'Format respon GitHub Release tidak valid.');
      }

      final json = Map<String, dynamic>.from(res.data as Map);
      final tagName = (json['tag_name'] ?? '').toString().trim();
      if (tagName.isEmpty) {
        return (update: null, latestTag: null, error: 'Belum ada rilis aplikasi di GitHub.');
      }

      final normalizedLatest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
      final current = overrideCurrentVersion ?? currentVersion;

      if (!isNewerVersion(current, normalizedLatest)) {
        return (update: null, latestTag: tagName, error: null);
      }

      final assets = ((json['assets'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((a) => (a['name'] ?? '').toString().toLowerCase().endsWith('.apk'))
          .toList();

      Map<String, dynamic>? bestApk;
      if (assets.isNotEmpty) {
        bestApk = assets.firstWhere(
          (a) => (a['name'] ?? '').toString().toLowerCase().contains('arm64'),
          orElse: () => assets.firstWhere(
            (a) => (a['name'] ?? '').toString().toLowerCase().contains('universal'),
            orElse: () => assets.first,
          ),
        );
      }

      final htmlUrl = (json['html_url'] ?? 'https://github.com/$githubRepo/releases/latest').toString();
      final downloadUrl = (bestApk?['browser_download_url'] ?? htmlUrl).toString();
      final assetName = (bestApk?['name'] ?? 'cater-tirta-tama-$tagName.apk').toString();
      final assetSize = (bestApk?['size'] as num? ?? 0).toInt();

      return (
        update: AppUpdateInfo(
          tagName: tagName,
          version: normalizedLatest,
          title: (json['name'] ?? 'Pembaruan $tagName').toString(),
          releaseNotes: (json['body'] ?? 'Perbaikan bug dan peningkatan performa aplikasi Cater.').toString().trim(),
          downloadUrl: downloadUrl,
          assetName: assetName,
          assetSizeBytes: assetSize,
          htmlUrl: htmlUrl,
          publishedAt: json['published_at']?.toString(),
        ),
        latestTag: tagName,
        error: null,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return (update: null, latestTag: null, error: 'Belum ada versi rilis APK di GitHub Release.');
      }
      return (update: null, latestTag: null, error: 'Tidak dapat memeriksa pembaruan (offline / limit API).');
    } catch (e) {
      return (update: null, latestTag: null, error: 'Gagal memeriksa pembaruan: $e');
    }
  }

  /// Tampilkan Popup Pembaruan Aplikasi M3 dengan unduhan & pemasangan langsung di dalam aplikasi (Android).
  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo info,
  ) async {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _AppUpdateDialog(info: info),
    );
  }
}

enum _UpdatePhase { idle, downloading, readyToInstall, needsPermission, error }

class _AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;

  const _AppUpdateDialog({required this.info});

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  _UpdatePhase _phase = _UpdatePhase.idle;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedFilePath;
  String? _errorMessage;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  String _formatMb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  Future<void> _startInAppUpdate() async {
    // Di Flutter Web / Desktop non-Android, fallback aman ke tautan unduh langsung
    if (!ApkInstaller.supportsInAppInstall) {
      final uri = Uri.tryParse(widget.info.downloadUrl);
      if (uri != null) {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!mounted) return;
        Navigator.of(context).pop();
        if (ok) {
          AppToast.info(context, 'Mengunduh ${widget.info.assetName} (mode preview browser).');
        } else {
          AppToast.error(context, 'Tidak dapat membuka tautan unduhan APK.');
        }
      }
      return;
    }

    _cancelToken = CancelToken();
    setState(() {
      _phase = _UpdatePhase.downloading;
      _receivedBytes = 0;
      _totalBytes = widget.info.assetSizeBytes;
      _errorMessage = null;
    });

    try {
      final savedPath = await ApkInstaller.downloadApk(
        url: widget.info.downloadUrl,
        filename: widget.info.assetName,
        cancelToken: _cancelToken,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
      );

      if (!mounted) return;
      _downloadedFilePath = savedPath;
      await _triggerInstall();
    } on DioException catch (e) {
      if (!mounted) return;
      if (CancelToken.isCancel(e)) {
        setState(() {
          _phase = _UpdatePhase.idle;
          _errorMessage = null;
        });
        return;
      }
      setState(() {
        _phase = _UpdatePhase.error;
        _errorMessage = 'Gagal mengunduh APK: ${e.message ?? "Koneksi terputus"}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _UpdatePhase.error;
        _errorMessage = 'Gagal menyiapkan pembaruan: $e';
      });
    }
  }

  Future<void> _triggerInstall() async {
    final path = _downloadedFilePath;
    if (path == null) return;

    try {
      final status = await ApkInstaller.installApk(path);
      if (!mounted) return;
      if (status == 'needs_permission') {
        setState(() => _phase = _UpdatePhase.needsPermission);
      } else {
        setState(() => _phase = _UpdatePhase.readyToInstall);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _UpdatePhase.error;
        _errorMessage = 'Gagal membuka pemasang APK: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final info = widget.info;
    final double? progress =
        _totalBytes > 0 ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0) : null;
    final pctText = progress != null ? '${(progress * 100).toStringAsFixed(0)}%' : '...';

    return PopScope(
      canPop: _phase != _UpdatePhase.downloading,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ClipOval(
                  child: Image.asset(
                    'assets/images/logo_tirta_tama.png',
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _phase == _UpdatePhase.downloading
                    ? 'Mengunduh Pembaruan...'
                    : _phase == _UpdatePhase.readyToInstall
                        ? 'Siap Dipasang'
                        : 'Pembaruan Aplikasi Tersedia',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'v${AppUpdateService.currentVersion}  →  ${info.tagName}  •  ${info.formattedSize}',
                    style: M3Theme.monoStyle(
                      context,
                      fontSize: 11.5,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // ── State 1: Idle (Catatan Rilis) ──
              if (_phase == _UpdatePhase.idle) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  constraints: const BoxConstraints(maxHeight: 160),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.assetName,
                          style: M3Theme.monoStyle(context, fontSize: 11, color: scheme.primary),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          info.releaseNotes.isNotEmpty
                              ? info.releaseNotes
                              : 'Perbaikan bug dan peningkatan fitur terbaru.',
                          style: TextStyle(fontSize: 12.5, color: scheme.onSurface, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _startInAppUpdate,
                  icon: const Icon(Icons.system_update_rounded, size: 19),
                  label: const Text('Unduh & Pasang Sekarang'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Nanti Saja'),
                ),
              ]

              // ── State 2: Downloading di dalam aplikasi ──
              else if (_phase == _UpdatePhase.downloading) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Mengunduh APK...',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          Text(
                            pctText,
                            style: M3Theme.monoStyle(context, fontSize: 13, color: scheme.primary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          color: scheme.primary,
                          backgroundColor: scheme.outlineVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _totalBytes > 0
                            ? '${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)}'
                            : _formatMb(_receivedBytes),
                        textAlign: TextAlign.right,
                        style: M3Theme.monoStyle(
                          context,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: () => _cancelToken?.cancel('Dibatalkan pengguna'),
                  child: const Text('Batalkan Unduhan'),
                ),
              ]

              // ── State 3: Butuh izin "Instal aplikasi tak dikenal" ──
              else if (_phase == _UpdatePhase.needsPermission) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: M3Theme.warningBg(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'File APK sudah selesai diunduh! Aktifkan izin "Izinkan dari sumber ini" pada pengaturan Android yang terbuka, lalu tekan tombol Pasang Sekarang di bawah.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: M3Theme.warningFg(context),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _triggerInstall,
                  icon: const Icon(Icons.install_mobile_rounded, size: 19),
                  label: const Text('Pasang Sekarang'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ]

              // ── State 4: Unduhan selesai & installer sudah dipicu ──
              else if (_phase == _UpdatePhase.readyToInstall) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: scheme.onTertiaryContainer, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Unduhan selesai. Ikuti dialog pemasangan Android untuk menyelesaikan pembaruan.',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _triggerInstall,
                  icon: const Icon(Icons.install_mobile_rounded, size: 19),
                  label: const Text('Buka Pemasang APK'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ]

              // ── State 5: Error ──
              else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMessage ?? 'Terjadi kesalahan saat mengunduh pembaruan.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _startInAppUpdate,
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                  label: const Text('Coba Unduh Lagi'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
