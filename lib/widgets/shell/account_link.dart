import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// The line between the two accounts. There is none while they go their own
/// way; a dot runs along it while changes travel.
class AccountLink extends StatefulWidget {
  const AccountLink({super.key, required this.on, required this.busy});
  final bool on;
  final bool busy;

  @override
  State<AccountLink> createState() => _AccountLinkState();
}

class _AccountLinkState extends State<AccountLink>
    with TickerProviderStateMixin {
  late final AnimationController _join = AnimationController(
      vsync: this, duration: HiemalMotion.large, value: widget.on ? 1 : 0);
  late final AnimationController _run = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(AccountLink old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    if (HiemalMotion.reduceMotion(context)) {
      _join.value = widget.on ? 1 : 0;
      _run.stop();
      return;
    }
    widget.on ? _join.forward() : _join.reverse();
    if (widget.busy && !_run.isAnimating) _run.repeat();
    if (!widget.busy && _run.isAnimating) _run.reset();
  }

  @override
  void dispose() {
    _join.dispose();
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: widget.on ? 'Kept the same' : 'Separate lists',
        child: CustomPaint(
          painter: _LinkPainter(
            join: CurvedAnimation(
                parent: _join, curve: HiemalMotion.emphasized),
            run: _run,
            palette: HiemalPalette.of(context),
          ),
        ),
      );
}

class _LinkPainter extends CustomPainter {
  _LinkPainter({required this.join, required this.run, required this.palette})
      : super(repaint: Listenable.merge([join, run]));

  final Animation<double> join;
  final AnimationController run;
  final HiemalPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final middle = size.width / 2;
    if (join.value < .01) return;
    final reach = middle * join.value;
    final line = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(palette.rimeStrong, palette.ice, join.value)!;
    canvas
      ..drawLine(Offset(0, y), Offset(reach, y), line)
      ..drawLine(Offset(size.width, y), Offset(size.width - reach, y), line);
    if (join.value > .95 && run.isAnimating) {
      final at = Offset(4 + (size.width - 8) * run.value, y);
      canvas.drawCircle(at, 5, Paint()..color = palette.ice);
    }
  }

  @override
  bool shouldRepaint(_LinkPainter old) => old.palette != palette;
}
