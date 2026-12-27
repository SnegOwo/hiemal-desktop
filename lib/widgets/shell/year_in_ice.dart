import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:hiemal/api/added_dates.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/util/year_recap.dart';
import 'package:hiemal/widgets/hiemal/dither.dart';
import 'package:hiemal/widgets/hiemal/hanabi.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/hiemal/poster_flock.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/sidebar.dart' show ChromeButton;
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The year on offer: this one from mid December, last year's after that.
int recapYear(DateTime now) => YearRecap.yearFor(now) ?? now.year - 1;

Future<YearRecap?> loadYear(int year) async {
  // The local profile keeps no dates to tell a story with.
  if (!malLibraryActive) return null;
  final list = await MalUser.getAllUserList('@me', 'anime');
  // When things were added fills in some of the missing dates. Nice to have.
  var added = const <int, DateTime>{};
  try {
    final name = (await MalUser.getUserInfo(fromCache: true)).name;
    if (name != null) added = await AddedDates.of(name, 'anime');
  } catch (e) {
    logHiemal(e);
  }
  return YearRecap.from(list.data ?? const [], year,
      added: added, picked: await YearRecap.picked(year));
}

/// A year of anime, frozen. Break it and fly through what was inside.
class YearInIcePage extends StatefulWidget {
  const YearInIcePage({super.key, required this.year, this.load = loadYear});

  final int year;
  final Future<YearRecap?> Function(int year) load;

  @override
  State<YearInIcePage> createState() => _YearInIcePageState();
}

class _YearInIcePageState extends State<YearInIcePage> {
  late Future<YearRecap?> _recap = widget.load(widget.year);

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: FutureBuilder<YearRecap?>(
          future: _recap,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const SnowEmpty("Your list didn't answer."),
                  FilledButton(
                      onPressed: () =>
                          setState(() => _recap = widget.load(widget.year)),
                      child: const Text('Try again')),
                ]),
              );
            }
            final recap = snap.data;
            if (recap == null) {
              return Center(
                child: SnowEmpty('Not enough finished shows with a date in '
                    '${widget.year}\nto tell a story. Next year.'),
              );
            }
            // Always dark, like a cinema.
            return Theme(
              data: Theme.of(context).brightness == Brightness.dark
                  ? Theme.of(context)
                  : hiemalThemeData(hiemalColorScheme(Brightness.dark)),
              child: LayoutBuilder(
                  builder: (context, box) =>
                      YearShow(recap: recap, size: box.biggest)),
            );
          },
        ),
      );
}

enum _Scene { cover, number, months, scores, podium, alone, crystal, keep }

const HiemalPalette _p = HiemalPalette.dark;

TextStyle _big(double size) => TextStyle(
      fontFamily: 'Poppins',
      fontSize: size,
      height: 1.06,
      fontWeight: FontWeight.w700,
      letterSpacing: -size * .035,
      color: _p.glacier,
    );

TextStyle _small([double size = 16]) => TextStyle(
      fontFamily: 'Geist',
      fontSize: size,
      height: 1.4,
      fontWeight: FontWeight.w500,
      color: _p.lantern,
    );

/// The year played by its own posters: one flock that flies from shape to
/// shape. Click or scroll to go on, press to scatter them, drag to look
/// around, point at one to see what it is.
class YearShow extends StatefulWidget {
  const YearShow({super.key, required this.recap, required this.size});
  final YearRecap recap;
  final Size size;

  @override
  State<YearShow> createState() => _YearShowState();
}

class _YearShowState extends State<YearShow>
    with SingleTickerProviderStateMixin {
  /// Enough for the longest number and the fullest crystal.
  /// shortcut: a year of more than 140 anime shows its best 140.
  late final int _count = _year.titles.length.clamp(91, 140);
  late final PosterFlock _flock = PosterFlock(_count, flight: 1.7);
  final PosterImages _images = PosterImages();

  /// The few that get to stand in front.
  final PosterImages _large = PosterImages();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  /// The room behind changes twelve times a second. It is a small old screen.
  final ValueNotifier<int> _room = ValueNotifier(0);
  final ValueNotifier<(int, Offset)?> _pointed = ValueNotifier(null);
  late final List<double> _lift = List.filled(_count, 0);
  final GlobalKey _picture = GlobalKey();
  final FocusNode _keys = FocusNode();

  int _at = 0;
  bool _breaking = false;
  bool _pressed = false;
  double _dragged = 0;
  Offset? _mouse;
  Offset _turned = Offset.zero;

  YearRecap get _year => widget.recap;
  Size get _size => widget.size;
  double get _w => _size.width;
  double get _h => _size.height;
  static const double _bar = 60;
  bool get _still => HiemalMotion.reduceMotion(context);

  late final List<RecapTitle> _podium = _year.scored.take(3).toList();
  RecapTitle get _winner => _podium.isEmpty ? _year.cast.first : _podium.first;

  late final List<_Scene> _scenes = [
    _Scene.cover,
    _Scene.number,
    _Scene.months,
    if (_year.scored.length >= YearRecap.least) _Scene.scores,
    if (_year.scored.length >= 3) _Scene.podium,
    if (_year.disagreement != null) _Scene.alone,
    _Scene.crystal,
    _Scene.keep,
  ];
  _Scene get _scene => _scenes[_at];

  static const Map<_Scene, String> _remarks = {
    _Scene.number: 'i counted twice.',
    _Scene.months: 'watch your head.',
    _Scene.scores: 'generous.',
    _Scene.podium: 'good taste. mostly.',
    _Scene.alone: 'they are all wrong.',
    _Scene.crystal: 'finally. something useful.',
    _Scene.keep: 'see you next winter.',
  };

  @override
  void initState() {
    super.initState();
    for (final title in _year.cast.take(_count)) {
      _images.load(title.poster, width: 220);
    }
    for (final title in [
      ..._podium,
      if (_year.disagreement case final it?) it
    ]) {
      _large.load(title.poster, width: 520);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still) {
      _flock.still();
      _ticker.stop();
      if (_flock.since == 0) _fly();
    } else if (!_ticker.isActive) {
      _ticker.start();
      _fly();
    }
  }

  @override
  void didUpdateWidget(YearShow old) {
    super.didUpdateWidget(old);
    if (old.size != widget.size) _flock.reshape(_formation());
  }

  @override
  void dispose() {
    _ticker.dispose();
    _flock.dispose();
    _images.dispose();
    _large.dispose();
    _room.dispose();
    _pointed.dispose();
    _keys.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    // A long pause is not a long step.
    final step = math.min((now - _last).inMicroseconds / 1e6, .1);
    _last = now;
    // Everybody is in place and nobody is looking.
    if (!WindowsDesktopHelper.focused.value &&
        _flock.flown >= 1 &&
        _flock.since > 6) {
      return;
    }
    _flock.tick(step, held: _pressed && _scene != _Scene.keep);
    // The whole scene leans a little towards the pointer.
    final mouse = _mouse;
    final lean = mouse == null
        ? Offset.zero
        : Offset((mouse.dx / _w - .5) * .34, (mouse.dy / _h - .5) * .26);
    if (!_turns) _turned *= math.exp(-step * 3);
    _flock.tilt =
        Offset.lerp(_flock.tilt, lean + _turned, 1 - math.exp(-step * 7))!;

    final seen = mouse == null || _pressed ? null : _find(mouse);
    if (seen != _pointed.value?.$1) {
      _pointed.value = seen == null ? null : (seen, mouse!);
    }
    for (var i = 0; i < _lift.length; i++) {
      _lift[i] += ((i == seen ? 1 : 0) - _lift[i]) * (1 - math.exp(-step * 13));
    }
    _room.value = (_flock.time * 12).floor();
  }

  /// The crystal stays the way it was turned.
  bool get _turns => _scene == _Scene.crystal || _scene == _Scene.cover;

  List<Pose> _poses() => [
        for (final (i, pose) in _flock.poses().indexed)
          _lift[i] < .01
              ? pose
              : Pose(pose.x, pose.y,
                  z: pose.z + 90 * _lift[i],
                  width: pose.width * (1 + .12 * _lift[i]),
                  turn: pose.turn * (1 - _lift[i]),
                  flip: pose.flip * (1 - .8 * _lift[i]),
                  lean: pose.lean,
                  light: pose.light + (1 - pose.light) * _lift[i],
                  alpha: pose.alpha),
      ];

  int? _find(Offset at) {
    // On the way somewhere nobody can be stopped.
    if (_flock.flown < 1) return null;
    return posterAt(at, _size,
        poses: _flock.poses(), tilt: _flock.tilt, visible: .5);
  }

  void _go(int to) {
    if (to < 0 || to >= _scenes.length || to == _at || _breaking) return;
    if (_at == 0 && !_still) {
      unawaited(_break());
      return;
    }
    setState(() => _at = to);
    _turned = Offset.zero;
    _fly();
    if (_remarks[_scene] case final remark?) SnowFriend.i.say(remark);
  }

  Future<void> _break() async {
    if (_breaking) return;
    _breaking = true;
    unawaited(YearDoor.close(_year.year));
    await IceEffects.i.shatterAll(onBroken: () {
      if (!mounted) return;
      setState(() => _at = 1);
      _fly();
      SnowFriend.i.say(_remarks[_Scene.number]!);
    });
    _breaking = false;
  }

  void _open(int poster) {
    final title = _titleOf(poster);
    gotoPage(
        context: context,
        newPage: ContentDetailedScreen(
            category: 'anime',
            id: title.id,
            node: Node(
                id: title.id,
                title: title.title,
                mainPicture:
                    Picture(large: title.poster, medium: title.poster))));
  }

  // --- where everybody goes -------------------------------------------------

  RecapTitle _titleOf(int poster) => _year.cast[poster % _year.cast.length];
  int _posterOf(RecapTitle title) => _year.cast.indexOf(title);
  int _placeOf(int poster) =>
      _podium.indexWhere((title) => _posterOf(title) == poster);

  /// The middle of the scene is 0, so this is a height measured from the top.
  double _y(double fromTop) => fromTop - _h / 2;

  void _fly() => _flock.fly(_formation(),
      now: _still,
      wait: switch (_scene) {
        _Scene.number => (i) => (i / 70).clamp(0, 1),
        // The year goes by from the left.
        _Scene.months => (i) {
            final spot = _monthSpots[i];
            return spot == null
                ? 0
                : ((spot.$1 + spot.$2 * .5) / 15).clamp(0, 1);
          },
        _Scene.scores => (i) => _isScored(i)
            ? (_rank(i) / math.max(1, _year.withScore(_year.usual) - 1))
                .clamp(0, 1)
            : 0,
        // Third, second, and then the winner.
        _Scene.podium => (i) => const [0.0, 1.0, .6, .2][_placeOf(i) + 1],
        _ => null,
      });

  Formation _formation() => switch (_scene) {
        _Scene.cover => _orbit,
        _Scene.number => _number(),
        _Scene.months => _months(),
        _Scene.scores => _scores(),
        _Scene.podium => _onPodium,
        _Scene.alone => _alone,
        _Scene.crystal => _crystal(),
        _Scene.keep => _snowfall,
      };

  static double _chance(int seed) => PosterFlock.chance(seed);

  /// Far behind, coming down like snow.
  Pose _snowfall(int i, double time) {
    final deep = _chance(i * 17);
    final fall = (_chance(i * 19) + time * (.012 + .016 * (1 - deep))) % 1;
    return Pose(
      (_chance(i * 23) - .5) * _w * 2.6 + math.sin(time * .5 + i) * 14,
      (fall - .5) * _h * 2.7,
      z: -420 - 900 * deep,
      width: math.min(_w * .1, 110),
      turn: math.sin(time * .3 + i) * .4,
      flip: time * .35 * (_chance(i * 29) - .5) + i,
      light: .2 * (1 - deep * .6),
    );
  }

  /// A wide ring around the year, seen from a little above.
  Pose _orbit(int i, double time) {
    const ring = 78;
    if (i >= ring) return _snowfall(i, time);
    final angle = i * 2.39996 + time * .2;
    final near = (math.cos(angle) + 1) / 2;
    final reach = _w * (.38 + .15 * _chance(i * 31));
    final height = ((i / ring + time * .004) % 1 - .5) * _h * 1.15;
    return Pose(
      math.sin(angle) * reach,
      height + (height < 0 ? -1 : 1) * near * _h * .16,
      z: math.cos(angle) * reach * .8 - _w * .1,
      width: math.min(_w * .1, _h * .17),
      turn: .08 * math.sin(angle * 2),
      flip: math.sin(angle) * .95,
      light: .22 + .78 * near,
    );
  }

  Formation _number() {
    final digits = '${_year.titles.length}'.split('').map(int.parse).toList();
    final columns = digits.length * 6 - 1;
    final cell = math.min(_w * .82 / columns, _h * .56 / 7 / 1.5);
    final middle = _y(_h * .4);
    final spots = <Offset>[
      for (final (d, digit) in digits.indexed)
        for (var row = 0; row < 7; row++)
          for (var column = 0; column < 5; column++)
            if (pixelDigits[digit][row][column] == '1')
              Offset((d * 6 + column - (columns - 1) / 2) * cell,
                  middle + (row - 3) * cell * 1.5),
    ];
    return (i, time) {
      if (i >= spots.length) return _snowfall(i, time);
      final at = spots[i];
      final wave = math.sin(time * 1.5 - at.dx * .012 + at.dy * .006);
      return Pose(at.dx, at.dy,
          z: 16 * wave, width: cell - 4, flip: .22 * wave);
    };
  }

  /// Month and place in its pile, for every poster that has one.
  late final Map<int, (int, int)> _monthSpots = () {
    final piles = List.filled(12, 0);
    return {
      for (final title in _year.titles)
        if (_posterOf(title) case final i when i < _count)
          i: (title.finished.month - 1, piles[title.finished.month - 1]++),
    };
  }();
  late final List<int> _perMonth = [
    for (var m = 0; m < 12; m++)
      _year.titles.where((t) => t.finished.month == m + 1).length
  ];
  int get _bestMonth => _perMonth.indexOf(_perMonth.reduce(math.max));

  double get _floor => _h - _bar - 34;
  double get _monthWidth => math.min((_w - 72) / 12, 96);
  double get _scoreWidth => math.min((_w - 72) / 10, 116);

  Formation _months() {
    final width = _monthWidth - 10, height = width * 1.5;
    final room = _floor - 128 - height;
    final step = math.min(
        height * .8, room / math.max(1, _perMonth.reduce(math.max) - 1));
    return (i, time) {
      final spot = _monthSpots[i];
      if (spot == null) return _snowfall(i, time);
      final (month, rank) = spot;
      return Pose(
        (month - 5.5) * _monthWidth,
        _y(_floor - height / 2 - rank * step),
        z: -rank * .6,
        width: width,
        turn: (_chance(i * 41) - .5) * .05,
        light: month == _bestMonth ? 1 : .74,
      );
    };
  }

  bool _isScored(int i) => i < _year.scored.length;

  /// How many with the same score stand under this one.
  int _rank(int i) {
    var rank = 0;
    for (var j = i - 1; j >= 0; j--) {
      if (_year.cast[j].mine != _year.cast[i].mine) break;
      rank++;
    }
    return rank;
  }

  Formation _scores() {
    final width = _scoreWidth - 10, height = width * 1.5;
    final most = _year.withScore(_year.usual);
    final room = _floor - 150 - height;
    final step = math.min(height * .72, room / math.max(1, most - 1));
    final ranks = [for (var i = 0; i < _year.scored.length; i++) _rank(i)];
    return (i, time) {
      if (!_isScored(i)) return _snowfall(i, time);
      final score = _year.cast[i].mine;
      return Pose(
        (score - 5.5) * _scoreWidth,
        _y(_floor - height / 2 - ranks[i] * step),
        // The lower ones in front, so the top of each one shows.
        z: -ranks[i] * .6,
        width: width,
        light: score == _year.usual ? 1 : .68,
      );
    };
  }

  double get _block => math.min(_w * .2, 236);
  double _blockHeight(int place) => _h * const [.25, .175, .12][place];

  /// Second on the left, the winner in the middle.
  static const _side = [0, -1, 1];
  double _standing(int place) => math.min(_block * const [.98, .82, .82][place],
      (_h - _bar - _blockHeight(place) - 118) / 1.5);

  Pose _onPodium(int i, double time) {
    final place = _placeOf(i);
    if (place < 0) return _snowfall(i, time);
    final width = _standing(place);
    return Pose(
      _side[place] * (_block + 16),
      _y(_h - _bar - _blockHeight(place) - 10 - width * .75),
      z: place == 0 ? 30 : 10,
      width: width,
      flip: math.sin(time * .9 + place * 2) * (place == 0 ? .2 : .12),
    );
  }

  double get _aloneWidth => math.min(_w * .27, _h * .42);

  Pose _alone(int i, double time) {
    if (i != _posterOf(_year.disagreement!)) return _snowfall(i, time);
    return Pose(-_w * .2, _y(_h * .47),
        z: 20, width: _aloneWidth, turn: -.045, flip: .2 * math.sin(time * .8));
  }

  Offset get _crystalCentre => Offset(_w * .5, (_h - _bar) * .5);

  Formation _crystal() {
    final spots = posterCrystal(
        reach: math.min(_w * .46, (_h - _bar) / 2 - 16),
        seed: _year.titles.fold(0, (sum, title) => sum + title.id));
    final middle = _y(_crystalCentre.dy);
    // The winner takes the middle, and swaps seats with whoever had it.
    final winner = _posterOf(_winner);
    return (i, time) {
      final seat = i == winner ? 0 : (i == 0 ? winner : i);
      if (seat >= spots.length) return _snowfall(i, time);
      final spot = spots[seat];
      final turn = time * .08;
      final x = spot.x * math.cos(turn) - spot.y * math.sin(turn);
      final y = spot.x * math.sin(turn) + spot.y * math.cos(turn);
      // A slow breath, from the middle out.
      final wave = math.sin(time * 1.4 - math.sqrt(x * x + y * y) * .02);
      return Pose(x, middle + y,
          z: spot.z + 12 * wave,
          width: spot.width,
          // The middle one stays upright.
          turn: seat == 0 ? 0 : spot.turn + turn,
          light: seat == 0 ? 1 : .86 + .14 * wave);
    };
  }

  // --- the screen -----------------------------------------------------------

  static DitherRoom _roomOf(_Scene scene) => switch (scene) {
        _Scene.podium => DitherRoom.spotlight,
        _Scene.crystal || _Scene.cover => DitherRoom.halo,
        _ => DitherRoom.night,
      };

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    // One notch, one page, however long the wheel spins.
    if (_flock.since < .7) return;
    _go(_at + (event.scrollDelta.dy > 0 ? 1 : -1));
  }

  void _release(PointerUpEvent event) {
    final clicked = _pressed && _dragged < 6;
    _pressed = false;
    if (!clicked || event.localPosition.dy > _h - _bar) return;
    final poster = _find(event.localPosition);
    if (_scene == _Scene.cover) {
      _still ? _go(1) : unawaited(_break());
    } else if (poster != null) {
      _open(poster);
    } else if (_scene != _Scene.keep) {
      _go(event.localPosition.dx < _w * .2 ? _at - 1 : _at + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        for (final key in [
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.space,
          LogicalKeyboardKey.enter
        ])
          SingleActivator(key): () => _go(_at + 1),
        for (final key in [
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowUp
        ])
          SingleActivator(key): () => _go(_at - 1),
      },
      child: Focus(
        focusNode: _keys,
        autofocus: true,
        child: Stack(fit: StackFit.expand, children: [
          Semantics(
            label: 'Your ${_year.year} in anime',
            child: Listener(
              key: const Key('year-scene'),
              behavior: HitTestBehavior.opaque,
              onPointerSignal: _wheel,
              onPointerHover: (event) => _mouse = event.localPosition,
              onPointerDown: (event) {
                _keys.requestFocus();
                _pressed = event.buttons == kPrimaryButton;
                _dragged = 0;
                _mouse = event.localPosition;
                _flock.scare(event.localPosition - _size.center(Offset.zero));
              },
              onPointerMove: (event) {
                if (!_pressed) return;
                _dragged += event.delta.distance;
                _mouse = event.localPosition;
                _flock.scare(event.localPosition - _size.center(Offset.zero));
                final to = _turned +
                    Offset(event.delta.dx / _w * 2.4, event.delta.dy / _h * 2);
                _turned =
                    Offset(to.dx.clamp(-1.2, 1.2), to.dy.clamp(-1.0, 1.0));
              },
              onPointerUp: _release,
              onPointerCancel: (_) => _pressed = false,
              child: MouseRegion(
                onExit: (_) {
                  _mouse = null;
                  _pointed.value = null;
                },
                child: ClipRect(
                  child: Stack(fit: StackFit.expand, children: [
                    AnimatedSwitcher(
                      duration: _still
                          ? Duration.zero
                          : const Duration(milliseconds: 900),
                      child: RepaintBoundary(
                        key: ValueKey(_roomOf(_scene)),
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _RoomPainter(_room, _roomOf(_scene)),
                        ),
                      ),
                    ),
                    RepaintBoundary(child: CustomPaint(painter: _painter())),
                  ]),
                ),
              ),
            ),
          ),
          Positioned.fill(
            bottom: _bar,
            child: AnimatedSwitcher(
              duration:
                  _still ? Duration.zero : const Duration(milliseconds: 420),
              reverseDuration:
                  _still ? Duration.zero : const Duration(milliseconds: 180),
              transitionBuilder: (child, animation) => AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, child) {
                  final sigma = 14 * (1 - animation.value);
                  return Opacity(
                    opacity: animation.value,
                    child: ImageFiltered(
                      enabled: sigma > .1,
                      imageFilter:
                          ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                      child: child,
                    ),
                  );
                },
              ),
              layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, if (current != null) current]),
              child: KeyedSubtree(key: ValueKey(_at), child: _words()),
            ),
          ),
          _name(),
          Positioned(
              left: 0, right: 0, bottom: 0, height: _bar, child: _dots()),
        ]),
      ),
    );
  }

  _ScenePainter _painter() => _ScenePainter(
        repaint: Listenable.merge([_flock, _images, _large]),
        flock: _flock,
        poses: _poses,
        image: (i) {
          final url = _titleOf(i).poster;
          return _large[url] ?? _images[url];
        },
        scene: _scene,
        year: '${_year.year}',
        centre: _scene == _Scene.crystal
            ? _crystalCentre
            : Offset(_w / 2, _h - _bar - _blockHeight(0) - _standing(0) * .8),
        blocks: _scene != _Scene.podium
            ? const []
            : [
                for (final place in const [0, 1, 2])
                  Rect.fromLTWH(
                      _w / 2 + _side[place] * (_block + 16) - _block / 2,
                      _h - _bar - _blockHeight(place),
                      _block,
                      _blockHeight(place) + _bar),
              ],
        still: _still,
      );

  /// What the pointer is on.
  Widget _name() => ValueListenableBuilder(
        valueListenable: _pointed,
        builder: (context, pointed, _) {
          if (pointed == null) return const SizedBox.shrink();
          final (poster, at) = pointed;
          final title = _titleOf(poster);
          final right = at.dx > _w - 300;
          return Positioned(
            left: right ? null : at.dx + 18,
            right: right ? _w - at.dx + 14 : null,
            top: (at.dy + 16).clamp(0.0, _h - 60),
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(poster),
                tween: Tween(begin: 0, end: 1),
                duration: HiemalMotion.standard,
                curve: Curves.easeOutBack,
                builder: (context, t, child) => Opacity(
                    opacity: t.clamp(0, 1),
                    child: Transform.scale(scale: .9 + .1 * t, child: child)),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 280),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(11)),
                  child: Text(
                      title.mine > 0
                          ? '${title.title}  \u2605 ${title.mine}'
                          : title.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.black)),
                ),
              ),
            ),
          );
        },
      );

  Widget _dots() => AnimatedOpacity(
        opacity: _at == 0 ? 0 : 1,
        duration: HiemalMotion.slow,
        child: IgnorePointer(
          ignoring: _at == 0,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            ChromeButton(
                icon: Icons.chevron_left,
                label: 'Back',
                onTap: () => _go(_at - 1)),
            const SizedBox(width: 8),
            for (var i = 0; i < _scenes.length; i++)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _go(i),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 3, vertical: 12),
                    child: AnimatedContainer(
                      duration: HiemalMotion.slow,
                      curve: HiemalMotion.emphasized,
                      width: i == _at ? 26 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: i == _at ? _p.ice : _p.rimeStrong,
                          borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            ChromeButton(
                icon: Icons.chevron_right,
                label: 'Next',
                onTap: _at == _scenes.length - 1 ? null : () => _go(_at + 1)),
          ]),
        ),
      );

  // --- the words ------------------------------------------------------------

  Widget _words() => switch (_scene) {
        _Scene.keep => _keep(),
        _ => IgnorePointer(
            child: switch (_scene) {
              _Scene.cover => _low([
                  _Rise(.5, Text('Your year in ice.', style: _big(26))),
                  _Rise(.65, Text('Break it.', style: _small(17))),
                ]),
              _Scene.number => _low([
                  _Rise(.45, Text('anime.', style: _big(50))),
                  const SizedBox(height: 6),
                  _Rise(
                      .6,
                      Text(
                          '${_year.finished} finished. '
                          '${_number_(_year.episodes)} episodes. '
                          '${_time(_year.hours)} of your life.',
                          style: _small(17))),
                  if (_year.unsure.isNotEmpty)
                    _Rise(
                        .75,
                        Text(
                            '${_year.unsure.length} more have no date to go '
                            'by, so they are not in here.',
                            style: _small(13).copyWith(color: _p.flurry))),
                ]),
              _Scene.months => _piles(),
              _Scene.scores => _given(),
              _Scene.podium => _high('Your favourites.', null),
              _Scene.alone => _against(),
              _Scene.crystal => Align(
                  alignment: Alignment.bottomLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 0, 0, 8),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Rise(
                              .5, Text('All of it,\nfrozen.', style: _big(34))),
                          const SizedBox(height: 6),
                          _Rise(.65, Text('Drag to turn it.', style: _small())),
                        ]),
                  ),
                ),
              _Scene.keep => null,
            },
          ),
      };

  static String _number_(num value) =>
      NumberFormat.decimalPattern('en').format(value);

  static String _time(double hours) => hours < 48
      ? '${hours.round()} hours'
      : '${(hours / 24).toStringAsFixed(1)} days';

  Widget _low(List<Widget> children) => Align(
        alignment: Alignment.bottomCenter,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );

  Widget _high(String title, String? line) => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _Rise(
                .05,
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(title, style: _big(40)))),
            if (line != null) ...[
              const SizedBox(height: 4),
              _Rise(
                  .2,
                  Text(line,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: _small())),
            ],
          ]),
        ),
      );

  Widget _under(int count, double width, String Function(int) label,
          bool Function(int) strong) =>
      Positioned(
        left: 0,
        right: 0,
        top: _floor + 8,
        height: 22,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < count; i++)
            SizedBox(
              width: width,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label(i),
                    style: _small(13.5).copyWith(
                        color: strong(i) ? _p.glacier : _p.flurry,
                        fontWeight: strong(i) ? FontWeight.w700 : null)),
              ),
            ),
        ]),
      );

  Widget _piles() {
    final best = _bestMonth;
    final most = _perMonth[best];
    return Stack(children: [
      _high(
          'It piled up in ${DateFormat.MMMM().format(DateTime(2026, best + 1))}.',
          most == 1
              ? 'One show at a time.'
              : '$most shows in one month. Nobody is judging.'),
      _under(
          12,
          _monthWidth,
          (m) => DateFormat.MMM().format(DateTime(2026, m + 1)),
          (m) => m == best),
    ]);
  }

  Widget _given() {
    final tens = _year.withScore(10);
    final averages = _year.averages;
    final more = averages == null ? 0.0 : averages.$1 - averages.$2;
    final manner = more > .4
        ? "You're kinder than most"
        : more < -.4
            ? "You're hard to please"
            : 'You and everyone else agree';
    return Stack(children: [
      _high(
          tens >= 3 ? '$tens tens.' : 'Mostly ${_year.usual}s.',
          averages == null
              ? null
              : '$manner: ${averages.$1.toStringAsFixed(1)} on average, '
                  'they say ${averages.$2.toStringAsFixed(1)}.'),
      _under(10, _scoreWidth, (i) => '${i + 1}\u2605',
          (i) => i + 1 == _year.usual),
    ]);
  }

  Widget _against() {
    final it = _year.disagreement!;
    final kinder = it.mine > it.mean;
    return Padding(
      padding: EdgeInsets.only(left: _w * .3 + _aloneWidth / 2 + 44, right: 32),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Rise(
                    .05,
                    Text(
                        kinder
                            ? "You saw something\nthey didn't."
                            : 'Everyone else\nliked it.',
                        style: _big(38))),
                const SizedBox(height: 10),
                _Rise(
                    .2,
                    Text(it.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _small(17))),
                const SizedBox(height: 26),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  _Rise(
                      .35,
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Everyone', style: _small(14)),
                            Text(it.mean.toStringAsFixed(2), style: _big(48)),
                          ])),
                  const SizedBox(width: 44),
                  _Rise(
                      .55,
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('You', style: _small(14)),
                            Text('${it.mine}', style: _big(108)),
                          ])),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- the picture ----------------------------------------------------------

  Widget _keep() => Column(children: [
        const SizedBox(height: 14),
        Expanded(
          child: _Rise(
            0,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: AnimatedBuilder(
                    animation: _flock,
                    child: RepaintBoundary(
                      key: _picture,
                      child: FittedBox(
                        child: YearPicture(
                            recap: _year, winner: _winner, images: _images),
                      ),
                    ),
                    builder: (context, child) => Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .0007)
                        ..rotateX(-_flock.tilt.dy * .9)
                        ..rotateY(_flock.tilt.dx * .9),
                      child: CustomPaint(
                        foregroundPainter: _ShinePainter(_flock.tilt),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _Rise(
          .35,
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Keep the picture')),
            const SizedBox(width: 10),
            OutlinedButton.icon(
                onPressed: () => _again(),
                icon: const Icon(Icons.replay_rounded, size: 17),
                label: const Text('Once more')),
          ]),
        ),
        const SizedBox(height: 2),
      ]);

  void _again() {
    setState(() => _at = 0);
    _fly();
  }

  Future<void> _save() async {
    try {
      final box =
          _picture.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: 2560 / box.size.width);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      final place = await FilePicker.platform.saveFile(
          fileName: 'hiemal-${_year.year}.png',
          type: FileType.custom,
          allowedExtensions: const ['png']);
      if (place == null) return;
      await File(place).writeAsBytes(bytes.buffer.asUint8List());
      SnowFriend.i.say('frame it.');
    } catch (e) {
      logHiemal(e);
      showToast("Couldn't save the picture.");
    }
  }
}

/// Comes up out of the dark, [from] being how far into the entrance.
class _Rise extends StatelessWidget {
  const _Rise(this.from, this.child);
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (HiemalMotion.reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1900),
      curve: Interval(from, math.min(1, from + .35), curve: HiemalMotion.enter),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child:
            Transform.translate(offset: Offset(0, 28 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}

class _RoomPainter extends CustomPainter {
  const _RoomPainter(this.beat, this.room) : super(repaint: beat);
  final ValueNotifier<int> beat;
  final DitherRoom room;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _p.frost);
    final time = beat.value / 12;
    paintDither(canvas, size,
        light: (x, y) => room.at(x, y, time),
        color: _p.snowbank,
        cell: 6,
        dot: 3.4);
  }

  @override
  bool shouldRepaint(_RoomPainter old) => old.room != room;
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required Listenable repaint,
    required this.flock,
    required this.poses,
    required this.image,
    required this.scene,
    required this.year,
    required this.centre,
    required this.blocks,
    required this.still,
  }) : super(repaint: repaint);

  final PosterFlock flock;
  final List<Pose> Function() poses;
  final ui.Image? Function(int poster) image;
  final _Scene scene;
  final String year;
  final Offset centre;
  final List<Rect> blocks;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    if (scene == _Scene.podium && !still) _fireworks(canvas, size);
    if (scene == _Scene.crystal && !still) _freeze(canvas, size);
    paintPosters(
      canvas,
      size,
      poses: poses(),
      image: image,
      tilt: flock.tilt,
      between: switch (scene) {
        _Scene.cover => (canvas) => _numerals(canvas, size),
        _Scene.podium => (canvas) {
            for (final (place, block) in blocks.indexed) {
              _ice(canvas, block, place);
            }
          },
        _ => null,
      },
    );
    if (scene == _Scene.cover) {
      final ground =
          Rect.fromLTRB(0, size.height * .62, size.width, size.height);
      canvas.drawRect(
          ground,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, .55, 1],
              colors: [
                _p.frost.withValues(alpha: 0),
                _p.frost.withValues(alpha: .86),
                _p.frost,
              ],
            ).createShader(ground));
    }
  }

  /// A block of ice to stand on, pushed up from the floor.
  void _ice(Canvas canvas, Rect block, int place) {
    final up = still
        ? 1.0
        : Curves.easeOutBack.transform(
            ((flock.since - const [.55, .35, .15][place]) / .7).clamp(0, 1));
    final box = block.shift(Offset(0, block.height * (1 - up)));
    final shape = RRect.fromRectAndCorners(box,
        topLeft: const Radius.circular(16),
        topRight: const Radius.circular(16));
    canvas
      ..drawRRect(
          shape,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3A3A3A), Color(0xFF161616), Color(0xFF070707)],
            ).createShader(box))
      ..drawRRect(
          shape.deflate(.75),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Colors.white.withValues(alpha: place == 0 ? .5 : .24));
    final number = TextPainter(
        textDirection: ui.TextDirection.ltr,
        text: TextSpan(text: '${place + 1}', style: _big(place == 0 ? 54 : 38)))
      ..layout();
    number.paint(
        canvas, Offset(box.center.dx - number.width / 2, box.top + 12));
    number.dispose();
  }

  /// The year stands in the middle of the ring: some pass behind it, some in
  /// front.
  void _numerals(Canvas canvas, Size size) {
    final arrive = still
        ? 1.0
        : HiemalMotion.enter.transform((flock.since / 1.6).clamp(0.0, 1.0));
    final style = _big(100).copyWith(height: 1, letterSpacing: -6);
    final words = TextPainter(
        textDirection: ui.TextDirection.ltr,
        text: TextSpan(text: year, style: style))
      ..layout();
    final box = Offset.zero & words.size;
    // Polished: a band of light wanders over it.
    final glint = still ? .5 : (flock.time * .16) % 1.6 - .3;
    final polished = TextPainter(
        textDirection: ui.TextDirection.ltr,
        text: TextSpan(
            text: year,
            style: TextStyle(
                fontFamily: style.fontFamily,
                fontSize: style.fontSize,
                height: 1,
                fontWeight: style.fontWeight,
                letterSpacing: style.letterSpacing,
                foreground: Paint()
                  ..shader = LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: [
                        0,
                        (glint - .16).clamp(0.0, 1.0),
                        glint.clamp(0.0, 1.0),
                        (glint + .16).clamp(0.0, 1.0),
                        1
                      ],
                      colors: [
                        for (final light in const [.86, .74, 1.0, .74, .6])
                          Colors.white.withValues(alpha: light * arrive)
                      ]).createShader(box))))
      ..layout();
    canvas
      ..save()
      ..translate(size.width / 2 + flock.tilt.dx * 40,
          size.height * .43 + flock.tilt.dy * 40)
      ..scale(math.min(
              size.width * .66 / words.width, size.height * .6 / words.height) *
          (1.25 - .25 * arrive));
    polished.paint(canvas, Offset(-words.width / 2 - 2, -words.height / 2));
    canvas.restore();
    words.dispose();
    polished.dispose();
  }

  /// The moment the last piece is in, it sends out two crystals of light.
  void _freeze(Canvas canvas, Size size) {
    for (final (late, reach, turn) in const [
      (1.5, .5, .52),
      (1.75, .66, 0.0)
    ]) {
      paintHanabi(canvas,
          from: centre,
          at: centre,
          // Already in the sky: only the part where it opens.
          t: .3 + (flock.since - late) / 1.6 * .7,
          reach: size.height * reach * 1.3,
          color: _p.glacier,
          pixel: 5,
          turn: turn);
    }
  }

  /// For whoever just won, and again every few seconds.
  static const shots = [
    (-.3, -.22, 1.4, .3),
    (.3, -.16, 1.65, .26),
    (-.42, .02, 2.0, .22),
    (.42, -.05, 2.35, .28),
    (-.2, -.3, 2.8, .24),
    (.22, -.3, 3.2, .3),
  ];

  void _fireworks(Canvas canvas, Size size) {
    for (final (x, y, start, reach) in shots) {
      paintHanabi(canvas,
          from: Offset(centre.dx + x * size.width * .7, size.height),
          at: Offset(centre.dx + x * size.width, size.height * (.42 + y)),
          t: flock.since < start ? 0 : ((flock.since - start) % 5.5) / 1.9,
          reach: reach * size.height * .8,
          color: _p.glacier,
          pixel: 5,
          turn: start);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => true;
}

/// Light running over the picture as it tilts.
class _ShinePainter extends CustomPainter {
  const _ShinePainter(this.tilt);
  final Offset tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
        box, Radius.circular(size.width * YearPicture.corner));
    final strength = (.07 + tilt.distance).clamp(0.0, .3);
    final at = tilt.dx * 3 + tilt.dy * 1.4;
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRect(
          box,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = LinearGradient(
              begin: Alignment(-1 + at * 2, -1),
              end: Alignment(1 + at * 2, 1),
              colors: [
                for (final light in const [0.0, .12, 1.0, .2, .55, 0.0])
                  Colors.white.withValues(alpha: light * strength),
              ],
              stops: const [.3, .42, .5, .55, .6, .72],
            ).createShader(box))
      ..restore()
      ..drawRRect(
          shape.deflate(.75),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Colors.white.withValues(alpha: .16 + strength));
  }

  @override
  bool shouldRepaint(_ShinePainter old) => old.tilt != tilt;
}

/// The picture to keep: the year as a snow crystal, every piece a poster.
class YearPicture extends StatelessWidget {
  const YearPicture(
      {super.key,
      required this.recap,
      required this.winner,
      required this.images});

  final YearRecap recap;
  final RecapTitle winner;
  final PosterImages images;

  static const double corner = .02;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 1280,
        height: 720,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(1280 * corner),
          child: Stack(children: [
            const Positioned.fill(
                child: CustomPaint(painter: _PictureRoomPainter())),
            Positioned(
              right: 28,
              top: 14,
              width: 692,
              height: 692,
              child: CustomPaint(
                  painter: _CrystalPainter(images, recap.cast, winner,
                      recap.titles.fold(0, (sum, title) => sum + title.id))),
            ),
            Positioned(
              left: 60,
              top: 54,
              width: 500,
              bottom: 50,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${recap.year}', style: _big(150)),
                  const SizedBox(height: 18),
                  Text('${recap.finished} anime finished',
                      maxLines: 1, style: _big(31)),
                  const SizedBox(height: 6),
                  Text(
                      '${_YearShowState._number_(recap.episodes)} episodes, '
                      '${_YearShowState._time(recap.hours)}',
                      maxLines: 1,
                      style: _small(24)),
                  const Spacer(),
                  if (recap.scored.length >= 3)
                    for (final (i, title) in recap.scored.take(3).indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: Row(children: [
                          SizedBox(
                              width: 34,
                              child: Text('${i + 1}', style: _big(25))),
                          Expanded(
                              child: Text(title.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      _small(22).copyWith(color: _p.glacier))),
                        ]),
                      ),
                  const SizedBox(height: 26),
                  Text('hiemal', style: _big(26)),
                ],
              ),
            ),
          ]),
        ),
      );
}

class _PictureRoomPainter extends CustomPainter {
  const _PictureRoomPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _p.frost);
    // The glow sits behind the crystal.
    paintDither(canvas, size,
        light: (x, y) => DitherRoom.halo.at((x - .2) * 1.02, y * .9, 4),
        color: _p.snowbank,
        cell: 6,
        dot: 3.4);
  }

  @override
  bool shouldRepaint(_PictureRoomPainter old) => false;
}

class _CrystalPainter extends CustomPainter {
  _CrystalPainter(this.images, this.cast, this.winner, this.seed)
      : super(repaint: images);

  final PosterImages images;
  final List<RecapTitle> cast;
  final RecapTitle winner;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rest = [...cast]..remove(winner);
    if (rest.isEmpty) rest.add(winner);
    paintPosters(
      canvas,
      size,
      poses: posterCrystal(reach: size.shortestSide * .475, seed: seed),
      image: (i) =>
          images[(i == 0 ? winner : rest[(i - 1) % rest.length]).poster],
    );
  }

  @override
  bool shouldRepaint(_CrystalPainter old) =>
      old.winner != winner || old.cast != cast || old.seed != seed;
}

/// The way in, on Home while the year is ending. Gone once it was broken:
/// after that Ctrl+K knows where it is.
class YearDoor extends StatefulWidget {
  const YearDoor({super.key, required this.year});
  final int year;

  static const _key = 'year_in_ice_broken';

  /// The last year somebody broke open here; null until that is known.
  static final ValueNotifier<int?> _broken = ValueNotifier(null);

  static Future<void> close(int year) async {
    _broken.value = year;
    await (await SharedPreferences.getInstance()).setInt(_key, year);
  }

  @override
  State<YearDoor> createState() => _YearDoorState();
}

class _YearDoorState extends State<YearDoor> {
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      YearDoor._broken.value = prefs.getInt(YearDoor._key) ?? 0;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([YearDoor._broken, WatchingNow.i]),
        builder: (context, _) {
          final broken = YearDoor._broken.value;
          if (broken == null || broken >= widget.year || !malLibraryActive) {
            return const SizedBox.shrink();
          }
          return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: _DoorCard(year: widget.year));
        },
      );
}

class _DoorCard extends StatelessWidget {
  const _DoorCard({required this.year});
  final int year;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Semantics(
      button: true,
      child: IceSurface(
        radius: 16,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () =>
                gotoPage(context: context, newPage: YearInIcePage(year: year)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              child: Row(children: [
                Icon(Icons.ac_unit, size: 18, color: p.glacier),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Your $year is frozen. Break it.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: p.glacier)),
                ),
                Icon(Icons.chevron_right, size: 18, color: p.flurry),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
