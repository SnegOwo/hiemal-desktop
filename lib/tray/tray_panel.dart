import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/widgets/hiemal/hiemal_logo.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/shell/home_hero.dart' show untilLabel;
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/shell/sidebar.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:line_icons/line_icons.dart';

/// What the tray icon opens: the show you are on, big, with the next episode
/// under your thumb; the others below it; and a way into the app.
class TrayPanel extends StatefulWidget {
  const TrayPanel({super.key});

  static const double width = 372;
  static const double _header = 52;
  static const double _hero = 196;
  static const double _row = 60;
  static const double _footer = 66;
  static const double _note = 56;
  static const int _maxRows = 4;

  /// Tall enough for what there is to show, and no taller.
  static Size sizeFor(int shows, {bool note = false}) {
    final rows = (shows - 1).clamp(0, _maxRows);
    return Size(
      width,
      _header +
          _hero +
          (rows == 0 ? 0 : rows * _row + 12) +
          _footer +
          (note ? _note : 0),
    );
  }

  @override
  State<TrayPanel> createState() => _TrayPanelState();
}

class _TrayPanelState extends State<TrayPanel> {
  DateTime? _scheduleDay;
  late Future<Map<int, ScheduleData>> _kept;

  /// Asked for once a day, not once per launch.
  Future<Map<int, ScheduleData>> get _schedule {
    final today = DateUtils.dateOnly(DateTime.now());
    if (_scheduleDay != today) {
      _scheduleDay = today;
      _kept = HiemalApi.i.scheduleForMalIds;
    }
    return _kept;
  }

  /// The show whose last click can still be taken back.
  WatchEntry? _undo;
  String? _failed;
  Timer? _noticeTimer;

  @override
  void dispose() {
    _noticeTimer?.cancel();
    super.dispose();
  }

  void _notice({WatchEntry? undo, String? failed}) {
    _noticeTimer?.cancel();
    setState(() {
      _undo = undo;
      _failed = failed;
    });
    _noticeTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) {
        setState(() {
          _undo = null;
          _failed = null;
        });
      }
    });
  }

  Future<void> _watched(WatchEntry show) async {
    _notice(undo: show);
    final saved = await WatchingNow.i.step(show);
    if (saved) {
      SnowFriend.i.watched(show.episodes, finished: show.atCap);
    }
    if (!mounted || saved) return;
    _notice(failed: "Couldn't save that episode.");
  }

  void _takeBack(WatchEntry show) {
    _notice();
    unawaited(WatchingNow.i.step(show, -1));
    SnowFriend.i.unwatched();
  }

  Future<void> _open(int page) async {
    await WindowsDesktopHelper.showFull();
    ShellController.i.select(page);
  }

  Future<void> _openShow(WatchEntry show) async {
    await WindowsDesktopHelper.showFull();
    final nav = MyApp.navigatorKey.currentContext;
    if (nav != null && nav.mounted) openWatchEntry(nav, show);
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            unawaited(WindowsDesktopHelper.hideToTray()),
      },
      child: FocusScope(
        autofocus: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(palette.drift, palette.snowbank, .3)!,
                palette.frost,
              ],
            ),
          ),
          child: ListenableBuilder(
            listenable: WatchingNow.i,
            builder: (context, _) {
              final shows = WatchingNow.i.entries;
              return FutureBuilder<Map<int, ScheduleData>>(
                future: _schedule,
                builder: (context, snap) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(palette),
                    if (WindowsDesktopHelper.explainTray) _note(palette),
                    if (shows.isEmpty)
                      Expanded(child: _nothing(palette))
                    else ...[
                      SizedBox(
                        height: TrayPanel._hero,
                        child: _Hero(
                          show: shows.first,
                          meta: _meta(shows.first, snap.data),
                          undo: _undo == shows.first
                              ? () => _takeBack(shows.first)
                              : null,
                          onWatched: () => _watched(shows.first),
                          onOpen: () => _openShow(shows.first),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                          itemExtent: TrayPanel._row,
                          itemCount: shows.length - 1,
                          itemBuilder: (context, i) {
                            final show = shows[i + 1];
                            return HiemalStagger(
                              index: i,
                              child: _Row(
                                show: show,
                                meta: _meta(show, snap.data),
                                undo: _undo == show
                                    ? () => _takeBack(show)
                                    : null,
                                onWatched: () => _watched(show),
                                onOpen: () => _openShow(show),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    if (_failed != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                        child: Text(_failed!, style: _text(palette, 12)),
                      ),
                    _footer(palette),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  String _meta(WatchEntry show, Map<int, ScheduleData>? schedule) {
    final next = schedule?[show.id];
    final stamp = next?.timestamp;
    if (stamp == null) return episodeLabel(show);
    final at = DateTime.fromMillisecondsSinceEpoch(stamp * 1000);
    final now = DateTime.now();
    if (!at.isAfter(now)) return episodeLabel(show);
    return '${episodeLabel(show)}  ·  next ${untilLabel(at, now)}';
  }

  Widget _header(HiemalPalette palette) => SizedBox(
        height: TrayPanel._header,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 10, 0),
          child: Row(children: [
            const HiemalLogo(size: 18),
            const SizedBox(width: 9),
            Text('hiemal',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                  color: palette.glacier,
                )),
            const Spacer(),
            TextButton(
              onPressed: () => unawaited(WindowsDesktopHelper.showFull()),
              style: TextButton.styleFrom(
                foregroundColor: palette.lantern,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Open', style: _text(palette, 12.5)),
                const SizedBox(width: 5),
                const Icon(Icons.open_in_full, size: 12),
              ]),
            ),
          ]),
        ),
      );

  /// Shown once, the first time closing the window left Hiemal running.
  Widget _note(HiemalPalette palette) => SizedBox(
        height: TrayPanel._note,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Text(
            'Hiemal stays down here when you close it. '
            'Right-click the icon to quit.',
            style: _text(palette, 12.5).copyWith(height: 1.4),
          ),
        ),
      );

  Widget _nothing(HiemalPalette palette) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!WatchingNow.i.loaded)
            Text('One moment', style: _text(palette, 15))
          else ...[
            const SnowEmpty(
                'Nothing in progress.\nStart something and it shows up here.'),
            FilledButton(
              onPressed: () => _open(exploreIndex),
              child: const Text('Find something to watch'),
            ),
          ],
        ]),
      );

  Widget _footer(HiemalPalette palette) {
    final items = [
      SidebarItem(homeIndex, S.current.Home, LineIcons.home),
      SidebarItem(userIndex, S.current.List, LineIcons.list),
      SidebarItem(calendarIndex, S.current.Calendar, LineIcons.calendar),
      SidebarItem(searchIndex, S.current.Search, LineIcons.search),
    ];
    return Container(
      height: TrayPanel._footer,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border:
            Border(top: BorderSide(color: palette.ice.withValues(alpha: .08))),
      ),
      child: Row(children: [
        for (final item in items)
          Expanded(
            child: HiemalPressScale(
              child: InkWell(
                onTap: () => _open(item.index),
                borderRadius: BorderRadius.circular(10),
                hoverColor: palette.ice.withValues(alpha: .06),
                child: SizedBox(
                  height: 50,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(item.icon, size: 18, color: palette.glacier),
                      const SizedBox(height: 4),
                      Text(item.label, style: _text(palette, 11)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

TextStyle _text(HiemalPalette palette, double size) => TextStyle(
      fontFamily: 'Geist',
      fontSize: size,
      fontWeight: FontWeight.w500,
      color: palette.lantern,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

class _Art extends StatelessWidget {
  const _Art(this.url, {required this.decodeWidth});
  final String? url;
  final int decodeWidth;

  @override
  Widget build(BuildContext context) {
    final empty = ColoredBox(color: HiemalPalette.of(context).snowbank);
    if (url == null) return empty;
    return CachedNetworkImage(
      imageUrl: url!,
      memCacheWidth: decodeWidth,
      fit: BoxFit.cover,
      placeholder: (_, __) => empty,
      errorWidget: (_, __, ___) => empty,
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.show,
    required this.meta,
    required this.undo,
    required this.onWatched,
    required this.onOpen,
  });

  final WatchEntry show;
  final String meta;
  final VoidCallback? undo;
  final VoidCallback onWatched;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ClipRRect(
        borderRadius: HiemalShape.card,
        child: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                  sigmaX: 26, sigmaY: 26, tileMode: TileMode.mirror),
              child: _Art(show.picture, decodeWidth: 120),
            ),
          ),
          const ColoredBox(color: Color(0x99000000)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Semantics(
                button: true,
                label: 'Open ${show.title}',
                child: HiemalHover(
                  child: GestureDetector(
                    onTap: onOpen,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                          width: 116,
                          height: 168,
                          child: _Art(show.picture, decodeWidth: 300)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(
                      show.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 17,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.4,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      maxLines: 2,
                      style: const TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12,
                        height: 1.4,
                        color: Color(0xCCFFFFFF),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    if (show.progress != null)
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: show.progress!),
                        duration: HiemalMotion.slow,
                        curve: HiemalMotion.emphasized,
                        builder: (_, value, __) => ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: value,
                            minHeight: 3,
                            color: Colors.white,
                            backgroundColor: const Color(0x40FFFFFF),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        autofocus: true,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11)),
                          textStyle: const TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                        onPressed: show.atCap ? null : onWatched,
                        child: Text(show.atCap
                            ? 'Finished'
                            : 'Watched episode ${show.episodes + 1}'),
                      ),
                    ),
                    SizedBox(
                      height: 26,
                      child: undo == null
                          ? null
                          : _UndoButton(onTap: undo!, light: true),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _UndoButton extends StatelessWidget {
  const _UndoButton({required this.onTap, this.light = false});
  final VoidCallback onTap;
  final bool light;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor:
              light ? Colors.white : HiemalPalette.of(context).glacier,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 26),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(
              fontFamily: 'Geist', fontSize: 12, fontWeight: FontWeight.w600),
        ),
        child: const Text('Undo'),
      );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.show,
    required this.meta,
    required this.undo,
    required this.onWatched,
    required this.onOpen,
  });

  final WatchEntry show;
  final String meta;
  final VoidCallback? undo;
  final VoidCallback onWatched;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      hoverColor: palette.ice.withValues(alpha: .05),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
                width: 32,
                height: 46,
                child: _Art(show.picture, decodeWidth: 96)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  show.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(palette, 13.5).copyWith(
                      fontWeight: FontWeight.w600, color: palette.glacier),
                ),
                const SizedBox(height: 2),
                Text(meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _text(palette, 11.5)),
              ],
            ),
          ),
          if (undo != null) _UndoButton(onTap: undo!),
          const SizedBox(width: 6),
          HiemalPressScale(
            child: IconButton(
              tooltip: show.atCap
                  ? 'Finished'
                  : 'Watched episode ${show.episodes + 1}',
              onPressed: show.atCap ? null : onWatched,
              icon: Icon(show.atCap ? Icons.check : Icons.add, size: 17),
              style: IconButton.styleFrom(
                backgroundColor: palette.ice.withValues(alpha: .09),
                foregroundColor: palette.glacier,
                fixedSize: const Size(34, 34),
                minimumSize: const Size(34, 34),
                padding: EdgeInsets.zero,
                shape: const CircleBorder(),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
