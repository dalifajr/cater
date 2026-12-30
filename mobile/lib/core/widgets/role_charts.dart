import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/m3_theme.dart';

/// Grafik batang interaktif ringan (zero-dependency, WCAG AA+ Light/Dark)
/// dengan tooltip sentuh untuk Dashboard Pimpinan & Pemakaian Air Pelanggan.
class WaterBarChart extends StatefulWidget {
  final List<String> labels;
  final List<num> values;
  final String unitSuffix;
  final Color? barColor;
  final List<Color>? barColors;
  final String Function(num value)? valueFormatter;
  final double height;

  const WaterBarChart({
    super.key,
    required this.labels,
    required this.values,
    this.unitSuffix = '',
    this.barColor,
    this.barColors,
    this.valueFormatter,
    this.height = 178,
  });

  @override
  State<WaterBarChart> createState() => _WaterBarChartState();
}

class _WaterBarChartState extends State<WaterBarChart> {
  int? _selectedIndex;

  String _format(num v) {
    if (widget.valueFormatter != null) return widget.valueFormatter!(v);
    final str = v is int ? '$v' : v.toStringAsFixed(1);
    return widget.unitSuffix.isEmpty ? str : '$str ${widget.unitSuffix}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (widget.labels.isEmpty || widget.values.isEmpty) {
      return SizedBox(
        height: 90,
        child: Center(
          child: Text(
            'Belum ada data untuk ditampilkan.',
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final count = math.min(widget.labels.length, widget.values.length);
    final maxVal = widget.values
        .take(count)
        .fold<double>(0, (prev, e) => math.max(prev, e.toDouble()));
    final safeMax = maxVal <= 0 ? 1.0 : maxVal;

    final activeIdx = (_selectedIndex != null && _selectedIndex! < count)
        ? _selectedIndex!
        : count - 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tooltip ringkas untuk bar yang dipilih
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  widget.labels[activeIdx],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _format(widget.values[activeIdx]),
                style: M3Theme.monoStyle(
                  context,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: widget.height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(count, (i) {
              final val = widget.values[i].toDouble();
              final frac = (val / safeMax).clamp(0.0, 1.0);
              final isSelected = i == activeIdx;
              final baseColor = (widget.barColors != null && i < widget.barColors!.length)
                  ? widget.barColors![i]
                  : (widget.barColor ?? scheme.primary);

              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selectedIndex = i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          val == 0 ? '0' : (val >= 1000 ? '${(val / 1000).toStringAsFixed(0)}k' : val.toStringAsFixed(0)),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                            color: isSelected ? baseColor : scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              width: double.infinity,
                              constraints: const BoxConstraints(maxWidth: 28),
                              height: math.max(6, (widget.height - 46) * frac),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? baseColor
                                    : baseColor.withValues(alpha: 0.45),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(7),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.labels[i].length > 7
                              ? widget.labels[i].substring(0, 7)
                              : widget.labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? scheme.onSurface : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

/// Grafik Donat Porsi Kanal Pembayaran (Tunai Cater, Tunai Bendahara, Cashless, Belum Bayar).
class WaterChannelDonutChart extends StatelessWidget {
  final List<String> labels;
  final List<int> values;
  final List<Color> colors;
  final String Function(int value) formatter;

  const WaterChannelDonutChart({
    super.key,
    required this.labels,
    required this.values,
    required this.colors,
    required this.formatter,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = values.fold<int>(0, (a, b) => a + b);

    return Row(
      children: [
        SizedBox(
          width: 112,
          height: 112,
          child: CustomPaint(
            painter: _DonutPainter(
              values: values,
              colors: colors,
              trackColor: scheme.outlineVariant,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Total',
                    style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
                  ),
                  Text(
                    total > 0 ? '100%' : '0%',
                    style: M3Theme.monoStyle(
                      context,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: List.generate(labels.length, (i) {
              final val = i < values.length ? values[i] : 0;
              final pct = total > 0 ? (val / total * 100).toStringAsFixed(1) : '0.0';
              final color = colors[i % colors.length];
              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${formatter(val)} ($pct%)',
                      style: M3Theme.monoStyle(
                        context,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  final Color trackColor;

  const _DonutPainter({
    required this.values,
    required this.colors,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 10;
    const stroke = 14.0;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final total = values.fold<int>(0, (a, b) => a + b);
    if (total <= 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = trackColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      return;
    }

    var startAngle = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v <= 0) continue;
      final sweep = (v / total) * math.pi * 2;
      canvas.drawArc(
        rect,
        startAngle,
        sweep,
        false,
        Paint()
          ..color = colors[i % colors.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.trackColor != trackColor;
}
