import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_theme.dart';

/// A reusable wrapper that provides interactive Left (<) and Right (>) navigation arrows,
/// an always-visible styled scrollbar, and mouse drag-to-scroll support for wide data tables.
class HorizontalTableNavWrapper extends StatefulWidget {
  final Widget child;
  final ScrollController? controller;
  final double scrollStep;
  final bool showHeaderArrows;
  final bool showFooterArrows;
  final String? title;
  final List<Widget>? headerActions;
  final bool isExpanded;

  const HorizontalTableNavWrapper({
    super.key,
    required this.child,
    this.controller,
    this.scrollStep = 320.0,
    this.showHeaderArrows = true,
    this.showFooterArrows = false,
    this.title,
    this.headerActions,
    this.isExpanded = false,
  });

  @override
  State<HorizontalTableNavWrapper> createState() => _HorizontalTableNavWrapperState();
}

class _HorizontalTableNavWrapperState extends State<HorizontalTableNavWrapper> {
  late ScrollController _scrollController;
  bool _isInternalController = false;

  bool _canScrollLeft = false;
  bool _canScrollRight = true;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _scrollController = widget.controller!;
      _isInternalController = false;
    } else {
      _scrollController = ScrollController();
      _isInternalController = true;
    }
    _scrollController.addListener(_updateScrollBounds);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateScrollBounds());
  }

  @override
  void didUpdateWidget(covariant HorizontalTableNavWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _scrollController.removeListener(_updateScrollBounds);
      if (_isInternalController) {
        _scrollController.dispose();
      }
      if (widget.controller != null) {
        _scrollController = widget.controller!;
        _isInternalController = false;
      } else {
        _scrollController = ScrollController();
        _isInternalController = true;
      }
      _scrollController.addListener(_updateScrollBounds);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateScrollBounds());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateScrollBounds);
    if (_isInternalController) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  void _updateScrollBounds() {
    if (!_scrollController.hasClients || _scrollController.positions.isEmpty) return;
    try {
      final pos = _scrollController.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final canLeft = pos.pixels > (pos.minScrollExtent + 2);
      final canRight = pos.pixels < (pos.maxScrollExtent - 2);

      if (canLeft != _canScrollLeft || canRight != _canScrollRight) {
        if (mounted) {
          setState(() {
            _canScrollLeft = canLeft;
            _canScrollRight = canRight;
          });
        }
      }
    } catch (_) {}
  }

  void scrollLeft() {
    if (!_scrollController.hasClients || _scrollController.positions.isEmpty) return;
    try {
      final pos = _scrollController.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final target = (pos.pixels - widget.scrollStep).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }

  void scrollRight() {
    if (!_scrollController.hasClients || _scrollController.positions.isEmpty) return;
    try {
      final pos = _scrollController.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final target = (pos.pixels + widget.scrollStep).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }

  void scrollToStart() {
    if (!_scrollController.hasClients || _scrollController.positions.isEmpty) return;
    try {
      final pos = _scrollController.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      _scrollController.animateTo(
        pos.minScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }

  void scrollToEnd() {
    if (!_scrollController.hasClients || _scrollController.positions.isEmpty) return;
    try {
      final pos = _scrollController.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      _scrollController.animateTo(
        pos.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }

  Widget _buildArrowControls() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Scroll to Left End (|‹)',
            child: IconButton(
              icon: const Icon(Icons.first_page, size: 20),
              color: _canScrollLeft ? AppTheme.primaryNavy : Colors.grey.shade400,
              onPressed: _canScrollLeft ? scrollToStart : null,
              visualDensity: VisualDensity.compact,
              splashRadius: 18,
            ),
          ),
          Tooltip(
            message: 'Scroll Left (‹)',
            child: InkWell(
              onTap: _canScrollLeft ? scrollLeft : null,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _canScrollLeft ? Colors.indigo.shade50 : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _canScrollLeft ? Colors.indigo.shade200 : Colors.grey.shade300,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_back_ios_new,
                      size: 14,
                      color: _canScrollLeft ? AppTheme.primaryNavy : Colors.grey.shade400,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Left',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _canScrollLeft ? AppTheme.primaryNavy : Colors.grey.shade400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Scroll Right (›)',
            child: InkWell(
              onTap: _canScrollRight ? scrollRight : null,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _canScrollRight ? Colors.teal.shade50 : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _canScrollRight ? Colors.teal.shade300 : Colors.grey.shade300,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Right',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _canScrollRight ? Colors.teal.shade900 : Colors.grey.shade400,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 14,
                      color: _canScrollRight ? Colors.teal.shade900 : Colors.grey.shade400,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Scroll to Right End (›|)',
            child: IconButton(
              icon: const Icon(Icons.last_page, size: 20),
              color: _canScrollRight ? Colors.teal.shade800 : Colors.grey.shade400,
              onPressed: _canScrollRight ? scrollToEnd : null,
              visualDensity: VisualDensity.compact,
              splashRadius: 18,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showHeaderArrows || widget.title != null || widget.headerActions != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                if (widget.title != null) ...[
                  Text(
                    widget.title!,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryDarkNavy,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                if (widget.headerActions != null) ...[
                  ...widget.headerActions!,
                  const SizedBox(width: 12),
                ],
                const Spacer(),
                if (widget.showHeaderArrows) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.swap_horiz, size: 16, color: Colors.grey),
                      const SizedBox(width: 4),
                      const Text(
                        'Horizontal Scroll:',
                        style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 8),
                      _buildArrowControls(),
                    ],
                  ),
                ],
              ],
            ),
          ),
        if (widget.isExpanded)
          Expanded(
            child: ScrollConfiguration(
              behavior: const MaterialScrollBehavior().copyWith(
                dragDevices: {
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.touch,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: RawScrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                trackVisibility: true,
                interactive: true,
                thickness: 10,
                radius: const Radius.circular(5),
                thumbColor: AppTheme.primaryNavy.withValues(alpha: 0.5),
                trackColor: Colors.grey.shade200,
                trackBorderColor: Colors.grey.shade300,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  child: widget.child,
                ),
              ),
            ),
          )
        else
          ScrollConfiguration(
            behavior: const MaterialScrollBehavior().copyWith(
              dragDevices: {
                PointerDeviceKind.mouse,
                PointerDeviceKind.touch,
                PointerDeviceKind.trackpad,
              },
            ),
            child: RawScrollbar(
              controller: _scrollController,
              thumbVisibility: true,
              trackVisibility: true,
              interactive: true,
              thickness: 10,
              radius: const Radius.circular(5),
              thumbColor: AppTheme.primaryNavy.withValues(alpha: 0.5),
              trackColor: Colors.grey.shade200,
              trackBorderColor: Colors.grey.shade300,
              child: SingleChildScrollView(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                child: widget.child,
              ),
            ),
          ),
        if (widget.showFooterArrows)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _buildArrowControls(),
              ],
            ),
          ),
      ],
    );
  }
}

/// Standalone Horizontal Arrow Controls Bar for headers & toolbars
class HorizontalScrollArrowControls extends StatelessWidget {
  final ScrollController controller;
  final double scrollStep;
  final VoidCallback? onScrolled;

  const HorizontalScrollArrowControls({
    super.key,
    required this.controller,
    this.scrollStep = 320.0,
    this.onScrolled,
  });

  void _scrollLeft() {
    if (!controller.hasClients || controller.positions.isEmpty) return;
    try {
      final pos = controller.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final target = (pos.pixels - scrollStep).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      controller.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
      onScrolled?.call();
    } catch (_) {}
  }

  void _scrollRight() {
    if (!controller.hasClients || controller.positions.isEmpty) return;
    try {
      final pos = controller.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final target = (pos.pixels + scrollStep).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      controller.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
      onScrolled?.call();
    } catch (_) {}
  }

  void _scrollToStart() {
    if (!controller.hasClients || controller.positions.isEmpty) return;
    try {
      final pos = controller.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      controller.animateTo(
        pos.minScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
      onScrolled?.call();
    } catch (_) {}
  }

  void _scrollToEnd() {
    if (!controller.hasClients || controller.positions.isEmpty) return;
    try {
      final pos = controller.position;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      controller.animateTo(
        pos.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
      onScrolled?.call();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        bool canLeft = false;
        bool canRight = true;

        if (controller.hasClients && controller.positions.isNotEmpty) {
          try {
            final pos = controller.position;
            if (pos.hasPixels && pos.hasContentDimensions) {
              canLeft = pos.pixels > (pos.minScrollExtent + 2);
              canRight = pos.pixels < (pos.maxScrollExtent - 2);
            }
          } catch (_) {}
        }

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.borderLight),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: 'Scroll to Left End (|‹)',
                child: IconButton(
                  icon: const Icon(Icons.first_page, size: 20),
                  color: canLeft ? AppTheme.primaryNavy : Colors.grey.shade400,
                  onPressed: canLeft ? _scrollToStart : null,
                  visualDensity: VisualDensity.compact,
                  splashRadius: 18,
                ),
              ),
              Tooltip(
                message: 'Scroll Left (‹)',
                child: InkWell(
                  onTap: canLeft ? _scrollLeft : null,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: canLeft ? Colors.indigo.shade50 : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: canLeft ? Colors.indigo.shade200 : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.arrow_back_ios_new,
                          size: 14,
                          color: canLeft ? AppTheme.primaryNavy : Colors.grey.shade400,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Left',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: canLeft ? AppTheme.primaryNavy : Colors.grey.shade400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: 'Scroll Right (›)',
                child: InkWell(
                  onTap: canRight ? _scrollRight : null,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: canRight ? Colors.teal.shade50 : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: canRight ? Colors.teal.shade300 : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Right',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: canRight ? Colors.teal.shade900 : Colors.grey.shade400,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_ios,
                          size: 14,
                          color: canRight ? Colors.teal.shade900 : Colors.grey.shade400,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: 'Scroll to Right End (›|)',
                child: IconButton(
                  icon: const Icon(Icons.last_page, size: 20),
                  color: canRight ? Colors.teal.shade800 : Colors.grey.shade400,
                  onPressed: canRight ? _scrollToEnd : null,
                  visualDensity: VisualDensity.compact,
                  splashRadius: 18,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
