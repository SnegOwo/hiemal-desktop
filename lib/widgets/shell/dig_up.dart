import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

/// A show from the plan-to-watch list, waiting in the ice.
class Buried {
  const Buried({
    required this.node,
    this.episodes,
    this.kind,
    this.score,
    this.year,
    this.genres = const [],
  });

  final Node node;
  final int? episodes;
  final String? kind;
  final double? score;
  final int? year;
  final List<String> genres;

  String get facts => [
        if (kind == 'movie')
          'Film'
        else if (episodes != null && episodes! > 0)
          episodes == 1 ? '1 episode' : '$episodes episodes',
        if (year != null) '$year',
        if (score != null && score! > 0) '★ ${score!.toStringAsFixed(2)}',
      ].join('  ·  ');
}

/// How much evening there is.
enum Appetite {
  anything('Anything'),
  short('Short'),
  long('Long'),
  film('Film');

  const Appetite(this.label);
  final String label;

  bool takes(Buried show) {
    final episodes = show.episodes ?? 0;
    return switch (this) {
      anything => true,
      film => show.kind == 'movie',
      short => show.kind != 'movie' && episodes > 0 && episodes <= 13,
      long => show.kind != 'movie' && episodes > 13,
    };
  }
}

/// Everything planned that can be watched today.
Future<List<Buried>> loadBuried() async {
  await LocalProfileService.i.load();
  final found = <int, Buried>{};
  for (final entry in LocalProfileService.i.entriesByStatus('plan_to_watch')) {
    final id = int.tryParse('${entry['id']}');
    if (id == null || entry['category'] == 'manga') continue;
    final picture = entry['picture'];
    found[id] = Buried(
      node: Node(
        id: id,
        title: '${entry['title'] ?? 'entry #$id'}',
        mainPicture:
            picture is String ? Picture(large: picture, medium: picture) : null,
      ),
      episodes: knownTotalEpisodes(entry),
    );
  }
  if (malLibraryActive) {
    final result = await MalUser.getMyContentList(
        category: 'anime',
        status: 'plan_to_watch',
        limit: 1000,
        fromCache: true);
    for (final item in result.data ?? const <BaseNode>[]) {
      final node = item.content;
      final id = node?.id;
      if (node == null || id == null) continue;
      final detail = node is AnimeDetailed ? node : null;
      if ((detail?.status ?? node.status) == 'not_yet_aired') continue;
      found[id] = Buried(
        node: node,
        episodes: node.numEpisodes,
        kind: detail?.mediaType,
        score: detail?.mean,
        year: detail?.startDate?.year,
        genres: [
          for (final genre in detail?.genres ?? const <MalGenre>[])
            if (genre.name != null) genre.name!,
        ],
      );
    }
  }
  // The list may come from the cache: leave out what has begun since.
  for (final entry in WatchingNow.i.entries) {
    found.remove(entry.id);
  }
  return found.values.toList();
}

/// "What do I watch tonight?" Something you planned is frozen in a block.
/// Three hits and it is out.
class DigUpPage extends StatefulWidget {
  const DigUpPage({super.key, this.load = loadBuried, this.random});

  final Future<List<Buried>> Function() load;
  final math.Random? random;

  @override
  State<DigUpPage> createState() => _DigUpPageState();
}

class _DigUpPageState extends State<DigUpPage> with TickerProviderStateMixin {
  static const int _toughness = 3;

  /// As big as leaves the buttons on screen.
  Size _block = const Size(244, 348);

  late final math.Random _random = widget.random ?? math.Random();
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 420));
  late final AnimationController _fall = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300));
  late final AnimationController _drop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 620));
  final GlobalKey _ice = GlobalKey();

  List<Buried>? _all;
  bool _failed = false;
  Appetite _appetite = Appetite.anything;

  /// Shuffled, so nothing comes twice before everything came once.
  List<Buried> _deck = [];
  Buried? _show;

  final List<(List<CrackLine>, Offset)> _cracks = [];
  bool _open = false;
  bool _breaking = false;
  ui.Image? _picture;
  List<List<Offset>> _shards = const [];
  Offset _origin = Offset.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final height =
        (MediaQuery.sizeOf(context).height - 345).clamp(230.0, 380.0);
    _block = Size(height * .7, height);
  }

  @override
  void dispose() {
    _shake.dispose();
    _fall.dispose();
    _drop.dispose();
    _picture?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final all = await widget.load();
      if (!mounted) return;
      setState(() => _all = all);
      _next();
    } catch (e) {
      logHiemal(e);
      if (mounted) setState(() => _failed = true);
    }
  }

  List<Buried> get _pool => (_all ?? const []).where(_appetite.takes).toList();

  void _choose(Appetite appetite) {
    if (_appetite == appetite || _breaking) return;
    setState(() {
      _appetite = appetite;
      _deck = [];
    });
    _next();
  }

  /// Puts another one in the ice.
  void _next() {
    if (_deck.isEmpty) {
      _deck = _pool..shuffle(_random);
      // Not the same one twice in a row over a reshuffle.
      if (_deck.length > 1 && _deck.last == _show) {
        _deck.insert(0, _deck.removeLast());
      }
    }
    setState(() {
      _show = _deck.isEmpty ? null : _deck.removeLast();
      _cracks.clear();
      _open = _breaking = false;
      _picture?.dispose();
      _picture = null;
    });
    _fall.value = 0;
    if (HiemalMotion.reduceMotion(context)) {
      _drop.value = 1;
    } else {
      _drop.forward(from: 0);
    }
    final upcoming = _deck.isEmpty ? null : _deck.last.node.mainPicture?.large;
    if (upcoming != null) {
      unawaited(precacheImage(
          // The size it is shown at, so it is not decoded twice.
          ResizeImage.resizeIfNeeded(
              730, null, CachedNetworkImageProvider(upcoming)),
          context,
          onError: (_, __) {}));
    }
  }

  void _hit([Offset? at]) {
    if (_open || _breaking || _show == null) return;
    if (HiemalMotion.reduceMotion(context)) {
      setState(() => _open = true);
      return;
    }
    if (_drop.isAnimating) return;
    final spot = at ??
        Offset(_block.width * (.3 + _random.nextDouble() * .4),
            _block.height * (.3 + _random.nextDouble() * .4));
    setState(
        () => _cracks.add((crackLines(spot, _random.nextInt(1 << 20)), spot)));
    _shake.forward(from: 0);
    SnowFriend.i.say(switch (_cracks.length) {
      1 => 'hit it again.',
      2 => 'almost.',
      _ => 'oh. that one.',
    });
    if (_cracks.length >= _toughness) unawaited(_break(spot));
  }

  Future<void> _break(Offset at) async {
    _breaking = true;
    await Future<void>.delayed(const Duration(milliseconds: 170));
    if (!mounted) return;
    ui.Image? picture;
    try {
      final box =
          _ice.currentContext!.findRenderObject() as RenderRepaintBoundary;
      picture =
          await box.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (e) {
      debugPrint('dig up: no picture to break: $e');
    }
    if (!mounted) {
      picture?.dispose();
      return;
    }
    setState(() {
      _picture = picture;
      _origin = at;
      _shards = iceShards(_block, at, _random.nextInt(1 << 20));
      _open = true;
      _breaking = false;
    });
    if (picture == null) return;
    await _fall.forward(from: 0).orCancel.catchError((_) {});
    if (!mounted || _picture != picture) return;
    setState(() => _picture = null);
    picture.dispose();
  }

  void _openShow() {
    final node = _show?.node;
    if (node == null) return;
    gotoPage(
        context: context,
        newPage:
            ContentDetailedScreen(category: 'anime', id: node.id, node: node));
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): () =>
              _open ? _next() : _hit(),
          const SingleActivator(LogicalKeyboardKey.enter): () =>
              _open ? _openShow() : _hit(),
        },
        child: Focus(
          autofocus: true,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Dig one up',
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.1,
                        color: p.glacier)),
                const SizedBox(height: 4),
                Text(_subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: 'Geist', fontSize: 14, color: p.lantern)),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final appetite in Appetite.values)
                      _Choice(
                        label: appetite.label,
                        selected: appetite == _appetite,
                        onTap: _all == null ? null : () => _choose(appetite),
                      ),
                  ],
                ),
                const SizedBox(height: 26),
                _stage(p),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  String get _subtitle {
    if (_failed) return "Your list didn't answer.";
    if (_all == null) return 'Looking under the snow…';
    final count = _pool.length;
    if (count == 0) return 'Nothing like that in your plan to watch.';
    return count == 1
        ? 'One show you planned is still in there.'
        : '$count shows you planned are still in there.';
  }

  Widget _stage(HiemalPalette p) {
    final show = _show;
    if (_failed) {
      return FilledButton(onPressed: _load, child: const Text('Try again'));
    }
    if (_all == null) {
      return const SizedBox(
          height: 460, child: Center(child: CircularProgressIndicator()));
    }
    if (show == null) {
      return const SizedBox(
          height: 460, child: Center(child: SnowEmpty('all dug up.')));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AnimatedBuilder(
        animation: Listenable.merge([_shake, _drop]),
        builder: (context, child) {
          final t = _shake.value;
          final shake = math.sin(t * math.pi * 7) * (1 - t) * 7;
          // Comes down like something heavy.
          final d = Curves.bounceOut.transform(_drop.value);
          return Opacity(
            opacity: (_drop.value * 4).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(shake, (d - 1) * 130),
              child: Transform.rotate(angle: shake * .0035, child: child),
            ),
          );
        },
        child: SizedBox.fromSize(
          size: _block,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: _open ? _revealed(show) : _frozen(show, p)),
            if (_picture case final picture?)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: IceShardPainter(
                      fall: _fall,
                      picture: picture,
                      shards: _shards,
                      origin: _origin,
                      pixelRatio: MediaQuery.devicePixelRatioOf(context),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 20),
      // The same height frozen or not: the block must not jump when it opens.
      Container(
        constraints: const BoxConstraints(minHeight: 134, maxWidth: 460),
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: HiemalMotion.reduceMotion(context)
              ? Duration.zero
              : HiemalMotion.large,
          switchInCurve: HiemalMotion.emphasized,
          child: _open ? _about(show, p) : _hint(p),
        ),
      ),
    ]);
  }

  Widget _hint(HiemalPalette p) => Padding(
        key: ValueKey(('hint', _cracks.length)),
        padding: EdgeInsets.zero,
        child: Text(
          switch (_cracks.length) {
            0 => 'Hit it.',
            1 => 'Harder.',
            2 => 'One more.',
            _ => '',
          },
          style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
              color: p.glacier),
        ),
      );

  Widget _about(Buried show, HiemalPalette p) => Column(
        key: ValueKey(show.node.id),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(show.node.title ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 19,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                  color: p.glacier)),
          const SizedBox(height: 5),
          Text(
              [
                if (show.facts.isNotEmpty) show.facts,
                if (show.genres.isNotEmpty) show.genres.take(3).join(', '),
              ].join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontFamily: 'Geist', fontSize: 13, color: p.lantern)),
          const SizedBox(height: 14),
          Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                FilledButton(
                    onPressed: _openShow, child: const Text("That's the one")),
                OutlinedButton(
                    onPressed: _next, child: const Text('Bury it, next')),
              ]),
        ],
      );

  Widget _poster(Buried show, {int? decode}) {
    final url = show.node.mainPicture?.large ?? show.node.mainPicture?.medium;
    if (url == null) {
      return const ColoredBox(
          color: Color(0xFF1B1B1B),
          child: Center(
              child: Icon(Icons.movie_outlined, color: Color(0x99FFFFFF))));
    }
    return CachedNetworkImage(
        imageUrl: url,
        memCacheWidth: decode,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) =>
            const ColoredBox(color: Color(0xFF1B1B1B)));
  }

  Widget _revealed(Buried show) {
    final card = Semantics(
      button: true,
      label: 'Open ${show.node.title}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _openShow,
          child: ClipRRect(
              borderRadius: HiemalShape.poster,
              child: SizedBox.expand(child: _poster(show, decode: 730))),
        ),
      ),
    );
    if (HiemalMotion.reduceMotion(context)) return card;
    return TweenAnimationBuilder<double>(
      key: ValueKey(show.node.id),
      tween: Tween(begin: .86, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: IceTilt(child: card),
    );
  }

  Widget _frozen(Buried show, HiemalPalette p) => Semantics(
        button: true,
        label: 'A block of ice with a show in it. Hit it.',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: const Key('dig-block'),
            onTapDown: (details) => _hit(details.localPosition),
            child: RepaintBoundary(
              key: _ice,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: Stack(fit: StackFit.expand, children: [
                  // Enough colour to be curious, not enough to tell.
                  ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                        sigmaX: 22, sigmaY: 22, tileMode: TileMode.mirror),
                    child: _poster(show, decode: 120),
                  ),
                  CustomPaint(
                      painter: _BlockPainter([
                    for (final (lines, _) in _cracks) ...lines,
                  ], _cracks.length)),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// The ice around it: cold light from above, bevelled edges, trapped air,
/// and every crack so far.
class _BlockPainter extends CustomPainter {
  const _BlockPainter(this.cracks, this.hits);
  final List<CrackLine> cracks;
  final int hits;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0, .32, .5, 1],
            colors: [
              Color(0x8CFFFFFF),
              Color(0x24FFFFFF),
              Color(0x4DFFFFFF),
              Color(0x99000000),
            ],
          ).createShader(rect));
    // One broad reflection across the face.
    canvas.drawPath(
        Path()
          ..moveTo(size.width * .08, size.height)
          ..lineTo(size.width * .62, 0)
          ..lineTo(size.width * .86, 0)
          ..lineTo(size.width * .32, size.height)
          ..close(),
        Paint()..color = const Color(0x17FFFFFF));
    final air = math.Random(11);
    for (var i = 0; i < 34; i++) {
      final at = Offset(air.nextDouble() * size.width,
          (.15 + air.nextDouble() * .85) * size.height);
      canvas.drawCircle(
          at,
          .6 + air.nextDouble() * 2.1,
          Paint()
            ..color =
                Color.fromRGBO(255, 255, 255, .2 + air.nextDouble() * .3));
    }
    final edge = RRect.fromRectAndRadius(rect, const Radius.circular(26));
    canvas.drawRRect(
        edge.deflate(5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..color = const Color(0x1FFFFFFF));
    canvas.drawRRect(
        edge.deflate(.75),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xA6FFFFFF));

    final depth = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = const Color(0x73000000);
    final light = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4
      ..color = const Color(0xE6FFFFFF);
    for (final line in cracks) {
      final path = Path()..addPolygon(line, false);
      canvas.drawPath(path.shift(const Offset(1, 1.5)), depth);
      canvas.drawPath(path, light);
    }
  }

  @override
  bool shouldRepaint(_BlockPainter old) => old.hits != hits;
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: AnimatedContainer(
            duration: HiemalMotion.standard,
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(
              color: selected ? p.ice : p.drift,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: selected ? p.ice : p.rime),
            ),
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected ? p.frost : p.glacier)),
            ),
          ),
        ),
      ),
    );
  }
}
