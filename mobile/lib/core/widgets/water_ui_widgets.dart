import 'package:flutter/material.dart';

/// Kurva horizon air statis super halus untuk jangkar identitas "Tirta Calm"
/// (hanya dipakai di Login & Kartu Progres Beranda agar tetap minimalis).
class WaterHorizonBackground extends StatelessWidget {
  final double height;
  final double primaryOpacity;
  final double secondaryOpacity;

  const WaterHorizonBackground({
    super.key,
    this.height = 140,
    this.primaryOpacity = 0.08,
    this.secondaryOpacity = 0.05,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boost = isDark ? 1.35 : 1.0;

    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _WaterHorizonPainter(
            primaryColor: scheme.primary.withValues(alpha: (primaryOpacity * boost).clamp(0.0, 0.22)),
            secondaryColor: scheme.secondary.withValues(alpha: (secondaryOpacity * boost).clamp(0.0, 0.18)),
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

/// Header seragam untuk seluruh Modal Bottom Sheet pada aplikasi Cater Android ("Tirta Calm").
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
