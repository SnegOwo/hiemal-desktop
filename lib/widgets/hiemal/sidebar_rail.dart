import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';

/// One destination in [HiemalPillRail]. [index] is the page index the
/// caller selects; [child] overrides the icon pair (avatar slot).
class HiemalRailItem {
  const HiemalRailItem({
    required this.index,
    required this.label,
    this.icon,
    this.selectedIcon,
    this.child,
    this.selectedChild,
  });

  final int index;
  final String label;
  final IconData? icon;
  final IconData? selectedIcon;
  final Widget? child;
  final Widget? selectedChild;
}

/// Floating pill sidebar. Each item is a round icon button; the selected
/// one is marked by a shared rounded indicator that glides between rows,
/// with glacier ink and a softly lifted glyph. Collapsed, the rail narrows
/// and the same icons stay usable with hover tooltips. Collapsing is the
/// chevron tab on the rail's right edge.
class HiemalPillRail extends StatefulWidget {
  const HiemalPillRail({
    super.key,
    required this.items,
    this.bottomItems = const [],
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.collapsed = false,
    this.onToggleCollapsed,
    this.collapseLabel = '',
    this.expandLabel = '',
    this.logo,
  });

  final List<HiemalRailItem> items;

  /// Pinned below the scrolling main list (profile, settings) so they
  /// never scroll or clip away on short screens.
  final List<HiemalRailItem> bottomItems;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool collapsed;
  final VoidCallback? onToggleCollapsed;
  final String collapseLabel;
  final String expandLabel;
  final Widget? logo;

  @override
  State<HiemalPillRail> createState() => _HiemalPillRailState();
}

class _HiemalPillRailState extends State<HiemalPillRail> {
  final GlobalKey _indicatorLayerKey = GlobalKey();
  final Map<int, GlobalKey> _itemKeys = {};
  final ScrollController _listScroll = ScrollController();
  Rect? _indicatorRect;

  @override
  void initState() {
    super.initState();
    _listScroll.addListener(_scheduleIndicatorMeasure);
  }

  @override
  void dispose() {
    _listScroll.removeListener(_scheduleIndicatorMeasure);
    _listScroll.dispose();
    super.dispose();
  }

  void _ensureItemKeys() {
    for (final item in [...widget.items, ...widget.bottomItems]) {
      _itemKeys.putIfAbsent(item.index, GlobalKey.new);
    }
  }

  void _scheduleIndicatorMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureIndicator();
    });
  }

  void _measureIndicator() {
    final layerContext = _indicatorLayerKey.currentContext;
    final itemContext = _itemKeys[widget.selectedIndex]?.currentContext;
    if (layerContext == null || itemContext == null) {
      if (_indicatorRect != null) {
        setState(() => _indicatorRect = null);
      }
      return;
    }
    final layer = layerContext.findRenderObject() as RenderBox?;
    final item = itemContext.findRenderObject() as RenderBox?;
    if (layer == null || item == null || !layer.attached || !item.attached) {
      return;
    }
    final topLeft = item.localToGlobal(Offset.zero, ancestor: layer);
    final rect = Rect.fromLTWH(
      topLeft.dx + (item.size.width - 44) / 2,
      topLeft.dy,
      44,
      44,
    );
    final previous = _indicatorRect;
    if (previous == null ||
        (previous.left - rect.left).abs() > .1 ||
        (previous.top - rect.top).abs() > .1) {
      setState(() => _indicatorRect = rect);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    _ensureItemKeys();
    _scheduleIndicatorMeasure();
    // A slab, not a capsule: 20dp matches the poster/card radii and
    // keeps a 200x800 rail from reading as a stretched phone pill.
    final railShape = BorderRadius.circular(20);
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.maxHeight.isFinite;
        final fullHeight = bounded
            ? (constraints.maxHeight > 24 ? constraints.maxHeight - 24 : 0.0)
            : null;
        // Compress spacing on short screens (720p); the main list
        // scrolls inside the pill, the pinned bottom items never do.
        final gap = (fullHeight ?? 600) < 600 ? 4.0 : 8.0;
        final pillWidth = widget.collapsed ? 56.0 : 72.0;
        // Keep the 44dp circle intact in the compact rail; expanded gets
        // 1dp border + 8dp item margin each side.
        final itemWidth = widget.collapsed ? 46.0 : pillWidth - 18;
        // The 44dp toggle hit area is centred on the pill edge, so 22dp
        // of it lies past the pill. Widening the Stack by that much puts
        // the whole target inside every ancestor's bounds, where hit
        // testing reaches it; Clip.none alone left the overhang to
        // ancestor size checks.
        final toggleAllowance = widget.onToggleCollapsed != null ? 24.0 : 0.0;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          // Animate the rail's own width too: previously only the slab's
          // paint animated while the Row snapped the content sideways on
          // every collapse tap.
          child: AnimatedContainer(
            width: pillWidth + toggleAllowance,
            height: fullHeight,
            duration: reduce ? Duration.zero : HiemalMotion.large,
            curve: HiemalMotion.air,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topLeft,
              children: [
                AnimatedContainer(
                  width: pillWidth,
                  height: fullHeight,
                  duration: reduce ? Duration.zero : HiemalMotion.large,
                  curve: HiemalMotion.air,
                  decoration: BoxDecoration(
                    // Collapsed: no slab, only the logo with a small shadow.
                    color: widget.collapsed
                        ? Colors.transparent
                        : palette.frost.withValues(alpha: .82),
                    borderRadius: railShape,
                    border: Border.all(
                      color:
                          widget.collapsed ? Colors.transparent : palette.rime,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: railShape,
                    child: Stack(
                      key: _indicatorLayerKey,
                      alignment: Alignment.topCenter,
                      children: [
                        if (_indicatorRect != null)
                          AnimatedPositioned(
                            duration:
                                reduce ? Duration.zero : HiemalMotion.standard,
                            curve: HiemalMotion.air,
                            left: _indicatorRect!.left,
                            top: _indicatorRect!.top,
                            width: 44,
                            height: 44,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                key: const Key('rail-active-indicator'),
                                decoration: BoxDecoration(
                                  color: palette.rime,
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: palette.rimeStrong
                                        .withValues(alpha: .35),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Column(
                          children: [
                            const SizedBox(height: 12),
                            _railLogo(widget.collapsed, widget.logo),
                            if (widget.onToggleCollapsed != null)
                              const SizedBox(height: 64)
                            else
                              SizedBox(height: gap < 10 ? 8 : 16),
                            if (bounded)
                              Expanded(
                                child: _mainList(context, gap, itemWidth),
                              )
                            else
                              _mainList(context, gap, itemWidth,
                                  shrinkWrap: true),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!widget.collapsed) _divider(palette),
                                _spaced(widget.bottomItems, gap, itemWidth),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.onToggleCollapsed != null)
                  AnimatedPositioned(
                    left: (pillWidth - 44) / 2,
                    top: 52,
                    duration: reduce ? Duration.zero : HiemalMotion.large,
                    curve: HiemalMotion.air,
                    child: _toggle(palette),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _railLogo(bool collapsed, Widget? logo) {
    final child = logo ?? const HiemalRailLogo();
    final reduce = HiemalMotion.reduceMotionGlobal;
    // The drop shadow fades in as the slab fades out, so the collapse reads
    // as one morph instead of a swap.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: AnimatedOpacity(
            opacity: collapsed ? 1 : 0,
            duration: reduce ? Duration.zero : HiemalMotion.large,
            curve: HiemalMotion.air,
            child: Transform.translate(
              offset: const Offset(0, 2),
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                child: ColorFiltered(
                  colorFilter: const ColorFilter.mode(
                    Color(0x99000000),
                    BlendMode.srcIn,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }

  Widget _divider(HiemalPalette palette) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Container(
        height: 1,
        color: palette.rime.withValues(alpha: .7),
      ),
    );
  }

  Widget _mainList(BuildContext context, double gap, double itemWidth,
      {bool shrinkWrap = false}) {
    if (shrinkWrap) return _spaced(widget.items, gap, itemWidth);
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        controller: _listScroll,
        child: _spaced(widget.items, gap, itemWidth),
      ),
    );
  }

  Widget _spaced(List<HiemalRailItem> railItems, double gap, double itemWidth) {
    return _RailItemsList(
      items: railItems,
      selectedIndex: widget.selectedIndex,
      gap: gap,
      itemWidth: itemWidth,
      collapsed: widget.collapsed,
      onTap: widget.onDestinationSelected,
      itemKey: (index) => _itemKeys[index]!,
    );
  }

  Widget _toggle(HiemalPalette palette) {
    final label = widget.collapsed ? widget.expandLabel : widget.collapseLabel;
    // 44dp hit area (keyed for tests) centred on the pill edge, small
    // visible circle centred inside it. InkWell is keyboard-focusable.
    final button = Semantics(
      key: const Key('rail-collapse-toggle'),
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: widget.onToggleCollapsed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: palette.frost,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.rime),
                ),
                child: Icon(
                  Icons.view_sidebar_outlined,
                  size: 15,
                  color: palette.glacier,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return label.isEmpty ? button : Tooltip(message: label, child: button);
  }
}

/// Animated rail logo: the plain glyph (no circular background), a slow
/// breathing scale, and a hover sheen through opacity. The asset is a
/// white glyph on opaque black, so black is keyed to transparency by
/// driving alpha from the red channel, then the glyph is tinted to
/// ice (white on dark, black on light). Reduced motion: static.
class HiemalRailLogo extends StatefulWidget {
  const HiemalRailLogo({super.key, this.size = 24});

  final double size;

  @override
  State<HiemalRailLogo> createState() => _HiemalRailLogoState();
}

class _HiemalRailLogoState extends State<HiemalRailLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  bool _hovered = false;

  // No perpetual ticker: a repeating breath controller forces a full
  // frame render every vsync forever (measured >100% CPU at idle).
  // The breath now plays once on hover and reverses on exit.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HiemalMotion.reduceMotion(context)) {
      if (_breath.isAnimating) _breath.stop();
      _breath.value = 0;
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  // Alpha from red: white glyph pixels stay opaque, black ground and
  // its anti-aliased greys fade out proportionally.
  static final _cutout = ColorFilter.matrix(const [
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    1, 0, 0, 0, 0,
  ]);

  Widget _glyph(Color tint) {
    // Glyph bbox measured from the asset: 41.2% wide, 44.6% tall,
    // centred at (0.499, 0.484) of the square, so scale the square up
    // and let the overflow crop it to the glyph.
    final side = widget.size / 0.446;
    return OverflowBox(
      minWidth: side,
      maxWidth: side,
      minHeight: side,
      maxHeight: side,
      alignment: const Alignment(0, -0.03),
      child: ColorFiltered(
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
        child: ColorFiltered(
          colorFilter: _cutout,
          child: Image(
            image: appLogoImage,
            width: side,
            height: side,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    return MouseRegion(
      onEnter: (e) {
        if (e.kind == PointerDeviceKind.mouse && !_hovered) {
          setState(() => _hovered = true);
          if (!reduce) _breath.forward();
        }
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
        if (!reduce) _breath.reverse();
      },
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: ScaleTransition(
          scale: Tween<double>(begin: 1, end: 1.06).animate(
            CurvedAnimation(parent: _breath, curve: Curves.easeInOut),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              _glyph(palette.ice),
              AnimatedOpacity(
                opacity: (_hovered && !reduce) ? .55 : 0,
                duration: reduce ? Duration.zero : HiemalMotion.micro,
                curve: HiemalMotion.air,
                child: _glyph(palette.flurry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One vertical run of rail destinations (the scrollable main list or the
/// pinned footer). Item keys let the rail-wide marker measure a row even
/// when it lives in the other run.
class _RailItemsList extends StatelessWidget {
  const _RailItemsList({
    required this.items,
    required this.selectedIndex,
    required this.gap,
    required this.itemWidth,
    required this.collapsed,
    required this.onTap,
    required this.itemKey,
  });

  final List<HiemalRailItem> items;
  final int selectedIndex;
  final double gap;
  final double itemWidth;
  final bool collapsed;
  final ValueChanged<int> onTap;
  final GlobalKey Function(int index) itemKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          KeyedSubtree(
            key: itemKey(items[i].index),
            child: _RailItemButton(
              key: ValueKey('rail-item-${items[i].index}'),
              item: items[i],
              selected: items[i].index == selectedIndex,
              collapsed: collapsed,
              width: itemWidth,
              onTap: () => onTap(items[i].index),
            ),
          ),
        ],
      ],
    );
  }
}

class _RailItemButton extends StatefulWidget {
  const _RailItemButton({
    super.key,
    required this.item,
    required this.selected,
    required this.collapsed,
    required this.width,
    required this.onTap,
  });

  final HiemalRailItem item;
  final bool selected;
  final bool collapsed;
  final double width;
  final VoidCallback onTap;

  @override
  State<_RailItemButton> createState() => _RailItemButtonState();
}

class _RailItemButtonState extends State<_RailItemButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    final item = widget.item;
    final lifted = widget.selected || _hovered;
    // The rail paints the active pill behind this row. Hover is a
    // quieter, circular step below it, so the selected state stays the
    // brightest surface in the rail.
    final bg = widget.selected
        ? Colors.transparent
        : (_hovered ? palette.snowbank : Colors.transparent);
    final ink = lifted ? palette.glacier : palette.flurry;
    final reveal = reduce ? Duration.zero : HiemalMotion.reveal;

    final Widget iconSlot;
    if (item.child != null) {
      final raw =
          widget.selected ? (item.selectedChild ?? item.child!) : item.child!;
      iconSlot = SizedBox(
        width: 40,
        height: 40,
        child: FittedBox(fit: BoxFit.scaleDown, child: raw),
      );
    } else {
      final data =
          widget.selected ? (item.selectedIcon ?? item.icon) : item.icon;
      iconSlot = SizedBox(
        width: 40,
        height: 40,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(begin: palette.flurry, end: ink),
          duration: reveal,
          curve: HiemalMotion.air,
          builder: (context, color, _) => Icon(
            data ?? Icons.circle,
            size: 20,
            color: color,
          ),
        ),
      );
    }

    // Hover gives the glyph a barely-there lift, so the rail feels alive
    // without the icon jumping or the row moving.
    final animatedIcon = AnimatedScale(
      scale: _hovered && !reduce ? 1.06 : 1,
      duration: reduce ? Duration.zero : HiemalMotion.micro,
      curve: HiemalMotion.air,
      child: iconSlot,
    );

    Widget button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: item.label,
        child: SizedBox(
          width: widget.width,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: reveal,
              curve: HiemalMotion.air,
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: _focused
                    ? Border.all(color: palette.glacier, width: 2)
                    : null,
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onTap,
                  onFocusChange: (value) {
                    if (value != _focused) {
                      setState(() => _focused = value);
                    }
                  },
                  focusColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  customBorder: const CircleBorder(),
                  child: Center(
                    child: HiemalPressScale(
                      scale: 0.94,
                      child: animatedIcon,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.collapsed) {
      button = Tooltip(message: item.label, child: button);
    }
    return button;
  }
}
