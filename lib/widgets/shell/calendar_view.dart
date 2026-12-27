import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/api/airing.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/skeleton.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/home/anime_calendar.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/countdown.dart';
import 'package:hiemal/widgets/shell/home_hero.dart' show untilLabel;
import 'package:hiemal/widgets/shell/own_scroll.dart';
import 'package:hiemal/widgets/shell/poster_card.dart';
import 'package:hiemal/widgets/shell/sidebar.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:intl/intl.dart';

/// What the calendar shows for one week.
class CalendarWeek {
  const CalendarWeek({
    required this.start,
    required this.airings,
    required this.mine,
    this.upcoming = const [],
    this.onlyMine = false,
  });

  final DateTime start;
  final List<Airing> airings;

  /// Status of every title on the list, by id.
  final Map<int, String> mine;

  /// The next episode of everything on the list, however far ahead.
  final List<Airing> upcoming;

  /// The full schedule was out of reach; [airings] is just the list.
  final bool onlyMine;

  List<Airing> on(DateTime day, {required bool everything}) => airings
      .where((e) => DateUtils.isSameDay(e.at, day))
      .where((e) => everything || mine.containsKey(e.id))
      .toList();

  /// What follows once this week is over.
  List<Airing> get later {
    final end = dayAfter(start, 7);
    return upcoming.where((e) => !e.at.isBefore(end)).toList();
  }

  /// The soonest episode of something on the list; watching before planned.
  Airing? next(DateTime now) {
    Airing? of(bool Function(Airing) test) => [...airings, ...upcoming]
        .where((e) => e.at.isAfter(now) && test(e))
        .fold(null, (a, b) => a == null || b.at.isBefore(a.at) ? b : a);
    return of((e) => mine[e.id] == 'watching') ??
        of((e) => mine.containsKey(e.id));
  }
}

typedef CalendarLoader = Future<CalendarWeek> Function(DateTime start,
    {bool fresh});

/// The calendar on desktop. Your week side by side, with quiet days folded
/// away; or everything that airs, hour by hour.
class CalendarView extends StatefulWidget {
  const CalendarView(
      {super.key, required this.load, this.clock = DateTime.now});

  final CalendarLoader load;
  final DateTime Function() clock;

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView>
    with CalendarExport<CalendarView> {
  int _week = 0;
  int _direction = 1;
  int _day = 0;
  bool _everything = false;
  late Future<CalendarWeek> _data;

  /// The day [_data] was asked for on.
  late DateTime _asked;

  @override
  void initState() {
    super.initState();
    _load();
    WindowsDesktopHelper.focused.addListener(_back);
  }

  @override
  void dispose() {
    WindowsDesktopHelper.focused.removeListener(_back);
    super.dispose();
  }

  /// The window can sit behind others, or in the tray, for days. Coming back
  /// moves the time on, and a new day asks for a new week.
  void _back() {
    if (!mounted || !WindowsDesktopHelper.focused.value) return;
    setState(() {
      if (_asked == _today) return;
      _day = 0;
      _load();
    });
  }

  DateTime get _today => DateUtils.dateOnly(widget.clock());
  DateTime get _start => dayAfter(_today, _week * 7);

  void _load({bool fresh = false}) {
    _asked = _today;
    _data = widget.load(_start, fresh: fresh);
  }

  void _goTo(int week) => setState(() {
        _direction = week >= _week ? 1 : -1;
        _week = week;
        _day = 0;
        _load();
      });

  @override
  Widget build(BuildContext context) {
    final reduce = HiemalMotion.reduceMotion(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _bar(),
      Expanded(
        child: FutureBuilder<CalendarWeek>(
          future: _data,
          builder: (context, snap) {
            final week =
                snap.connectionState == ConnectionState.done ? snap.data : null;
            return AnimatedSwitcher(
              duration: reduce ? Duration.zero : HiemalMotion.slow,
              reverseDuration: reduce ? Duration.zero : HiemalMotion.fast,
              switchInCurve: HiemalMotion.emphasized,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                          begin: Offset(.03 * _direction, 0), end: Offset.zero)
                      .animate(animation),
                  child: child,
                ),
              ),
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, if (current != null) current],
              ),
              child: OwnScroll(
                key: ValueKey((
                  _week,
                  _everything,
                  snap.connectionState == ConnectionState.done,
                  snap.hasError
                )),
                child: snap.connectionState != ConnectionState.done
                    ? const _Loading()
                    : week == null
                        ? _failed()
                        : _page(week),
              ),
            );
          },
        ),
      ),
    ]);
  }

  // The top bar.

  Widget _bar() {
    final p = HiemalPalette.of(context);
    final end = dayAfter(_start, 6);
    final from = DateFormat.MMMd().format(_start);
    final to = _start.month == end.month
        ? DateFormat.d().format(end)
        : DateFormat.MMMd().format(end);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 16, 14),
      child: Row(children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(S.current.Calendar,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                  color: p.glacier,
                )),
          ),
        ),
        const SizedBox(width: 18),
        ChromeButton(
            icon: Icons.chevron_left,
            label: 'The week before',
            onTap: () => _goTo(_week - 1)),
        SizedBox(
          width: 118,
          child: Text('$from – $to',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.glacier,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        ChromeButton(
            icon: Icons.chevron_right,
            label: 'The week after',
            onTap: () => _goTo(_week + 1)),
        if (_week != 0)
          TextButton(onPressed: () => _goTo(0), child: const Text('Today')),
        const Spacer(),
        _Segments(
          labels: const ['My list', 'Everything'],
          selected: _everything ? 1 : 0,
          onChanged: (i) => setState(() {
            _direction = i == 1 ? 1 : -1;
            _everything = i == 1;
          }),
        ),
        const SizedBox(width: 6),
        ChromeButton(
          icon: Icons.refresh,
          label: S.current.refresh,
          onTap: () => setState(() => _load(fresh: true)),
        ),
      ]),
    );
  }

  Widget _failed() => _Message(
        title: "The schedule didn't answer",
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: () => setState(() => _load(fresh: true)),
      );

  Widget _page(CalendarWeek week) {
    final now = widget.clock();
    if (_everything) {
      if (week.onlyMine) {
        return _Message(
          title: 'Only your list this time',
          body: 'The full schedule comes from AniList, and it is not '
              'answering right now.',
          action: 'Try again',
          onAction: () => setState(() => _load(fresh: true)),
        );
      }
      return _hours(week, now);
    }
    return _myWeek(week, now);
  }

  // My week.

  Widget _myWeek(CalendarWeek week, DateTime now) {
    final days = [for (var i = 0; i < 7; i++) dayAfter(week.start, i)];
    final byDay = [for (final d in days) week.on(d, everything: false)];
    final next = _week == 0 ? week.next(now) : null;
    final later = _week == 0 ? week.later : const <Airing>[];
    if (byDay.every((e) => e.isEmpty) && later.isEmpty) {
      return _Message(
        title: 'A quiet week',
        body: 'Nothing on your list airs from '
            '${DateFormat.MMMMd().format(week.start)} on.',
        action: 'See everything that does',
        onAction: () => setState(() => _everything = true),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      children: [
        if (next != null) ...[
          _NextUp(
            airing: next,
            now: now,
            onOpen: () => _open(next),
            onRemind: () => _remind(next),
            onAired: () => setState(() {}),
          ),
          const SizedBox(height: 26),
        ],
        LayoutBuilder(builder: (context, box) {
          const gap = 14.0;
          const slim = 52.0;
          final busy = byDay.where((e) => e.isNotEmpty).length;
          final quiet = 7 - busy;
          // With only a day or two to show, a day's posters sit side by side.
          final across = busy <= 2;
          int posters(int i) =>
              across ? byDay[i].length : math.min(1, byDay[i].length);
          final count =
              [for (var i = 0; i < 7; i++) posters(i)].fold(0, (a, b) => a + b);
          final room = box.maxWidth - gap * (6 + count - busy);
          // Quiet days give their room away, up to a sensible poster, and
          // share what is left. Too narrow even so: a strip to push sideways.
          final wide =
              ((room - slim * quiet) / count).clamp(118.0, 176.0).toDouble();
          final folded =
              quiet == 0 ? 0.0 : math.max(slim, (room - wide * count) / quiet);
          final row = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                SizedBox(
                  width: byDay[i].isEmpty
                      ? folded
                      : wide * posters(i) + gap * (posters(i) - 1),
                  child: _column(days[i], byDay[i], week, now, i, wide,
                      across: across),
                ),
              ],
            ],
          );
          final total =
              wide * count + folded * quiet + gap * (6 + count - busy);
          if (total <= box.maxWidth + .5) return row;
          return SingleChildScrollView(
              primary: false, scrollDirection: Axis.horizontal, child: row);
        }),
        if (later.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text('Coming up later',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -.7,
                color: HiemalPalette.of(context).glacier,
              )),
          const SizedBox(height: 14),
          SizedBox(
            height: 128 * 1.42 + kPosterCaption,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: later.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (context, i) => SizedBox(
                width: 128,
                child: _poster(later[i], week, now, 128, dated: true),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _column(DateTime day, List<Airing> airings, CalendarWeek week,
      DateTime now, int index, double width,
      {required bool across}) {
    final today = DateUtils.isSameDay(day, now);
    if (across && airings.length > 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DayHead(day: day, today: today, quiet: false),
          const SizedBox(height: 14),
          Row(children: [
            for (final (i, airing) in airings.indexed) ...[
              if (i > 0) const SizedBox(width: 14),
              SizedBox(
                width: width,
                child: HiemalStagger(
                  index: index + i,
                  child: _poster(airing, week, now, width),
                ),
              ),
            ],
          ]),
        ],
      );
    }
    final children = <Widget>[];
    var nowShown = !today;
    for (final airing in airings) {
      if (!nowShown && airing.at.isAfter(now)) {
        nowShown = true;
        if (children.isNotEmpty) children.add(_NowLine(now));
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: HiemalStagger(
          index: index,
          child: _poster(airing, week, now, width),
        ),
      ));
    }
    if (!nowShown && children.isNotEmpty) children.add(_NowLine(now));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DayHead(day: day, today: today, quiet: airings.isEmpty),
        const SizedBox(height: 14),
        ...children,
      ],
    );
  }

  // Everything, one day at a time.

  Widget _hours(CalendarWeek week, DateTime now) {
    final p = HiemalPalette.of(context);
    final days = [for (var i = 0; i < 7; i++) dayAfter(week.start, i)];
    final airings = week.on(days[_day], everything: true);
    final today = DateUtils.isSameDay(days[_day], now);
    // Within one minute, what most people watch comes first.
    airings.sort((a, b) {
      final byTime = a.at.compareTo(b.at);
      return byTime != 0 ? byTime : b.popularity.compareTo(a.popularity);
    });
    // Today starts at now; what is already out waits at the end.
    final out = today
        ? airings.where((e) => !e.at.isAfter(now)).toList()
        : const <Airing>[];
    final latest = [...out]..sort((a, b) {
        final byTime = b.at.compareTo(a.at);
        return byTime != 0 ? byTime : b.popularity.compareTo(a.popularity);
      });
    final parts = <String, List<Airing>>{};
    for (final airing in airings.skip(out.length)) {
      final part = switch (airing.at.hour) {
        < 6 => 'Night',
        < 12 => 'Morning',
        < 18 => 'Afternoon',
        _ => 'Evening',
      };
      parts.putIfAbsent(part, () => []).add(airing);
    }
    final rows = <Widget>[
      if (today)
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: _NowLine(now, wide: true),
        ),
      for (final MapEntry(key: name, value: list) in parts.entries)
        _part(name, list, week, now, p),
      if (out.isNotEmpty) _part('Already out', latest, week, now, p),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: _DayRibbon(
          days: days,
          now: now,
          counts: [for (final d in days) week.on(d, everything: true).length],
          selected: _day,
          onChanged: (i) => setState(() => _day = i),
        ),
      ),
      Expanded(
        child: OwnScroll(
          key: ValueKey(_day),
          child: airings.isEmpty
              ? const _Message(
                  title: 'Nothing airs', body: 'Not one episode that day.')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => rows[i],
                ),
        ),
      ),
    ]);
  }

  Widget _part(String name, List<Airing> airings, CalendarWeek week,
          DateTime now, HiemalPalette p) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 19,
                fontWeight: FontWeight.w700,
                letterSpacing: -.5,
                color: p.glacier,
              )),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, box) {
            const gap = 14.0;
            final across = math.max(1, (box.maxWidth + gap) ~/ (138 + gap));
            final width = (box.maxWidth - gap * (across - 1)) / across;
            return Wrap(spacing: gap, runSpacing: gap, children: [
              for (final airing in airings)
                SizedBox(
                    // Rounding must not push the last one to the next line.
                    width: width - .01,
                    child: _poster(airing, week, now, width)),
            ]);
          }),
        ]),
      );

  // One episode.

  void _open(Airing airing) => gotoPage(
      context: context,
      newPage: ContentDetailedScreen(
          category: 'anime', id: airing.id, node: airing.node));

  void _remind(Airing airing) => addToCalendar(SchduledNode(
        airing.at.weekday,
        ScheduleData(
            timestamp: airing.at.millisecondsSinceEpoch ~/ 1000,
            episode: airing.episode),
        airing.node..numEpisodes = airing.total,
      ));

  Widget _poster(Airing airing, CalendarWeek week, DateTime now, double width,
      {bool dated = false}) {
    final p = HiemalPalette.of(context);
    final aired = !airing.at.isAfter(now);
    final soon = !aired && airing.at.difference(now).inHours < 24;
    final show =
        WatchingNow.i.entries.where((e) => e.id == airing.id).firstOrNull;
    // Out, and the next one to watch: it can be ticked off here.
    final up = (show?.episodes ?? 0) + 1;
    final last = airing.episode;
    final canTick = aired &&
        show != null &&
        last != null &&
        up >= (airing.from ?? last) &&
        up <= last;
    final mine = week.mine[airing.id];
    return AnimatedOpacity(
      duration: HiemalMotion.standard,
      opacity: aired && !canTick ? .5 : 1,
      child: SizedBox(
        height: width * 1.42 + kPosterCaption,
        child: PosterCard(
          title: airing.title,
          meta: [
            if (dated)
              DateFormat.E().format(airing.at)
            else
              DateFormat.Hm().format(airing.at),
            if (airing.episodeLabel.isNotEmpty) airing.episodeLabel,
          ].join('  ·  '),
          actionIcon: canTick ? Icons.check : Icons.add_alert_outlined,
          editLabel: canTick
              ? 'Watched episode $up'
              : S.current.Add_To_Calendar_Prompt,
          onEdit: canTick
              ? () => stepWithNotice(show)
                  .then((_) => mounted ? setState(() {}) : null)
              : aired
                  ? null
                  : () => _remind(airing),
          art: HiemalHover(
            child: InkWell(
              onTap: () => _open(airing),
              child: SizedBox.expand(
                child: airing.picture == null
                    ? const Icon(Icons.movie_outlined)
                    : CachedNetworkImage(
                        imageUrl: airing.picture!,
                        fit: BoxFit.cover,
                        memCacheWidth: decodeWidthFor(context, width: width),
                        placeholder: (_, __) => const SizedBox.shrink(),
                        errorWidget: (_, __, ___) =>
                            const Icon(Icons.movie_outlined),
                      ),
              ),
            ),
          ),
          overlays: [
            Positioned(
              left: 8,
              top: 8,
              child: IgnorePointer(
                child: _Tag(
                  dated
                      ? DateFormat.MMMd().format(airing.at)
                      : canTick
                          ? 'Out now'
                          : aired
                              ? 'Aired'
                              : untilLabel(airing.at, now),
                  bright: soon || canTick,
                ),
              ),
            ),
            if (_everything && mine != null)
              Positioned(
                right: 8,
                top: 8,
                child: Tooltip(
                  message: mine == 'watching'
                      ? 'You are watching it'
                      : 'You plan to watch it',
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration:
                        BoxDecoration(color: p.ice, shape: BoxShape.circle),
                    child: Icon(
                        mine == 'watching'
                            ? Icons.play_arrow_rounded
                            : Icons.bookmark_rounded,
                        size: 13,
                        color: p.frost),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.bright});
  final String text;
  final bool bright;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: bright ? Colors.white : const Color(0xCC000000),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(text,
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: bright ? Colors.black : Colors.white,
            )),
      );
}

/// Where the day is right now.
class _NowLine extends StatelessWidget {
  const _NowLine(this.now, {this.wide = false});
  final DateTime now;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final time = Text(DateFormat.Hm().format(now),
        style: TextStyle(
            fontFamily: 'Geist',
            fontSize: wide ? 17 : 11.5,
            fontWeight: FontWeight.w700,
            color: p.ice,
            fontFeatures: const [FontFeature.tabularFigures()]));
    return Padding(
      padding: EdgeInsets.only(bottom: wide ? 0 : 14),
      child: Row(children: [
        if (wide)
          SizedBox(width: 64, child: time)
        else ...[
          time,
          const SizedBox(width: 6),
        ],
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: p.ice,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: p.ice.withValues(alpha: .7), blurRadius: 10),
            ],
          ),
        ),
        Expanded(
          child: Container(
            height: 1.5,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                p.ice,
                p.ice.withValues(alpha: wide ? .05 : .2),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _DayHead extends StatelessWidget {
  const _DayHead({required this.day, required this.today, required this.quiet});
  final DateTime day;
  final bool today;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Semantics(
      label: '${DateFormat.MMMMEEEEd().format(day)}'
          '${quiet ? ', nothing airs' : ''}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(DateFormat.E().format(day),
              style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: today ? p.glacier : p.flurry)),
          const SizedBox(height: 4),
          Container(
            width: 40,
            height: 40,
            alignment: today ? Alignment.center : Alignment.centerLeft,
            decoration: today
                ? BoxDecoration(color: p.ice, shape: BoxShape.circle)
                : null,
            child: Text('${day.day}',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: today ? 19 : 26,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                  color: today
                      ? p.frost
                      : quiet
                          ? p.rimeStrong
                          : p.glacier,
                )),
          ),
        ],
      ),
    );
  }
}

/// Seven days to pick from, with how much airs on each.
class _DayRibbon extends StatelessWidget {
  const _DayRibbon({
    required this.days,
    required this.now,
    required this.counts,
    required this.selected,
    required this.onChanged,
  });

  final List<DateTime> days;
  final DateTime now;
  final List<int> counts;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    final most = counts.fold(1, math.max);
    return IceSurface(
      radius: 16,
      child: SizedBox(
        height: 78,
        child: LayoutBuilder(builder: (context, box) {
          final slot = box.maxWidth / 7;
          return Stack(children: [
            AnimatedPositioned(
              duration: reduce ? Duration.zero : HiemalMotion.slow,
              curve: HiemalMotion.emphasized,
              left: slot * selected + 5,
              width: slot - 10,
              top: 5,
              bottom: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: p.ice, borderRadius: BorderRadius.circular(12)),
              ),
            ),
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    label: '${DateFormat.MMMMEEEEd().format(days[i])}, '
                        '${counts[i]} episodes',
                    excludeSemantics: true,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => onChanged(i),
                        borderRadius: BorderRadius.circular(12),
                        child: _day(p, i, most),
                      ),
                    ),
                  ),
                ),
            ]),
          ]);
        }),
      ),
    );
  }

  Widget _day(HiemalPalette p, int i, int most) {
    final on = i == selected;
    final ink = on ? p.frost : p.glacier;
    final quiet = on ? p.frost.withValues(alpha: .65) : p.flurry;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      AnimatedDefaultTextStyle(
        duration: HiemalMotion.standard,
        style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: quiet),
        child: Text(DateUtils.isSameDay(days[i], now)
            ? 'Today'
            : DateFormat.E().format(days[i])),
      ),
      AnimatedDefaultTextStyle(
        duration: HiemalMotion.standard,
        style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 20,
            height: 1.3,
            fontWeight: FontWeight.w700,
            letterSpacing: -.6,
            color: ink),
        child: Text('${days[i].day}'),
      ),
      const SizedBox(height: 3),
      // How full the day is, next to the fullest one.
      AnimatedContainer(
        duration: HiemalMotion.slow,
        curve: HiemalMotion.emphasized,
        width: 6 + 26 * counts[i] / most,
        height: 3,
        decoration: BoxDecoration(
            color: counts[i] == 0 ? Colors.transparent : quiet,
            borderRadius: BorderRadius.circular(2)),
      ),
    ]);
  }
}

class _Segments extends StatelessWidget {
  const _Segments(
      {required this.labels, required this.selected, required this.onChanged});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    const width = 92.0;
    return Container(
      height: 34,
      width: width * labels.length + 6,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.drift,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.rime),
      ),
      child: Stack(children: [
        AnimatedPositioned(
          duration: HiemalMotion.reduceMotion(context)
              ? Duration.zero
              : HiemalMotion.standard,
          curve: HiemalMotion.emphasized,
          left: width * selected,
          width: width,
          top: 0,
          bottom: 0,
          child: DecoratedBox(
              decoration: BoxDecoration(
                  color: p.rime, borderRadius: BorderRadius.circular(8))),
        ),
        Row(children: [
          for (final (i, label) in labels.indexed)
            Semantics(
              selected: i == selected,
              child: InkWell(
                onTap: () => onChanged(i),
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: width,
                  height: 30,
                  child: Center(
                    child: Text(label,
                        style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: i == selected ? p.glacier : p.flurry)),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

/// The next episode on your list, on its own artwork, counting down.
class _NextUp extends StatelessWidget {
  const _NextUp({
    required this.airing,
    required this.now,
    required this.onOpen,
    required this.onRemind,
    required this.onAired,
  });

  final Airing airing;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onRemind;
  final VoidCallback onAired;

  String get _when {
    final day = DateUtils.dateOnly(airing.at);
    final time = DateFormat.Hm().format(airing.at);
    if (DateUtils.isSameDay(day, now)) return 'Today at $time';
    if (DateUtils.isSameDay(day, dayAfter(now, 1))) return 'Tomorrow at $time';
    final far = !day.isBefore(dayAfter(now, 7));
    return far
        ? '${DateFormat.MMMMEEEEd().format(day)} at $time'
        : '${DateFormat.EEEE().format(day)} at $time';
  }

  @override
  Widget build(BuildContext context) {
    final art = airing.banner ?? airing.picture;
    const quiet = Color(0xCCFFFFFF);
    return SizedBox(
      height: 236,
      child: IceSurface(
        child: Stack(fit: StackFit.expand, children: [
          if (art == null)
            const ColoredBox(color: Color(0xFF101010))
          else if (airing.banner != null)
            CachedNetworkImage(
                imageUrl: art,
                fit: BoxFit.cover,
                fadeInDuration: HiemalMotion.large,
                errorWidget: (_, __, ___) =>
                    const ColoredBox(color: Color(0xFF101010)))
          else
            RepaintBoundary(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                    sigmaX: 40, sigmaY: 40, tileMode: TileMode.mirror),
                child: CachedNetworkImage(
                    imageUrl: art, memCacheWidth: 200, fit: BoxFit.cover),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                stops: [0, .5, 1],
                colors: [
                  Color(0xF0000000),
                  Color(0xA6000000),
                  Color(0x33000000)
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(26),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        _when,
                        if (airing.episodeLabel.isNotEmpty) airing.episodeLabel,
                      ].join('  ·  '),
                      style: const TextStyle(
                          fontFamily: 'Geist', fontSize: 14, color: quiet),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      airing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 27,
                        height: 1.18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.8,
                        color: Colors.white,
                      ),
                    ),
                    const Spacer(),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Countdown(to: airing.at, onDone: onAired),
                            const SizedBox(width: 30),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: OutlinedButton.icon(
                                onPressed: onRemind,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: const Color(0x1FFFFFFF),
                                  side: const BorderSide(
                                      color: Color(0x33FFFFFF)),
                                  minimumSize: const Size(0, 38),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11)),
                                ),
                                icon: const Icon(Icons.add_alert_outlined,
                                    size: 16),
                                label: const Text('Remind me'),
                              ),
                            ),
                          ]),
                    ),
                  ],
                ),
              ),
              if (airing.picture != null) ...[
                const SizedBox(width: 24),
                IceTilt(
                  child: Semantics(
                    button: true,
                    label: 'Open ${airing.title}',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: onOpen,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            borderRadius: HiemalShape.poster,
                            boxShadow: [
                              BoxShadow(
                                  color: Color(0x99000000),
                                  blurRadius: 32,
                                  offset: Offset(0, 14)),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: HiemalShape.poster,
                            child: CachedNetworkImage(
                                imageUrl: airing.picture!,
                                width: 128,
                                height: 184,
                                memCacheWidth: 384,
                                fit: BoxFit.cover),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(
      {required this.title, required this.body, this.action, this.onAction});
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(title,
            style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -.5,
                color: p.glacier)),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Text(body,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  height: 1.45,
                  color: p.lantern)),
        ),
        if (action != null) ...[
          const SizedBox(height: 18),
          FilledButton(onPressed: onAction, child: Text(action!)),
        ],
      ]),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => HiemalSkeletonShimmer(
        ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          children: [
            const HiemalSkeletonBox(
                height: 236, radius: HiemalShape.radiusCard),
            const SizedBox(height: 26),
            Row(children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HiemalSkeletonLine(width: 34, height: 40),
                        SizedBox(height: 14),
                        HiemalSkeletonBox(
                            height: 230, radius: HiemalShape.radiusPoster),
                      ]),
                ),
              ],
            ]),
          ],
        ),
      );
}
