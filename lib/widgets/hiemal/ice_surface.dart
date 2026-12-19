import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// Black ice: a dark, polished slab. A faint vertical sheen, a hairline rim
/// that catches light at the top-left, and, with [live], a glint on the rim
/// that follows the pointer. The one signature surface of the desktop app.
class IceSurface extends StatefulWidget {
  const IceSurface({
    super.key,
    required this.child,
    this.radius = HiemalShape.radiusCard,
    this.opacity = .86,
    this.live = true,
  });

  final Widget child;
  final double radius;
  final double opacity;
  final bool live;

  @override
  State<IceSurface> createState() => _IceSurfaceState();
}

class _IceSurfaceState extends State<IceSurface> {
  final ValueNotifier<Offset?> _pointer = ValueNotifier(null);

  @override
  void dispose() {
    _pointer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.live && !HiemalMotion.reduceMotion(context);
    final radius = BorderRadius.circular(widget.radius);
    final surface = CustomPaint(
      painter: _IcePainter(
        palette: HiemalPalette.of(context),
        radius: widget.radius,
        opacity: widget.opacity,
      ),
      child: ClipRRect(borderRadius: radius, child: widget.child),
    );
    if (!live) return surface;
    return MouseRegion(
      opaque: false,
      onHover: (e) => _pointer.value = e.localPosition,
      onExit: (_) => _pointer.value = null,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          surface,
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _GlintPainter(
                    pointer: _pointer,
                    color: HiemalPalette.of(context).ice,
                    radius: widget.radius,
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

class _IcePainter extends CustomPainter {
  const _IcePainter({
    required this.palette,
    required this.radius,
    required this.opacity,
  });

  final HiemalPalette palette;
  final double radius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(palette.drift, palette.snowbank, .35)!
                .withValues(alpha: opacity),
            Color.lerp(palette.drift, palette.frost, .35)!
                .withValues(alpha: opacity),
          ],
        ).createShader(rect),
    );
    canvas.drawRRect(
      shape.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .35, .7, 1],
          colors: [
            palette.ice.withValues(alpha: .26),
            palette.ice.withValues(alpha: .09),
            palette.ice.withValues(alpha: .06),
            palette.ice.withValues(alpha: .14),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_IcePainter old) =>
      old.palette != palette || old.radius != radius || old.opacity != opacity;
}

class _GlintPainter extends CustomPainter {
  _GlintPainter({
    required this.pointer,
    required this.color,
    required this.radius,
  }) : super(repaint: pointer);

  final ValueNotifier<Offset?> pointer;
  final Color color;
  final double radius;

  static const double _reach = 170;

  @override
  void paint(Canvas canvas, Size size) {
    final at = pointer.value;
    if (at == null) return;
    final spot = Rect.fromCircle(center: at, radius: _reach);
    Paint light(double alpha) => Paint()
      ..shader = RadialGradient(
        colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
      ).createShader(spot);
    final shape =
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.drawRRect(shape, light(.035));
    canvas.drawRRect(
      shape.deflate(.5),
      light(.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_GlintPainter old) =>
      old.color != color || old.radius != radius || old.pointer != pointer;
}