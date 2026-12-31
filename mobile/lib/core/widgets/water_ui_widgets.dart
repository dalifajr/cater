import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/m3_theme.dart';

/// Kurva horizon air statis halus untuk jangkar identitas visual "Sky Horizon Split".
class WaterHorizonBackground extends StatelessWidget {
  final double height;
  final double primaryOpacity;
  final double secondaryOpacity;
  final bool onDarkBackground;

  const WaterHorizonBackground({
    super.key,
    this.height = 140,
    this.primaryOpacity = 0.08,
    this.secondaryOpacity = 0.05,
    this.onDarkBackground = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boost = isDark ? 1.35 : 1.0;

    final pColor = onDarkBackground
        ? Colors.white.withValues(alpha: primaryOpacity.clamp(0.0, 0.20))
        : scheme.primary.withValues(alpha: (primaryOpacity * boost).clamp(0.0, 0.22));
    final sColor = onDarkBackground
        ? Colors.white.withValues(alpha: secondaryOpacity.clamp(0.0, 0.14))
        : scheme.secondary.withValues(alpha: (secondaryOpacity * boost).clamp(0.0, 0.18));

    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _WaterHorizonPainter(
            primaryColor: pColor,
            secondaryColor: sColor,
          ),
        ),
      ),
    );
  }
}

class _WaterHorizonPainter extends CustomPainter {
  final Color primaryColor;
  final Color secondaryColor;

  const _WaterHorizonPainter({
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p1 = Paint()..color = primaryColor;
    final path1 = Path()
      ..lineTo(0, size.height * 0.72)
      ..cubicTo(
        size.width * 0.28,
        size.height * 1.02,
        size.width * 0.64,
        size.height * 0.42,
        size.width,
        size.height * 0.70,
      )
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path1, p1);

    final p2 = Paint()..color = secondaryColor;
    final path2 = Path()
      ..lineTo(0, size.height * 0.48)
      ..cubicTo(
        size.width * 0.36,
        size.height * 0.76,
        size.width * 0.70,
        size.height * 0.18,
        size.width,
        size.height * 0.46,
      )
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path2, p2);
  }

  @override
  bool shouldRepaint(covariant _WaterHorizonPainter oldDelegate) =>
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor;
}

/// Panel Header Biru Langit "Sky Horizon Split" (Varian F) dengan aksen gelombang air halus.
/// Dipakai sebagai jangkar kontras di atas lembar melengkung pada setiap layar utama.
class SkyHorizonHeader extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool roundedBottom;

  const SkyHorizonHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 6, 16, 20),
    this.roundedBottom = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: M3Theme.skyHeaderGradient(context),
        borderRadius: roundedBottom
            ? const BorderRadius.vertical(bottom: Radius.circular(26))
            : null,
      ),
      child: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: WaterHorizonBackground(
              height: 110,
              primaryOpacity: 0.08,
              secondaryOpacity: 0.05,
              onDarkBackground: true,
            ),
          ),
          Padding(
            padding: padding,
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Lembar konten utama melengkung di bawah SkyHorizonHeader (radius atas 26px).
class SkyHorizonSheet extends StatelessWidget {
  final Widget child;
  final double overlapTop;

  const SkyHorizonSheet({
    super.key,
    required this.child,
    this.overlapTop = 20,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Transform.translate(
      offset: Offset(0, -overlapTop),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: child,
      ),
    );
  }
}

/// Item tombol pada Overlapping 3-Action Dock (Varian F — Sky Horizon Split).
class SkyDockActionItem {
  final IconData icon;
  final String label;
  final Color iconBg;
  final Color iconFg;
  final int badgeCount;
  final VoidCallback onTap;

  const SkyDockActionItem({
    required this.icon,
    required this.label,
    required this.iconBg,
    required this.iconFg,
    this.badgeCount = 0,
    required this.onTap,
  });
}

/// Dock 3 tombol aksi cepat melayang di perbatasan kurva SkyHorizonHeader & lembar utama.
class SkyOverlappingDock extends StatelessWidget {
  final List<SkyDockActionItem> items;

  const SkyOverlappingDock({
    super.key,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.34)
                : M3Theme.skyDeep.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: items.map((item) {
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: item.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: item.iconBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(item.icon, size: 21, color: item.iconFg),
                        ),
                        if (item.badgeCount > 0)
                          Positioned(
                            top: -5,
                            right: -6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.error,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${item.badgeCount}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Header seragam untuk seluruh Modal Bottom Sheet pada aplikasi Cater Android.
class WaterModalSheetHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? iconBg;
  final Color? iconColor;
  final Widget? trailing;

  const WaterModalSheetHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.iconBg,
    this.iconColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg ?? scheme.primaryContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              size: 20,
              color: iconColor ?? scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Ikon badge lingkaran tonal untuk seluruh Dialog aplikasi Android Cater.
class WaterDialogIconBadge extends StatelessWidget {
  final IconData icon;
  final Color? background;
  final Color? foreground;

  const WaterDialogIconBadge({
    super.key,
    required this.icon,
    this.background,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: background ?? scheme.primaryContainer,
        shape: BoxShape.circle,
        border: Border.all(
          color: (foreground ?? scheme.primary).withValues(alpha: 0.22),
        ),
      ),
      child: Icon(
        icon,
        size: 26,
        color: foreground ?? scheme.onPrimaryContainer,
      ),
    );
  }
}

/// Bar atas transparan yang menyatu di dalam SkyHorizonHeader (menggantikan AppBar ganda).
class SkyHorizonTopBar extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool showBack;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final bool includeStatusBarPadding;

  const SkyHorizonTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.showBack = false,
    this.onBack,
    this.actions = const [],
    this.includeStatusBarPadding = false,
  });

  @override
  Widget build(BuildContext context) {
    final topPad = includeStatusBarPadding ? MediaQuery.of(context).padding.top : 0.0;
    final canPop = showBack || (leading == null && Navigator.of(context).canPop() && onBack != null);

    return Padding(
      padding: EdgeInsets.only(top: topPad),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 10),
          ] else if (showBack || canPop) ...[
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.8,
                      color: Colors.white.withValues(alpha: 0.84),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: 6),
            Row(mainAxisSize: MainAxisSize.min, children: actions),
          ],
        ],
      ),
    );
  }
}

/// Tombol aksi bulat/kotak halus di atas SkyHorizonHeader.
class SkyHeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool loading;
  final int badgeCount;

  const SkyHeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.loading = false,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    Widget child = loading
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Icon(icon, color: Colors.white, size: 20);

    if (badgeCount > 0 && !loading) {
      child = Badge.count(count: badgeCount, child: child);
    }

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: loading ? null : onPressed,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(11),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Template halaman tunggal Varian F (Sky Horizon Split) tanpa AppBar ganda.
/// Mendukung mode embedded (di dalam tab NavigationBar) maupun standalone (route penuh).
class SkyHorizonPageShell extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool embedded;
  final bool showBack;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Widget? headerContent;
  final Widget body;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final bool pinnedHeader;

  const SkyHorizonPageShell({
    super.key,
    required this.title,
    this.subtitle,
    this.embedded = false,
    this.showBack = false,
    this.onBack,
    this.actions = const [],
    this.headerContent,
    required this.body,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.pinnedHeader = true,
  });

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final header = SkyHorizonHeader(
      roundedBottom: pinnedHeader,
      padding: EdgeInsets.fromLTRB(
        16,
        topInset + 10,
        16,
        headerContent != null ? 16 : 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SkyHorizonTopBar(
            title: title,
            subtitle: subtitle,
            showBack: showBack || !embedded,
            onBack: onBack,
            actions: actions,
          ),
          if (headerContent != null) ...[
            const SizedBox(height: 12),
            headerContent!,
          ],
        ],
      ),
    );

    final content = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(child: body),
        ],
      ),
    );

    if (embedded) {
      if (floatingActionButton != null) {
        return Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: content,
          floatingActionButton: floatingActionButton,
        );
      }
      return content;
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: content,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}

/// Pasangan kunci-nilai terstruktur untuk menggantikan dump teks mentah `\n`.
class SkyKeyValueItem {
  final String label;
  final String value;
  final bool mono;
  final Color? valueColor;

  const SkyKeyValueItem({
    required this.label,
    required this.value,
    this.mono = false,
    this.valueColor,
  });
}

/// Kartu rincian kunci-nilai rapi bergaya Varian F.
class SkyKeyValueCard extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final List<SkyKeyValueItem> items;

  const SkyKeyValueCard({
    super.key,
    this.title,
    this.trailing,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null || trailing != null) ...[
              Row(
                children: [
                  if (title != null)
                    Expanded(
                      child: Text(
                        title!,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 8),
            ],
            for (int i = 0; i < items.length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        items[i].label,
                        style: TextStyle(
                          fontSize: 12.2,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 7,
                      child: Text(
                        items[i].value,
                        textAlign: TextAlign.right,
                        style: items[i].mono
                            ? M3Theme.monoStyle(
                                context,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: items[i].valueColor ?? scheme.onSurface,
                              )
                            : TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: items[i].valueColor ?? scheme.onSurface,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              if (i < items.length - 1)
                Divider(
                  height: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.55),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pemetaan terpusat untuk menerjemahkan nilai enum snake_case API menjadi label Indonesia.
class SkyStatusLabels {
  SkyStatusLabels._();

  static String format(String? raw) {
    final key = (raw ?? '').trim().toLowerCase();
    switch (key) {
      case 'lunas':
        return 'Lunas';
      case 'belum_bayar':
        return 'Belum Bayar';
      case 'menunggu_verifikasi_setoran':
        return 'Lunas (Via Petugas)';
      case 'diterima_petugas':
        return 'Diterima Petugas';
      case 'masuk_kas':
        return 'Masuk Kas';
      case 'dibatalkan':
        return 'Dibatalkan';
      case 'parsial':
      case 'sebagian':
        return 'Sebagian';
      case 'tercukupi':
        return 'Tercukupi';
      case 'belum':
      case 'belum_disetor':
        return 'Belum Disetor';
      case 'tunai_cater':
        return 'Tunai Petugas';
      case 'tunai_bendahara':
        return 'Tunai Kantor';
      case 'midtrans':
      case 'cashless':
        return 'Cashless';
      case 'settlement':
      case 'capture':
        return 'Lunas';
      case 'pending':
        return 'Menunggu Bayar';
      case 'expire':
        return 'Kedaluwarsa';
      case 'cancel':
        return 'Dibatalkan';
      case 'deny':
      case 'failure':
        return 'Gagal';
      case 'pembacaan_meter':
        return 'Koreksi Meter';
      case 'setoran_cater':
        return 'Pembatalan Setoran';
      case 'pembayaran':
        return 'Koreksi Pembayaran';
      case 'versi_tarif':
        return 'Usulan Tarif';
      case 'menunggu':
        return 'Menunggu';
      case 'menunggu_persetujuan':
        return 'Menunggu Persetujuan';
      case 'disetujui':
        return 'Disetujui';
      case 'ditolak':
        return 'Ditolak';
      case 'aktif':
        return 'Aktif';
      case 'nonaktif':
        return 'Nonaktif';
      case 'arsip':
        return 'Arsip';
      case 'draft':
        return 'Draf';
      case 'dibuka':
        return 'Dibuka';
      case 'ditutup':
        return 'Ditutup';
      case 'normal':
        return 'Normal';
      case 'pergantian_meter':
        return 'Ganti Meter';
      case 'pengecualian':
        return 'Pengecualian';
      case 'tervalidasi':
        return 'Tervalidasi';
      case 'butuh_tinjauan':
        return 'Perlu Tinjauan';
      case 'dikoreksi':
        return 'Dikoreksi';
      default:
        if (key.isEmpty) return '-';
        return key
            .split('_')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
    }
  }

  static ({Color bg, Color fg}) colors(BuildContext context, String? raw) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final key = (raw ?? '').trim().toLowerCase();

    switch (key) {
      case 'lunas':
      case 'masuk_kas':
      case 'tercukupi':
      case 'settlement':
      case 'capture':
      case 'disetujui':
      case 'aktif':
      case 'dibuka':
      case 'tervalidasi':
      case 'menunggu_verifikasi_setoran':
        return (bg: scheme.tertiaryContainer, fg: scheme.onTertiaryContainer);
      case 'belum_bayar':
      case 'belum_disetor':
      case 'belum':
      case 'dibatalkan':
      case 'cancel':
      case 'deny':
      case 'failure':
      case 'ditolak':
      case 'nonaktif':
      case 'ditutup':
        return (bg: scheme.errorContainer, fg: scheme.onErrorContainer);
      case 'parsial':
      case 'sebagian':
      case 'pending':
      case 'menunggu':
      case 'menunggu_persetujuan':
      case 'diterima_petugas':
      case 'butuh_tinjauan':
      case 'expire':
        return (
          bg: isDark ? const Color(0xFF422C08) : M3Theme.warningSoft,
          fg: isDark ? const Color(0xFFFCD34D) : M3Theme.warningAmber,
        );
      default:
        return (bg: scheme.primaryContainer, fg: scheme.onPrimaryContainer);
    }
  }
}

/// Badge status semantik seragam yang otomatis menerjemahkan snake_case ke bahasa Indonesia.
class SkyStatusPill extends StatelessWidget {
  final String? status;
  final String? labelOverride;
  final IconData? icon;

  const SkyStatusPill({
    super.key,
    required this.status,
    this.labelOverride,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final palette = SkyStatusLabels.colors(context, status);
    final label = labelOverride ?? SkyStatusLabels.format(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: palette.fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: palette.fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar foto profil pengguna seragam (otomatis fallback ke inisial bila belum diunggah).
class SkyUserAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final double size;
  final bool onSkyHeader;
  final bool showEditBadge;
  final VoidCallback? onTap;

  const SkyUserAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.size = 44,
    this.onSkyHeader = true,
    this.showEditBadge = false,
    this.onTap,
  });

  static String initialsOf(String raw) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[^a-zA-Z]'), ''))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPhoto = avatarUrl != null && avatarUrl!.trim().isNotEmpty;
    final bg = onSkyHeader
        ? Colors.white.withValues(alpha: 0.20)
        : scheme.primaryContainer;
    final fg = onSkyHeader ? Colors.white : scheme.onPrimaryContainer;
    final borderColor = onSkyHeader
        ? Colors.white.withValues(alpha: 0.55)
        : scheme.outlineVariant;

    final fallback = Center(
      child: Text(
        initialsOf(name),
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.3,
        ),
      ),
    );

    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasPhoto
          ? Image.network(
              avatarUrl!,
              fit: BoxFit.cover,
              width: size,
              height: size,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
    );

    Widget content = circle;
    if (showEditBadge) {
      content = Stack(
        clipBehavior: Clip.none,
        children: [
          circle,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: M3Theme.skyDeep, width: 1.5),
              ),
              child: const Icon(
                Icons.camera_alt_rounded,
                size: 12.5,
                color: M3Theme.skyDeep,
              ),
            ),
          ),
        ],
      );
    }

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

/// Dialog pratinjau foto meter interaktif (pinch-to-zoom) untuk seluruh peran.
class SkyPhotoLightbox {
  SkyPhotoLightbox._();

  static Future<void> show(
    BuildContext context, {
    required String imageUrl,
    required String title,
    String? subtitle,
  }) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.84),
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          if (subtitle != null && subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Center(
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return const CircularProgressIndicator(color: Colors.white);
                      },
                      errorBuilder: (context, error, stack) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white70,
                            size: 48,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Foto meter gagal dimuat.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
