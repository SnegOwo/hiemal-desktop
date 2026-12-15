import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:hiemal/theme/design_system.dart';

/// Re-tighten a dimension the parent forced (e.g. an `Expanded` pill slot)
/// before a Transform wrapper loosens it: Transforms pass loose constraints
/// to their child, so a button that must fill its slot would shrink-wrap
/// around its label and stop hit-testing (and sizing) across the slot.
Widget _tightSized(BoxConstraints constraints, Widget child) {
  final width = constraints.minWidth == constraints.maxWidth &&
          constraints.maxWidth.isFinite
      ? constraints.maxWidth
      : null;
  final height = constraints.minHeight == constraints.maxHeight &&
          constraints.maxHeight.isFinite
      ? constraints.maxHeight
      : null;
  if (width == null && height == null) return child;
  return SizedBox(width: width, height: height, child: child);
}

/// Scale-only press feedback that never competes for the gesture: use it
/// around Material buttons and ink surfaces that must keep their own taps.
class HiemalPressScale extends StatefulWidget {
  const HiemalPressScale({
    super.key,
    required this.child,
    this.scale = 0.97,
    this.tilt = false,
  });

  final Widget child;
  final double scale;

  /// Thumbprint tilt: rotate ±4° toward the touch point while pressed,
  /// following the same spring as the scale (release overshoot settles past
  /// flat). Visual only — this widget still never competes for the gesture.
  final bool tilt;

  @override
  State<HiemalPressScale> createState() => _HiemalPressScaleState();
}

class _HiemalPressScaleState extends State<HiemalPressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController.unbounded(vsync: this, value: 1);
  Offset _touch = Offset.zero;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _springTo(double target) {
    _controller.animateWith(SpringSimulation(
      HiemalMotion.pressSpring,
      _controller.value,
      target,
      _controller.velocity / 1000,
    ));
  }

  void _down(PointerDownEvent event) {
    if (HiemalMotion.reduceMotion(context)) return;
    if (widget.tilt) {
      final box = context.findRenderObject() as RenderBox?;
      final size = box?.size ?? Size.zero;
      _touch = size.isEmpty
          ? Offset.zero
          : Offset(
              (2 * event.localPosition.dx / size.width - 1).clamp(-1.0, 1.0),
              (2 * event.localPosition.dy / size.height - 1).clamp(-1.0, 1.0),
            );
    }
    _springTo(widget.scale);
  }

  Widget _tilt(BuildContext context, Widget? child) {
    final factor = widget.scale == 1
        ? 0.0
        : ((1 - _controller.value) / (1 - widget.scale)).clamp(-0.5, 1.5);
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0012)
        ..rotateY(_touch.dx * 0.07 * factor)
        ..rotateX(-_touch.dy * 0.07 * factor),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = ScaleTransition(
            scale: _controller, child: _tightSized(constraints, widget.child));
        return Listener(
          onPointerDown: _down,
          onPointerUp: (_) => _springTo(1),
          onPointerCancel: (_) => _springTo(1),
          child: widget.tilt
              ? AnimatedBuilder(
                  animation: _controller, builder: _tilt, child: scaled)
              : scaled,
        );
      },
    );
  }
}

/// Magnetic poster tilt: follows the mouse over the poster with the same
/// normalized math and 0.10rad cap as the press tilt, driven by
/// [HiemalMotion.pressSpring], scaling to 1.03 at the pointer edge so the
/// tilt reads at a glance; a solid sheen (no gradient) peaks at alpha .10
/// under the pointer. Mouse only; reduced motion renders the child
/// unchanged. Compose outside [HiemalHover]/[HiemalPressScale].
class HiemalMagnetic extends StatefulWidget {
  const HiemalMagnetic({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<HiemalMagnetic> createState() => _HiemalMagneticState();
}

class _HiemalMagneticState extends State<HiemalMagnetic>
    with TickerProviderStateMixin {
  late final AnimationController _x =
      AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _y =
      AnimationController.unbounded(vsync: this, value: 0);
  Offset _lastTarget = const Offset(99, 99);

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  void _springTo(Offset target) {
    _x.animateWith(SpringSimulation(
      HiemalMotion.pressSpring,
      _x.value,
      target.dx,
      _x.velocity / 1000,
    ));
    _y.animateWith(SpringSimulation(
      HiemalMotion.pressSpring,
      _y.value,
      target.dy,
      _y.velocity / 1000,
    ));
  }

  void _hover(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (HiemalMotion.reduceMotion(context)) return;
    final box = context.findRenderObject() as RenderBox?;
    final size = box?.size ?? Size.zero;
    if (size.isEmpty) return;
    final target = Offset(
      (2 * event.localPosition.dx / size.width - 1).clamp(-1.0, 1.0),
      (2 * event.localPosition.dy / size.height - 1).clamp(-1.0, 1.0),
    );
    // Throttle: hover events arrive per pointer poll; retargeting the
    // springs every event thrashes the UI isolate during scrolls.
    if ((target - _lastTarget).distance < 0.12) return;
    _lastTarget = target;
    _springTo(target);
  }

  void _exit(PointerExitEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    _lastTarget = const Offset(99, 99);
    _springTo(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || HiemalMotion.reduceMotion(context)) {
      return widget.child;
    }
    final sheen = HiemalPalette.of(context).glacier;
    return LayoutBuilder(
      builder: (context, constraints) => MouseRegion(
        onHover: _hover,
        onEnter: _hover,
        onExit: _exit,
        child: AnimatedBuilder(
          animation: Listenable.merge([_x, _y]),
          child: _tightSized(constraints, widget.child),
          builder: (context, child) {
            final nx = _x.value.clamp(-1.5, 1.5);
            final ny = _y.value.clamp(-1.5, 1.5);
            final reach = ((nx.abs() + ny.abs()) / 2).clamp(0.0, 1.0);
            final sheenAlpha = 0.10 * reach;
            final scale = 1.0 + 0.03 * reach;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(nx * 0.10)
                ..rotateX(-ny * 0.10)
                ..scaleByDouble(scale, scale, 1.0, 1.0),
              child: Stack(
                children: [
                  child!,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: HiemalShape.poster,
                        child: ColoredBox(
                            color: sheen.withValues(alpha: sheenAlpha)),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Desktop hover cue: click cursor, magnetic pull toward the pointer (up
/// to 6dp horizontal / 4dp vertical on [HiemalMotion.pressSpring], springing
/// back on exit), 1.045 scale with -3dp rise, and a solid glacier sheen
/// flash on enter (alpha .08 fading to 0, color alpha only, no gradient).
/// Mouse only; reduced motion renders the child unchanged apart from the
/// click cursor. Compose outside press widgets.
class HiemalHover extends StatefulWidget {
  const HiemalHover({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<HiemalHover> createState() => _HiemalHoverState();
}

class _HiemalHoverState extends State<HiemalHover>
    with TickerProviderStateMixin {
  bool _hovered = false;
  Offset _lastPull = const Offset(99, 99);
  late final AnimationController _x =
      AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _y =
      AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _sheen = AnimationController(
    vsync: this,
    duration: HiemalMotion.standard,
    value: 0,
  );

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    _sheen.dispose();
    super.dispose();
  }

  void _springTo(Offset target) {
    _x.animateWith(SpringSimulation(
      HiemalMotion.pressSpring,
      _x.value,
      target.dx,
      _x.velocity / 1000,
    ));
    _y.animateWith(SpringSimulation(
      HiemalMotion.pressSpring,
      _y.value,
      target.dy,
      _y.velocity / 1000,
    ));
  }

  void _pull(PointerEvent event) {
    // Hover is scale + rise + sheen only. The pointer-following pull fought
    // the card's own layout and read as a jump, so it stays at zero.
  }

  void _enter(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (!_hovered) setState(() => _hovered = true);
    _pull(event);
    if (HiemalMotion.reduceMotion(context)) return;
    _sheen.value = 1;
    _sheen.animateTo(0, curve: HiemalMotion.air);
  }

  void _exit(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (_hovered) setState(() => _hovered = false);
    _lastPull = const Offset(99, 99);
    _springTo(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final reduced = HiemalMotion.reduceMotion(context);
    final active = _hovered && !reduced;
    final glacier = HiemalPalette.of(context).glacier;
    return LayoutBuilder(
      builder: (context, constraints) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: _enter,
        onHover: _pull,
        onExit: _exit,
        child: AnimatedBuilder(
          animation: Listenable.merge([_x, _y, _sheen]),
          child: _tightSized(constraints, widget.child),
          builder: (context, child) {
            final dx = reduced ? 0.0 : _x.value;
            final dy = reduced ? 0.0 : _y.value;
            final sheenAlpha =
                reduced ? 0.0 : 0.08 * _sheen.value.clamp(0.0, 1.0);
            return Transform(
              transform: Matrix4.identity()
                ..translateByDouble(dx, dy, 0.0, 1.0),
              child: AnimatedContainer(
                duration: HiemalMotion.micro,
                curve: HiemalMotion.air,
                transformAlignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(0.0, active ? -2.0 : 0.0, 0.0, 1.0)
                  ..scaleByDouble(
                      active ? 1.03 : 1.0, active ? 1.03 : 1.0, 1.0, 1.0),
                child: Stack(
                  children: [
                    child!,
                    if (sheenAlpha > 0.001)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ClipRRect(
                            borderRadius: HiemalShape.tile,
                            child: ColoredBox(
                                color: glacier.withValues(alpha: sheenAlpha)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Any tappable surface: scale 0.97 on press, springs back on release, drops
/// one depth level while held, and ticks the haptics (§5, §6 of DESIGN.md).
///
/// Pass [depth] when the surface has its own shadow so the press can visibly
/// reduce it; otherwise the scale alone carries the feedback.
class HiemalPressable extends StatefulWidget {
  const HiemalPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.depth,
    this.borderRadius = HiemalShape.pill,
    this.haptic = true,
    this.tilt = false,
    this.scale = 0.97,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Resting shadows for the surface, dropped to `base` while pressed.
  final List<BoxShadow>? depth;
  final BorderRadius borderRadius;
  final bool haptic;
  final bool tilt;
  final double scale;
  final String? semanticLabel;

  @override
  State<HiemalPressable> createState() => _HiemalPressableState();
}

class _HiemalPressableState extends State<HiemalPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController.unbounded(vsync: this, value: 1);
  bool _pressed = false;
  Offset _touch = Offset.zero;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _springTo(double target) {
    _controller.animateWith(SpringSimulation(
      HiemalMotion.pressSpring,
      _controller.value,
      target,
      _controller.velocity / 1000,
    ));
  }

  void _down(TapDownDetails details) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    setState(() => _pressed = true);
    if (HiemalMotion.reduceMotion(context)) return;
    if (widget.tilt) {
      final box = context.findRenderObject() as RenderBox;
      final size = box.size;
      final delta =
          details.globalPosition - box.localToGlobal(size.center(Offset.zero));
      _touch = size.isEmpty
          ? Offset.zero
          : Offset(
              (2 * delta.dx / size.width).clamp(-1.0, 1.0),
              (2 * delta.dy / size.height).clamp(-1.0, 1.0),
            );
    }
    _springTo(widget.scale);
  }

  Widget _tilt(BuildContext context, Widget? child) {
    final factor = widget.scale == 1
        ? 0.0
        : ((1 - _controller.value) / (1 - widget.scale)).clamp(-0.5, 1.5);
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0012)
        ..rotateY(_touch.dx * 0.07 * factor)
        ..rotateX(-_touch.dy * 0.07 * factor),
      child: child,
    );
  }

  void _up() {
    if (!_pressed) return;
    setState(() => _pressed = false);
    if (HiemalMotion.reduceMotion(context)) return;
    _springTo(1);
  }

  @override
  Widget build(BuildContext context) {
    final shadows = widget.depth ?? const <BoxShadow>[];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = ScaleTransition(
          scale: _controller,
          child: AnimatedContainer(
            duration: HiemalMotion.micro,
            curve: HiemalMotion.air,
            decoration: BoxDecoration(
              borderRadius: widget.borderRadius,
              boxShadow: _pressed ? HiemalDepth.base : shadows,
            ),
            child: _tightSized(constraints, widget.child),
          ),
        );
        return Semantics(
          button: true,
          label: widget.semanticLabel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: _down,
            onTapUp: (_) => _up(),
            onTapCancel: _up,
            onTap: widget.onTap == null
                ? null
                : () {
                    if (widget.haptic) HiemalHaptics.tap();
                    widget.onTap!();
                  },
            onLongPress: widget.onLongPress == null
                ? null
                : () {
                    if (widget.haptic) HiemalHaptics.tap();
                    widget.onLongPress!();
                  },
            child: widget.tilt
                ? AnimatedBuilder(
                    animation: _controller, builder: _tilt, child: scaled)
                : scaled,
          ),
        );
      },
    );
  }
}
