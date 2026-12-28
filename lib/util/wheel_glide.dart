import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:hiemal/theme/design_system.dart';

/// Turns the steps of a mouse wheel into one glide. It works on the wheel and
/// not on a list, so everything that scrolls moves the same way.
///
/// The distance left behaves like a weight on a spring that never overshoots:
/// it leaves gently, and another step while it moves only adds to it.
class WheelGlide {
  WheelGlide(this._send);

  /// Passes a slice of the way on, as if the wheel had turned that little.
  final void Function(PointerScrollEvent slice) _send;

  /// Higher is snappier. At 17 one step has arrived after about .3 seconds.
  static const double _stiffness = 17;

  /// A wheel that spins freely must not queue up pages.
  static const double _most = 3200;

  Offset _left = Offset.zero;
  Offset _speed = Offset.zero;
  PointerScrollEvent? _step;
  Ticker? _ticker;
  Duration _last = Duration.zero;

  /// True when [step] will be passed on in slices instead.
  bool take(PointerScrollEvent step) {
    final delta = step.scrollDelta;
    if (step.kind != PointerDeviceKind.mouse ||
        delta == Offset.zero ||
        HiemalMotion.reduceMotionGlobal) {
      stop();
      return false;
    }
    // The other way: turn round at once.
    if (_left.dx * delta.dx + _left.dy * delta.dy < 0) stop();
    _left += delta;
    if (_left.distance > _most) _left = _left / _left.distance * _most;
    _step = step;
    final ticker = _ticker ??= Ticker(_tick, debugLabel: 'wheel');
    if (!ticker.isActive) {
      _last = Duration.zero;
      ticker.start();
    }
    return true;
  }

  void stop() {
    _left = _speed = Offset.zero;
    _ticker?.stop();
  }

  void _tick(Duration now) {
    final seconds = now == Duration.zero
        ? 1 / 120
        : ((now - _last).inMicroseconds / 1e6).clamp(.001, .05);
    _last = now;
    final pull = _speed + _left * _stiffness;
    final fade = math.exp(-_stiffness * seconds);
    final left = (_left + pull * seconds) * fade;
    final speed = (_speed - pull * (_stiffness * seconds)) * fade;
    final there = left.distance < .4 && speed.distance < 12;
    final slice = there ? _left : _left - left;
    final step = _step!;
    if (there) {
      stop();
    } else {
      _left = left;
      _speed = speed;
    }
    _send(PointerScrollEvent(
      viewId: step.viewId,
      timeStamp: step.timeStamp,
      kind: step.kind,
      device: step.device,
      position: step.position,
      scrollDelta: slice,
      embedderId: step.embedderId,
    ));
  }
}

/// The app's binding: every wheel step goes through a [WheelGlide].
class HiemalBinding extends WidgetsFlutterBinding {
  late final WheelGlide _glide = WheelGlide(super.handlePointerEvent);

  static HiemalBinding? _instance;
  static WidgetsBinding ensureInitialized() => _instance ??= HiemalBinding();

  @override
  void handlePointerEvent(PointerEvent event) {
    if (event is PointerScrollEvent && _glide.take(event)) return;
    // A click means here, not wherever the glide would have ended.
    if (event is PointerDownEvent) _glide.stop();
    super.handlePointerEvent(event);
  }
}
