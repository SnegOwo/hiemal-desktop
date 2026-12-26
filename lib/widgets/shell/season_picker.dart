import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/pages/search/seasonalwidget.dart' show seasonLabel;
import 'package:hiemal/screens/seasonal_screen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/shell/sidebar.dart' show ChromeButton;
import 'package:hiemal/widgets/shell/snow_friend.dart';

/// Four seasons of a year, each with its own weather. One click opens one.
class SeasonPicker extends StatefulWidget {
  const SeasonPicker({super.key, this.onOpen});

  /// Test seam; opens the season's page otherwise.
  final void Function(SeasonType season, int year)? onOpen;

  @override
  State<SeasonPicker> createState() => _SeasonPickerState();
}

class _SeasonPickerState extends State<SeasonPicker> {
  static const _order = [
    SeasonType.WINTER,
    SeasonType.SPRING,
    SeasonType.SUMMER,
    SeasonType.FALL,
  ];

  final int _thisYear = MalApi.getCurrentSeasonYear();
  final SeasonType _now = MalApi.getSeasonType();
  late int _year = _thisYear;
  int _direction = 1;

  int get _first =>
      SeasonalConstants.maxYear - SeasonalConstants.totalYears + 1;

  void _turn(int by) {
    final year = _year + by;
    if (year < _first || year > SeasonalConstants.maxYear) return;
    setState(() {
      _direction = by;
      _year = year;
    });
  }

  void _open(SeasonType season) {
    // It has opinions.
    SnowFriend.i.say(switch (season) {
      SeasonType.WINTER => 'correct choice.',
      SeasonType.SPRING => 'ugh. melting.',
      SeasonType.SUMMER => 'absolutely not.',
      SeasonType.FALL => 'nearly winter.',
    });
    final open = widget.onOpen;
    if (open != null) return open(season, _year);
    gotoPage(
        context: context,
        newPage: SeasonalScreen(seasonType: season, year: _year));
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final locale = Localizations.localeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          ChromeButton(
              icon: Icons.chevron_left,
              label: 'The year before',
              onTap: _year > _first ? () => _turn(-1) : null),
          SizedBox(
            width: 74,
            child: AnimatedSwitcher(
              duration: HiemalMotion.reduceMotion(context)
                  ? Duration.zero
                  : HiemalMotion.standard,
              switchInCurve: HiemalMotion.emphasized,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                          begin: Offset(
                              (child.key == ValueKey(_year) ? .4 : -.4) *
                                  _direction,
                              0),
                          end: Offset.zero)
                      .animate(animation),
                  child: child,
                ),
              ),
              child: Text('$_year',
                  key: ValueKey(_year),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.6,
                      color: p.glacier)),
            ),
          ),
          ChromeButton(
              icon: Icons.chevron_right,
              label: 'The year after',
              onTap: _year < SeasonalConstants.maxYear ? () => _turn(1) : null),
          if (_year != _thisYear)
            TextButton(
                onPressed: () => _turn(_thisYear - _year),
                child: const Text('This year')),
        ]),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, box) {
          const gap = 12.0;
          final across = box.maxWidth < 560 ? 2 : 4;
          final width = (box.maxWidth - gap * (across - 1)) / across - .01;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (final season in _order)
              SizedBox(
                width: width,
                height: 148,
                child: _SeasonCard(
                  season: season,
                  label: seasonLabel(season, locale),
                  now: season == _now && _year == _thisYear,
                  onTap: () => _open(season),
                ),
              ),
          ]);
        }),
      ]),
    );
  }
}

class _SeasonCard extends StatefulWidget {
  const _SeasonCard({
    required this.season,
    required this.label,
    required this.now,
    required this.onTap,
  });

  final SeasonType season;
  final String label;
  final bool now;
  final VoidCallback onTap;

  @override
  State<_SeasonCard> createState() => _SeasonCardState();
}

class _SeasonCardState extends State<_SeasonCard>
    with SingleTickerProviderStateMixin {
  /// The weather only moves while someone looks at it.
  late final AnimationController _weather = AnimationController(
      vsync: this, duration: const Duration(seconds: 14), value: .3);
  bool _hot = false;

  static const _months = {
    SeasonType.WINTER: 'January to March',
    SeasonType.SPRING: 'April to June',
    SeasonType.SUMMER: 'July to September',
    SeasonType.FALL: 'October to December',
  };

  void _look(bool hot) {
    setState(() => _hot = hot);
    if (hot && !HiemalMotion.reduceMotion(context)) {
      _weather.repeat();
    } else {
      _weather.stop();
    }
  }

  @override
  void dispose() {
    _weather.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Semantics(
      button: true,
      label: '${widget.label}, ${_months[widget.season]}'
          '${widget.now ? ', now' : ''}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: HiemalMotion.standard,
        curve: HiemalMotion.emphasized,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _hot ? p.snowbank : p.drift,
          borderRadius: HiemalShape.card,
          border: Border.all(
              color: widget.now
                  ? p.ice.withValues(alpha: .55)
                  : _hot
                      ? p.rimeStrong
                      : p.rime),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onHover: _look,
            child: Stack(fit: StackFit.expand, children: [
              AnimatedOpacity(
                duration: HiemalMotion.slow,
                opacity: _hot ? 1 : .5,
                child: RepaintBoundary(
                  child: CustomPaint(
                      painter:
                          _WeatherPainter(_weather, widget.season, p.glacier)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.now)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                            color: p.ice,
                            borderRadius: BorderRadius.circular(8)),
                        // The app moves on to a new season a few days early.
                        child: Text(
                            (DateTime.now().month - 1) ~/ 3 ==
                                    widget.season.index
                                ? 'Now'
                                : 'Starting',
                            style: TextStyle(
                                fontFamily: 'Geist',
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: p.frost)),
                      ),
                    const Spacer(),
                    Text(widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 21,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.7,
                            color: p.glacier)),
                    Text(_months[widget.season]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 12,
                            color: p.lantern)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Snow, petals, sun or leaves. Every speed is a whole number of rounds per
/// cycle, so the loop has no seam.
class _WeatherPainter extends CustomPainter {
  _WeatherPainter(this.anim, this.season, this.ink) : super(repaint: anim);
  final Animation<double> anim;
  final SeasonType season;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value;
    if (season == SeasonType.SUMMER) return _sun(canvas, size, t);
    final random = math.Random(season.index + 5);
    final count = season == SeasonType.WINTER ? 26 : 15;
    for (var i = 0; i < count; i++) {
      final x0 = random.nextDouble(), y0 = random.nextDouble();
      final near = .4 + random.nextDouble() * .6;
      final rounds = 1 + random.nextInt(3);
      final turn = random.nextBool() ? 1 : -1;
      final y = (y0 + t * rounds) % 1;
      final sway = math.sin((t * rounds * 2 + x0) * 2 * math.pi);
      final wind = season == SeasonType.WINTER ? 6.0 : 16.0;
      // Rises out of nothing at the top and is gone before the words.
      final fade = math.min(1.0, math.min(y * 6, (1 - y) * 2.2));
      canvas
        ..save()
        ..translate(x0 * size.width + sway * wind, y * (size.height + 24) - 12)
        ..rotate((t * rounds * turn + x0) * 2 * math.pi);
      final color = ink.withValues(alpha: fade * near * .75);
      switch (season) {
        case SeasonType.WINTER:
          _flake(canvas, 2.5 + near * 5, color);
        case SeasonType.SPRING:
          _petal(canvas, 4 + near * 5, color);
        default:
          _leaf(canvas, 6 + near * 7, color);
      }
      canvas.restore();
    }
  }

  void _flake(Canvas canvas, double r, Color color) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final arm = Offset.fromDirection(i * math.pi / 3, r);
      canvas.drawLine(-arm, arm, line);
    }
  }

  void _petal(Canvas canvas, double r, Color color) => canvas.drawPath(
      Path()
        ..moveTo(0, r)
        ..cubicTo(-r * 1.1, 0, -r * .6, -r, 0, -r * .65)
        ..cubicTo(r * .6, -r, r * 1.1, 0, 0, r),
      Paint()..color = color);

  void _leaf(Canvas canvas, double r, Color color) {
    canvas.drawPath(
        Path()
          ..moveTo(0, r)
          ..quadraticBezierTo(-r * .85, 0, 0, -r)
          ..quadraticBezierTo(r * .85, 0, 0, r),
        Paint()..color = color.withValues(alpha: color.a * .55));
    canvas.drawLine(
        Offset(0, r * 1.45),
        Offset(0, -r * .6),
        Paint()
          ..color = color
          ..strokeWidth = 1);
  }

  void _sun(Canvas canvas, Size size, double t) {
    final at = Offset(size.width * .74, size.height * .34);
    final breath = math.sin(t * 8 * math.pi) * 1.5;
    canvas.drawCircle(
        at,
        74,
        Paint()
          ..shader = RadialGradient(colors: [
            ink.withValues(alpha: .28),
            ink.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: at, radius: 74)));
    canvas.drawCircle(
        at, 19 + breath * .4, Paint()..color = ink.withValues(alpha: .85));
    final ray = Paint()
      ..color = ink.withValues(alpha: .7)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final way = i * math.pi / 6 + t * 2 * math.pi / 2;
      final long = i.isEven ? 11.0 : 6.0;
      canvas.drawLine(at + Offset.fromDirection(way, 27 + breath),
          at + Offset.fromDirection(way, 27 + long + breath * 2), ray);
    }
  }

  @override
  bool shouldRepaint(_WeatherPainter old) =>
      old.season != season || old.ink != ink;
}
