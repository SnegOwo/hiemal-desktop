import 'dart:math';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// Where one poster is, in pixels from the middle of the scene. [z] comes
/// towards the viewer. The angles turn it flat, like a page, and like a lid.
class Pose {
  const Pose(
    this.x,
    this.y, {
    this.z = 0,
    this.width = 60,
    this.turn = 0,
    this.flip = 0,
    this.lean = 0,
    this.light = 1,
    this.alpha = 1,
  });

  final double x, y, z, width, turn, flip, lean, light, alpha;

  static Pose lerp(Pose a, Pose b, double t) {
    double mix(double from, double to) => from + (to - from) * t;
    return Pose(
      mix(a.x, b.x),
      mix(a.y, b.y),
      z: mix(a.z, b.z),
      width: mix(a.width, b.width),
      turn: mix(a.turn, b.turn),
      flip: mix(a.flip, b.flip),
      lean: mix(a.lean, b.lean),
      light: mix(a.light, b.light),
      alpha: mix(a.alpha, b.alpha),
    );
  }
}

/// Somewhere for every poster to be. [time] is in seconds and never stops, for
/// the ones that keep drifting.
typedef Formation = Pose Function(int poster, double time);

/// Many posters flying as one. Give it a [Formation] and they go there, each
/// in its own time.
class PosterFlock extends ChangeNotifier {
  PosterFlock(this.count, {this.flight = 1.9});

  final int count;

  /// Seconds until the last one is there.
  final double flight;

  Formation? _to;
  double Function(int poster)? _wait;
  List<Pose>? _from;
  double _flown = 1;
  double _time = 0;
  bool _settled = false;

  /// How far a finger has tilted the whole scene, sideways and up.
  Offset tilt = Offset.zero;

  double get time => _time;

  /// 0..1 of the way to the last formation.
  double get flown => _flown;

  /// Seconds since everyone was told to go there.
  double since = 0;

  Offset _finger = Offset.zero;
  double _fear = 0;

  /// A finger at [spot], from the middle of the scene: they scatter from it.
  void scare(Offset spot) => _finger = spot;

  /// [wait] is how long each one stays put first, from 0 to 1.
  void fly(Formation to,
      {double Function(int poster)? wait, bool now = false}) {
    _from = _to == null ? null : _places();
    _to = to;
    _wait = wait;
    _flown = now ? 1 : 0;
    since = now ? 60 : 0;
    notifyListeners();
  }

  /// The same place, worked out again: the screen changed size.
  void reshape(Formation to) => _to = to;

  /// Nothing moves on its own; every formation is simply there.
  void still() => _settled = true;

  void tick(double seconds, {required bool held}) {
    if (_settled) return;
    _time += seconds;
    since += seconds;
    _flown = min(1, _flown + seconds / flight);
    if (!held) tilt *= exp(-seconds * 3.2);
    // Quick to run, slower to come back.
    _fear += ((held ? 1 : 0) - _fear) * (1 - exp(-seconds * (held ? 12 : 4)));
    notifyListeners();
  }

  void lean(Offset by) {
    tilt = Offset(
        (tilt.dx + by.dx).clamp(-1.0, 1.0), (tilt.dy + by.dy).clamp(-1.0, 1.0));
    notifyListeners();
  }

  static double chance(int seed) {
    final wave = sin(seed * 127.1 + 311.7) * 43758.5453;
    return wave - wave.floorToDouble();
  }

  static const _afraid = 120.0;

  Pose _flee(int i, Pose pose) {
    final away = Offset(pose.x, pose.y) - _finger;
    final far = away.distance;
    if (far >= _afraid) return pose;
    final near = 1 - far / _afraid;
    final push = near * near * _fear;
    final way = far < 1 ? const Offset(0, -1) : away / far;
    final side = chance(i * 37) - .5;
    return Pose(
      pose.x + way.dx * push * 85,
      pose.y + way.dy * push * 85,
      z: pose.z + push * 130,
      width: pose.width,
      turn: pose.turn + side * push * 2.4,
      flip: pose.flip + way.dx * push * 1.1,
      lean: pose.lean - way.dy * push * .9,
      light: pose.light,
      alpha: pose.alpha,
    );
  }

  List<Pose> poses() {
    if (_fear < .01) return _places();
    // The ones far behind don't notice.
    return [
      for (final (i, pose) in _places().indexed)
        pose.z < -300 ? pose : _flee(i, pose),
    ];
  }

  List<Pose> _places() {
    final to = _to;
    if (to == null) return const [];
    final from = _from;
    return [
      for (var i = 0; i < count; i++)
        if (_flown >= 1)
          to(i, _time)
        else
          _between(
              i,
              // The very first ones come out of the dark.
              from?[i] ??
                  Pose((chance(i) - .5) * 900, (chance(i + 99) - .5) * 1500,
                      z: -2600, width: 70, flip: 2, light: 0, alpha: 0),
              to(i, _time)),
    ];
  }

  Pose _between(int i, Pose from, Pose to) {
    const late = .42;
    final wait = (_wait?.call(i) ?? chance(i * 3)) * late;
    final t = HiemalMotion.inOut
        .transform(((_flown - wait) / (1 - late)).clamp(0.0, 1.0));
    if (t == 0) return from;
    if (t == 1) return to;
    final pose = Pose.lerp(from, to, t);
    final arc = sin(pi * t);
    final spin = chance(i * 7) > .5 ? 1 : -1;
    return Pose(
      pose.x + arc * 46 * (chance(i * 5) - .5),
      pose.y - arc * 40 * chance(i * 11),
      z: pose.z + arc * (60 + 190 * chance(i * 13)),
      width: pose.width,
      turn: pose.turn + arc * .3 * spin,
      // One whole turn on the way, so it lands facing the right way.
      flip: pose.flip + spin * 2 * pi * t,
      lean: pose.lean + arc * .5,
      light: pose.light,
      alpha: pose.alpha,
    );
  }
}

/// The posters as pictures with round corners, ready to be thrown around.
class PosterImages extends ChangeNotifier {
  final _images = <String, ui.Image>{};
  final _asked = <String>{};
  bool _gone = false;

  @visibleForTesting
  static ImageProvider Function(String url) open =
      (url) => CachedNetworkImageProvider(url);

  ui.Image? operator [](String? url) => _images[url];

  int get ready => _images.length;

  void load(String? url, {required int width}) {
    if (url == null || !_asked.add(url)) return;
    final stream =
        ResizeImage(open(url), width: width).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) async {
      stream.removeListener(listener);
      final image = await _rounded(info.image, width);
      info.dispose();
      if (_gone) return image.dispose();
      _images[url] = image;
      notifyListeners();
    }, onError: (_, __) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  static Future<ui.Image> _rounded(ui.Image image, int width) async {
    final box = Rect.fromLTWH(0, 0, width.toDouble(), width * 1.5);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..clipRRect(RRect.fromRectAndRadius(box, Radius.circular(width * .09)));
    paintImage(
        canvas: canvas,
        rect: box,
        image: image,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium);
    // A thin edge, or a dark poster is a hole in a dark room.
    canvas.drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(width * .09)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * .035
          ..color = Colors.white.withValues(alpha: .2));
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, (width * 1.5).round());
    } finally {
      picture.dispose();
    }
  }

  @override
  void dispose() {
    _gone = true;
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }
}

const double _eye = 900;

Matrix4 _camera(Size size, Offset tilt) => Matrix4.identity()
  ..translateByDouble(size.width / 2, size.height / 2, 0, 1)
  ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / _eye))
  ..rotateX(-tilt.dy * .5)
  ..rotateY(tilt.dx * .6);

Matrix4 _place(Matrix4 camera, Pose pose) => camera.clone()
  ..translateByDouble(pose.x, pose.y, pose.z, 1)
  ..rotateZ(pose.turn)
  ..rotateY(pose.flip)
  ..rotateX(pose.lean);

/// The nearest poster under [at], of those at least [visible] bright.
int? posterAt(Offset at, Size size,
    {required List<Pose> poses,
    Offset tilt = Offset.zero,
    double visible = 0}) {
  final camera = _camera(size, tilt);
  int? found;
  var nearest = double.infinity;
  for (final (i, pose) in poses.indexed) {
    if (pose.light * pose.alpha < visible) continue;
    final matrix = _place(camera, pose);
    final depth = matrix.entry(3, 3);
    if (depth < .12 || depth >= nearest) continue;
    final x = pose.width / 2, y = pose.width * .75;
    final corners = [
      for (final corner in [
        Offset(-x, -y),
        Offset(x, -y),
        Offset(x, y),
        Offset(-x, y)
      ])
        MatrixUtils.transformPoint(matrix, corner),
    ];
    // Inside when it is on the same side of all four edges.
    var left = 0;
    for (var c = 0; c < 4; c++) {
      final edge = corners[(c + 1) % 4] - corners[c], to = at - corners[c];
      if (edge.dx * to.dy - edge.dy * to.dx > 0) left++;
    }
    if (left != 0 && left != 4) continue;
    found = i;
    nearest = depth;
  }
  return found;
}

/// Paints [poses], far ones first, with [between] at the depth of the screen.
void paintPosters(
  Canvas canvas,
  Size size, {
  required List<Pose> poses,
  required ui.Image? Function(int poster) image,
  Offset tilt = Offset.zero,
  void Function(Canvas canvas)? between,
}) {
  const p = HiemalPalette.dark;
  final camera = _camera(size, tilt);
  final placed = <(double, int, Matrix4)>[];
  for (final (i, pose) in poses.indexed) {
    if (pose.alpha <= .01) continue;
    final matrix = _place(camera, pose);
    // Too close to the eye, or behind it.
    if (matrix.entry(3, 3) < .12) continue;
    placed.add((-matrix.entry(3, 3), i, matrix));
  }
  placed.sort((a, b) => a.$1.compareTo(b.$1));
  final paint = Paint()..filterQuality = FilterQuality.medium;
  var drewBetween = between == null;
  for (final (depth, i, matrix) in placed) {
    if (!drewBetween && depth > -1) {
      drewBetween = true;
      between!(canvas);
    }
    final pose = poses[i];
    final width = pose.width, height = width * 1.5;
    final box =
        Rect.fromCenter(center: Offset.zero, width: width, height: height);
    // Which side is showing: does a clockwise corner stay clockwise?
    final a = MatrixUtils.transformPoint(matrix, Offset.zero);
    final b = MatrixUtils.transformPoint(matrix, Offset(width, 0)) - a;
    final c = MatrixUtils.transformPoint(matrix, Offset(0, height)) - a;
    final front = b.dx * c.dy - b.dy * c.dx > 0;
    final light = pose.light.clamp(0.0, 1.0);
    final alpha = pose.alpha.clamp(0.0, 1.0);
    canvas
      ..save()
      ..transform(matrix.storage);
    final picture = front ? image(i) : null;
    if (picture != null) {
      paint
        ..color = Colors.white.withValues(alpha: alpha)
        ..colorFilter = light > .99
            ? null
            : ColorFilter.mode(Color.lerp(Colors.black, Colors.white, light)!,
                BlendMode.modulate);
      canvas.drawImageRect(
          picture,
          Offset.zero &
              Size(picture.width.toDouble(), picture.height.toDouble()),
          box,
          paint);
    } else {
      canvas.drawRRect(
          RRect.fromRectAndRadius(box, Radius.circular(width * .09)),
          Paint()
            ..color = Color.lerp(p.frost, p.snowbank, .3 + .7 * light)!
                .withValues(alpha: alpha));
      if (!front) {
        paintFlake(canvas, Offset.zero, width * .26,
            p.glacier.withValues(alpha: alpha * light * .5), width * .025);
      }
    }
    canvas.restore();
  }
  if (!drewBetween) between!(canvas);
}

/// The little crystal on the back of every card.
void paintFlake(
    Canvas canvas, Offset at, double reach, Color color, double stroke) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = stroke
    ..strokeCap = StrokeCap.round;
  for (var arm = 0; arm < 6; arm++) {
    final angle = pi / 2 + arm * pi / 3;
    canvas.drawLine(at, at + Offset.fromDirection(angle, reach), paint);
    final fork = at + Offset.fromDirection(angle, reach * .6);
    for (final side in const [-1, 1]) {
      canvas.drawLine(
          fork,
          fork + Offset.fromDirection(angle + side * pi / 4, reach * .34),
          paint);
    }
  }
}

/// A snow crystal made of posters, [reach] from the middle to the tips. Who
/// it belongs to ([seed]) decides how its arms branch.
List<Pose> posterCrystal({required double reach, required int seed}) {
  final twigs = const [
    [0, 1, 2, 1],
    [1, 2, 1, 1],
    [1, 1, 2, 1],
    [0, 2, 2, 1],
    [1, 2, 2, 0],
    [1, 0, 2, 1],
  ][seed.abs() % 6];
  final width = reach * .118;
  return [
    Pose(0, 0, z: 26, width: reach * .27),
    for (var arm = 0; arm < 6; arm++) ...[
      for (var step = 0; step < 5; step++)
        _along(-pi / 2 + arm * pi / 3, reach * (.29 + step * .165),
            width * (step == 4 ? .92 : 1)),
      for (var step = 0; step < 4; step++)
        for (final side in const [-1, 1])
          for (var twig = 1; twig <= twigs[step]; twig++)
            _twig(-pi / 2 + arm * pi / 3, reach * (.29 + step * .165),
                side * pi / 3, reach * .15 * twig, width * (1 - .12 * twig)),
    ],
  ];
}

Pose _along(double angle, double far, double width) =>
    Pose(cos(angle) * far, sin(angle) * far,
        z: 8, width: width, turn: angle + pi / 2);

Pose _twig(double arm, double far, double side, double length, double width) {
  final spot =
      Offset.fromDirection(arm, far) + Offset.fromDirection(arm + side, length);
  return Pose(spot.dx, spot.dy, width: width, turn: arm + side + pi / 2);
}
