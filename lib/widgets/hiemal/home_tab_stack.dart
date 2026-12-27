import 'package:flutter/material.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/theme/design_system.dart';

/// A section stack with one live element per visited tab.
///
/// Unlike the old transition that wrapped the stack in a second copy of the
/// page, every page stays mounted exactly once. Switching sections only
/// changes the opacity / offset of the old and new pages, and tickers are
/// frozen while the two are composited. That keeps first-visit entrance
/// animations from replaying, and there is no full-screen blur on every
/// switch - the desktop shell stays responsive.
class HomeTabStack extends StatefulWidget {
  const HomeTabStack({
    super.key,
    required this.index,
    required this.children,
    this.direction = 0,
  });

  final int index;
  final Map<int, Widget> children;

  /// +1 when the selected index moved higher, -1 when it moved lower, 0 to
  /// infer it from the current and previous index.
  final int direction;

  @override
  State<HomeTabStack> createState() => _HomeTabStackState();
}

class _Visual {
  const _Visual(this.opacity, this.dx);
  final double opacity;
  final double dx;
}

class _Layer {
  const _Layer({
    required this.index,
    required this.start,
    required this.end,
    required this.incoming,
  });

  final int index;
  final _Visual start;
  final _Visual end;
  final bool incoming;

  _Visual at(double t) => _Visual(
        start.opacity + (end.opacity - start.opacity) * t,
        start.dx + (end.dx - start.dx) * t,
      );
}

class _HomeTabStackState extends State<HomeTabStack>
    with SingleTickerProviderStateMixin {
  static const _swish = 12.0;
  static const _duration = HiemalMotion.fast;
  static const _reduceDuration = HiemalMotion.instant;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _duration,
    value: 1,
  )..addStatusListener(_onStatus);

  List<_Layer> _layers = const [];
  int _direction = 1;
  bool _reduce = false;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _layers.isNotEmpty) {
      setState(() => _layers = const []);
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HomeTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;

    _reduce = HiemalMotion.reduceMotion(context);
    _direction = widget.direction != 0
        ? widget.direction
        : (widget.index > oldWidget.index ? 1 : -1);
    final available = widget.children.keys.toSet();

    final v = _controller.value.clamp(0.0, 1.0);
    final visible = <int, _Visual>{};
    if (_controller.status != AnimationStatus.completed && _layers.isNotEmpty) {
      for (final layer in _layers) {
        if (!available.contains(layer.index)) continue;
        final visual = _visualFor(layer, v);
        if (visual.opacity > 0.01) visible[layer.index] = visual;
      }
    } else {
      visible[oldWidget.index] = const _Visual(1, 0);
    }
    // The page that was on screen is always the outgoing base, even if a
    // previous transition is still settling.
    if (available.contains(oldWidget.index)) {
      visible.putIfAbsent(oldWidget.index, () => const _Visual(1, 0));
    }
    // Only the newest incoming page stays lit; the rest drift away.
    visible.remove(widget.index);

    final layers = <_Layer>[
      for (final entry in visible.entries)
        _Layer(
          index: entry.key,
          start: entry.value,
          end: _reduce ? const _Visual(0, 0) : _Visual(0, -_swish * _direction),
          incoming: false,
        ),
      _Layer(
        index: widget.index,
        start: _reduce ? const _Visual(0, 0) : _Visual(0, _swish * _direction),
        end: const _Visual(1, 0),
        incoming: true,
      ),
    ];
    // Rapid taps can leave a trail of fading pages; keep the two most
    // recent plus the new page so the stack stays bounded.
    final incoming = layers.removeLast();
    if (layers.length > 2) {
      layers.sort((a, b) => b.start.opacity.compareTo(a.start.opacity));
      layers.removeRange(2, layers.length);
    }
    layers.add(incoming);
    _layers = layers;
    _controller.duration = _reduce
        ? _reduceDuration
        : ShellScope.of(context)
            ? HiemalMotion.slow
            : _duration;
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final running = _controller.status == AnimationStatus.forward ||
            _controller.status == AnimationStatus.reverse ||
            (_layers.isNotEmpty && _controller.value < 1);
        final v = running ? _controller.value.clamp(0.0, 1.0) : 1.0;
        final freezeTickers = _layers.isNotEmpty && v < 1;

        final pages = widget.children.entries.toList();
        int rank(MapEntry<int, Widget> entry) {
          final layer = _layerFor(entry.key);
          if (layer != null) return layer.incoming ? 1 : 0;
          return entry.key == widget.index ? 1 : 2;
        }

        pages.sort((a, b) {
          final byRank = rank(a).compareTo(rank(b));
          return byRank != 0 ? byRank : a.key.compareTo(b.key);
        });
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            for (final entry in pages)
              _page(entry.key, entry.value, v, freezeTickers),
          ],
        );
      },
    );
  }

  _Layer? _layerFor(int index) {
    for (final layer in _layers) {
      if (layer.index == index) return layer;
    }
    return null;
  }

  _Visual _visualFor(_Layer layer, double v) {
    final t = _reduce
        ? v
        : (layer.incoming
            ? HiemalMotion.enter.transform(v)
            : HiemalMotion.air.transform(v));
    return layer.at(t);
  }

  Widget _page(int index, Widget child, double v, bool freezeTickers) {
    final layer = _layerFor(index);
    final isCurrent = index == widget.index;
    final visual = layer != null
        ? _visualFor(layer, v)
        : (isCurrent ? const _Visual(1, 0) : const _Visual(0, 0));
    final visible =
        layer != null ? visual.opacity > 0.002 : v >= 1 && isCurrent;
    final interactive = isCurrent &&
        (layer == null ? v >= 1 : (v >= 1 || layer.incoming && v > 0));
    final opacity = visual.opacity.clamp(0.0, 1.0);

    // Every wrapper stays in the same tree position for the life of the
    // page, so a page moving between idle / incoming / outgoing never
    // re-inflates its state.
    return KeyedSubtree(
      key: ValueKey('homeTab-$index'),
      child: Offstage(
        key: ValueKey('homeTabOffstage-$index'),
        offstage: !visible,
        child: TickerMode(
          key: ValueKey('homeTabTicker-$index'),
          // Freeze in-page tickers while the two pages are composited; a
          // hidden/settling page must never schedule frames.
          enabled: interactive && !freezeTickers,
          child: IgnorePointer(
            ignoring: !interactive,
            child: ExcludeSemantics(
              excluding: !interactive,
              child: Opacity(
                opacity: visible ? opacity : 1,
                child: Transform.translate(
                  offset: !visible
                      ? Offset.zero
                      : ShellScope.of(context)
                          ? Offset(0, visual.dx * 3)
                          : Offset(visual.dx, 0),
                  child: RepaintBoundary(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
