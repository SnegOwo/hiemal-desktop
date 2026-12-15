import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// AFK thresholds (seconds) for the escalating frost tiers. Tweak here.
/// Tier 1 is the first appearance; tiers 2 and 3 thicken the frost; the heart
/// forms at [kFrostHeartDelay].
const Duration kFrostIdleDelay = Duration(seconds: 60);
const Duration kFrostTier2Delay = Duration(seconds: 72);
const Duration kFrostTier3Delay = Duration(seconds: 82);
const Duration kFrostHeartDelay = Duration(seconds: 90);

/// Time for one full crystal growth pass, edge to frame.
const Duration kFrostGrowDuration = Duration(seconds: 8);

/// Time for each tier step to grow, and for the heart to form.
const Duration kFrostTierGrow = Duration(seconds: 10);
const Duration kFrostHeartGrow = Duration(seconds: 20);

/// Time for frost to thaw (fade/shrink back) on the next interaction.
const Duration kFrostThawDuration = Duration(milliseconds: 1400);

/// Fixed seed: the frost pattern is stable for a given size.
const int kFrostSeed = 20261214;

/// Hard segment budget for one frame; keeps low-end repaint cheap.
const int kFrostMaxSegments = 3600;

/// Inset of the central clear rectangle, as a fraction of width/height.
/// Larger lets branches fringe closer to the centre (wider frost band).
const double kFrostClearInset = 0.16;

/// Pale icy blue the fine tips shade into (user-requested for frost only).
const Color kFrostBluePale = Color(0xFFCFE9F7);

/// Deeper icy blue at the outermost twigs. Desaturated, never neon.
const Color kFrostBlueDeep = Color(0xFF9FD0E8);

/// Idle-gated procedural frost overlay. Mount once, app-wide.
///
/// After [idleDelay] with no pointer/key interaction, dendrites grow from
/// the corners and edges inward over [growDuration], then hold as a
/// static edge frame (the centre stays clear). Any interaction thaws it
/// over [thawDuration] and restarts the idle timer. The overlay is
/// ignore-pointer and excluded from semantics, so content underneath stays
/// fully interactive. Never shown when animations are disabled.
///
/// Growth and thaw are stepped by a 100ms timer writing the controller's
/// value — no vsync ticker, no looping repaint. Branch geometry is
/// precomputed once per size (seeded); the painter just clips it to the
/// current progress.
class FrostIdleOverlay extends StatefulWidget {
  const FrostIdleOverlay({
    super.key,
    required this.child,
    this.idleDelay = kFrostIdleDelay,
    this.growDuration = kFrostGrowDuration,
    this.thawDuration = kFrostThawDuration,
    this.opacity = 1.0,
  });

  final Widget child;
  final Duration idleDelay;
  final Duration growDuration;
  final Duration thawDuration;

  /// Peak-opacity scale for the painter (1 = full branch alpha).
  final double opacity;

  @override
  State<FrostIdleOverlay> createState() => _FrostIdleOverlayState();
}

class _FrostIdleOverlayState extends State<FrostIdleOverlay>
    with SingleTickerProviderStateMixin {
  static const Duration _tick = Duration(milliseconds: 50);

  late final AnimationController _controller;
  late final Animation<double> _progressAnimation;
  final ValueNotifier<double> _shimmer = ValueNotifier<double>(0);
  final ValueNotifier<double> _tier = ValueNotifier<double>(0); // 0..3
  final ValueNotifier<double> _heart = ValueNotifier<double>(0); // 0..1
  Timer? _idleTimer;
  Timer? _stepTimer;
  Timer? _shimmerTimer;
  Timer? _stageTimer;
  double _stageDelta = 0;
  int _stage = 0;
  DateTime? _idleStart;
  double _stepDelta = 0;
  bool? _animationsDisabled;

  bool get _disableAnimations =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.growDuration,
      reverseDuration: widget.thawDuration,
    );
    _progressAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _scheduleIdle(checkContext: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_animationsDisabled != disabled) {
      _animationsDisabled = disabled;
      if (disabled) {
        _idleTimer?.cancel();
        _stopStepping();
      }
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _stepTimer?.cancel();
    _shimmerTimer?.cancel();
    _stageTimer?.cancel();
    _shimmer.dispose();
    _tier.dispose();
    _heart.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _scheduleIdle({required bool checkContext}) {
    _idleTimer?.cancel();
    if (checkContext && _disableAnimations) return;
    _idleStart = DateTime.now();
    _idleTimer = Timer(widget.idleDelay, _beginGrowth);
  }

  void _stopStage() {
    _stageTimer?.cancel();
    _stageTimer = null;
    _stageDelta = 0;
  }

  /// Schedules the next tier step (or the heart) relative to the idle start.
  void _scheduleStage() {
    _stopStage();
    final start = _idleStart;
    if (start == null || _disableAnimations) return;
    final next = switch (_stage) {
      0 => kFrostTier2Delay,
      1 => kFrostTier3Delay,
      2 => kFrostHeartDelay,
      _ => null,
    };
    if (next == null) return;
    final elapsed = DateTime.now().difference(start);
    final wait = next - elapsed;
    _stageTimer = Timer(wait.isNegative ? Duration.zero : wait, _advanceStage);
  }

  void _advanceStage() {
    if (!mounted || _disableAnimations) return;
    _stage++;
    final isHeart = _stage == 3;
    final target = isHeart ? 1.0 : _stage.toDouble();
    final notifier = isHeart ? _heart : _tier;
    final from = notifier.value;
    final duration = isHeart ? kFrostHeartGrow : kFrostTierGrow;
    final ticks = duration.inMilliseconds / _tick.inMilliseconds;
    if (ticks <= 0) {
      notifier.value = target;
      _scheduleStage();
      return;
    }
    _stageDelta = (target - from) / ticks;
    _stageTimer = Timer.periodic(_tick, (_) {
      final next = (notifier.value + _stageDelta).clamp(0.0, target);
      notifier.value = next;
      if (next >= target) {
        _stopStage();
        _scheduleStage();
      }
    });
  }

  void _thawStages() {
    final duration = widget.thawDuration;
    final ticks = duration.inMilliseconds / _tick.inMilliseconds;
    if (ticks <= 0) {
      _tier.value = 0;
      _heart.value = 0;
      return;
    }
    final tierDelta = _tier.value / ticks;
    final heartDelta = _heart.value / ticks;
    _stageTimer = Timer.periodic(_tick, (_) {
      _tier.value = (_tier.value - tierDelta).clamp(0.0, 3.0);
      _heart.value = (_heart.value - heartDelta).clamp(0.0, 1.0);
      if (_tier.value <= 0 && _heart.value <= 0) _stopStage();
    });
  }

  void _stopStepping() {
    _stepTimer?.cancel();
    _stepTimer = null;
    _stepDelta = 0;
    _shimmerTimer?.cancel();
    _shimmerTimer = null;
    _shimmer.value = 0;
  }

  // Once the frost has fully grown it keeps a slow twinkle going, stepped at
  // 10fps so the hold costs a handful of repaints a second.
  void _startShimmer() {
    if (_shimmerTimer != null || _disableAnimations) return;
    _shimmerTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      _shimmer.value = (_shimmer.value + 100 / 6000) % 1;
    });
  }

  // Step the controller's value by timer (10fps) instead of running a
  // vsync ticker: the painter is quantized to 2% steps anyway.
  void _startStepping({required bool grow, required Duration duration}) {
    _stopStepping();
    final ticks = duration.inMilliseconds / _tick.inMilliseconds;
    if (ticks <= 0) {
      _controller.value = grow ? 1 : 0;
      return;
    }
    _stepDelta = (grow ? 1 : -1) / ticks;
    _stepTimer = Timer.periodic(_tick, (_) {
      final next = (_controller.value + _stepDelta).clamp(0.0, 1.0);
      _controller.value = next;
      if (next <= 0 || next >= 1) {
        _stopStepping();
        if (next >= 1) {
          _startShimmer();
          _scheduleStage();
        }
      }
    });
  }

  void _beginGrowth() {
    if (!mounted || _disableAnimations) return;
    if (_controller.value > 0) return;
    _startStepping(grow: true, duration: widget.growDuration);
  }

  void _onInteraction() {
    if (!mounted) return;
    _stopStage();
    _stage = 0;
    final thawing = _stepTimer?.isActive == true && _stepDelta < 0;
    if (_controller.value > 0 && !thawing) {
      if (widget.thawDuration <= Duration.zero) {
        _stopStepping();
        _controller.value = 0;
      } else {
        _startStepping(grow: false, duration: widget.thawDuration);
      }
    } else if (_controller.value == 0) {
      _stopStepping();
    }
    if (_tier.value > 0 || _heart.value > 0) _thawStages();
    _scheduleIdle(checkContext: true);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    _onInteraction();
    // Ignored, so app shortcuts further up the tree still receive the key.
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final stroke = HiemalPalette.of(context).glacier;
    return Stack(
      children: [
        Focus(
          canRequestFocus: false,
          onKeyEvent: _onKey,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _onInteraction(),
            onPointerMove: (_) => _onInteraction(),
            onPointerSignal: (_) => _onInteraction(),
            child: widget.child,
          ),
        ),
        AnimatedBuilder(
          animation:
              Listenable.merge([_progressAnimation, _shimmer, _tier, _heart]),
          builder: (context, _) {
            // Quantize to 1% steps: the 2400-segment painter then repaints
            // ~100 times per growth instead of every vsync for the whole
            // animation, and the creep reads smooth at 20fps.
            final progress = (_progressAnimation.value * 100).round() / 100;
            final tier = (_tier.value * 100).round() / 100;
            final heart = (_heart.value * 100).round() / 100;
            if ((progress <= 0 && tier <= 0 && heart <= 0) ||
                _disableAnimations) {
              return const SizedBox.shrink();
            }
            return Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: FrostCrystallisationPainter(
                        progress: progress,
                        color: stroke,
                        opacity: widget.opacity,
                        shimmer: _shimmer.value,
                        tier: tier,
                        heart: heart,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// One crystal step, with its branching depth.
class FrostSegment {
  const FrostSegment({
    required this.start,
    required this.end,
    required this.depth,
    required this.order,
    required this.stemT,
    required this.shade,
  });

  final Offset start;
  final Offset end;
  final int depth;

  /// Growth timeline within its seed (0 at the edge, ~1 at the tip).
  final double order;

  /// Progress along this segment's own stem (0 at its base, 1 at its tip).
  final double stemT;

  /// Blue mix for this segment (0 = stem white, 1 = deepest icy blue).
  final double shade;

  double get length => (end - start).distance;
}

/// A tiny static glint seeded in a mature zone near a thick stem.
class FrostSparkle {
  const FrostSparkle({
    required this.position,
    required this.size,
    required this.angle,
    required this.order,
  });

  final Offset position;
  final double size;
  final double angle;

  /// Growth order of the stem the glint sits on; it fades in near maturity.
  final double order;
}

/// The innermost drawn point of one corner's frost, and the direction the
/// branch was heading there. The heart grows out of these four anchors.
class FrostTip {
  const FrostTip({required this.position, required this.direction});

  final Offset position;
  final Offset direction;
}

/// Precomputed dendrite frame for one size, in growth order.
class FrostPattern {
  const FrostPattern({
    required this.segments,
    required this.totalLength,
    this.sparkles = const <FrostSparkle>[],
    this.tips = const <FrostTip>[],
  });

  final List<FrostSegment> segments;
  final double totalLength;
  final List<FrostSparkle> sparkles;

  /// One per corner, in order top-left, top-right, bottom-left, bottom-right.
  final List<FrostTip> tips;
}

/// Generates the dendritic frame for [size] with a fixed [seed].
///
/// Growth is corner-led. Each corner sends two stems along its edges,
/// whose branches fringe inward; the edge middles stay calm. Stems wander:
/// per-segment heading jitter plus a persistent curvature per stem, a
/// slight pull toward the centre, and per-corner lengths/offsets drawn
/// from the seed, so no two corners mirror each other. Side branches are
/// fern-like but irregular — clustered or missing nodes, jittered
/// 35–55° angles, shorter toward the tip, sparser and finer with depth —
/// and tips occasionally split into one long and one short prong. Segments
/// are capped at [kFrostMaxSegments] overall, with a per-stem allowance
/// proportional to stem length so no single stem can starve the others.
/// No segment enters the central clear rectangle ([kFrostClearInset]
/// inset on every side), so the centre stays readable underneath.
FrostPattern generateFrostPattern(
  Size size, {
  int seed = kFrostSeed,
  int maxSegments = kFrostMaxSegments,
}) {
  if (size.width <= 0 || size.height <= 0) {
    return const FrostPattern(segments: <FrostSegment>[], totalLength: 0);
  }
  final rng = math.Random(seed);
  final w = size.width;
  final h = size.height;
  final clearL = w * kFrostClearInset, clearR = w * (1 - kFrostClearInset);
  final clearT = h * kFrostClearInset, clearB = h * (1 - kFrostClearInset);

  bool inClear(Offset p) =>
      p.dx > clearL && p.dx < clearR && p.dy > clearT && p.dy < clearB;
  bool inBounds(Offset p) => p.dx >= 0 && p.dx <= w && p.dy >= 0 && p.dy <= h;

  final segments = <FrostSegment>[];

  // Fern-like grower. [seedDistance0] is the spawn point's distance along
  // the seed stem; [seedLength] normalises `order` across all seeds.
  void grow(
    Offset start,
    double angle,
    double length,
    int depth,
    double seedDistance0,
    double seedLength,
    int budget, {
    required double curve,
    required double pull,
  }) {
    const stepBases = [7.0, 5.5, 4.5, 3.8];
    const branchGaps = [17.0, 12.0, 9.0, 0.0];
    const branchCaps = [44, 24, 12, 0];
    // Chance a node throws no branch at all; rises with depth so the fine
    // twigs stay sparse instead of combing every stem.
    const branchSkip = [0.03, 0.2, 0.4, 1.0];
    const forkChance = [1.0, 0.75, 0.5, 0.0];
    const minRemain = [24.0, 14.0, 8.0, 0.0];
    const forkLens = [28.0, 16.0, 10.0, 0.0];
    const jitter = [0.18, 0.20, 0.26, 0.32];

    double irregularGap(int d) =>
        branchGaps[d] * (0.55 + rng.nextDouble() * rng.nextDouble() * 1.9);

    var pos = start;
    var a = angle;
    var travelled = 0.0;
    var used = 0;
    final stepBase = stepBases[depth];
    var branchSide = rng.nextBool() ? 1.0 : -1.0;
    var nextBranchAt = depth < 3
        ? branchGaps[depth] * (0.8 + rng.nextDouble() * 0.7)
        : double.infinity;

    while (travelled < length && used < budget) {
      final remaining = length - travelled;
      final step =
          math.min(remaining, stepBase * (0.75 + rng.nextDouble() * 0.5));
      // Wander: bell-shaped jitter each step, plus this stem's persistent
      // curvature, plus a slight pull toward the centre. A weak hold on
      // the spawn heading keeps main stems from curling back on themselves.
      final wander = rng.nextDouble() + rng.nextDouble() - 1;
      a += wander * jitter[depth] + curve * step;
      final toCentre = math.atan2(h / 2 - pos.dy, w / 2 - pos.dx);
      a += _angleDiff(toCentre, a) * pull;
      a += _angleDiff(angle, a) *
          (depth == 0
              ? 0.05
              : depth == 1
                  ? 0.05
                  : 0.035);
      var next = pos + Offset(math.cos(a) * step, math.sin(a) * step);
      if (!inBounds(next)) {
        if (depth != 0) break;
        // Edge-hugging stems slide along the boundary instead of dying.
        if (next.dx < 0 || next.dx > w) a = math.pi - a;
        if (next.dy < 0 || next.dy > h) a = -a;
        next = Offset(
          next.dx.clamp(1.5, w - 1.5),
          next.dy.clamp(1.5, h - 1.5),
        );
      }
      if (inClear(next)) break;

      final order = (seedDistance0 + travelled + step / 2) / seedLength;
      segments.add(FrostSegment(
        start: pos,
        end: next,
        depth: depth,
        order: order,
        stemT:
            length <= 0 ? 0 : ((travelled + step / 2) / length).clamp(0.0, 1.0),
        shade: (depth * 0.16 + order * 0.5 + (rng.nextDouble() - 0.5) * 0.08)
            .clamp(0.0, 0.92),
      ));
      used++;
      travelled += step;
      pos = next;

      if (depth < 3 &&
          travelled >= nextBranchAt &&
          length - travelled > minRemain[depth] &&
          used < budget) {
        final frac = travelled / length;
        // Nodes pack tighter near a stem's base (the corner) and open
        // out toward its tip.
        nextBranchAt = travelled + irregularGap(depth) * (1.3 - 0.7 * frac);
        if (rng.nextDouble() >= branchSkip[depth]) {
          final baseLen = depth == 0
              ? 54 * (1 - 0.55 * frac) + 7
              : depth == 1
                  ? 28 * (1 - 0.5 * frac) + 4
                  : 15 * (1 - 0.4 * frac) + 3;
          final branchLen = math.min(
            (length - travelled) * 0.8,
            baseLen * (0.75 + rng.nextDouble() * 0.5),
          );
          // 35-55 degrees off the parent heading, jittered per branch.
          final spread = (35 + rng.nextDouble() * 20) * math.pi / 180;
          // Mostly alternate sides, sometimes repeat one: real fern
          // nodes are not metronomes. Along an edge only the inward
          // side fits; take it instead of wasting the node off-screen.
          bool branchFits(double side) {
            final ba = a + side * spread;
            final probe =
                pos + Offset(math.cos(ba), math.sin(ba)) * branchLen * 0.45;
            return inBounds(probe) && !inClear(probe);
          }

          final preferred = rng.nextDouble() < 0.7 ? -branchSide : branchSide;
          final side = branchFits(preferred)
              ? preferred
              : branchFits(-preferred)
                  ? -preferred
                  : preferred;
          // A branch may not eat the budget the main stem still needs.
          final mainReserve = ((length - travelled) / stepBase).ceil() + 6;
          final branchBudget =
              math.min(branchCaps[depth], budget - used - mainReserve);
          if (branchBudget > 2) {
            final before = segments.length;
            grow(
              pos,
              a + side * spread,
              branchLen,
              depth + 1,
              seedDistance0 + travelled,
              seedLength,
              branchBudget,
              curve: (rng.nextDouble() - 0.5) * 0.012,
              pull: pull * 0.5,
            );
            used += segments.length - before;
          }
          branchSide = side;
        }
      }
    }

    // A completed tip sometimes splits: one prong carries on near the
    // parent heading, a shorter one peels off at 35-55 degrees.
    if (depth < 3 &&
        travelled >= length - 0.01 &&
        used < budget &&
        rng.nextDouble() < forkChance[depth]) {
      final forkLen = forkLens[depth] * (0.85 + rng.nextDouble() * 0.3);
      final side = rng.nextBool() ? 1.0 : -1.0;
      final prongs = <(double, double)>[
        ((rng.nextDouble() - 0.5) * 0.3, forkLen),
        (
          side * (35 + rng.nextDouble() * 20) * math.pi / 180,
          forkLen * (0.45 + rng.nextDouble() * 0.25)
        ),
      ];
      for (var i = 0; i < prongs.length; i++) {
        final (prongAngle, prongLen) = prongs[i];
        final otherReserve =
            i == 0 ? (prongs[1].$2 / stepBases[depth + 1]).ceil() + 2 : 0;
        final forkBudget = budget - used - otherReserve;
        if (forkBudget <= 1) break;
        final before = segments.length;
        grow(
          pos,
          a + prongAngle,
          prongLen,
          depth + 1,
          seedDistance0 + travelled,
          seedLength,
          forkBudget,
          curve: (rng.nextDouble() - 0.5) * 0.012,
          pull: pull * 0.5,
        );
        used += segments.length - before;
      }
    }
  }

  // Corner-led stems: two per corner, along its edges. Every stem draws
  // its own length, hug distance, heading jitter, curvature and inward
  // pull from the seed, so corners differ instead of mirroring.
  final seedSpecs = <(Offset, double, double, Offset)>[
    (const Offset(0, 0), 0, w * 0.50, const Offset(0, 1)),
    (const Offset(0, 0), math.pi / 2, h * 0.43, const Offset(1, 0)),
    (Offset(w, 0), math.pi, w * 0.50, const Offset(0, 1)),
    (Offset(w, 0), math.pi / 2, h * 0.43, const Offset(-1, 0)),
    (Offset(0, h), 0, w * 0.50, const Offset(0, -1)),
    (Offset(0, h), -math.pi / 2, h * 0.43, const Offset(1, 0)),
    (Offset(w, h), math.pi, w * 0.50, const Offset(0, -1)),
    (Offset(w, h), -math.pi / 2, h * 0.43, const Offset(-1, 0)),
  ];
  final stems = <(Offset, double, double, double, double)>[
    for (final (corner, angle, baseLen, inset) in seedSpecs)
      (
        corner + inset * (2 + rng.nextDouble() * 7),
        angle + (rng.nextDouble() - 0.5) * 0.14,
        baseLen *
            (angle == 0 || angle == math.pi
                ? 0.78 + rng.nextDouble() * 0.34
                : 0.75 + rng.nextDouble() * 0.45),
        (rng.nextDouble() - 0.5) * 0.005,
        0.005 + rng.nextDouble() * 0.009,
      ),
  ];
  final totalStemLength = stems.fold<double>(0, (sum, s) => sum + s.$3);
  final stemRanges = <(int, int)>[];
  for (final (start, angle, len, curve, pull) in stems) {
    final before = segments.length;
    if (segments.length < maxSegments) {
      final proportional =
          (maxSegments * len / totalStemLength).round().clamp(24, maxSegments);
      final stemBudget = math.min(proportional, maxSegments - segments.length);
      grow(start, angle, len, 0, 0, len, stemBudget, curve: curve, pull: pull);
    }
    stemRanges.add((before, segments.length));
  }

  // Anchor each corner on the end of its main trunk: the depth-0 stem that
  // runs along the left/right edge toward the heart's side (stem index 1, 3,
  // 5, 7). The heart is the continuation of that exact branch.
  final tips = <FrostTip>[];
  for (var corner = 0; corner < 4; corner++) {
    final si = corner * 2 + 1;
    if (si >= stemRanges.length) continue;
    final (from, to) = stemRanges[si];
    FrostSegment? lastTrunk;
    for (var i = from; i < to; i++) {
      final seg = segments[i];
      if (seg.depth == 0) lastTrunk = seg;
    }
    if (lastTrunk != null) {
      final dir = lastTrunk.end - lastTrunk.start;
      final len = dir.distance;
      tips.add(FrostTip(
        position: lastTrunk.end,
        direction: len > 0 ? dir / len : Offset.zero,
      ));
    }
  }

  // Sparkles only deep in mature zones: on thick stems early in growth.
  final sparkles = <FrostSparkle>[];
  final mature = [
    for (final s in segments)
      if (s.depth <= 1 && s.order > 0.06 && s.order < 0.7) s,
  ];
  for (var attempt = 0; attempt < 140 && sparkles.length < 36; attempt++) {
    if (mature.isEmpty) break;
    final seg = mature[rng.nextInt(mature.length)];
    final at = Offset.lerp(seg.start, seg.end, rng.nextDouble())!;
    if (!inBounds(at) || inClear(at)) continue;
    if (sparkles.any((sp) => (sp.position - at).distance < 34)) continue;
    sparkles.add(FrostSparkle(
      position: at,
      size: 1.9 + rng.nextDouble() * 1.8,
      angle: rng.nextDouble() * math.pi,
      order: seg.order,
    ));
  }

  // Interleave seeds: sort by growth order, generation order breaks ties.
  final indexed = <(int, FrostSegment)>[
    for (var i = 0; i < segments.length; i++) (i, segments[i]),
  ]..sort((a, b) {
      final byOrder = a.$2.order.compareTo(b.$2.order);
      return byOrder != 0 ? byOrder : a.$1.compareTo(b.$1);
    });
  final ordered = [for (final e in indexed) e.$2];
  final total = ordered.fold<double>(0, (sum, s) => sum + s.length);
  return FrostPattern(
      segments: ordered, totalLength: total, sparkles: sparkles, tips: tips);
}

double _angleDiff(double target, double value) {
  var d = (target - value) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  if (d < -math.pi) d += 2 * math.pi;
  return d;
}

/// One segment of the heart frost, carrying its trunk position as [order]
/// so the painter can reveal it behind the advancing head.
class _HeartSegment {
  const _HeartSegment(this.start, this.end, this.depth, this.order, this.stemT,
      this.shade, this.line);

  final Offset start;
  final Offset end;
  final int depth;
  final double order;
  final double stemT;
  final double shade;
  final int line;
}

/// Paints the first [progress] fraction (by path length) of the cached
/// dendrite pattern for the size. Geometry is generated once per size
/// (single-entry cache) and shared across frames; only [progress] drives
/// repaints.
class FrostCrystallisationPainter extends CustomPainter {
  FrostCrystallisationPainter({
    required this.progress,
    required this.color,
    this.seed = kFrostSeed,
    this.opacity = 1.0,
    this.shimmer = 0,
    this.tier = 0,
    this.heart = 0,
  });

  final double progress;
  final Color color;
  final int seed;
  final double opacity;

  /// 0..1 twinkle phase while the frost holds at full growth.
  final double shimmer;

  /// 0..3 escalating frost tiers (longer, denser, more sparkle).
  final double tier;

  /// 0..1 heart formation progress.
  final double heart;

  static Size? _cachedSize;
  static FrostPattern? _cachedPattern;
  static int? _cachedSeed;

  // Depth-indexed stroke styles: stems strongest, tips faint. Width and
  // colour are blended per segment (see paint), not banded by depth.
  static const List<double> _alphas = [0.62, 0.58, 0.56, 0.52];
  static const List<double> _widths = [2.9, 2.15, 1.65, 1.2];

  FrostPattern _patternFor(Size size) {
    if (_cachedPattern == null || _cachedSize != size || _cachedSeed != seed) {
      _cachedPattern = generateFrostPattern(size, seed: seed);
      _cachedSize = size;
      _cachedSeed = seed;
    }
    return _cachedPattern!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || size.isEmpty) return;
    final pattern = _patternFor(size);
    if (pattern.segments.isEmpty || pattern.totalLength <= 0) return;

    // A light base reads as white stems; a dark base (light theme) is kept
    // so frost stays visible there, with tips still shading toward blue.
    final stemWhite = color.computeLuminance() >= 0.4 ? Colors.white : color;
    final clearL = size.width * kFrostClearInset;
    final clearR = size.width * (1 - kFrostClearInset);
    final clearT = size.height * kFrostClearInset;
    final clearB = size.height * (1 - kFrostClearInset);

    // One paint reconfigured per segment: canvas copies the values at
    // draw time, so this avoids allocating a Paint per segment per frame.
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // Softness for the widest stems comes from a wide low-alpha
    // under-stroke rather than a blur filter, which would tax every
    // repaint during growth on low-end devices.
    final underPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final pulse = 0.88 + 0.12 * math.sin(shimmer * 2 * math.pi);
    final tierT = (tier / 3).clamp(0.0, 1.0);
    // Tier 1 draws the outer two thirds; higher tiers reveal the inner
    // branches, so the frost gets longer and denser toward the centre.
    final drawFraction = 0.62 + 0.38 * tierT;

    // Soft blue/white glow creeping in from the four corners, slower than
    // the lines themselves (eased behind progress).
    final glowT = math.pow(progress.clamp(0.0, 1.0), 1.8).toDouble();
    if (glowT > 0.01) {
      final radius = math.min(size.width, size.height) * 0.55;
      final glowColor = Color.lerp(kFrostBluePale, stemWhite, 0.25)!;
      final glow = Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          radius,
          [
            glowColor.withValues(
                alpha: 0.22 *
                    glowT *
                    (0.6 + 0.4 * tierT) *
                    opacity.clamp(0.0, 1.0) *
                    pulse),
            glowColor.withValues(alpha: 0.0),
          ],
        );
      for (final corner in [
        Offset.zero,
        Offset(size.width, 0),
        Offset(0, size.height),
        Offset(size.width, size.height),
      ]) {
        canvas.save();
        canvas.translate(corner.dx, corner.dy);
        canvas.drawRect(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          glow,
        );
        canvas.restore();
      }
    }

    var remaining =
        progress.clamp(0.0, 1.0) * pattern.totalLength * drawFraction;
    for (final seg in pattern.segments) {
      if (remaining <= 0) break;
      final len = seg.length;
      final drawn = len <= remaining ? 1.0 : remaining / len;
      if (len <= 0 || drawn <= 0) {
        remaining -= len;
        continue;
      }
      final end =
          drawn >= 1 ? seg.end : Offset.lerp(seg.start, seg.end, drawn)!;

      // Colour blends per segment: white at thick edge stems, through
      // pale blue, to deep blue at the outermost twigs.
      final mix = seg.shade;
      var base =
          Color.lerp(stemWhite, kFrostBluePale, (mix * 2).clamp(0.0, 1.0))!;
      base =
          Color.lerp(base, kFrostBlueDeep, ((mix - 0.5) * 2).clamp(0.0, 1.0))!;

      // Alpha dissolves toward the centre front so growth fronts fade
      // into the clear rectangle instead of ending in hard cut lines.
      final mid = (seg.start + seg.end) / 2;
      final dx = math.max(math.max(clearL - mid.dx, mid.dx - clearR), 0.0);
      final dy = math.max(math.max(clearT - mid.dy, mid.dy - clearB), 0.0);
      final dist = math.sqrt(dx * dx + dy * dy);
      final front = (dist / 70).clamp(0.0, 1.0);
      final dissolve = 0.45 + 0.55 * (front * front * (3 - 2 * front));
      final depth = seg.depth.clamp(0, _alphas.length - 1);
      final alpha = (_alphas[depth] *
              dissolve *
              (1 - 0.35 * seg.stemT) *
              opacity.clamp(0.0, 1.0) *
              pulse)
          .clamp(0.0, 1.0);
      // Width tapers along each stem from its base to its tip.
      final width = math.max(
        0.55,
        _widths[depth] * (1.18 - 0.75 * seg.stemT),
      );

      if (seg.depth == 0) {
        underPaint
          ..color = base.withValues(alpha: alpha * 0.16)
          ..strokeWidth = width * 2.7;
        canvas.drawLine(seg.start, end, underPaint);
      } else if (seg.depth == 1) {
        underPaint
          ..color = base.withValues(alpha: alpha * 0.10)
          ..strokeWidth = width * 1.9;
        canvas.drawLine(seg.start, end, underPaint);
      }
      paint
        ..color = base.withValues(alpha: alpha)
        ..strokeWidth = width;
      canvas.drawLine(seg.start, end, paint);

      remaining -= len;
    }

    // Glints fade in only once growth is nearly mature.
    final grown = progress.clamp(0.0, 1.0);
    if (grown > 0.65 && pattern.sparkles.isNotEmpty) {
      final fade = ((grown - 0.65) / 0.35).clamp(0.0, 1.0);
      final glint = Color.lerp(kFrostBluePale, stemWhite, 0.3)!;
      paint.strokeWidth = 1.1;
      for (final sp in pattern.sparkles) {
        if (sp.order > grown) continue;
        final twinkle =
            0.55 + 0.45 * math.sin(shimmer * 2 * math.pi + sp.order * 6.283);
        paint.color = glint.withValues(
            alpha: 0.8 *
                fade *
                (0.55 + 0.45 * tierT) *
                opacity.clamp(0.0, 1.0) *
                twinkle);
        final u = Offset(math.cos(sp.angle), math.sin(sp.angle));
        final v = Offset(-u.dy, u.dx);
        canvas.drawLine(
            sp.position - u * sp.size, sp.position + u * sp.size, paint);
        canvas.drawLine(
          sp.position - v * sp.size * 0.6,
          sp.position + v * sp.size * 0.6,
          paint,
        );
      }
    }

    // Heart: the four corner frosts keep growing from their innermost tips
    // along the heart outline until they meet. Same recipe as the edge
    // frost: beaded trunk, side branches and sub-branches, revealed behind
    // the advancing head.
    if (heart > 0 && pattern.tips.length == 4) {
      final segs = _heartSegmentsFor(size, pattern.tips);
      final t = heart.clamp(0.0, 1.0);
      for (final seg in segs) {
        final tLine = _lineProgress(t, seg.line);
        final reveal = ((tLine - seg.order) / 0.06).clamp(0.0, 1.0);
        if (reveal <= 0) continue;
        final end =
            reveal >= 1 ? seg.end : Offset.lerp(seg.start, seg.end, reveal)!;
        final mix = seg.shade;
        var base =
            Color.lerp(stemWhite, kFrostBluePale, (mix * 2).clamp(0.0, 1.0))!;
        base = Color.lerp(
            base, kFrostBlueDeep, ((mix - 0.5) * 2).clamp(0.0, 1.0))!;
        final depth = seg.depth.clamp(0, _alphas.length - 1);
        final alpha = (_alphas[depth] *
                (1 - 0.35 * seg.stemT) *
                opacity.clamp(0.0, 1.0) *
                pulse)
            .clamp(0.0, 1.0);
        final width =
            math.max(0.55, _widths[depth] * (1.18 - 0.75 * seg.stemT));
        if (seg.depth == 0) {
          underPaint
            ..color = base.withValues(alpha: alpha * 0.16)
            ..strokeWidth = width * 2.7;
          canvas.drawLine(seg.start, end, underPaint);
        } else if (seg.depth == 1) {
          underPaint
            ..color = base.withValues(alpha: alpha * 0.10)
            ..strokeWidth = width * 1.9;
          canvas.drawLine(seg.start, end, underPaint);
        }
        paint
          ..color = base.withValues(alpha: alpha)
          ..strokeWidth = width;
        canvas.drawLine(seg.start, end, paint);
      }
      // Growth head glint per line, same kind as the sparkles.
      final glint = Color.lerp(kFrostBluePale, stemWhite, 0.3)!;
      paint.strokeWidth = 1.1;
      for (var line = 0; line < 4; line++) {
        final tLine = _lineProgress(t, line);
        if (tLine >= 1) continue;
        Offset? head;
        for (final seg in segs) {
          if (seg.line == line && seg.depth == 0 && seg.order <= tLine) {
            head = seg.end;
          }
        }
        if (head == null) continue;
        paint.color =
            glint.withValues(alpha: 0.8 * opacity.clamp(0.0, 1.0) * pulse);
        canvas.drawLine(
            head - const Offset(4, 0), head + const Offset(4, 0), paint);
        canvas.drawLine(
            head - const Offset(0, 4), head + const Offset(0, 4), paint);
      }
    }
  }

  /// Organic heart progress: slow start, gentle middle acceleration, very
  /// slow final approach, plus a small per-line wobble (pauses/surges) that
  /// vanishes at 0 and 1 so all four heads still meet together.
  static double _lineProgress(double t, int line) {
    final x = t.clamp(0.0, 1.0);
    final eased = x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
    final wobble = 0.035 *
        math.sin(math.pi * x) *
        math.sin(2 * math.pi * (2 + line) * x + line * 1.7);
    return (eased + wobble).clamp(0.0, 1.0);
  }

  static List<_HeartSegment>? _cachedHeartSegments;
  static Size? _cachedHeartSize;
  static List<FrostTip>? _cachedHeartTips;

  static List<_HeartSegment> _heartSegmentsFor(Size size, List<FrostTip> tips) {
    if (_cachedHeartSegments != null &&
        _cachedHeartSize == size &&
        _cachedHeartTips == tips) {
      return _cachedHeartSegments!;
    }
    final segs = _buildHeartSegments(size, tips);
    _cachedHeartSegments = segs;
    _cachedHeartSize = size;
    _cachedHeartTips = tips;
    return segs;
  }

  /// Builds the heart frost once per size: a beaded trunk along each quarter
  /// plus side branches and sub-branches using the same recipe as the edge
  /// frost. Each segment carries its trunk position as `order`, so the
  /// painter can reveal it behind the advancing head.
  static List<_HeartSegment> _buildHeartSegments(
      Size size, List<FrostTip> tips) {
    final c = Offset(size.width / 2, size.height / 2);
    final s = size.height * 0.66;
    final rng = math.Random(kFrostSeed ^ 0x4EA27);
    final out = <_HeartSegment>[];
    for (var line = 0; line < 4; line++) {
      final path = _heartQuarterPath(c, s, tips[line], line);
      final metrics = path.computeMetrics().toList();
      final total = metrics.fold<double>(0, (a, m) => a + m.length);
      if (total <= 0) continue;
      const step = 6.5;
      var d = 0.0;
      var branchAt = 10.0;
      var side = rng.nextBool() ? 1.0 : -1.0;
      while (d < total) {
        final d1 = math.min(d + step, total);
        final t0 = _tangentAt(metrics, d);
        final t1 = _tangentAt(metrics, d1);
        if (t0 == null || t1 == null) break;
        final order = d / total;
        final shade =
            (order * 0.5 + (rng.nextDouble() - 0.5) * 0.08).clamp(0.0, 0.92);
        out.add(_HeartSegment(t0.position, t1.position, 0, order,
            1.0 + 0.5 * order, shade, line));
        if (d >= branchAt && total - d > 24) {
          branchAt =
              d + 17 * (0.55 + rng.nextDouble() * rng.nextDouble() * 1.9);
          if (rng.nextDouble() >= 0.03) {
            final frac = d / total;
            final baseLen = 54 * (1 - 0.55 * frac) + 7;
            final len = math.min(
                (total - d) * 0.8, baseLen * (0.75 + rng.nextDouble() * 0.5));
            final spread = (35 + rng.nextDouble() * 20) * math.pi / 180;
            final heading = math.atan2(t1.vector.dy, t1.vector.dx);
            _growHeartBranch(out, t1.position, heading + side * spread, len, 1,
                order, line, rng);
            side = -side;
          }
        }
        d = d1;
      }
    }
    return out;
  }

  static void _growHeartBranch(
      List<_HeartSegment> out,
      Offset start,
      double angle,
      double length,
      int depth,
      double order,
      int line,
      math.Random rng) {
    const stepBases = [7.0, 5.5, 4.5, 3.8];
    const branchGaps = [17.0, 12.0, 9.0, 0.0];
    const branchSkip = [0.03, 0.2, 0.4, 1.0];
    const jitter = [0.18, 0.20, 0.26, 0.32];
    var pos = start;
    var a = angle;
    var travelled = 0.0;
    var side = rng.nextBool() ? 1.0 : -1.0;
    var nextBranchAt = depth < 3
        ? branchGaps[depth] * (0.8 + rng.nextDouble() * 0.7)
        : double.infinity;
    final stepBase = stepBases[depth];
    while (travelled < length) {
      final step = math.min(
          length - travelled, stepBase * (0.75 + rng.nextDouble() * 0.5));
      final wander = rng.nextDouble() + rng.nextDouble() - 1;
      a += wander * jitter[depth];
      final next = pos + Offset(math.cos(a) * step, math.sin(a) * step);
      final stemT = ((travelled + step / 2) / length).clamp(0.0, 1.0);
      final shade =
          (depth * 0.16 + order * 0.5 + (rng.nextDouble() - 0.5) * 0.08)
              .clamp(0.0, 0.92);
      out.add(_HeartSegment(pos, next, depth, order, stemT, shade, line));
      travelled += step;
      pos = next;
      if (depth < 3 && travelled >= nextBranchAt && length - travelled > 8) {
        final frac = travelled / length;
        nextBranchAt = travelled +
            branchGaps[depth] *
                (1.3 - 0.7 * frac) *
                (0.55 + rng.nextDouble() * rng.nextDouble() * 1.9);
        if (rng.nextDouble() >= branchSkip[depth]) {
          final baseLen = depth == 1
              ? 28 * (1 - 0.5 * frac) + 4
              : 15 * (1 - 0.4 * frac) + 3;
          final bl = math.min((length - travelled) * 0.8,
              baseLen * (0.75 + rng.nextDouble() * 0.5));
          final spread = (35 + rng.nextDouble() * 20) * math.pi / 180;
          _growHeartBranch(
              out, pos, a + side * spread, bl, depth + 1, order, line, rng);
          side = -side;
        }
      }
    }
  }

  static ui.Tangent? _tangentAt(List<ui.PathMetric> metrics, double d) {
    var remaining = d;
    for (final m in metrics) {
      if (remaining <= m.length) return m.getTangentForOffset(remaining);
      remaining -= m.length;
    }
    return null;
  }

  /// One heart quarter: from the corner frost tip (position and direction)
  /// along a smooth curve into the heart's left/right extreme, then the
  /// outline arc to the top notch or bottom tip.
  static Path _heartQuarterPath(Offset c, double s, FrostTip tip, int line) {
    Offset hp(double t) {
      final x = 16 * math.pow(math.sin(t), 3).toDouble();
      final y = 13 * math.cos(t) -
          5 * math.cos(2 * t) -
          2 * math.cos(3 * t) -
          math.cos(4 * t);
      return Offset(c.dx + x * s / 32, c.dy - y * s / 32);
    }

    const half = math.pi / 2;
    const arcs = [
      (3 * half, 2 * math.pi), // TL: left -> top notch
      (half, 0.0), // TR: right -> top notch
      (3 * half, math.pi), // BL: left -> bottom tip
      (half, math.pi), // BR: right -> bottom tip
    ];
    final (from, to) = arcs[line];
    final extreme = hp(from);
    final p = Path()..moveTo(tip.position.dx, tip.position.dy);
    final dist = (extreme - tip.position).distance;
    final c1 = tip.position + tip.direction * (dist * 0.4);
    final c2 = extreme + (tip.position - extreme) * 0.25;
    p.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, extreme.dx, extreme.dy);
    const steps = 28;
    // Slight overlap past the meeting point so the two heads blend instead
    // of stopping edge to edge.
    final end = to + (to > from ? 0.06 : -0.06);
    for (var k = 1; k <= steps; k++) {
      final q = hp(from + (end - from) * k / steps);
      p.lineTo(q.dx, q.dy);
    }
    return p;
  }

  @override
  bool shouldRepaint(FrostCrystallisationPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.seed != seed ||
      old.opacity != opacity ||
      old.shimmer != shimmer ||
      old.tier != tier ||
      old.heart != heart;

  @override
  bool hitTest(Offset position) => false;
}
