import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/m3_theme.dart';

enum AppToastType { info, success, warning, error }

/// Notifikasi Toast Mengambang dengan Animasi Halus (Slide + Fade + Scale)
/// yang tampil aman di atas layar tanpa menutupi bottom navbar / sticky bar.
class AppToast {
  AppToast._();

  static OverlayEntry? _activeEntry;
  static VoidCallback? _dismissCurrent;

  static void show(
    BuildContext context,
    String message, {
    AppToastType type = AppToastType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    // Tutup toast sebelumnya secara instan sebelum menampilkan yang baru
    _dismissCurrent?.call();
    _activeEntry?.remove();
    _activeEntry = null;
    _dismissCurrent = null;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _AnimatedToastOverlay(
        message: message,
        type: type,
        duration: duration,
        onRegisterDismiss: (fn) => _dismissCurrent = fn,
        onRemoved: () {
          if (_activeEntry == entry) {
            _activeEntry = null;
            _dismissCurrent = null;
          }
          if (entry.mounted) {
            entry.remove();
          }
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);
  }

  static void success(BuildContext context, String message) =>
      show(context, message, type: AppToastType.success);

  static void error(BuildContext context, String message) =>
      show(context, message, type: AppToastType.error, duration: const Duration(seconds: 4));

  static void warning(BuildContext context, String message) =>
      show(context, message, type: AppToastType.warning, duration: const Duration(seconds: 4));

  static void info(BuildContext context, String message) =>
      show(context, message, type: AppToastType.info);
}

class _AnimatedToastOverlay extends StatefulWidget {
  final String message;
  final AppToastType type;
  final Duration duration;
  final ValueChanged<VoidCallback> onRegisterDismiss;
  final VoidCallback onRemoved;

  const _AnimatedToastOverlay({
    required this.message,
    required this.type,
    required this.duration,
    required this.onRegisterDismiss,
    required this.onRemoved,
  });

  @override
  State<_AnimatedToastOverlay> createState() => _AnimatedToastOverlayState();
}

class _AnimatedToastOverlayState extends State<_AnimatedToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _scaleAnim;
  Timer? _autoTimer;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 200),
    );

    _fadeAnim = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, -0.45),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _scaleAnim = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    widget.onRegisterDismiss(_instantCancel);
    _controller.forward();
    _autoTimer = Timer(widget.duration, _dismissAnimated);
  }

  void _instantCancel() {
    _autoTimer?.cancel();
  }

  Future<void> _dismissAnimated() async {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    _autoTimer?.cancel();
    try {
      await _controller.reverse();
    } catch (_) {}
    widget.onRemoved();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final topPad = MediaQuery.of(context).padding.top + 12;

    final (Color bg, Color fg, Color border, IconData icon) = switch (widget.type) {
      AppToastType.success => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
          scheme.tertiary.withValues(alpha: 0.35),
          Icons.check_circle_rounded,
        ),
      AppToastType.error => (
          scheme.errorContainer,
          scheme.onErrorContainer,
          scheme.error.withValues(alpha: 0.35),
          Icons.error_rounded,
        ),
      AppToastType.warning => (
          M3Theme.warningBg(context),
          M3Theme.warningFg(context),
          M3Theme.warningFg(context).withValues(alpha: 0.35),
          Icons.warning_amber_rounded,
        ),
      AppToastType.info => (
          scheme.inverseSurface,
          scheme.onInverseSurface,
          scheme.outlineVariant.withValues(alpha: 0.2),
          Icons.info_rounded,
        ),
    };

    return Positioned(
      top: topPad,
      left: 16,
      right: 16,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SlideTransition(
            position: _slideAnim,
            child: FadeTransition(
              opacity: _fadeAnim,
              child: ScaleTransition(
                scale: _scaleAnim,
                child: Dismissible(
                  key: ValueKey('toast_${widget.message}_${widget.type}'),
                  direction: DismissDirection.up,
                  onDismissed: (_) => widget.onRemoved(),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Icon(icon, size: 20, color: fg),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.message,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: fg,
                                height: 1.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: _dismissAnimated,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.close_rounded, size: 16, color: fg.withValues(alpha: 0.8)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
