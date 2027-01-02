import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/billing_calculator.dart';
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
      case 'putus_sementara':
        return 'Putus Sementara';
      case 'butuh_tindakan':
        return 'Butuh Tindakan';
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
      case 'putus_sementara':
      case 'butuh_tindakan':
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

/// Tab pil seragam bergaya Varian F (menggantikan variasi TabBar/SegmentedButton berbeda-beda).
class SkySegmentedTabs extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool onSkyHeader;

  const SkySegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.onSkyHeader = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final containerBg = onSkyHeader
        ? Colors.white.withValues(alpha: 0.16)
        : scheme.surfaceContainer;
    final borderColor = onSkyHeader
        ? Colors.white.withValues(alpha: 0.28)
        : scheme.outlineVariant;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          for (int i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: selectedIndex == i
                        ? (onSkyHeader ? Colors.white : scheme.primary)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.2,
                      fontWeight: FontWeight.w700,
                      color: selectedIndex == i
                          ? (onSkyHeader ? M3Theme.skyDeep : scheme.onPrimary)
                          : (onSkyHeader
                              ? Colors.white.withValues(alpha: 0.9)
                              : scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tombol pil dropdown/filter seragam (untuk Filter Tahun, Periode, Jalur, Golongan).
class SkyFilterPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool onSkyHeader;
  final VoidCallback? onTap;

  const SkyFilterPill({
    super.key,
    required this.icon,
    required this.label,
    this.active = false,
    this.onSkyHeader = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color bg;
    final Color fg;
    final Color border;

    if (onSkyHeader) {
      bg = active ? Colors.white : Colors.white.withValues(alpha: 0.16);
      fg = active ? M3Theme.skyDeep : Colors.white;
      border = active ? Colors.white : Colors.white.withValues(alpha: 0.30);
    } else {
      bg = active ? scheme.primaryContainer : scheme.surfaceContainerLow;
      fg = active ? scheme.onPrimaryContainer : scheme.onSurface;
      border = active ? scheme.primary : scheme.outlineVariant;
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14.5, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opsi pemilih untuk SkySelectorSheet seragam.
class SkySelectorOption<T> {
  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;

  const SkySelectorOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
  });
}

/// Bottom sheet pemilih opsi seragam untuk seluruh dropdown/filter di aplikasi SiTirta.
class SkySelectorSheet {
  SkySelectorSheet._();

  static Future<T?> show<T>(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required List<SkySelectorOption<T>> options,
    T? selectedValue,
    bool searchable = false,
    String searchHint = 'Cari...',
  }) async {
    return showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        String query = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = query.trim().isEmpty
                ? options
                : options.where((o) {
                    final q = query.trim().toLowerCase();
                    return o.label.toLowerCase().contains(q) ||
                        (o.subtitle?.toLowerCase().contains(q) ?? false);
                  }).toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.76,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WaterModalSheetHeader(
                          icon: icon,
                          title: title,
                          subtitle: subtitle,
                        ),
                        if (searchable) ...[
                          TextField(
                            autofocus: false,
                            onChanged: (v) => setSheetState(() => query = v),
                            decoration: InputDecoration(
                              hintText: searchHint,
                              prefixIcon: const Icon(Icons.search_rounded, size: 19),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Flexible(
                          child: filtered.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 28),
                                  child: Text(
                                    'Tidak ada hasil yang cocok.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                                  itemBuilder: (_, idx) {
                                    final opt = filtered[idx];
                                    final selected = opt.value == selectedValue;
                                    return Material(
                                      color: selected
                                          ? scheme.primaryContainer
                                          : scheme.surfaceContainer,
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: () => Navigator.of(ctx).pop(opt.value),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                          child: Row(
                                            children: [
                                              if (opt.icon != null) ...[
                                                Icon(
                                                  opt.icon,
                                                  size: 18,
                                                  color: selected
                                                      ? scheme.onPrimaryContainer
                                                      : scheme.primary,
                                                ),
                                                const SizedBox(width: 10),
                                              ],
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      opt.label,
                                                      style: TextStyle(
                                                        fontSize: 13.8,
                                                        fontWeight: FontWeight.w700,
                                                        color: selected
                                                            ? scheme.onPrimaryContainer
                                                            : scheme.onSurface,
                                                      ),
                                                    ),
                                                    if (opt.subtitle != null &&
                                                        opt.subtitle!.isNotEmpty)
                                                      Text(
                                                        opt.subtitle!,
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          color: scheme.onSurfaceVariant,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              if (selected)
                                                Icon(
                                                  Icons.check_circle_rounded,
                                                  size: 19,
                                                  color: scheme.primary,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Modal pemilih penanda tangan PDF resmi (mengatasi konflik user multi-role Pimpinan + Bendahara).
class SkyPdfSignatorySheet {
  SkyPdfSignatorySheet._();

  static Future<Map<String, dynamic>?> pick(
    BuildContext context, {
    required Map<String, dynamic>? signatories,
    required bool includePimpinan,
    required bool includeBendahara,
    required bool actorIsMultiRole,
  }) async {
    if (signatories == null) return <String, dynamic>{};

    final pimpCandidates = ((signatories['pimpinan_candidates'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final bendCandidates = ((signatories['bendahara_candidates'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final hasConflict = signatories['has_signatory_conflict'] == true;
    final hasChoices = (includePimpinan && pimpCandidates.length > 1) ||
        (includeBendahara && bendCandidates.length > 1);

    // Jika bukan multi-role, tidak ada konflik, dan hanya 1 kandidat, langsung unduh tanpa modal
    if (!actorIsMultiRole && !hasConflict && !hasChoices) {
      return <String, dynamic>{
        if (includePimpinan && signatories['ttd_pimpinan_user_id'] != null)
          'ttd_pimpinan_id': signatories['ttd_pimpinan_user_id'],
        if (includeBendahara && signatories['ttd_bendahara_user_id'] != null)
          'ttd_bendahara_id': signatories['ttd_bendahara_user_id'],
      };
    }

    int? selectedPimpId = (signatories['ttd_pimpinan_user_id'] as num?)?.toInt() ??
        (pimpCandidates.isNotEmpty ? (pimpCandidates.first['id'] as num).toInt() : null);
    int? selectedBendId = (signatories['ttd_bendahara_user_id'] as num?)?.toInt() ??
        (bendCandidates.isNotEmpty ? (bendCandidates.first['id'] as num).toInt() : null);

    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const WaterModalSheetHeader(
                  icon: Icons.draw_rounded,
                  title: 'Pilih Penanda Tangan PDF',
                  subtitle: 'Tentukan nama pengurus yang tercantum di kolom tanda tangan dokumen.',
                ),
                if (includePimpinan && pimpCandidates.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    initialValue: pimpCandidates.any((u) => (u['id'] as num).toInt() == selectedPimpId)
                        ? selectedPimpId
                        : (pimpCandidates.first['id'] as num).toInt(),
                    decoration: const InputDecoration(
                      labelText: 'Kolom TTD Ketua (Pimpinan)',
                      prefixIcon: Icon(Icons.workspace_premium_outlined),
                    ),
                    items: pimpCandidates
                        .map((u) => DropdownMenuItem(
                              value: (u['id'] as num).toInt(),
                              child: Text('${u['name']} (@${u['username']})'),
                            ))
                        .toList(),
                    onChanged: (v) => setD(() => selectedPimpId = v),
                  ),
                  const SizedBox(height: 10),
                ],
                if (includeBendahara && bendCandidates.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    initialValue: bendCandidates.any((u) => (u['id'] as num).toInt() == selectedBendId)
                        ? selectedBendId
                        : (bendCandidates.first['id'] as num).toInt(),
                    decoration: const InputDecoration(
                      labelText: 'Kolom TTD Bendahara',
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    ),
                    items: bendCandidates
                        .map((u) => DropdownMenuItem(
                              value: (u['id'] as num).toInt(),
                              child: Text('${u['name']} (@${u['username']})'),
                            ))
                        .toList(),
                    onChanged: (v) => setD(() => selectedBendId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton.icon(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Lanjutkan Ekspor PDF'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (ok != true) return null;
    return <String, dynamic>{
      if (includePimpinan && selectedPimpId != null)
        'ttd_pimpinan_id': selectedPimpId,
      if (includeBendahara && selectedBendId != null)
        'ttd_bendahara_id': selectedBendId,
    };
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

/// Kartu daftar pelanggan seragam (Master Pelanggan Admin, Bendahara, & Cater):
/// menampilkan avatar inisial, ID + nama, status sambungan, jalur/golongan/alamat,
/// nomor WhatsApp, rata-rata pemakaian air, dan trailing nominal tunggakan opsional.
class CustomerDirectoryCard extends StatelessWidget {
  final String nomorId;
  final String nama;
  final String jalur;
  final String golongan;
  final String alamat;
  final String? phone;
  final String status;
  final double avgUsage;
  final String unitLabel;
  final int? tunggakanNominal;
  final VoidCallback? onTap;

  const CustomerDirectoryCard({
    super.key,
    required this.nomorId,
    required this.nama,
    required this.jalur,
    required this.golongan,
    required this.alamat,
    this.phone,
    this.status = 'aktif',
    this.avgUsage = 0,
    this.unitLabel = 'm³',
    this.tunggakanNominal,
    this.onTap,
  });

  static String initialsFrom(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  static (Color bg, Color fg) avatarTone(BuildContext context, String seed) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const light = [
      (Color(0xFFDBEAFE), Color(0xFF1D4ED8)),
      (Color(0xFFDCFCE7), Color(0xFF15803D)),
      (Color(0xFFFEF3C7), Color(0xFFB45309)),
      (Color(0xFFCCFBF1), Color(0xFF0F766E)),
      (Color(0xFFF3E8FF), Color(0xFF7E22CE)),
      (Color(0xFFE0F2FE), Color(0xFF0369A1)),
    ];
    const dark = [
      (Color(0xFF1E3A5F), Color(0xFF93C5FD)),
      (Color(0xFF14532D), Color(0xFF86EFAC)),
      (Color(0xFF78350F), Color(0xFFFCD34D)),
      (Color(0xFF134E4A), Color(0xFF5EEAD4)),
      (Color(0xFF3B0764), Color(0xFFD8B4FE)),
      (Color(0xFF0C4A6E), Color(0xFF7DD3FC)),
    ];
    final palette = isDark ? dark : light;
    final idx = seed.codeUnits.fold<int>(0, (acc, u) => acc + u) % palette.length;
    return palette[idx];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (avatarBg, avatarFg) = avatarTone(context, nomorId);
    final cleanPhone = (phone ?? '').trim();
    final hasPhone = cleanPhone.isNotEmpty;
    final subtitleParts = [
      if (jalur.trim().isNotEmpty) jalur.trim(),
      if (golongan.trim().isNotEmpty && golongan.trim() != '-') golongan.trim(),
      if (alamat.trim().isNotEmpty) alamat.trim(),
    ].join(' • ');

    final statusLabel = status == 'putus_sementara'
        ? 'Putus'
        : (status == 'nonaktif' ? 'Nonaktif' : 'Aktif');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: avatarBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initialsFrom(nama),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                    color: avatarFg,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$nomorId • $nama',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SkyStatusPill(
                          status: status,
                          labelOverride: statusLabel,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitleParts,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.8,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              hasPhone ? Icons.chat_outlined : Icons.phone_disabled_outlined,
                              size: 13,
                              color: hasPhone ? const Color(0xFF15803D) : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              hasPhone ? cleanPhone : 'Belum ada WA',
                              style: TextStyle(
                                fontSize: 11.4,
                                fontWeight: hasPhone ? FontWeight.w600 : FontWeight.w400,
                                color: hasPhone ? scheme.onSurface : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.water_drop_outlined,
                              size: 13,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Rata-rata ${avgUsage.toStringAsFixed(1)} $unitLabel',
                              style: TextStyle(
                                fontSize: 11.4,
                                fontWeight: FontWeight.w600,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                        if (tunggakanNominal != null && tunggakanNominal! > 0)
                          Text(
                            'Tunggakan ${BillingCalculator.formatRupiah(tunggakanNominal!)}',
                            style: TextStyle(
                              fontSize: 11.4,
                              fontWeight: FontWeight.w700,
                              color: scheme.error,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
