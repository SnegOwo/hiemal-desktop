import 'dart:math';

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

class InterlaceAnimation extends StatefulWidget {
  final ColorScheme colorScheme;
  const InterlaceAnimation({super.key, required this.colorScheme});
  @override
  _InterlaceAnimationState createState() => _InterlaceAnimationState();
}

class _InterlaceAnimationState extends State<InterlaceAnimation>
    with TickerProviderStateMixin {
  static final _shiftTween = Tween<double>(begin: -pi, end: pi);
  static final _aTween = Tween<double>(begin: -10.0, end: 10.0);
  static final _bTween = Tween<double>(begin: -70.0, end: 70.0);
  static final _cTween = Tween<double>(begin: -100.0, end: 100.0);
  static final _dTween = Tween<double>(begin: -200.0, end: 200.0);
  static final _eTween = Tween<double>(begin: -300.0, end: 300.0);

  static final _glowInterval = CurveTween(curve: Interval(0.9, 1.0));

  static final _curve = CurveTween(curve: Curves.easeInOut);

  late AnimationController _shiftController;
  late AnimationController _aController;
  late AnimationController _bController;
  late AnimationController _cController;
  late AnimationController _dController;
  late AnimationController _eController;

  late AnimationController _glowController;

  @override
  void initState() {
    super.initState();

    final init = (int duration, double value) {
      return AnimationController(
        vsync: this,
        duration: Duration(milliseconds: duration),
        value: value,
      );
    };

    _shiftController = init(8000, 0.0);
    _aController = init(6000, 0.7);
    _bController = init(4000, 0.3);
    _cController = init(8000, 0.8);
    _dController = init(8000, 0.0);
    _eController = init(8000, 0.6);
    _glowController = init(4000, 0.0);

    _shiftController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _shiftController.forward(from: 0.0);
      }
    });

    [
      _aController,
      _bController,
      _cController,
      _dController,
      _eController,
      _glowController,
    ].forEach((c) {
      c.addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          c.reverse();
        } else if (status == AnimationStatus.dismissed) {
          c.forward();
        }
      });

      c.forward();
    });

    _shiftController.forward();
  }

  @override
  void dispose() {
    _shiftController.dispose();
    _aController.dispose();
    _bController.dispose();
    _cController.dispose();
    _dController.dispose();
    _eController.dispose();
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final ink = ColorTween(begin: p.glacier, end: p.flurry)
        .chain(_glowInterval)
        .chain(_curve);
    return Scaffold(
      body: Center(
        child: AnimatedBuilder(
          animation: _shiftController,
          builder: (context, _) {
            return RepaintBoundary(
              child: CustomPaint(
                painter: CirclePainter(
                  shift: _shiftTween.evaluate(_shiftController),
                  a: _aTween.chain(_curve).evaluate(_aController),
                  b: _bTween.chain(_curve).evaluate(_bController),
                  c: _cTween.chain(_curve).evaluate(_cController),
                  d: _dTween.chain(_curve).evaluate(_dController),
                  e: _eTween.chain(_curve).evaluate(_eController),
                  color: ink.evaluate(_glowController)!,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class CirclePainter extends CustomPainter {
  CirclePainter({
    required this.shift,
    required this.a,
    required this.b,
    required this.c,
    required this.d,
    required this.e,
    required this.color,
  });

  final double shift;
  final double a;
  final double b;
  final double c;
  final double d;
  final double e;

  final Color color;

  double getHarmonic(double x, double shift, List<double> components) {
    double y = 0;

    final angle = sin(x + shift);
    for (var i = 0; i < components.length; i++) {
      y += components[i] * angle / (i + 1);
    }

    return y;
  }

  Offset polarToCartesian({required double distance, required double angle}) {
    final x = distance * cos(angle);
    final y = distance * sin(angle);
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();

    var points = <Offset>[];
    for (var i = 0; i <= pi * 2 * 1000; i++) {
      final point = polarToCartesian(
        distance: 110.0 + getHarmonic(i / 1000, shift, [a, b, c, d, e]),
        angle: i / 1000,
      );

      points.add(point);
    }

    path.addPolygon(points, false);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.0
      ..color = color;

    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => true;
}
