import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:hiemal/api/added_dates.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/util/year_recap.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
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
    final name = (await MalUser.getUserInfo(fromCache: true))?.name;
    if (name != null) added = await AddedDates.of(name, 'anime');
  } catch (e) {
    logHiemal(e);
  }
  return YearRecap.from(list.data ?? const [], year,
      added: added, picked: await YearRecap.picked(year));
}

/// A year of anime, frozen. Break it and look through what was inside.
class YearInIcePage extends StatefulWidget {
  const YearInIcePage({super.key, required this.year, this.load = loadYear});

  final int year;
  final Future<YearRecap?> Function(int year) load;

  @override
  State<YearInIcePage> createState() => _YearInIcePageState();
}

class _YearInIcePageState extends State<YearInIcePage> {
  late Future<YearRecap?> _recap = widget.load(widget.year);
  final GlobalKey _picture = GlobalKey();
  int _at = 0;
  int _direction = 1;
  bool _breaking = false;

  List<(String, Widget Function(YearRecap))> _slides(YearRecap recap) => [
        ('', (_) => _Frozen(year: widget.year, onHit: _break)),
        ('i counted twice.', (r) => _Numbers(r)),
        ('busy month, that one.', (r) => _Months(r, onOpen: _open)),
        if (recap.scored.length >= 3)
          ('good taste. mostly.', (r) => _Podium(r, onOpen: _open)),
        if (recap.disagreement != null)
          ('they are all wrong.', (r) => _Disagreement(r, onOpen: _open)),
        (
          'see you next winter.',
          (r) => _Everything(r, picture: _picture, onSave: _save, onOpen: _open)
        ),
      ];

  void _go(int to, int count) {
    if (to < 0 || to >= count || to == _at || _breaking) return;
    setState(() {
      _direction = to > _at ? 1 : -1;
      _at = to;
    });
  }

  Future<void> _break() async {
    if (_breaking) return;
    _breaking = true;
    unawaited(YearDoor.close(widget.year));
    await IceEffects.i.shatterAll(onBroken: () {
      if (mounted) setState(() => _at = 1);
    });
    _breaking = false;
  }

  void _open(RecapTitle title) => gotoPage(
      context: context,
      newPage: ContentDetailedScreen(
          category: 'anime',
          id: title.id,
          node: Node(
              id: title.id,
              title: title.title,
              mainPicture:
                  Picture(large: title.poster, medium: title.poster))));

  Future<void> _save() async {
    try {
      final box =
          _picture.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      final place = await FilePicker.platform.saveFile(
          fileName: 'hiemal-${widget.year}.png',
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
            return _show(recap);
          },
        ),
      );

  Widget _show(YearRecap recap) {
    final p = HiemalPalette.of(context);
    final slides = _slides(recap);
    final reduce = HiemalMotion.reduceMotion(context);
    void go(int to) {
      _go(to, slides.length);
      if (_at == to && slides[to].$1.isNotEmpty) {
        SnowFriend.i.say(slides[to].$1);
      }
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _at == 0 ? _break() : go(_at + 1),
        const SingleActivator(LogicalKeyboardKey.space): () =>
            _at == 0 ? _break() : go(_at + 1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(_at - 1),
      },
      child: Focus(
        autofocus: true,
        child: Column(children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: reduce ? Duration.zero : HiemalMotion.large,
              reverseDuration: reduce ? Duration.zero : HiemalMotion.fast,
              switchInCurve: HiemalMotion.emphasized,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                          begin: Offset(.05 * _direction, 0), end: Offset.zero)
                      .animate(animation),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey(_at),
                child: slides[_at].$2(recap),
              ),
            ),
          ),
          SizedBox(
            height: 56,
            child: _at == 0
                ? null
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ChromeButton(
                          icon: Icons.chevron_left,
                          label: 'Back',
                          onTap: () => go(_at - 1)),
                      const SizedBox(width: 10),
                      for (var i = 0; i < slides.length; i++)
                        AnimatedContainer(
                          duration: HiemalMotion.standard,
                          curve: HiemalMotion.emphasized,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _at ? 22 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _at ? p.ice : p.rimeStrong,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      const SizedBox(width: 10),
                      ChromeButton(
                          icon: Icons.chevron_right,
                          label: 'Next',
                          onTap: _at == slides.length - 1
                              ? null
                              : () => go(_at + 1)),
                    ],
                  ),
          ),
        ]),
      ),
    );
  }
}

TextStyle _big(BuildContext context, double size) => TextStyle(
      fontFamily: 'Poppins',
      fontSize: size,
      height: 1.12,
      fontWeight: FontWeight.w700,
      letterSpacing: -size * .035,
      color: HiemalPalette.of(context).glacier,
    );

TextStyle _small(BuildContext context, [double size = 15]) => TextStyle(
      fontFamily: 'Geist',
      fontSize: size,
      height: 1.45,
      color: HiemalPalette.of(context).lantern,
    );

class _Frozen extends StatelessWidget {
  const _Frozen({required this.year, required this.onHit});
  final int year;
  final VoidCallback onHit;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Your $year, frozen. Break it.',
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: const Key('year-frozen'),
            behavior: HitTestBehavior.opaque,
            onTap: onHit,
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Your year in ice', style: _small(context, 17)),
                FittedBox(
                  child: ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: const [0, .42, .5, .58, 1],
                      colors: [
                        for (final alpha in const [.95, .45, 1.0, .5, .2])
                          HiemalPalette.of(context)
                              .glacier
                              .withValues(alpha: alpha),
                      ],
                    ).createShader(rect),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text('$year', style: _big(context, 230)),
                    ),
                  ),
                ),
                Text('Break it.', style: _big(context, 21)),
              ]),
            ),
          ),
        ),
      );
}

/// A number that runs up to its value.
class _Count extends StatelessWidget {
  const _Count(this.value, this.unit, {this.delay = 0});
  final int value;
  final String unit;
  final double delay;

  @override
  Widget build(BuildContext context) {
    final format = NumberFormat.decimalPattern();
    return Semantics(
      label: '${format.format(value)} $unit',
      excludeSemantics: true,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: HiemalMotion.reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 1900),
          curve: Interval(delay, 1, curve: Curves.easeOutExpo),
          builder: (context, t, _) => Text(format.format((value * t).round()),
              style: _big(context, 78).copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        Text(unit, style: _small(context, 16)),
      ]),
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers(this.recap);
  final YearRecap recap;

  @override
  Widget build(BuildContext context) {
    final days = recap.hours / 24;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(
            spacing: 64,
            runSpacing: 24,
            alignment: WrapAlignment.center,
            children: [
              _Count(recap.finished,
                  recap.finished == 1 ? 'show finished' : 'shows finished'),
              _Count(recap.episodes, 'episodes', delay: .12),
              _Count(recap.hours.round(), 'hours', delay: .24),
            ],
          ),
          const SizedBox(height: 34),
          Text(
              days >= 1
                  ? 'That is ${days.toStringAsFixed(1)} days on the sofa. '
                      'Well spent.'
                  : 'A short one. Quality over quantity.',
              textAlign: TextAlign.center,
              style: _small(context, 17)),
          if (recap.unsure.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
                'Counted from the dates in your list. '
                '${recap.unsure.length} finished shows have no date to go by, '
                'so they are not in here.',
                textAlign: TextAlign.center,
                style: _small(context, 13)
                    .copyWith(color: HiemalPalette.of(context).flurry)),
          ],
        ]),
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster(this.title, {required this.onOpen, this.width});
  final RecapTitle title;
  final ValueChanged<RecapTitle> onOpen;
  final double? width;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: title.title,
        child: Semantics(
          button: true,
          label: title.title,
          child: Material(
            color: HiemalPalette.of(context).snowbank,
            borderRadius:
                BorderRadius.circular(math.min(14, (width ?? 140) * .12)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onOpen(title),
              child: title.poster == null
                  ? const Center(child: Icon(Icons.movie_outlined, size: 18))
                  : Ink.image(
                      image: CachedNetworkImageProvider(title.poster!,
                          maxWidth: ((width ?? 140) * 2).round()),
                      fit: BoxFit.cover,
                      onImageError: (_, __) {},
                    ),
            ),
          ),
        ),
      );
}

/// Every show falls on the month it was finished in and piles up.
class _Months extends StatefulWidget {
  const _Months(this.recap, {required this.onOpen});
  final YearRecap recap;
  final ValueChanged<RecapTitle> onOpen;

  @override
  State<_Months> createState() => _MonthsState();
}

class _MonthsState extends State<_Months> with SingleTickerProviderStateMixin {
  late final AnimationController _fall = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HiemalMotion.reduceMotion(context)) {
      _fall.value = 1;
    } else if (_fall.isDismissed) {
      _fall.forward();
    }
  }

  @override
  void dispose() {
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final months = List.generate(12, (_) => <RecapTitle>[]);
    for (final title in widget.recap.titles) {
      months[title.finished.month - 1].add(title);
    }
    final most = months.map((m) => m.length).reduce(math.max);
    final best = months.indexWhere((m) => m.length == most);
    final name = DateFormat.MMMM().format(DateTime(2026, best + 1));
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 0),
      child: Column(children: [
        Text('It piled up in $name', style: _big(context, 30)),
        const SizedBox(height: 4),
        Text(most == 1 ? 'One show at a time.' : '$most shows in one month.',
            style: _small(context)),
        const SizedBox(height: 18),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            const gap = 10.0;
            const label = 26.0;
            final width = math.min(104.0, (box.maxWidth - gap * 11) / 12);
            final height = width * 1.42;
            final room = box.maxHeight - label;
            // A tall pile overlaps instead of leaving the page.
            final step = most < 2
                ? height
                : math.min(height + 6, (room - height) / (most - 1));
            final left = (box.maxWidth - width * 12 - gap * 11) / 2;
            var order = 0;
            return Stack(clipBehavior: Clip.none, children: [
              for (var m = 0; m < 12; m++)
                Positioned(
                  left: left + m * (width + gap),
                  width: width,
                  bottom: 0,
                  height: label,
                  child: Center(
                    child: Text(DateFormat.MMM().format(DateTime(2026, m + 1)),
                        style: _small(context, 12.5).copyWith(
                            fontWeight: m == best ? FontWeight.w700 : null,
                            color: m == best ? p.glacier : p.flurry)),
                  ),
                ),
              for (var m = 0; m < 12; m++)
                for (final (i, title) in months[m].indexed)
                  _falling(
                    order++,
                    left: left + m * (width + gap),
                    bottom: label + i * step,
                    size: Size(width, height),
                    drop: room,
                    child: _Poster(title, onOpen: widget.onOpen, width: width),
                  ),
            ]);
          }),
        ),
      ]),
    );
  }

  Widget _falling(int order,
      {required double left,
      required double bottom,
      required Size size,
      required double drop,
      required Widget child}) {
    final start = .55 * order / widget.recap.titles.length;
    final fall = CurvedAnimation(
        parent: _fall,
        curve: Interval(start, start + .45, curve: Curves.bounceOut));
    return Positioned(
      left: left,
      bottom: bottom,
      width: size.width,
      height: size.height,
      child: AnimatedBuilder(
        animation: fall,
        builder: (context, child) => Opacity(
          opacity: _fall.value > start ? 1 : 0,
          child: Transform.translate(
              offset: Offset(0, (fall.value - 1) * drop), child: child),
        ),
        child: child,
      ),
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium(this.recap, {required this.onOpen});
  final YearRecap recap;
  final ValueChanged<RecapTitle> onOpen;

  @override
  Widget build(BuildContext context) {
    final top = recap.scored.take(3).toList();
    return LayoutBuilder(builder: (context, box) {
      final tall = (box.maxHeight - 190).clamp(150.0, 330.0);
      return Center(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Your favourites', style: _big(context, 30)),
            const SizedBox(height: 26),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // The winner stands in the middle.
                for (final (i, scale) in const [(1, .84), (0, 1.0), (2, .76)])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      width: tall * scale * .7,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                          height: tall * scale,
                          child: IceTilt(
                            child: SizedBox.expand(
                              child: _Poster(top[i],
                                  onOpen: onOpen, width: tall * scale * .7),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(top[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _small(context, 13.5).copyWith(
                                fontWeight: FontWeight.w600,
                                color: HiemalPalette.of(context).glacier)),
                        Text('${top[i].mine} out of 10',
                            style: _small(context, 12.5)),
                      ]),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      );
    });
  }
}

class _Disagreement extends StatelessWidget {
  const _Disagreement(this.recap, {required this.onOpen});
  final YearRecap recap;
  final ValueChanged<RecapTitle> onOpen;

  @override
  Widget build(BuildContext context) {
    final title = recap.disagreement!;
    final higher = title.mine > title.mean;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Wrap(
          spacing: 44,
          runSpacing: 24,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
                width: 210,
                height: 298,
                child: IceTilt(
                    child: SizedBox.expand(
                        child: _Poster(title, onOpen: onOpen, width: 210)))),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      higher
                          ? title.mean >= 7
                              ? 'You loved it. They only liked it.'
                              : 'You loved it. They did not.'
                          : title.mine >= 6
                              ? 'They loved it. You only liked it.'
                              : 'They loved it. You did not.',
                      style: _big(context, 32)),
                  const SizedBox(height: 10),
                  Text(title.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _small(context, 16)),
                  const SizedBox(height: 26),
                  _bar(context, 'You', title.mine.toDouble(), true),
                  const SizedBox(height: 12),
                  _bar(context, 'Everyone', title.mean, false),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, String who, double score, bool mine) {
    final p = HiemalPalette.of(context);
    return Row(children: [
      SizedBox(width: 76, child: Text(who, style: _small(context, 14))),
      Expanded(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: score / 10),
          duration: HiemalMotion.reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 1100),
          curve: HiemalMotion.emphasized,
          builder: (context, value, _) => ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
                value: value,
                minHeight: 12,
                color: mine ? p.ice : p.flurry,
                backgroundColor: p.drift),
          ),
        ),
      ),
      SizedBox(
        width: 52,
        child: Text(mine ? '${score.round()}' : score.toStringAsFixed(2),
            textAlign: TextAlign.end,
            style: _small(context, 15)
                .copyWith(fontWeight: FontWeight.w600, color: p.glacier)),
      ),
    ]);
  }
}

/// All of it on one picture, to keep.
class _Everything extends StatelessWidget {
  const _Everything(this.recap,
      {required this.picture, required this.onSave, required this.onOpen});
  final YearRecap recap;
  final GlobalKey picture;
  final VoidCallback onSave;
  final ValueChanged<RecapTitle> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final cast = recap.cast;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 6, 28, 0),
      child: Column(children: [
        Expanded(
          child: RepaintBoundary(
            key: picture,
            child: ColoredBox(
              color: p.frost,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('${recap.year}', style: _big(context, 34)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                            '${recap.finished} finished  ·  '
                            '${recap.episodes} episodes  ·  '
                            '${recap.hours.round()} hours',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _small(context, 14)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text('hiemal', style: _big(context, 15)),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Expanded(
                    child: LayoutBuilder(builder: (context, box) {
                      const gap = 8.0;
                      // The biggest posters that still all fit.
                      var across = 1;
                      double width;
                      do {
                        width = (box.maxWidth - gap * (across - 1)) / across;
                        final rows = (cast.length / across).ceil();
                        if (rows * (width * 1.42 + gap) - gap <=
                            box.maxHeight) {
                          break;
                        }
                        across++;
                      } while (across < 40);
                      width = math.min(width, 190) - .01;
                      return Center(
                        child: Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final title in cast)
                              SizedBox(
                                  width: width,
                                  height: width * 1.42,
                                  child: _Poster(title,
                                      onOpen: onOpen, width: width)),
                          ],
                        ),
                      );
                    }),
                  ),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
            onPressed: onSave,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Keep the picture')),
        const SizedBox(height: 6),
        Text('To see it again: Ctrl K, "my year".',
            style: _small(context, 12)
                .copyWith(color: HiemalPalette.of(context).flurry)),
      ]),
    );
  }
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
