import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

const _bayer = [
  0, 32, 8, 40, 2, 34, 10, 42, //
  48, 16, 56, 24, 50, 18, 58, 26,
  12, 44, 4, 36, 14, 46, 6, 38,
  60, 28, 52, 20, 62, 30, 54, 22,
  3, 35, 11, 43, 1, 33, 9, 41,
  51, 19, 59, 27, 49, 17, 57, 25,
  15, 47, 7, 39, 13, 45, 5, 37,
  63, 31, 55, 23, 61, 29, 53, 21,
];

/// Light drawn with nothing but dots, the way old screens did it. [light] is
/// asked for 0..1 at a place given in 0..1 of the box.
void paintDither(
  Canvas canvas,
  Size size, {
  required double Function(double x, double y) light,
  required Color color,
  double cell = 5,
  double dot = 3,
}) {
  final columns = (size.width / cell).ceil(), rows = (size.height / cell).ceil();
  final spots = Float32List(columns * rows * 2);
  var n = 0;
  for (var row = 0; row < rows; row++) {
    for (var column = 0; column < columns; column++) {
      final v = light(column / columns, row / rows);
      if (v * 64 <= _bayer[(row & 7) * 8 + (column & 7)] + .5) continue;
      spots[n++] = (column + .5) * cell;
      spots[n++] = (row + .5) * cell;
    }
  }
  canvas.drawRawPoints(
      ui.PointMode.points,
      Float32List.sublistView(spots, 0, n),
      Paint()
        ..color = color
        ..strokeWidth = dot
        ..isAntiAlias = false);
}

/// How a dithered room is lit.
enum DitherRoom {
  /// Slow clouds, and snow on the floor.
  night,

  /// One lamp from above.
  spotlight,

  /// A glow around the middle.
  halo;

  double at(double x, double y, double time) {
    // Two slow waves against each other, so it never quite repeats.
    final cloud = .5 +
        .25 * sin(x * 5 + time * .23 + 2 * sin(y * 3 - time * .11)) +
        .25 * sin(y * 7 - x * 3 + time * .17);
    final ground = .9 + .025 * sin(x * 7 + 1) + .02 * sin(x * 15 + time * .1);
    final floor = ((y - ground + .12) / .2).clamp(0.0, 1.0);
    return switch (this) {
      night => cloud * cloud * .62 * (1 - y * .5) + floor * floor * .9,
      spotlight => () {
          final wide = .1 + y * .52;
          final beam = 1 - ((x - .5).abs() / wide);
          return max(0.0, beam) * (.8 - .3 * y) + cloud * .08 + floor * .3;
        }(),
      halo => () {
          final dx = x - .5, dy = (y - .42) * 1.9;
          final far = sqrt(dx * dx + dy * dy);
          final ring = .5 + .5 * sin(far * 30 - time * .8);
          return max(0.0, 1 - far / .72) * (.5 + .3 * ring) + floor * .6;
        }(),
    };
  }
}
