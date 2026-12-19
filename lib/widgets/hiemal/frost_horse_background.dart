import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';

const Color _paleFrostBlue = Color(0xFFCFE9F7);

/// Full-bleed frost horse: plays the animated WebP twice, then rests on the
/// still PNG. Tap replays (ignored under reduced motion, which shows the
/// still immediately). Stack-ready: size it with Positioned.fill.
class FrostHorseBackground extends StatefulWidget {
  const FrostHorseBackground({super.key, this.playDuration});

  static const String horseWebp = 'assets/animations/frost_horse.webp';
  static const String horsePng = 'assets/animations/frost_horse.png';

  // Frame count and fps of the shipped 720x1280 animated WebP (ffprobe).
  static const int horseFrames = 142;
  static const int framesPerSecond = 20;
  static const int playsBeforeRest = 2;

  static const double dimmedOpacity = 0.8;
  static const Duration entranceDuration = Duration(milliseconds: 800);
  static const Duration crossfadeDuration = Duration(milliseconds: 600);

  static Duration get defaultPlayDuration =>
      const Duration(seconds: horseFrames) ~/ framesPerSecond;

  /// Test hook: overrides the per-play duration so tests can run the
  /// two-plays-then-rest timer with fake async instead of real seconds.
  final Duration? playDuration;

  @override
  State<FrostHorseBackground> createState() => _FrostHorseBackgroundState();
}

class _FrostHorseBackgroundState extends State<FrostHorseBackground> {
  bool _rested = false;
  bool? _reduceMotion;
  int _replay = 0;
  Timer? _restTimer;

  Duration get _playDuration =>
      widget.playDuration ?? FrostHorseBackground.defaultPlayDuration;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = HiemalMotion.reduceMotion(context);
    if (_reduceMotion == reduce) return;
    _reduceMotion = reduce;
    if (reduce) {
      _restTimer?.cancel();
      _restTimer = null;
    } else if (!_rested) {
      _scheduleRest();
    }
  }

  @override
  void dispose() {
    _restTimer?.cancel();
    super.dispose();
  }

  void _scheduleRest() {
    _restTimer?.cancel();
    _restTimer = Timer(
      _playDuration * FrostHorseBackground.playsBeforeRest,
      () {
        if (mounted) setState(() => _rested = true);
      },
    );
  }

  void _restart() {
    setState(() {
      _rested = false;
      _replay++;
    });
    _scheduleRest();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = HiemalMotion.reduceMotion(context);
    final asset = (reduceMotion || _rested)
        ? FrostHorseBackground.horsePng
        : FrostHorseBackground.horseWebp;
    final image = Image.asset(
      asset,
      fit: BoxFit.cover,
    );
    if (reduceMotion) {
      return Opacity(
        opacity: FrostHorseBackground.dimmedOpacity,
        child: image,
      );
    }
    return GestureDetector(
      onTap: _restart,
      child: TweenAnimationBuilder<double>(
        key: const ValueKey('frost-horse-entrance'),
        tween: Tween(begin: 0, end: 1),
        duration: FrostHorseBackground.entranceDuration,
        curve: Curves.easeInOut,
        builder: (context, t, child) => Opacity(
          opacity: t * FrostHorseBackground.dimmedOpacity,
          child: child,
        ),
        child: AnimatedSwitcher(
          key: const ValueKey('frost-horse-crossfade'),
          duration: FrostHorseBackground.crossfadeDuration,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: SizedBox.expand(
            key: ValueKey<String>('$asset-$_replay'),
            child: image,
          ),
        ),
      ),
    );
  }
}

/// Falling snowflakes and twinkling four-point stars over the frost horse.
/// A 10fps stepped timer advances both while mounted; static under reduced
/// motion. Ignore-pointer and excluded from semantics.
class FrostSnowStarsOverlay extends StatefulWidget {
  const FrostSnowStarsOverlay({super.key});

  static const int snowCount = 44;
  static const int starCount = 24;
  static const Duration period = Duration(seconds: 12);
  static const Duration entranceDelay = Duration(milliseconds: 250);
  static const Duration entranceDuration = Duration(milliseconds: 600);

  static const Duration tick = Duration(milliseconds: 33);

  @override
  State<FrostSnowStarsOverlay> createState() => _FrostSnowStarsOverlayState();
}

class _FrostSnowStarsOverlayState extends State<FrostSnowStarsOverlay> {
  // Stepped 10fps progress, not a repeating AnimationController: a vsync
  // ticker would repaint the window every frame forever while idle.
  final ValueNotifier<double> _t = ValueNotifier<double>(0);
  Timer? _timer;
  bool? _reduceMotion;

  // Snow behind another app is wasted work: it holds still until the window
  // is in front again, then falls on from where it was.
  void _onFocus() {
    if (_reduceMotion != false) return;
    WindowsDesktopHelper.focused.value ? _startTimer() : _stopTimer();
  }

  @override
  void initState() {
    super.initState();
    WindowsDesktopHelper.focused.addListener(_onFocus);
  }

  void _startTimer() {
    _timer?.cancel();
    final step = FrostSnowStarsOverlay.tick.inMilliseconds /
        FrostSnowStarsOverlay.period.inMilliseconds;
    _timer = Timer.periodic(FrostSnowStarsOverlay.tick, (_) {
      _t.value = (_t.value + step) % 1.0;
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = HiemalMotion.reduceMotion(context);
    if (_reduceMotion == reduce) return;
    _reduceMotion = reduce;
    if (reduce) {
      _stopTimer();
      _t.value = 0;
    } else {
      _onFocus();
    }
  }

  @override
  void dispose() {
    WindowsDesktopHelper.focused.removeListener(_onFocus);
    _stopTimer();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = HiemalMotion.reduceMotion(context);
    final child = IgnorePointer(
      child: ExcludeSemantics(
        child: ValueListenableBuilder<double>(
          valueListenable: _t,
          builder: (context, t, _) => RepaintBoundary(
            child: CustomPaint(
              painter: FrostSnowPainter(t: t, animate: !reduce),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
    if (reduce) return child;
    return TweenAnimationBuilder<double>(
      key: const ValueKey('frost-snow-entrance'),
      tween: Tween(begin: 0, end: 1),
      duration: FrostSnowStarsOverlay.entranceDelay +
          FrostSnowStarsOverlay.entranceDuration,
      curve: const Interval(
        250 / 850,
        1.0,
        curve: Curves.easeInOut,
      ),
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: child,
    );
  }
}

class _SnowFlake {
  const _SnowFlake({
    required this.x,
    required this.y,
    required this.radius,
    required this.fall,
    required this.swayAmp,
    required this.swayPhase,
    required this.alpha,
    required this.blue,
  });

  final double x;
  final double y;
  final double radius;
  final double fall;
  final double swayAmp;
  final double swayPhase;
  final double alpha;
  final bool blue;
}

class _TwinkleStar {
  const _TwinkleStar({
    required this.x,
    required this.y,
    required this.radius,
    required this.phase,
    required this.speed,
    required this.blue,
  });

  final double x;
  final double y;
  final double radius;
  final double phase;
  final double speed;
  final bool blue;
}

/// Seeded, deterministic snow/star layout shared by every frame. [t] is the
/// overlay controller value (0..1 over one period); when [animate] is false
/// flakes sit at their base positions and stars hold a fixed mid-twinkle.
class FrostSnowPainter extends CustomPainter {
  FrostSnowPainter({required this.t, required this.animate});

  final double t;
  final bool animate;

  static const int _seed = 0xF2057;

  static final List<_SnowFlake> snowflakes = _makeFlakes();
  static final List<_TwinkleStar> stars = _makeStars();

  static List<_SnowFlake> _makeFlakes() {
    final rng = math.Random(_seed);
    return List.generate(FrostSnowStarsOverlay.snowCount, (_) {
      return _SnowFlake(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: 1.4 + rng.nextDouble() * 2.0,
        fall: 1.0 + rng.nextInt(2),
        swayAmp: 6 + rng.nextDouble() * 14,
        swayPhase: rng.nextDouble(),
        alpha: 0.18 + rng.nextDouble() * 0.32,
        blue: rng.nextDouble() < 0.3,
      );
    });
  }

  static List<_TwinkleStar> _makeStars() {
    final rng = math.Random(_seed ^ 0x51A2);
    return List.generate(FrostSnowStarsOverlay.starCount, (_) {
      return _TwinkleStar(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: 3.5 + rng.nextDouble() * 4.0,
        phase: rng.nextDouble(),
        speed: 1.0 + rng.nextInt(2),
        blue: rng.nextDouble() < 0.35,
      );
    });
  }

  Color _color(bool blue, double alpha) =>
      (blue ? _paleFrostBlue : Colors.white)
          .withValues(alpha: alpha.clamp(0.0, 1.0));

  Path _starPath(Offset c, double r) {
    const waist = 0.18;
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final rad = i.isEven ? r : r * waist;
      final pt = c + Offset(math.cos(a) * rad, math.sin(a) * rad);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final tEff = animate ? t : 0.0;
    final flakePaint = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final flake in snowflakes) {
      final prog = (flake.y + tEff * flake.fall) % 1;
      final sway = animate
          ? math.sin((prog * 2 + flake.swayPhase * 2) * math.pi) * flake.swayAmp
          : 0.0;
      var dx = (flake.x * size.width + sway) % size.width;
      if (dx < 0) dx += size.width;
      final center = Offset(dx, prog * size.height);
      flakePaint
        ..color = _color(flake.blue, flake.alpha)
        ..strokeWidth = (flake.radius * 0.55).clamp(0.8, 1.4);
      for (var i = 0; i < 3; i++) {
        final a = i * math.pi / 3;
        final d = Offset(math.cos(a), math.sin(a)) * flake.radius;
        canvas.drawLine(center - d, center + d, flakePaint);
      }
    }

    final starPaint = Paint();
    for (final star in stars) {
      final tw = animate
          ? 0.5 - 0.5 * math.cos((t * star.speed + star.phase) * 2 * math.pi)
          : 0.3;
      final center = Offset(star.x * size.width, star.y * size.height);
      starPaint.color = _color(star.blue, 0.06 + 0.44 * tw);
      canvas.drawPath(
          _starPath(center, star.radius * (0.65 + 0.6 * tw)), starPaint);
    }
  }

  @override
  bool shouldRepaint(FrostSnowPainter old) =>
      old.t != t || old.animate != animate;

  @override
  bool hitTest(Offset position) => false;
}
