import 'dart:math';

import 'package:flutter/material.dart';

/// One firework. [t] runs from 0, when it leaves the ground, to 1, when the
/// last spark is gone. It opens like a snow crystal: six arms and their twigs.
void paintHanabi(
  Canvas canvas, {
  required Offset from,
  required Offset at,
  required double t,
  required double reach,
  required Color color,
  required double pixel,
  double turn = 0,
}) {
  if (t <= 0 || t >= 1) return;
  const opens = .3;
  final paint = Paint()..isAntiAlias = false;
  void spark(Offset spot, double alpha, [double scale = 1]) {
    if (alpha <= 0.02) return;
    paint.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
    // On a grid, so it stays pixel art however it moves.
    final x = (spot.dx / pixel).round() * pixel;
    final y = (spot.dy / pixel).round() * pixel;
    canvas.drawRect(Rect.fromLTWH(x, y, pixel * scale, pixel * scale), paint);
  }

  if (t < opens) {
    for (var tail = 0; tail < 5; tail++) {
      final rise = Curves.easeOut
          .transform(((t - tail * .02) / opens).clamp(0.0, 1.0));
      spark(Offset.lerp(from, at, rise)!, (1 - tail / 5) * .9);
    }
    return;
  }
  final u = (t - opens) / (1 - opens);
  final out = Curves.easeOutCubic.transform(u);
  final fade = 1 - Curves.easeIn.transform(u);
  final fall = Offset(0, reach * .35 * u * u);
  spark(at, 1 - u * 5, 2);
  for (var arm = 0; arm < 6; arm++) {
    final angle = turn + arm * pi / 3;
    for (var step = 1; step <= 5; step++) {
      final along = Offset.fromDirection(angle, reach * out * step / 5);
      // The tips burn longest.
      spark(at + along + fall, fade * (.35 + .65 * step / 5));
      if (step != 3 && step != 4) continue;
      for (final side in const [-1, 1]) {
        spark(
            at +
                along +
                Offset.fromDirection(
                    angle + side * pi / 3, reach * out * (step == 3 ? .3 : .2)) +
                fall,
            fade * .8);
      }
    }
  }
}

/// Digits, five dots wide and seven high.
const pixelDigits = [
  ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
  ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
];
