import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the snow friend can wear, and how many episodes each one costs.
enum Outfit {
  none(0, 'Just snow'),
  scarf(3, 'Scarf'),
  beanie(10, 'Bobble hat'),
  headphones(25, 'Headphones'),
  topHat(50, 'Top hat'),
  crown(100, 'Crown');

  const Outfit(this.episodes, this.label);
  final int episodes;
  final String label;
}

/// Days it dresses up for, whatever it is wearing.
enum Occasion {
  birthday,
  christmas,
  newYear,
  halloween;

  /// [born] on a leap day celebrates on the first of March in other years.
  static Occasion? on(DateTime day, {DateTime? born}) {
    if (born != null &&
        DateUtils.isSameDay(day, DateTime(day.year, born.month, born.day))) {
      return birthday;
    }
    return switch ((day.month, day.day)) {
      (12, >= 24 && <= 26) => christmas,
      (12, 31) || (1, 1) => newYear,
      (10, 31) => halloween,
      _ => null,
    };
  }
}

/// What it says when the app opens. [show] is what you are in the middle of.
String snowGreeting(DateTime now, {String? show, int? next, DateTime? born}) {
  switch (Occasion.on(now, born: born)) {
    case Occasion.birthday:
      return 'happy birthday. i made you some snow.';
    case Occasion.christmas:
      return 'merry christmas. i am very in season.';
    case Occasion.newYear:
      return now.month == 1 ? 'new year. same snow.' : 'last one of the year?';
    case Occasion.halloween:
      return 'boo.';
    case null:
  }
  final hour = now.hour;
  if (hour < 5) return 'still up?';
  if (show != null && next != null && now.day.isEven) {
    return '$show, episode $next?';
  }
  return hour < 11
      ? 'morning.'
      : hour < 18
          ? 'you came back.'
          : 'good evening. one episode?';
}

/// The snowman who lives in the sidebar. Counts the episodes you watch
/// together and earns clothes for them. It never asks for anything.
class SnowFriend extends ChangeNotifier {
  SnowFriend._();
  static final SnowFriend i = SnowFriend._();

  static const _countKey = 'snow_friend_episodes';
  static const _wearsKey = 'snow_friend_wears';
  static const _homeKey = 'snow_friend_home';

  int episodes = 0;
  Outfit wears = Outfit.none;

  /// Living in the sidebar, as opposed to sent outside.
  bool home = true;

  /// From the profile, when it is on there. Stays in memory.
  DateTime? born;

  /// Said hello already: once per launch, however often it is rebuilt.
  bool greeted = false;

  _SnowFriendHostState? _host;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    episodes = prefs.getInt(_countKey) ?? 0;
    wears =
        Outfit.values.asNameMap()[prefs.getString(_wearsKey)] ?? Outfit.none;
    home = prefs.getBool(_homeKey) ?? true;
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_countKey, episodes);
    await prefs.setString(_wearsKey, wears.name);
    await prefs.setBool(_homeKey, home);
  }

  bool owns(Outfit outfit) => episodes >= outfit.episodes;

  Outfit? get next =>
      Outfit.values.where((outfit) => !owns(outfit)).firstOrNull;

  /// An episode was watched.
  void watched(int? episode, {bool finished = false}) {
    final before = next;
    episodes++;
    final earned = before != null && owns(before) ? before : null;
    if (earned != null) wears = earned;
    unawaited(_save());
    _host?._cheer(episode, finished: finished, earned: earned);
  }

  /// That one was a misclick.
  void unwatched() {
    if (episodes == 0) return;
    episodes--;
    if (!owns(wears)) {
      wears = Outfit.values.lastWhere(owns);
    }
    unawaited(_save());
    _host?._say('i saw nothing.');
  }

  void wear(Outfit outfit) {
    if (!owns(outfit)) return;
    wears = outfit;
    unawaited(_save());
    _host?._hop();
  }

  /// Right click: the next thing in the wardrobe.
  void changeClothes() {
    final owned = Outfit.values.where(owns).toList();
    if (owned.length == 1) {
      _host
          ?._say('no clothes yet. ${next!.episodes - episodes} more episodes.');
      return;
    }
    wear(owned[(owned.indexOf(wears) + 1) % owned.length]);
  }

  set isHome(bool value) {
    home = value;
    unawaited(_save());
  }

  void blizzard() => _host?._blizzard();

  /// Something worth a word happened elsewhere in the window.
  void say(String line) => _host?._remark(line);
}

/// How the snowman stands at one moment.
class SnowPose {
  double time = 0;

  /// Above zero is flattened, below is stretched.
  double squash = 0;
  double lean = 0;
  Offset look = Offset.zero;
  double headOff = 0;
  int headSide = 1;
  double arms = 0;
  double shades = 0;
  bool asleep = false;
  bool happy = false;
  bool blink = false;
}

const Size _size = Size(56, 66);

class SnowmanPainter extends CustomPainter {
  SnowmanPainter({
    required this.pose,
    required this.outfit,
    this.occasion,
    this.silhouette,
    super.repaint,
  });

  final SnowPose pose;
  final Outfit outfit;
  final Occasion? occasion;

  /// Flat, in this colour: something not earned yet.
  final Color? silhouette;

  static const _ink = Color(0xFF141414);
  static const _cloth = Color(0xFF7C7C7C);
  static const _pale = Color(0xFFDADADA);

  Paint _fill(Color color) => Paint()..color = silhouette ?? color;
  Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = silhouette ?? color;

  void _ball(Canvas canvas, Offset at, double radius) {
    final rect = Rect.fromCircle(center: at, radius: radius);
    canvas.drawCircle(
        at,
        radius,
        silhouette != null
            ? _fill(_pale)
            : (Paint()
              ..shader = const RadialGradient(
                center: Alignment(-.35, -.45),
                radius: 1.05,
                colors: [Colors.white, Color(0xFFEDEDED), Color(0xFFA9A9A9)],
                stops: [0, .5, 1],
              ).createShader(rect)));
    // Snow on a white page would not be there without an edge.
    if (silhouette == null) {
      canvas.drawCircle(at, radius - .3, _line(const Color(0x4D808080), .7));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _size.width);
    canvas.translate(_size.width / 2, _size.height - 2);
    canvas.save();
    canvas.rotate(pose.lean);
    final squash = pose.squash.clamp(-.3, .45);
    canvas.scale(1 + squash * .55, 1 - squash);

    // Arms go up when there is something to be glad about.
    for (final side in const [-1.0, 1.0]) {
      final up = pose.arms;
      final from = Offset(side * 13, -20);
      final hand = Offset(side * (23 - up * 2), -20 - 2 - up * 16);
      final twig = _line(_cloth, 1.7);
      canvas.drawLine(from, hand, twig);
      final elbow = Offset.lerp(from, hand, .65)!;
      canvas.drawLine(elbow, elbow + Offset(side * 3.4, -4), twig);
    }
    _ball(canvas, const Offset(0, -15), 16);
    for (final y in const [-19.0, -12.0]) {
      canvas.drawCircle(Offset(0, y), 1.5, _fill(_ink));
    }

    // The head, on its shoulders or rolling next to them.
    final off = pose.headOff;
    final at = Offset.lerp(
            const Offset(0, -37), Offset(19.0 * pose.headSide, -10.5), off)! -
        Offset(0, math.sin(off * math.pi) * 9);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(off * 1.9 * pose.headSide);
    _ball(canvas, Offset.zero, 11.5);
    _face(canvas);
    _hat(canvas);
    canvas.restore();
    if (outfit.index >= Outfit.scarf.index) _scarf(canvas);
    canvas.restore();
    if (pose.asleep && silhouette == null) _snore(canvas);
    canvas.restore();
  }

  void _face(Canvas canvas) {
    if (silhouette != null) return;
    final look = pose.asleep ? Offset.zero : pose.look;
    final face = Offset(look.dx * 3, look.dy * 2.2);
    final thin = _line(_ink, 1.6);
    for (final side in const [-1.0, 1.0]) {
      final eye = face + Offset(side * 4, -2);
      if (pose.headOff > .5) {
        canvas.drawLine(
            eye - const Offset(1.6, 1.6), eye + const Offset(1.6, 1.6), thin);
        canvas.drawLine(
            eye - const Offset(1.6, -1.6), eye + const Offset(1.6, -1.6), thin);
      } else if (pose.happy) {
        canvas.drawArc(
            Rect.fromCenter(
                center: eye + const Offset(0, 1), width: 4.6, height: 4.4),
            math.pi,
            math.pi,
            false,
            thin);
      } else if (pose.asleep || pose.blink) {
        canvas.drawLine(
            eye - const Offset(1.8, -.5), eye + const Offset(1.8, .5), thin);
      } else {
        canvas.drawOval(
            Rect.fromCenter(center: eye, width: 3, height: 3.8), _fill(_ink));
      }
    }
    // A carrot, in the only colour we carry.
    final nose = face + const Offset(0, .8);
    canvas.drawPath(
        Path()
          ..moveTo(nose.dx - 1, nose.dy - 1.3)
          ..lineTo(nose.dx + 5.5 * (look.dx < -.25 ? -1 : 1), nose.dy + .7)
          ..lineTo(nose.dx - 1, nose.dy + 1.7)
          ..close(),
        _fill(_cloth));
    final mouth = face + const Offset(0, 4.6);
    if (pose.arms > .5) {
      canvas.drawOval(
          Rect.fromCenter(center: mouth, width: 3.6, height: 3.4), _fill(_ink));
    } else {
      canvas.drawArc(Rect.fromCenter(center: mouth, width: 4.6, height: 2.6),
          .3, math.pi - .6, false, _line(_ink, 1.2));
    }
    if (pose.shades > 0) {
      // They come down from above, slowly. Deal with it.
      final y = -2.2 - (1 - pose.shades) * 26;
      final glass = _fill(_ink.withValues(alpha: math.min(1, pose.shades * 3)));
      for (final side in const [-1.0, 1.0]) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(
                    center: Offset(side * 4.7, y), width: 8, height: 5.4),
                const Radius.circular(1.6)),
            glass);
      }
      canvas.drawRect(Rect.fromLTRB(-10.5, y - 2.7, 10.5, y - 1.4), glass);
    }
  }

  void _scarf(Canvas canvas) {
    final sway = math.sin(pose.time * 2.2) * 1.4 - pose.lean * 14;
    canvas.drawPath(
        Path()
          ..moveTo(4, -28)
          ..quadraticBezierTo(9 + sway * .4, -22, 8 + sway, -15)
          ..lineTo(12.5 + sway, -16)
          ..quadraticBezierTo(13 + sway * .4, -24, 9, -29)
          ..close(),
        _fill(const Color(0xFF5E5E5E)));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: const Offset(0, -28), width: 23, height: 5.4),
            const Radius.circular(2.7)),
        _fill(_cloth));
  }

  void _hat(Canvas canvas) {
    final edge = _line(const Color(0xFF9A9A9A), 1);
    switch (occasion) {
      case Occasion.christmas:
        return _floppyHat(canvas);
      case Occasion.newYear || Occasion.birthday:
        return _partyHat(canvas);
      case Occasion.halloween:
        return _pumpkin(canvas);
      case null:
    }
    switch (outfit) {
      case Outfit.none || Outfit.scarf:
        break;
      case Outfit.beanie:
        canvas.drawPath(
            Path()
              ..moveTo(-10.5, -5)
              ..quadraticBezierTo(-10, -17, 0, -17)
              ..quadraticBezierTo(10, -17, 10.5, -5)
              ..close(),
            _fill(_cloth));
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTRB(-11.6, -8, 11.6, -4),
                const Radius.circular(2)),
            _fill(_pale));
        canvas.drawCircle(const Offset(0, -18), 3.4, _fill(_pale));
      case Outfit.headphones:
        canvas.drawArc(
            Rect.fromCircle(center: const Offset(0, -1), radius: 12.6),
            math.pi * 1.02,
            math.pi * .96,
            false,
            _line(_cloth, 2.4));
        for (final side in const [-1.0, 1.0]) {
          canvas.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromCenter(
                      center: Offset(side * 12, 0), width: 5, height: 9.4),
                  const Radius.circular(2.4)),
              _fill(_cloth));
        }
      case Outfit.topHat:
        canvas.save();
        canvas.rotate(.12);
        for (final part in [
          RRect.fromRectAndRadius(const Rect.fromLTRB(-7.5, -22, 7.5, -8),
              const Radius.circular(1.5)),
          RRect.fromRectAndRadius(const Rect.fromLTRB(-12, -9.6, 12, -7),
              const Radius.circular(1.3)),
        ]) {
          canvas.drawRRect(part, _fill(const Color(0xFF242424)));
          canvas.drawRRect(part, edge);
        }
        canvas.drawRect(
            const Rect.fromLTRB(-7.5, -13, 7.5, -10.4), _fill(_pale));
        canvas.restore();
      case Outfit.crown:
        final crown = Path()
          ..moveTo(-9, -8)
          ..lineTo(-10.5, -18)
          ..lineTo(-4.8, -13)
          ..lineTo(0, -20.5)
          ..lineTo(4.8, -13)
          ..lineTo(10.5, -18)
          ..lineTo(9, -8)
          ..close();
        canvas.drawPath(crown, _fill(_pale));
        canvas.drawPath(crown, edge);
        for (final x in const [-5.0, 0.0, 5.0]) {
          canvas.drawCircle(Offset(x, -10.4), 1.1, _fill(_ink));
        }
    }
  }

  void _floppyHat(Canvas canvas) {
    final sway = math.sin(pose.time * 2) * 1.2;
    canvas.drawPath(
        Path()
          ..moveTo(-10.5, -5)
          ..quadraticBezierTo(-9, -21, 5, -20)
          ..quadraticBezierTo(15, -18, 15 + sway, -7)
          ..quadraticBezierTo(11, -13, 10.5, -5)
          ..close(),
        _fill(_cloth));
    canvas.drawCircle(Offset(15 + sway, -6), 3, _fill(_pale));
    canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTRB(-12, -8.4, 12, -3.8),
            const Radius.circular(2.3)),
        _fill(_pale));
  }

  void _partyHat(Canvas canvas) {
    canvas.save();
    canvas.rotate(-.16);
    final cone = Path()
      ..moveTo(-8, -8.5)
      ..lineTo(0, -26)
      ..lineTo(8, -8.5)
      ..close();
    canvas.drawPath(cone, _fill(_cloth));
    canvas.save();
    canvas.clipPath(cone);
    for (final y in const [-11.0, -17.0, -23.0]) {
      canvas.drawLine(Offset(-9, y + 2), Offset(9, y - 2), _line(_pale, 2));
    }
    canvas.restore();
    canvas.drawCircle(const Offset(0, -26), 2.6, _fill(_pale));
    canvas.restore();
  }

  /// Not a pumpkin on its head: its head in a pumpkin's lid.
  void _pumpkin(Canvas canvas) {
    for (final x in const [-6.0, 6.0, 0.0]) {
      canvas.drawOval(
          Rect.fromCenter(center: Offset(x, -11), width: 12, height: 12),
          _fill(x == 0 ? const Color(0xFF8E8E8E) : _cloth));
    }
    canvas.drawLine(const Offset(0, -16), const Offset(2.5, -21),
        _line(const Color(0xFF5E5E5E), 2.6));
  }

  void _snore(Canvas canvas) {
    for (var i = 0; i < 3; i++) {
      final t = (pose.time * .32 + i / 3) % 1;
      final at = Offset(10 + t * 11 + math.sin(t * 7) * 2, -44 - t * 19);
      final half = 1.6 + t * 2;
      canvas.drawPath(
          Path()
            ..moveTo(at.dx - half, at.dy - half)
            ..lineTo(at.dx + half, at.dy - half)
            ..lineTo(at.dx - half, at.dy + half)
            ..lineTo(at.dx + half, at.dy + half),
          _line(_cloth.withValues(alpha: math.sin(t * math.pi)), 1.3));
    }
  }

  @override
  bool shouldRepaint(SnowmanPainter old) =>
      old.outfit != outfit ||
      old.occasion != occasion ||
      old.silhouette != silhouette ||
      old.pose != pose;
}

/// The room the snow friend moves in: from the floor (the bottom edge) up.
/// Poke it, pick it up, drop it, right click it. Everything else goes through.
class SnowFriendHost extends StatefulWidget {
  const SnowFriendHost({super.key, this.clock = DateTime.now});

  final DateTime Function() clock;

  /// Room it needs under the shows. A tall hat may reach a little past it.
  static const double height = 48;

  @override
  State<SnowFriendHost> createState() => _SnowFriendHostState();
}

class _SnowFriendHostState extends State<SnowFriendHost>
    with SingleTickerProviderStateMixin {
  static const double _gravity = 1500;

  /// Landing faster than this is not something a snowman survives.
  static const double _breaks = 640;

  final math.Random _random = math.Random();
  final SnowPose _pose = SnowPose();
  final ValueNotifier<int> _frame = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Size _room = Size.zero;

  double _x = 6, _y = 0, _vx = 0, _vy = 0, _squashSpeed = 0;
  double? _walkTo;
  bool _held = false;
  Offset? _pointer;

  double _now = 0;
  double _awakeAt = 0, _nextBlink = 2, _nextIdea = 9;
  double _happyUntil = 0, _armsUntil = 0, _shadesUntil = 0, _windUntil = 0;
  double _apartAt = -100;
  double _petted = 0;
  double _nextLook = 0;
  bool _rang = false;
  final List<double> _pokes = [];

  String? _line;
  bool _lineOnRight = true;
  Timer? _quiet;

  @override
  void initState() {
    super.initState();
    SnowFriend.i._host = this;
    unawaited(_meet());
    GestureBinding.instance.pointerRouter.addGlobalRoute(_follow);
    WindowsDesktopHelper.focused.addListener(_run);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void dispose() {
    if (SnowFriend.i._host == this) SnowFriend.i._host = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_follow);
    WindowsDesktopHelper.focused.removeListener(_run);
    _quiet?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool get _birthday =>
      Occasion.on(widget.clock(), born: SnowFriend.i.born) == Occasion.birthday;

  /// Looks up whose snowman it is.
  Future<void> _meet() async {
    if (SnowFriend.i.born != null || !malLibraryActive) return;
    try {
      final who = await MalUser.getUserInfo(fromCache: true);
      SnowFriend.i.born = who.birthday;
    } catch (e) {
      debugPrint('snow friend: no profile: $e');
      return;
    }
    // The hello came first: say it properly after all.
    if (mounted && _birthday && SnowFriend.i.greeted) {
      SnowFriend.i.greeted = false;
    }
  }

  bool get _still => HiemalMotion.reduceMotion(context);

  /// Alive only while someone can see it.
  void _run() {
    final go = WindowsDesktopHelper.focused.value && !_still;
    if (go == _ticker.isActive) return;
    if (go) {
      _last = Duration.zero;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void _follow(PointerEvent event) {
    if (event is! PointerHoverEvent && event is! PointerMoveEvent) return;
    _pointer = event.position;
    // By day anything keeps it up; at night only company does.
    if (!_night || _near(event.position)) _awakeAt = _now;
  }

  bool get _night {
    final hour = widget.clock().hour;
    return hour >= 23 || hour < 6;
  }

  Offset? get _head {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box
        .localToGlobal(Offset(_x + _size.width / 2, box.size.height - _y - 38));
  }

  bool _near(Offset at) {
    final head = _head;
    return head != null && (at - head).distance < 110;
  }

  void _tick(Duration at) {
    final dt = math.min((at - _last).inMicroseconds / 1e6, .04);
    _last = at;
    _now += dt;
    final pose = _pose..time = _now;
    final apart = _now - _apartAt;
    pose.asleep = !_held &&
        apart > 4 &&
        _now > _armsUntil &&
        _now - _awakeAt > (_night ? 40 : 150);
    pose.happy = _now < _happyUntil;

    // Falls apart, thinks about it, puts itself back together.
    pose.headOff = apart < .35
        ? Curves.easeIn.transform(apart / .35)
        : apart < 1.9
            ? 1
            : apart < 2.3
                ? 1 - Curves.easeInOut.transform((apart - 1.9) / .4)
                : 0;

    double ease(double from, double to, double speed) =>
        from + (to - from) * (1 - math.exp(-speed * dt));
    pose.arms = ease(pose.arms, _held || _now < _armsUntil ? 1 : 0, 14);
    pose.shades = _now < _shadesUntil
        ? math.min(1, pose.shades + dt / .9)
        : math.max(0, pose.shades - dt / .4);

    var look = Offset.zero;
    final head = _head, pointer = _pointer;
    if (head != null && pointer != null) {
      final way = pointer - head;
      final far = way.distance;
      if (far > 1) look = way / far * math.min(1, far / 90);
    }
    pose.look =
        Offset(ease(pose.look.dx, look.dx, 9), ease(pose.look.dy, look.dy, 9));
    if (_now > _nextBlink) {
      pose.blink = _now < _nextBlink + .12;
      if (!pose.blink) _nextBlink = _now + 1.8 + _random.nextDouble() * 4;
    }

    final wind = _now < _windUntil;
    final sway = _held
        ? (-_vx / 900).clamp(-.5, .5)
        : wind
            ? -.32 + math.sin(_now * 19) * .05
            : pose.asleep
                ? math.sin(_now * 1.1) * .05
                : 0.0;
    pose.lean = ease(pose.lean, sway.toDouble(), 10);
    if (_held) _vx = ease(_vx, 0, 8);

    _fall(dt);
    // A spring, plus breathing.
    _squashSpeed += (-300 * pose.squash - 13 * _squashSpeed) * dt;
    pose.squash += _squashSpeed * dt;
    if (_y == 0) {
      pose.squash += math.sin(_now * (pose.asleep ? 1.6 : 3)) * .05 * dt * 3;
    }

    if (!SnowFriend.i.greeted && _now > 2.5) {
      SnowFriend.i.greeted = true;
      final show = WatchingNow.i.entries.firstOrNull;
      if (_birthday) IceEffects.i.celebrate();
      _remark(snowGreeting(widget.clock(),
          born: SnowFriend.i.born,
          show: show?.title,
          next: show == null ? null : show.episodes + 1));
    }
    if (_now > _nextLook) {
      _nextLook = _now + 1;
      final time = widget.clock();
      final midnight = time.month == 1 &&
          time.day == 1 &&
          time.hour == 0 &&
          time.minute == 0;
      if (midnight && !_rang) {
        IceEffects.i.celebrate();
        _armsUntil = _now + 8;
        _remark('HAPPY NEW YEAR.');
      }
      _rang = midnight;
    }
    if (_now > _nextIdea) {
      _nextIdea = _now + 14 + _random.nextDouble() * 22;
      if (!pose.asleep && !_held && _line == null && apart > 4) {
        final right = _room.width - _size.width - 6;
        if (right > 20 && _random.nextDouble() < .7) {
          _walkTo = 6 + _random.nextDouble() * (right - 6);
        }
        _hop();
      }
    }
    _frame.value++;
  }

  void _fall(double dt) {
    final right = math.max(0.0, _room.width - _size.width);
    if (!_held && (_y > 0 || _vy > 0)) {
      _vy -= _gravity * dt;
      _y += _vy * dt;
      _x += _vx * dt;
      if (_x < 0 || _x > right) _vx = -_vx * .5;
      if (_y <= 0) {
        final speed = -_vy;
        _y = _vy = _vx = 0;
        _squashSpeed += speed / 75;
        if (speed > _breaks) {
          _fallApart();
        } else if (speed > 330) {
          _vy = speed * .32;
        } else if (_walkTo != null) {
          (_walkTo! - _x).abs() < 2 ? _walkTo = null : _hop();
        }
      }
    }
    _x = _x.clamp(0.0, right);
    // A narrow sidebar has one place to stand.
    if (right < 20) {
      _x = right / 2;
      _walkTo = null;
    }
  }

  void _hop([double speed = 215]) {
    if (_still || _held || _y > 0) return;
    _vy = speed;
    final to = _walkTo;
    if (to != null) {
      _vx = ((to - _x) / (2 * speed / _gravity)).clamp(-75.0, 75.0);
    }
  }

  void _fallApart() {
    if (_still) return;
    _walkTo = null;
    _pose.headSide = _x > _room.width / 2 ? -1 : 1;
    _apartAt = _now;
    _pokes.clear();
    _say(_pick(const [
      'rude.',
      'ow.',
      'give me a second.',
      'i felt that.',
      'my head. where is my head.',
    ]));
  }

  T _pick<T>(List<T> list) => list[_random.nextInt(list.length)];

  void _say(String line) {
    if (!mounted) return;
    _quiet?.cancel();
    _quiet = Timer(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => _line = null);
    });
    _walkTo = null;
    setState(() {
      _line = line;
      _lineOnRight = _x + _size.width / 2 <= _room.width / 2;
    });
  }

  void _remark(String line) {
    _awakeAt = _now;
    _hop(140);
    _say(line);
  }

  void _poke() {
    final slept = _pose.asleep;
    _awakeAt = _now;
    _squashSpeed += 5;
    final time = widget.clock();
    if (slept) {
      final clock = '${time.hour}:${time.minute.toString().padLeft(2, '0')}';
      _say(_night ? "it's $clock. bed?" : 'i was not sleeping.');
      return;
    }
    if (_now - _apartAt < 3) return;
    _pokes
      ..removeWhere((at) => _now - at > 2.5)
      ..add(_now);
    if (!_still && _pokes.length >= 5) return _fallApart();
    _say(_pokes.length == 4
        ? "don't."
        : _pick(const [
            'hey.',
            'cold hands.',
            'what.',
            'i am not a button.',
            'brr.',
            'no spoilers.',
            'pick me up. i dare you.',
            'nice list.',
            'one more episode?',
            'snow.',
            'i live here now.',
          ]));
  }

  void _pet(PointerHoverEvent event) {
    _petted += event.delta.distance;
    if (_petted < 260) return;
    _petted = 0;
    _awakeAt = _now;
    _happyUntil = _now + 1.8;
    _squashSpeed += 2;
  }

  void _cheer(int? episode, {required bool finished, Outfit? earned}) {
    _awakeAt = _now;
    _armsUntil = _now + (finished ? 5 : 1.1);
    if (finished) _shadesUntil = _now + 5;
    _hop(finished ? 330 : 250);
    _say(earned != null
        ? 'new: ${earned.label.toLowerCase()}. it suits me.'
        : finished
            ? _pick(const [
                'we did it. we.',
                'the end. now what.',
                'i cried. it froze.'
              ])
            : _pick([
                if (episode != null) 'episode $episode. good one?',
                'i watched too.',
                'one more?',
                'no spoilers.',
                'that one was good.',
              ]));
  }

  void _blizzard() {
    _awakeAt = _now;
    _windUntil = _now + 8;
    _armsUntil = _now + 8;
    _say('FINALLY. WEATHER.');
  }

  void _drag(DragUpdateDetails details) {
    _x += details.delta.dx;
    _vx = details.delta.dx * 60;
    _y = (_y - details.delta.dy)
        .clamp(0.0, math.max(0.0, _room.height - _size.height));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _room = box.biggest;
      _fall(0);
      return Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: 0,
          bottom: 0,
          child: AnimatedBuilder(
            animation: _frame,
            builder: (context, child) =>
                Transform.translate(offset: Offset(_x, -_y), child: child),
            child: Semantics(
              button: true,
              label: 'Snow friend',
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                onHover: _pet,
                child: GestureDetector(
                  key: const Key('snow-friend'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _poke,
                  onSecondaryTap: SnowFriend.i.changeClothes,
                  onPanStart: _still
                      ? null
                      : (_) {
                          _held = true;
                          _awakeAt = _now;
                          _vy = 0;
                          _walkTo = null;
                        },
                  onPanUpdate: _still ? null : _drag,
                  onPanEnd: _still ? null : (_) => _drop(),
                  onPanCancel: _still ? null : _drop,
                  child: RepaintBoundary(
                    child: ListenableBuilder(
                      listenable: SnowFriend.i,
                      builder: (context, _) => CustomPaint(
                        size: _size,
                        painter: SnowmanPainter(
                            pose: _pose,
                            outfit: SnowFriend.i.wears,
                            occasion: Occasion.on(widget.clock(),
                                born: SnowFriend.i.born),
                            repaint: _frame),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // No room to talk when the sidebar is folded.
        if (box.maxWidth > 150)
          Positioned(
            left: _lineOnRight ? _x + _size.width : 6,
            right: _lineOnRight ? 6 : box.maxWidth - _x,
            bottom: 20,
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: _still ? Duration.zero : HiemalMotion.standard,
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: animation,
                  alignment: _lineOnRight
                      ? Alignment.bottomLeft
                      : Alignment.bottomRight,
                  child: child,
                ),
                child: _line == null
                    ? const SizedBox.shrink()
                    : Align(
                        key: ValueKey(_line),
                        heightFactor: 1,
                        alignment: _lineOnRight
                            ? Alignment.bottomLeft
                            : Alignment.bottomRight,
                        child: _Bubble(_line!, onRight: _lineOnRight),
                      ),
              ),
            ),
          ),
      ]);
    });
  }

  void _drop() {
    if (!_held) return;
    _held = false;
    // Even from right above the floor it lands rather than stops.
    if (_y == 0) _hop(120);
    _vx = _vx.clamp(-260.0, 260.0);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text, {required this.onRight});
  final String text;
  final bool onRight;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    const round = Radius.circular(12);
    const point = Radius.circular(3);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: p.ice,
        borderRadius: BorderRadius.only(
          topLeft: round,
          topRight: round,
          bottomLeft: onRight ? point : round,
          bottomRight: onRight ? round : point,
        ),
      ),
      child: Text(text,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 12,
              height: 1.25,
              fontWeight: FontWeight.w500,
              color: p.frost)),
    );
  }
}

/// Everything it can wear, on About: earned ones to put on, the others as a
/// shape in the snow with what is left to go.
class SnowWardrobe extends StatelessWidget {
  const SnowWardrobe({super.key});

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return ListenableBuilder(
      listenable: SnowFriend.i,
      builder: (context, _) {
        final friend = SnowFriend.i;
        final quiet = TextStyle(
            fontFamily: 'Geist', fontSize: 13.5, height: 1.5, color: p.lantern);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              friend.episodes == 0
                  ? 'It lives in your sidebar. Tick off an episode and it '
                      'watches along. Right click changes its clothes.'
                  : friend.episodes == 1
                      ? 'One episode watched together.'
                      : '${friend.episodes} episodes watched together.',
              style: quiet),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, box) {
            // One row when it fits, two even ones when it does not.
            final across = box.maxWidth >= 520 ? 6 : 3;
            final width = math.min(
                116.0, (box.maxWidth - 10 * (across - 1)) / across - .01);
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final outfit in Outfit.values)
                SizedBox(width: width, child: _piece(p, outfit, friend, quiet)),
            ]);
          }),
          const SizedBox(height: 10),
          MergeSemantics(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Switch(value: friend.home, onChanged: (v) => friend.isHome = v),
              const SizedBox(width: 10),
              Text('Let it live in the sidebar', style: quiet),
            ]),
          ),
        ]);
      },
    );
  }

  Widget _piece(
      HiemalPalette p, Outfit outfit, SnowFriend friend, TextStyle quiet) {
    final owned = friend.owns(outfit);
    final on = friend.wears == outfit;
    final left = outfit.episodes - friend.episodes;
    return SizedBox(
      width: double.infinity,
      child: Semantics(
        button: owned,
        selected: on,
        child: IceSurface(
          radius: 16,
          child: Material(
            color: on ? p.ice.withValues(alpha: .1) : Colors.transparent,
            child: InkWell(
              onTap: owned ? () => friend.wear(outfit) : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
                child: Column(children: [
                  CustomPaint(
                    size: _size,
                    painter: SnowmanPainter(
                        pose: SnowPose(),
                        outfit: outfit,
                        silhouette: owned ? null : p.rime),
                  ),
                  const SizedBox(height: 10),
                  Text(owned ? outfit.label : '$left to go',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: quiet.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: owned ? p.glacier : p.flurry)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An empty page, with somebody in it.
class SnowEmpty extends StatelessWidget {
  const SnowEmpty(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ExcludeSemantics(
          child: CustomPaint(
            size: _size * 1.5,
            painter: SnowmanPainter(
                pose: SnowPose()..look = const Offset(-.6, .8),
                outfit: SnowFriend.i.wears),
          ),
        ),
        const SizedBox(height: 14),
        Text(text,
            textAlign: TextAlign.center,
            style:
                TextStyle(fontFamily: 'Geist', fontSize: 14, color: p.lantern)),
      ]),
    );
  }
}
