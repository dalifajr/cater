import 'package:flutter/material.dart';

/// Widget 2-tab beranimasi swipe kiri-kanan 1:1 mengikuti jari dengan indikator kapsul geser halus.
class SmoothSwipeTabPager extends StatefulWidget {
  final int selectedIndex;
  final String leftLabel;
  final String rightLabel;
  final ValueChanged<int> onIndexChanged;
  final Widget leftPage;
  final Widget rightPage;
  final EdgeInsetsGeometry tabBarPadding;

  const SmoothSwipeTabPager({
    super.key,
    required this.selectedIndex,
    required this.leftLabel,
    required this.rightLabel,
    required this.onIndexChanged,
    required this.leftPage,
    required this.rightPage,
    this.tabBarPadding = const EdgeInsets.fromLTRB(16, 0, 16, 10),
  });

  @override
  State<SmoothSwipeTabPager> createState() => _SmoothSwipeTabPagerState();
}

class _SmoothSwipeTabPagerState extends State<SmoothSwipeTabPager> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.selectedIndex);
  }

  @override
  void didUpdateWidget(covariant SmoothSwipeTabPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex && _pageController.hasClients) {
      final current = (_pageController.page ?? widget.selectedIndex.toDouble()).round();
      if (current != widget.selectedIndex) {
        _pageController.animateToPage(
          widget.selectedIndex,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectTab(int target) {
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
    widget.onIndexChanged(target);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: widget.tabBarPadding,
          child: Container(
            height: 44,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: AnimatedBuilder(
              animation: _pageController,
              builder: (context, _) {
                final page = _pageController.hasClients
                    ? (_pageController.page ?? widget.selectedIndex.toDouble()).clamp(0.0, 1.0)
                    : widget.selectedIndex.toDouble();
                final alignX = -1.0 + (page * 2.0);
                final leftColor = Color.lerp(scheme.onPrimary, scheme.onSurface, page) ?? scheme.onSurface;
                final rightColor = Color.lerp(scheme.onSurface, scheme.onPrimary, page) ?? scheme.onSurface;

                return Stack(
                  children: [
                    Align(
                      alignment: Alignment(alignX, 0),
                      child: FractionallySizedBox(
                        widthFactor: 0.5,
                        heightFactor: 1.0,
                        child: Container(
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(9),
                            onTap: () => _selectTab(0),
                            child: Center(
                              child: Text(
                                widget.leftLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: page < 0.5 ? FontWeight.w700 : FontWeight.w500,
                                  color: leftColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(9),
                            onTap: () => _selectTab(1),
                            child: Center(
                              child: Text(
                                widget.rightLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: page >= 0.5 ? FontWeight.w700 : FontWeight.w500,
                                  color: rightColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        Expanded(
          child: PageView(
            controller: _pageController,
            physics: const BouncingScrollPhysics(),
            onPageChanged: widget.onIndexChanged,
            children: [
              widget.leftPage,
              widget.rightPage,
            ],
          ),
        ),
      ],
    );
  }
}
