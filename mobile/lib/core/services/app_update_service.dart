import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/m3_theme.dart';
import '../widgets/app_toast.dart';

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
/// Mendukung perbandingan semver otomatis & popup pembaruan langsung unduh file .apk murni.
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
    // Jika ada +build atau -bN, ikutkan sebagai elemen ke-4 agar build lebih baru tetap terdeteksi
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

  /// Tampilkan Popup Permintaan Update M3 yang langsung mengunduh file .apk dari GitHub Release.
  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo info,
  ) async {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return Dialog(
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
                const Text(
                  'Pembaruan Aplikasi Tersedia',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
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
                      'v$currentVersion  →  ${info.tagName}  •  ${info.formattedSize}',
                      style: M3Theme.monoStyle(
                        ctx,
                        fontSize: 11.5,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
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
                          style: M3Theme.monoStyle(ctx, fontSize: 11, color: scheme.primary),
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
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    final uri = Uri.tryParse(info.downloadUrl);
                    if (uri != null) {
                      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
                      if (!launched && context.mounted) {
                        AppToast.error(context, 'Tidak dapat membuka tautan unduhan APK.');
                      } else if (context.mounted) {
                        AppToast.info(context, 'Mengunduh ${info.assetName}...');
                      }
                    }
                  },
                  icon: const Icon(Icons.system_update_rounded, size: 19),
                  label: const Text('Unduh & Perbarui Sekarang'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Nanti Saja'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
