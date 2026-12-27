import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hiemal/widgets/shell/black_ice.dart' show crackLines;

/// What lies over the poster of a show you left: frost when it is on hold, a
/// cracked pane when it was dropped. Null for everything else.
Widget? posterVeil(String? status, int? id) => switch (status) {
      'on_hold' => CustomPaint(painter: _FrostPainter(id ?? 0)),
      'dropped' => CustomPaint(painter: _CrackedPainter(id ?? 0)),
      _ => null,
    };

/// Creeps in from the edges and leaves the middle clear.
class _FrostPainter extends CustomPainter {
  const _FrostPainter(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const RadialGradient(
            radius: .95,
            stops: [.25, .72, 1],
            colors: [Color(0x1FFFFFFF), Color(0x73FFFFFF), Color(0xD9FFFFFF)],
          ).createShader(rect));
    final random = math.Random(seed);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // Ferns of ice growing inwards from the border.
    for (var i = 0; i < 26; i++) {
      final along = random.nextDouble();
      final (at, way) = switch (i % 4) {
        0 => (Offset(along * size.width, 0), math.pi / 2),
        1 => (Offset(size.width, along * size.height), math.pi),
        2 => (Offset(along * size.width, size.height), -math.pi / 2),
        _ => (Offset(0, along * size.height), 0.0),
      };
      final long = size.width * (.12 + random.nextDouble() * .2);
      final angle = way + (random.nextDouble() - .5) * .9;
      line
        ..strokeWidth = 1.1
        ..color =
            Colors.white.withValues(alpha: .35 + random.nextDouble() * .4);
      canvas.drawLine(at, at + Offset.fromDirection(angle, long), line);
      for (var k = 1; k < 5; k++) {
        final knot = at + Offset.fromDirection(angle, long * k / 5);
        final side = long * .34 * (1 - k / 6);
        for (final turn in const [-.85, .85]) {
          canvas.drawLine(
              knot, knot + Offset.fromDirection(angle + turn, side), line);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_FrostPainter old) => old.seed != seed;
}

/// One hit, somewhere in the upper half. Always the same one for a show.
class _CrackedPainter extends CustomPainter {
  const _CrackedPainter(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0x59000000));
    final random = math.Random(seed);
    final hit = Offset(size.width * (.25 + random.nextDouble() * .5),
        size.height * (.2 + random.nextDouble() * .35));
    final depth = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0x59000000);
    final light = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = .9
      ..color = const Color(0x99FFFFFF);
    for (final line in crackLines(hit, seed)) {
      final path = Path()..addPolygon(line, false);
      canvas
        ..drawPath(path.shift(const Offset(.8, 1.2)), depth)
        ..drawPath(path, light);
    }
  }

  @override
  bool shouldRepaint(_CrackedPainter old) => old.seed != seed;
}
