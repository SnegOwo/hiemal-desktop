import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// Overlapping tab-switch transition (300ms, `HiemalMotion.standard`),
/// wrapping the child (usually an [IndexedStack]) without ever unmounting
/// the live stack, so each tab keeps its scroll/state:
///
/// - The incoming layer starts immediately (no dead phase): it fades in
///   on `HiemalMotion.enter` and slides in on `HiemalMotion.air` from
///   +32dp·direction, riding on top of the outgoing layer. No scale layer.
/// - The outgoing layer beneath fades out faster than it slides away
///   (gone by 55% of the run: opacity on `air` over that window, slide
///   only −20dp·direction), so the expensive double-layer repaint lasts
///   ~165ms instead of the whole transition. While leaving it is
///   [IgnorePointer]d and semantics-hidden.
///
/// No veil: the overlap means the scaffold background never shows through
/// mid-switch — the incoming layer is opaque enough before the outgoing
/// one finishes fading beneath it. On desktop the veil itself is
/// transparent, so the ambient layer behind the switch shows through
/// the gaps instead of the scaffold frost.
///
/// Interruption: a tap mid-transition captures the exact visual state of
/// every layer (opacity/offset of the incoming and any leaving layers)
/// before restarting. The captured layers stay mounted as fading ghosts
/// on top of each other in their original stacking order while the new
/// incoming layer fades in over them, so the composite at the tap instant
/// is unchanged — no jump-cut to a stale layer, no double flash. The run
/// always settles exactly on the last tapped tab (opacity 1, offset 0).
///
/// Per tick only the layer wrappers (opacity/transform) change: the
/// incoming child travels through the [AnimatedBuilder] `child:` slot and
/// leaving instances are cached at switch time, so no page subtree
/// rebuilds or lays out mid-flight, in both keep-pages-in-memory modes.
///
/// `direction` is +1 when switching to a higher tab index (content
/// enters from the right, pans left), -1 for a lower index (from the
/// left, pans right), 0 for none. Reduced motion collapses this to a
/// plain 120ms fade, no slide; a mid-fade tap resumes the fade from the
/// current opacity instead of restarting at 0.
class TabSwitchTransition extends StatefulWidget {
  const TabSwitchTransition({
    Key? key,
    required this.tabIndex,
    required this.direction,
    required this.child,
  }) : super(key: key);

  final int tabIndex;
  final int direction;
  final Widget child;

  @override
  State<TabSwitchTransition> createState() => _TabSwitchTransitionState();
}

/// One layer's look at an instant: opacity / horizontal offset / scale / blur.
class _Visual {
  const _Visual(this.opacity, this.dx, this.scale, this.blur);
  final double opacity;
  final double dx;
  final double scale;
  final double blur;
}

/// A leaving layer: its widget plus the captured look it starts from, the
/// look it fades/slides to, and the fraction of the run its fade spans.
class _Leaving {
  const _Leaving({
    required this.child,
    required this.start,
    required this.endDx,
    required this.endScale,
    required this.fadeFraction,
  });

  final Widget child;
  final _Visual start;
  final double endDx;
  final double endScale;
  final double fadeFraction;
}

class _TabSwitchTransitionState extends State<TabSwitchTransition>
    with SingleTickerProviderStateMixin {
  static const _slide = 32.0;
  static const _outgoingSlide = 20.0;
  static const _incomingScaleFrom = 0.985;
  static const _outgoingFadeFraction = 0.55;
  static const _ghostFadeFraction = 0.45;
  static const _incomingBlurFrom = 1.2;
  static const _maxBlur = 3.0;
  static const _incomingKey = ValueKey('tabSwitchIncoming');
  static const _outgoingKey = ValueKey('tabSwitchOutgoing');

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: HiemalMotion.standard,
    value: 1.0,
  );

  int _direction = 0;

  /// Layers on their way out, bottom→top; the last one is the primary
  /// outgoing layer (slides/scales away), earlier ones are frozen ghosts
  /// kept only so an interrupted composite survives the redirect.
  List<_Leaving> _leaving = const [];

  /// Reduced-motion fade start opacity (resume point after a mid-fade tap).
  double _fadeStartOpacity = 0;

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  _Visual _incomingVisual(double v) {
    final tAir = HiemalMotion.air.transform(v);
    final tEnter = HiemalMotion.enter.transform(v);
    // Cross-fade: the old tab fades out underneath while the new one fades
    // in and slides, so the switch reads as one transition.
    return _Visual(
      tEnter,
      _slide * _direction * (1 - tAir),
      _incomingScaleFrom + (1 - _incomingScaleFrom) * tAir,
      _incomingBlurFrom * (1 - tEnter),
    );
  }

  _Visual _leavingVisual(_Leaving layer, double v) {
    final t =
        HiemalMotion.air.transform((v / layer.fadeFraction).clamp(0.0, 1.0));
    return _Visual(
      layer.start.opacity * (1 - t),
      _lerp(layer.start.dx, layer.endDx, t),
      _lerp(layer.start.scale, layer.endScale, t),
      _lerp(layer.start.blur, _maxBlur, t),
    );
  }

  @override
  void didUpdateWidget(TabSwitchTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabIndex == widget.tabIndex) return;

    final dir = widget.direction != 0
        ? widget.direction
        : (widget.tabIndex > oldWidget.tabIndex ? 1 : -1);
    final v = _controller.value.clamp(0.0, 1.0);
    final reduce = HiemalMotion.reduceMotion(context);

    if (reduce) {
      _fadeStartOpacity = _controller.isAnimating
          ? _lerp(_fadeStartOpacity, 1, HiemalMotion.enter.transform(v))
          : 0;
      _leaving = const [];
    } else {
      // Capture every visible layer exactly as it looks right now (with
      // the OLD direction still in effect), then swap roles: existing
      // leaving layers freeze as ghosts, the current incoming becomes
      // the primary outgoing (sliding out against the new travel
      // direction), and the new child fades in on top.
      final current =
          _controller.value >= 1
              ? const _Visual(1, 0, 1, 0)
              : _incomingVisual(v);
      final ghosts = <_Leaving>[];
      for (final layer in _leaving) {
        final visual = _leavingVisual(layer, v);
        if (visual.opacity > 0.02) {
          ghosts.add(_Leaving(
            child: layer.child,
            start: visual,
            endDx: visual.dx,
            endScale: visual.scale,
            fadeFraction: _ghostFadeFraction,
          ));
        }
      }
      // Cap ghosts: each rapid tap adds one, but the oldest have faded
      // furthest — keeping the newest two bounds the extra layers.
      if (ghosts.length > 2) ghosts.removeRange(0, ghosts.length - 2);
      _direction = dir;
      _leaving = [
        ...ghosts,
        _Leaving(
          child: oldWidget.child,
          start: current,
          endDx: current.dx - _outgoingSlide * dir,
          endScale: (current.scale * 0.985).clamp(0.0, 1.0),
          fadeFraction: _outgoingFadeFraction,
        ),
      ];
    }

    _direction = dir;
    _controller.duration =
        reduce ? const Duration(milliseconds: 120) : HiemalMotion.standard;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _layer({
    required Key layerKey,
    required _Visual visual,
    required Widget child,
    bool leaving = false,
  }) {
    Widget content = visual.blur > 0
        ? ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: visual.blur,
              sigmaY: visual.blur,
              tileMode: ui.TileMode.decal,
            ),
            child: child,
          )
        : child;
    content = Transform.scale(
      scale: visual.scale,
      alignment: Alignment.center,
      child: content,
    );
    // Opacity saveLayer during overlap is accepted.
    final layer = Opacity(
      key: layerKey,
      opacity: visual.opacity.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(visual.dx, 0),
        child: content,
      ),
    );
    if (!leaving) return layer;
    return IgnorePointer(
      child: ExcludeSemantics(child: layer),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduce = HiemalMotion.reduceMotion(context);
    // Desktop: transparent veil so AmbientBackground shows during/behind
    // the switch; phone keeps the opaque scaffold veil. Animation unchanged.
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    final background = ColoredBox(
        color: isDesktop
            ? Colors.transparent
            : Theme.of(context).scaffoldBackgroundColor);
    // Cached-child pattern: the incoming subtree is built once by the
    // parent and passed through untouched; the builder only swaps the
    // cheap layer wrappers around it per tick.
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final v = _controller.value.clamp(0.0, 1.0);

        if (reduce) {
          return Stack(
            fit: StackFit.expand,
            children: [
              background,
              _layer(
                layerKey: _incomingKey,
                visual: _Visual(
                    _lerp(
                        _fadeStartOpacity, 1, HiemalMotion.enter.transform(v)),
                    0,
                    1,
                    0),
                child: child!,
              ),
            ],
          );
        }

        if (v >= 1 || _leaving.isEmpty) {
          return Stack(
            fit: StackFit.expand,
            children: [
              background,
              _layer(
                  layerKey: _incomingKey,
                  visual: const _Visual(1, 0, 1, 0),
                  child: child!),
            ],
          );
        }

        final visuals = [
          for (final layer in _leaving) _leavingVisual(layer, v),
        ];
        return Stack(
          fit: StackFit.expand,
          children: [
            background,
            for (var i = 0; i < _leaving.length; i++)
              if (visuals[i].opacity > 0.001)
                _layer(
                  layerKey: i == _leaving.length - 1
                      ? _outgoingKey
                      : ValueKey('tabSwitchGhost$i'),
                  visual: visuals[i],
                  child: _leaving[i].child,
                  leaving: true,
                ),
            _layer(
              layerKey: _incomingKey,
              visual: _incomingVisual(v),
              child: child!,
            ),
          ],
        );
      },
    );
  }
}
