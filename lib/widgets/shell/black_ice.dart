import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Name of this desktop release. The intro, the wordmark and the "seen" flag
/// all follow it.
const String kReleaseName = 'BLACK ICE';

/// One jagged line of a crack, from the point of impact outwards.
typedef CrackLine = List<Offset>;

/// Rays that wander off [origin] plus the short links between them.
/// Deterministic for a given [seed].
List<CrackLine> crackLines(Offset origin, int seed) {
  final random = math.Random(seed);
  const rays = 9;
  final lines = <CrackLine>[];
  for (var i = 0; i < rays; i++) {
    var angle = (i + random.nextDouble() * .7) * 2 * math.pi / rays;
    final reach = 90 + random.nextDouble() * 260;
    var at = origin;
    final line = <Offset>[at];
    for (var gone = 0.0; gone < reach;) {
      final step = 14 + random.nextDouble() * 34;
      angle += (random.nextDouble() - .5) * .55;
      at += Offset.fromDirection(angle, step);
      line.add(at);
      gone += step;
      if (random.nextDouble() < .28) {
        final side = angle + (random.nextBool() ? .7 : -.7);
        final twig = at + Offset.fromDirection(side, 16 + 40 * random.nextDouble());
        lines.add([at, twig]);
      }
    }
    lines.add(line);
  }
  final mains = lines.where((l) => l.first == origin).toList();
  for (var i = 0; i < mains.length; i++) {
    final next = mains[(i + 1) % mains.length];
    for (final ring in const [1, 3]) {
      if (mains[i].length > ring && next.length > ring && random.nextBool()) {
        lines.add([mains[i][ring], next[ring]]);
      }
    }
  }
  return lines;
}

/// Pieces of a [size] pane broken at [origin]. Neighbours share their
/// corners, so together they cover the pane without a gap.
List<List<Offset>> iceShards(Size size, Offset origin, int seed) {
  final random = math.Random(seed);
  const rays = 13;
  final far = size.longestSide * 1.6;
  final radii = [0.0, 70.0, 190.0, 380.0, 680.0, far];
  final angles = [
    for (var i = 0; i < rays; i++)
      (i + random.nextDouble() * .55) * 2 * math.pi / rays,
  ];
  Offset corner(int ring, int ray) => ring == 0
      ? origin
      : origin +
          Offset.fromDirection(
              angles[ray],
              ring == radii.length - 1
                  ? radii[ring]
                  : radii[ring] *
                      (.8 + .4 * math.Random(seed + ring * 97 + ray).nextDouble()));
  final pane = Offset.zero & size;
  final shards = <List<Offset>>[];
  for (var ring = 1; ring < radii.length; ring++) {
    for (var ray = 0; ray < rays; ray++) {
      final next = (ray + 1) % rays;
      final piece = [
        corner(ring - 1, ray),
        corner(ring, ray),
        corner(ring, next),
        if (ring > 1) corner(ring - 1, next),
      ];
      final bounds = Rect.fromPoints(piece.first, piece.first)
          .expandToInclude(Rect.fromPoints(piece[1], piece[2]))
          .expandToInclude(Rect.fromPoints(piece.last, piece[1]));
      if (bounds.overlaps(pane)) shards.add(piece);
    }
  }
  return shards;
}

/// Cracks and shatters the window, on request.
class IceEffects extends ChangeNotifier {
  IceEffects._();
  static final IceEffects i = IceEffects._();

  static const int _hitsToShatter = 5;

  _IceEffectsHostState? _host;
  int _hits = 0;
  Timer? _refreeze;

  /// One hit at a window position. The ice heals by itself; five hits before
  /// it does and the whole window gives way.
  void hit(Offset at) {
    if (HiemalMotion.reduceMotionGlobal) return;
    _hits++;
    _refreeze?.cancel();
    _refreeze = Timer(const Duration(seconds: 3), () => _hits = 0);
    if (_hits >= _hitsToShatter) {
      _hits = 0;
      unawaited(shatter(at));
    } else {
      _host?.crack(at);
    }
  }

  /// Ice crystals thrown from the middle of the window: a show is finished.
  void celebrate() {
    if (!HiemalMotion.reduceMotionGlobal) _host?.burst();
  }

  /// Eight seconds of proper weather.
  void blizzard() {
    if (HiemalMotion.reduceMotionGlobal) return;
    _host?.storm();
    SnowFriend.i.blizzard();
  }

  /// [shatter] from the middle of the window.
  Future<void> shatterAll({VoidCallback? onBroken}) => shatter(
      _host?.context.size?.center(Offset.zero) ?? Offset.zero,
      onBroken: onBroken);

  /// Breaks what is on screen now. [onBroken] runs once the picture of it is
  /// taken, so whatever changes underneath is what the falling pieces reveal.
  Future<void> shatter(Offset at, {VoidCallback? onBroken}) async {
    final host = _host;
    if (host == null || HiemalMotion.reduceMotionGlobal) {
      onBroken?.call();
      return;
    }
    await host.shatter(at, onBroken);
  }
}

class IceEffectsHost extends StatefulWidget {
  const IceEffectsHost({super.key, required this.child});
  final Widget child;

  @override
  State<IceEffectsHost> createState() => _IceEffectsHostState();
}

class _Crack {
  _Crack(this.lines, this.anim) {
    for (final line in lines) {
      final path = Path()..moveTo(line.first.dx, line.first.dy);
      for (final point in line.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      metrics.addAll(path.computeMetrics());
    }
  }
  final List<CrackLine> lines;
  final AnimationController anim;
  final List<ui.PathMetric> metrics = [];
}

class _IceEffectsHostState extends State<IceEffectsHost>
    with TickerProviderStateMixin {
  final GlobalKey _pane = GlobalKey();
  final List<_Crack> _cracks = [];
  AnimationController? _fall;
  AnimationController? _burst;
  AnimationController? _storm;
  List<_Flake> _flakes = const [];
  ui.Image? _picture;
  List<List<Offset>> _shards = const [];
  Offset _origin = Offset.zero;

  @override
  void initState() {
    super.initState();
    IceEffects.i._host = this;
  }

  @override
  void dispose() {
    if (IceEffects.i._host == this) IceEffects.i._host = null;
    for (final crack in _cracks) {
      crack.anim.dispose();
    }
    _fall?.dispose();
    _burst?.dispose();
    _storm?.dispose();
    _picture?.dispose();
    super.dispose();
  }

  void burst() {
    _burst?.dispose();
    final random = math.Random();
    final anim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2200));
    setState(() {
      _burst = anim;
      _flakes = List.generate(70, (_) => _Flake(random));
    });
    anim.forward().whenComplete(() {
      if (!mounted || _burst != anim) return;
      setState(() => _burst = null);
      anim.dispose();
    });
  }

  void storm() {
    if (_storm != null) return;
    final anim = AnimationController(
        vsync: this, duration: const Duration(seconds: 8));
    setState(() => _storm = anim);
    anim.forward().whenComplete(() {
      if (!mounted) return;
      setState(() => _storm = null);
      anim.dispose();
    });
  }

  void crack(Offset at) {
    final anim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2600));
    final crack = _Crack(
        crackLines(at, DateTime.now().microsecondsSinceEpoch & 0xFFFFFF), anim);
    anim.addStatusListener((status) {
      if (status != AnimationStatus.completed || !mounted) return;
      setState(() => _cracks.remove(crack));
      anim.dispose();
    });
    setState(() => _cracks.add(crack));
    anim.forward();
  }

  Future<void> shatter(Offset at, VoidCallback? onBroken) async {
    // Already breaking: skip the show, never what it was meant to reveal.
    if (_fall != null) return onBroken?.call();
    crack(at);
    // Let the crack be seen before the pane goes.
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!mounted || _fall != null) return onBroken?.call();
    ui.Image? picture;
    try {
      final box = _pane.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      picture = await box.toImage(
          pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (e) {
      debugPrint('ice: no picture to break: $e');
    }
    if (!mounted) {
      picture?.dispose();
      return onBroken?.call();
    }
    if (picture == null) {
      onBroken?.call();
      return;
    }
    final fall = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1500));
    setState(() {
      // The cracks are in the picture now and fall with it.
      for (final crack in _cracks) {
        crack.anim.dispose();
      }
      _cracks.clear();
      _picture = picture;
      _origin = at;
      _shards = iceShards(context.size!, at, at.dx.round() * 31 + at.dy.round());
      _fall = fall;
    });
    onBroken?.call();
    await fall.forward().orCancel.catchError((_) {});
    if (!mounted) return;
    setState(() {
      _fall = null;
      _picture = null;
      _shards = const [];
    });
    fall.dispose();
    picture.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fall = _fall;
    final picture = _picture;
    final burst = _burst;
    final storm = _storm;
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(
        key: _pane,
        child: Stack(fit: StackFit.expand, children: [
          widget.child,
          for (final crack in _cracks)
            IgnorePointer(
              child: CustomPaint(painter: _CrackPainter(crack)),
            ),
        ]),
      ),
      if (storm != null)
        IgnorePointer(child: CustomPaint(painter: _StormPainter(storm))),
      if (burst != null)
        IgnorePointer(
          child: LayoutBuilder(
            builder: (context, box) => CustomPaint(
              painter: _BurstPainter(
                  burst, box.biggest.center(Offset.zero), _flakes),
            ),
          ),
        ),
      if (fall != null && picture != null)
        IgnorePointer(
          child: CustomPaint(
            painter: IceShardPainter(
              fall: fall,
              picture: picture,
              shards: _shards,
              origin: _origin,
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
            ),
          ),
        ),
    ]);
  }
}

/// Snow driven sideways in three depths, with gusts. Comes up, blows itself
/// out.
class _StormPainter extends CustomPainter {
  _StormPainter(this.anim) : super(repaint: anim);
  final Animation<double> anim;

  static final List<(double, double, double)> _flakes = () {
    final random = math.Random(7);
    return List.generate(
        420,
        (_) => (
              random.nextDouble(),
              random.nextDouble(),
              .25 + math.pow(random.nextDouble(), 2) * .75
            ));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value;
    final power =
        math.min(1.0, math.min(t / .15, (1 - t) / .3)).clamp(0.0, 1.0);
    final seconds = t * 8;
    canvas.drawRect(Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: .07 * power));
    final gust = seconds + math.sin(seconds * 1.7) * .22;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final wide = size.width + 160, high = size.height + 80;
    for (final (x, y, near) in _flakes) {
      final at = Offset(
        wide - (x * wide + gust * 900 * near) % wide - 80,
        (y * high + gust * 260 * near + math.sin(seconds * 3 + x * 40) * 10) %
                high -
            40,
      );
      paint
        ..strokeWidth = .8 + near * 2.6
        ..color = Colors.white.withValues(alpha: (.2 + near * .65) * power);
      canvas.drawLine(at, at + Offset(26, -8) * near, paint);
    }
  }

  @override
  bool shouldRepaint(_StormPainter old) => old.anim != anim;
}

/// One crystal thrown off when a show is finished.
class _Flake {
  _Flake(math.Random random)
      : angle = random.nextDouble() * 2 * math.pi,
        speed = 160 + random.nextDouble() * 620,
        size = 5 + random.nextDouble() * 15,
        spin = (random.nextDouble() - .5) * 5,
        delay = random.nextDouble() * .12,
        arms = random.nextBool() ? 6 : 4;
  final double angle, speed, size, spin, delay;
  final int arms;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.anim, this.at, this.flakes) : super(repaint: anim);
  final Animation<double> anim;
  final Offset at;
  final List<_Flake> flakes;

  @override
  void paint(Canvas canvas, Size size) {
    // A ring of light first, then the crystals, slowing as they drift down.
    final ring = Curves.easeOutCubic.transform((anim.value / .5).clamp(0, 1));
    if (ring < 1) {
      canvas.drawCircle(
          at,
          40 + ring * 420,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 * (1 - ring)
            ..color = Colors.white.withValues(alpha: .7 * (1 - ring)));
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    for (final flake in flakes) {
      final t = ((anim.value - flake.delay) / (1 - flake.delay)).clamp(0.0, 1.0);
      if (t == 0) continue;
      final out = 1 - math.pow(1 - t, 3).toDouble();
      final centre = at +
          Offset.fromDirection(flake.angle, flake.speed * out) +
          Offset(0, 170 * t * t);
      paint.color = Colors.white.withValues(alpha: .9 * (1 - t * t));
      for (var arm = 0; arm < flake.arms; arm++) {
        final way = flake.spin * t + arm * 2 * math.pi / flake.arms;
        final tip = centre + Offset.fromDirection(way, flake.size);
        canvas.drawLine(centre, tip, paint);
        if (flake.size > 11 && flake.arms == 6) {
          final knot = centre + Offset.fromDirection(way, flake.size * .6);
          for (final side in const [-.7, .7]) {
            canvas.drawLine(knot,
                knot + Offset.fromDirection(way + side, flake.size * .32), paint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.anim != anim;
}

class _CrackPainter extends CustomPainter {
  _CrackPainter(this.crack) : super(repaint: crack.anim);
  final _Crack crack;

  @override
  void paint(Canvas canvas, Size size) {
    final t = crack.anim.value;
    // Shoots out in the first tenth, holds, then heals.
    final grow = Curves.easeOutExpo.transform((t / .12).clamp(0.0, 1.0));
    final heal = Curves.easeInOut.transform(((t - .45) / .55).clamp(0.0, 1.0));
    final light = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: .8 * (1 - heal));
    final depth = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = Colors.black.withValues(alpha: .5 * (1 - heal));
    for (final metric in crack.metrics) {
      final part = metric.extractPath(
          0, metric.length * grow * (1 - heal * .35));
      canvas.drawPath(part.shift(const Offset(1, 1.4)), depth);
      canvas.drawPath(part, light);
    }
  }

  @override
  bool shouldRepaint(_CrackPainter old) => old.crack != crack;
}

/// [picture] in pieces, falling away from [origin].
class IceShardPainter extends CustomPainter {
  IceShardPainter({
    required this.fall,
    required this.picture,
    required this.shards,
    required this.origin,
    required this.pixelRatio,
  }) : super(repaint: fall);

  final Animation<double> fall;
  final ui.Image picture;
  final List<List<Offset>> shards;
  final Offset origin;
  final double pixelRatio;
  List<Path>? _paths;

  @override
  void paint(Canvas canvas, Size size) {
    final source = Rect.fromLTWH(
        0, 0, picture.width.toDouble(), picture.height.toDouble());
    final target = Offset.zero & (source.size / pixelRatio);
    final reach = size.longestSide;
    final paths = _paths ??= [
      // The outer pieces reach past the pane; only what was there can fall.
      for (final shard in shards)
        Path.combine(PathOperation.intersect, Path()..addPolygon(shard, true),
            Path()..addRect(target)),
    ];
    for (var i = 0; i < shards.length; i++) {
      final shard = shards[i];
      final centre =
          shard.reduce((a, b) => a + b) / shard.length.toDouble();
      final away = centre - origin;
      // Pieces near the hit let go first.
      final delay = (away.distance / reach).clamp(0.0, 1.0) * .32;
      final t = ((fall.value - delay) / (1 - .32)).clamp(0.0, 1.0);
      final spin = (i.isEven ? 1 : -1) * (.25 + (i % 5) * .13);
      final outward = away.distance < 1 ? Offset.zero : away / away.distance;
      final drop = outward * (70 * Curves.easeOut.transform(t)) +
          Offset(0, t * t * (size.height * 1.25));
      canvas.save();
      canvas.translate(centre.dx + drop.dx, centre.dy + drop.dy);
      canvas.rotate(spin * t * t);
      canvas.scale(1 - .12 * t);
      canvas.translate(-centre.dx, -centre.dy);
      final path = paths[i];
      canvas.save();
      canvas.clipPath(path);
      canvas.drawImageRect(
          picture,
          source,
          target,
          Paint()
            ..filterQuality = FilterQuality.low
            ..color = Color.fromRGBO(
                0, 0, 0, 1 - Curves.easeIn.transform(((t - .6) / .4).clamp(0, 1))));
      canvas.restore();
      if (fall.value > 0) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = Colors.white.withValues(alpha: .4 * (1 - t)));
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(IceShardPainter old) =>
      old.picture != picture || old.shards != shards;
}

/// The release name in polished letters. A glint crosses it once when it
/// appears and again under the pointer. Tap it: it is ice.
class BlackIceWordmark extends StatefulWidget {
  const BlackIceWordmark({super.key, this.size = 13});
  final double size;

  @override
  State<BlackIceWordmark> createState() => _BlackIceWordmarkState();
}

class _BlackIceWordmarkState extends State<BlackIceWordmark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glint = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || HiemalMotion.reduceMotion(context)) return;
    _started = true;
    _glint.forward();
  }

  @override
  void dispose() {
    _glint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    final low = Color.lerp(palette.flurry, palette.lantern, .5)!;
    return MouseRegion(
      onEnter: (_) {
        if (!reduce && !_glint.isAnimating) _glint.forward(from: 0);
      },
      child: GestureDetector(
        onTapDown: (details) => IceEffects.i.hit(details.globalPosition),
        child: AnimatedBuilder(
          animation: _glint,
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (rect) {
              final at = Curves.easeInOut.transform(_glint.value) * 1.6 - .3;
              return LinearGradient(
                begin: const Alignment(-1, -.4),
                end: const Alignment(1, .4),
                colors: [low, palette.glacier, palette.ice, palette.glacier, low],
                stops: [
                  0,
                  (at - .16).clamp(0.0, 1.0),
                  at.clamp(0.0, 1.0),
                  (at + .16).clamp(0.0, 1.0),
                  1,
                ],
              ).createShader(rect);
            },
            child: child,
          ),
          child: Text(
            kReleaseName,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: widget.size,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: widget.size * .02,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// Follows the pointer with a slight 3D tilt and a moving reflection.
class IceTilt extends StatefulWidget {
  const IceTilt({super.key, required this.child, this.radius = 14});
  final Widget child;
  final double radius;

  @override
  State<IceTilt> createState() => _IceTiltState();
}

class _IceTiltState extends State<IceTilt> {
  /// Pointer position from the centre, -1..1 on both axes; null at rest.
  Offset? _at;

  @override
  Widget build(BuildContext context) {
    if (HiemalMotion.reduceMotion(context)) return widget.child;
    return Builder(
      builder: (context) => MouseRegion(
        onHover: (event) {
          final size = context.size;
          if (size == null || size.isEmpty) return;
          setState(() => _at = Offset(
                (event.localPosition.dx / size.width * 2 - 1).clamp(-1, 1),
                (event.localPosition.dy / size.height * 2 - 1).clamp(-1, 1),
              ));
        },
        onExit: (_) => setState(() => _at = null),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: _at ?? Offset.zero),
          duration: Duration(milliseconds: _at == null ? 520 : 160),
          curve: Curves.easeOutCubic,
          child: widget.child,
          builder: (context, at, child) {
            final amount = at.distance.clamp(0.0, 1.0);
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0011)
                ..rotateX(-at.dy * .13)
                ..rotateY(at.dx * .13),
              child: Stack(fit: StackFit.passthrough, children: [
                child!,
                if (amount > .01)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(widget.radius),
                          gradient: RadialGradient(
                            center: Alignment(-at.dx, -at.dy),
                            radius: 1.1,
                            colors: [
                              Colors.white.withValues(alpha: .2 * amount),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// First launch of this release: the window is frozen over. Break it.
class BlackIceIntro extends StatefulWidget {
  const BlackIceIntro({super.key});

  static const String seenKey = 'release_seen';

  static final ValueNotifier<bool> _replay = ValueNotifier(false);

  /// Freezes the window again (About, "What's new").
  static void show() => _replay.value = true;

  @override
  State<BlackIceIntro> createState() => _BlackIceIntroState();
}

class _BlackIceIntroState extends State<BlackIceIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500));
  bool _unseen = false;
  bool _breaking = false;

  /// No icon: the snowman stands there itself.
  static const List<({IconData? icon, String title, String body})> _news = [
    (
      icon: Icons.view_sidebar_outlined,
      title: 'A real desktop app',
      body: 'A sidebar that stays, and Ctrl K to find anything from anywhere.',
    ),
    (
      icon: Icons.swap_horiz_rounded,
      title: 'AniList is here',
      body: 'Use it instead of MyAnimeList, or keep both the same.',
    ),
    (
      icon: null,
      title: 'Somebody moved in',
      body: 'It lives in the sidebar and watches along. Be nice to it.',
    ),
    (
      icon: Icons.ac_unit,
      title: "Can't pick? Dig one up",
      body: 'A show you planned, frozen in a block. Hit it until it gives in.',
    ),
    (
      icon: Icons.calendar_view_week_outlined,
      title: 'A calendar that counts down',
      body: 'Your week, everything else that airs, and what comes back next.',
    ),
    (
      icon: Icons.south_east,
      title: 'Down in the tray',
      body: 'One click on the icon: your shows, and the next episode.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    ShellController.i.index.addListener(_check);
    BlackIceIntro._replay.addListener(_check);
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      _unseen = prefs.getString(BlackIceIntro.seenKey) != kReleaseName;
      _check();
    });
  }

  @override
  void dispose() {
    ShellController.i.index.removeListener(_check);
    BlackIceIntro._replay.removeListener(_check);
    _enter.dispose();
    super.dispose();
  }

  bool get _visible =>
      ShellController.i.attached && (_unseen || BlackIceIntro._replay.value);

  void _check() {
    if (!mounted) return;
    setState(() {});
    if (_visible && _enter.value == 0) {
      HiemalMotion.reduceMotion(context) ? _enter.value = 1 : _enter.forward();
    }
  }

  Future<void> _break(Offset at) async {
    if (_breaking) return;
    _breaking = true;
    await IceEffects.i.shatter(at, onBroken: () {
      if (!mounted) return;
      _unseen = false;
      BlackIceIntro._replay.value = false;
      setState(() => _enter.value = 0);
    });
    _breaking = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(BlackIceIntro.seenKey, kReleaseName);
  }

  Widget _rise(double from, Widget child) => AnimatedBuilder(
        animation: _enter,
        child: child,
        builder: (context, child) {
          final t = Interval(from, math.min(1, from + .45),
                  curve: HiemalMotion.enter)
              .transform(_enter.value);
          return Opacity(
            opacity: t,
            child: Transform.translate(
                offset: Offset(0, 18 * (1 - t)), child: child),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    const palette = HiemalPalette.dark;
    return Theme(
      data: ThemeData.dark(),
      child: FadeTransition(
        opacity: CurvedAnimation(
            parent: _enter, curve: const Interval(0, .25)),
        child: Material(
          color: Colors.black,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => IceEffects.i._host?.crack(details.globalPosition),
            child: Stack(fit: StackFit.expand, children: [
              const RepaintBoundary(
                  child: CustomPaint(painter: _FrozenPanePainter())),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 56, 32, 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      _rise(
                        .05,
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image(
                                image: appLogoImage, width: 28, height: 28),
                          ),
                          const SizedBox(width: 10),
                          Text('hiemal for desktop',
                              style: TextStyle(
                                  fontFamily: 'Geist',
                                  fontSize: 15,
                                  color: palette.lantern)),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      _rise(
                        .12,
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: BlackIceWordmark(size: 96),
                        ),
                      ),
                      const SizedBox(height: 36),
                      LayoutBuilder(builder: (context, box) {
                        final two = box.maxWidth >= 560;
                        final width =
                            two ? (box.maxWidth - 14) / 2 : box.maxWidth;
                        return Wrap(spacing: 14, runSpacing: 14, children: [
                          for (final (index, item) in _news.indexed)
                            _rise(
                              .22 + index * .07,
                              SizedBox(
                                  width: width,
                                  height: 98,
                                  child: _newsCard(item)),
                            ),
                        ]);
                      }),
                      const SizedBox(height: 32),
                      _rise(
                        .55,
                        Builder(
                          builder: (context) => FilledButton(
                            key: const Key('break-the-ice'),
                            autofocus: true,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black,
                              minimumSize: const Size(0, 46),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 28),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13)),
                              textStyle: const TextStyle(
                                fontFamily: 'Geist',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () {
                              final box =
                                  context.findRenderObject() as RenderBox;
                              _break(box.localToGlobal(
                                  box.size.center(Offset.zero)));
                            },
                            child: const Text('Break the ice'),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _newsCard(({IconData? icon, String title, String body}) item) {
    const palette = HiemalPalette.dark;
    return IceSurface(
      radius: 16,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (item.icon case final icon?)
            Icon(icon, size: 20, color: palette.glacier)
          else
            CustomPaint(
              size: const Size(34, 40),
              painter: SnowmanPainter(
                  pose: SnowPose()..arms = .8, outfit: Outfit.beanie),
            ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title,
                    style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: palette.glacier)),
                const SizedBox(height: 4),
                Text(item.body,
                    style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 13,
                        height: 1.4,
                        color: palette.lantern)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// A sheet of black ice: a few broad reflections and hairline flaws.
class _FrozenPanePainter extends CustomPainter {
  const _FrozenPanePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    void glow(Alignment at, double radius, double alpha) => canvas.drawRect(
          rect,
          Paint()
            ..shader = RadialGradient(center: at, radius: radius, colors: [
              Colors.white.withValues(alpha: alpha),
              Colors.white.withValues(alpha: 0),
            ]).createShader(rect),
        );
    glow(const Alignment(-.7, -1.1), 1.1, .13);
    glow(const Alignment(.9, 1.2), .9, .08);
    final random = math.Random(11);
    final flaw = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (var i = 0; i < 16; i++) {
      var at = Offset(
          random.nextDouble() * size.width, random.nextDouble() * size.height);
      var angle = random.nextDouble() * 2 * math.pi;
      final path = Path()..moveTo(at.dx, at.dy);
      for (var s = 0; s < 5; s++) {
        angle += (random.nextDouble() - .5) * .8;
        at += Offset.fromDirection(angle, 20 + random.nextDouble() * 60);
        path.lineTo(at.dx, at.dy);
      }
      canvas.drawPath(
          path,
          flaw
            ..color =
                Colors.white.withValues(alpha: .03 + random.nextDouble() * .05));
    }
  }

  @override
  bool shouldRepaint(_FrozenPanePainter old) => false;
}
