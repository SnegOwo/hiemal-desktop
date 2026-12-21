import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';

/// Days, hours, minutes and seconds until [to], each digit rolling over as it
/// changes. Stops counting while it is off screen or behind another app.
class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.to, this.onDone, this.size = 34});

  final DateTime to;
  final VoidCallback? onDone;
  final double size;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WindowsDesktopHelper.focused.addListener(_follow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.to != widget.to) _done = false;
  }

  void _follow() {
    final go = TickerMode.valuesOf(context).enabled &&
        WindowsDesktopHelper.focused.value;
    if (go == (_timer != null)) return;
    _timer?.cancel();
    _timer =
        go ? Timer.periodic(const Duration(seconds: 1), (_) => _tick()) : null;
    if (go) WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    if (!_done && !widget.to.isAfter(DateTime.now())) {
      _done = true;
      widget.onDone?.call();
    }
  }

  @override
  void dispose() {
    WindowsDesktopHelper.focused.removeListener(_follow);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var left = widget.to.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    final parts = [
      if (left.inDays > 0) (left.inDays, left.inDays == 1 ? 'day' : 'days'),
      (left.inHours % 24, 'hours'),
      (left.inMinutes % 60, 'min'),
      (left.inSeconds % 60, 'sec'),
    ];
    return Semantics(
      label: '${left.inDays} days, ${left.inHours % 24} hours, '
          '${left.inMinutes % 60} minutes left',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, (value, unit)) in parts.indexed)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : widget.size * .55),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final digit
                      in value.toString().padLeft(2, '0').characters)
                    _Digit(digit, size: widget.size),
                ]),
                Text(unit,
                    style: const TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 11.5,
                        color: Color(0xB3FFFFFF))),
              ],
            ),
          ),
      ]),
    );
  }
}

class _Digit extends StatelessWidget {
  const _Digit(this.value, {required this.size});
  final String value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      value,
      key: ValueKey(value),
      style: TextStyle(
        fontFamily: 'Geist',
        fontSize: size,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -size * .03,
        color: Colors.white,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    if (HiemalMotion.reduceMotion(context)) return text;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: HiemalMotion.emphasized,
        switchOutCurve: HiemalMotion.emphasized.flipped,
        transitionBuilder: (child, animation) {
          // The new digit comes up from below; the old one leaves upwards.
          final coming = child.key == ValueKey(value);
          return SlideTransition(
            position: Tween<Offset>(
                    begin: Offset(0, coming ? .8 : -.8), end: Offset.zero)
                .animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: text,
      ),
    );
  }
}
