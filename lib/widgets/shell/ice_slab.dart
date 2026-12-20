import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/widgets/hiemal/hiemal_logo.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';

/// The Hiemal mark frozen in a slab of black ice (shaders/black_ice.frag).
/// The light follows the pointer, or wanders by itself when there is none.
/// Draws only while it is on screen and the window is in front.
class IceSlab extends StatefulWidget {
  const IceSlab({super.key});

  @override
  State<IceSlab> createState() => _IceSlabState();
}

class _IceSlabState extends State<IceSlab> with SingleTickerProviderStateMixin {
  static Future<(ui.FragmentProgram, ui.Image)>? _assets;

  late final Ticker _ticker = createTicker(_tick);
  final ValueNotifier<int> _frame = ValueNotifier(0);
  ui.FragmentShader? _shader;
  ui.Image? _glyph;
  Duration _last = Duration.zero;
  double _time = 0;
  double _freeze = 0;
  Offset _light = const Offset(.3, .2);
  Offset? _pointer;

  @override
  void initState() {
    super.initState();
    WindowsDesktopHelper.focused.addListener(_run);
    (_assets ??= _load()).then((assets) {
      if (!mounted) return;
      setState(() {
        _shader = assets.$1.fragmentShader();
        _glyph = assets.$2;
      });
      _run();
    }, onError: (Object e) {
      _assets = null;
      debugPrint('ice slab unavailable: $e');
    });
  }

  static Future<(ui.FragmentProgram, ui.Image)> _load() async {
    final program =
        await ui.FragmentProgram.fromAsset('shaders/black_ice.frag');
    final bytes =
        await ui.ImmutableBuffer.fromAsset('assets/images/hiemal_logo.png');
    final codec =
        await ui.instantiateImageCodecFromBuffer(bytes, targetWidth: 1024);
    return (program, (await codec.getNextFrame()).image);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  void _run() {
    if (!mounted || _shader == null) return;
    final still = HiemalMotion.reduceMotion(context);
    if (still) _freeze = 1;
    final go = !still && WindowsDesktopHelper.focused.value;
    if (go == _ticker.isActive) return;
    _last = Duration.zero;
    go ? _ticker.start() : _ticker.stop();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    // A long gap is a pause, not time to catch up on.
    if (dt <= 0 || dt > .25) return;
    _time += dt;
    _freeze = math.min(1, _freeze + dt / 1.6);
    final target = _pointer ??
        Offset(.5 + .38 * math.sin(_time * .43),
            .38 + .26 * math.sin(_time * .61 + 1.3));
    // Same feel at any frame rate.
    final follow = 1 - math.exp(-dt * (_pointer == null ? 1.6 : 9));
    _light += (target - _light) * follow;
    _frame.value++;
  }

  @override
  void dispose() {
    WindowsDesktopHelper.focused.removeListener(_run);
    _ticker.dispose();
    _shader?.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    final glyph = _glyph;
    if (shader == null || glyph == null) {
      return const ColoredBox(
          color: Colors.black, child: Center(child: HiemalLogo(size: 120)));
    }
    return Semantics(
      image: true,
      label: 'The Hiemal logo, frozen in black ice',
      child: MouseRegion(
        onHover: (e) {
          final size = context.size!;
          _pointer = Offset(e.localPosition.dx / size.width,
              e.localPosition.dy / size.height);
        },
        onExit: (_) => _pointer = null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => IceEffects.i.hit(details.globalPosition),
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _SlabPainter(this, shader, glyph),
            ),
          ),
        ),
      ),
    );
  }
}

class _SlabPainter extends CustomPainter {
  _SlabPainter(this.state, this.shader, this.glyph)
      : super(repaint: state._frame);

  final _IceSlabState state;
  final ui.FragmentShader shader;
  final ui.Image glyph;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, state._light.dx)
      ..setFloat(3, state._light.dy)
      ..setFloat(4, state._time)
      ..setFloat(5, Curves.easeOutCubic.transform(state._freeze))
      ..setImageSampler(0, glyph);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_SlabPainter old) =>
      old.shader != shader || old.glyph != glyph;
}
