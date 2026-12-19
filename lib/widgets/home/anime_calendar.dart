import 'package:collection/collection.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/util/file_service.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/upcoming_releases.dart';
import 'dart:io';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/pages/animedetailed/synopsiswidget.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/fade_blur.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/home/accordion.dart';
import 'package:hiemal/widgets/loading/skeleton.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal/widgets/shell/home_hero.dart' show untilLabel;
import 'package:hiemal/widgets/shell/poster_card.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../api/maluser.dart';

class SchduledNode {
  final int dayofWeek;
  final ScheduleData scheduleData;
  final Node anime;
  final bool currentDay;

  SchduledNode(
    this.dayofWeek,
    this.scheduleData,
    this.anime, {
    this.currentDay = false,
  });

  static SchduledNode _currentDayNode() {
    final now = DateTime.now();
    return SchduledNode(
      now.weekday,
      ScheduleData(timestamp: now.millisecondsSinceEpoch ~/ 1000),
      Node(),
      currentDay: true,
    );
  }
}

class _Filter {
  final String displayText;
  final String value;
  final bool isAll;
  bool isApplied;

  _Filter({
    required this.displayText,
    required this.value,
    this.isAll = false,
    this.isApplied = true,
  });
}

class AnimeCalendarWidget extends StatefulWidget {
  final bool showCloseButton;

  /// Test seam: supplies releases directly, bypassing MAL/LiveChart.
  final Future<List<UpcomingRelease>> Function()? releasesLoader;

  const AnimeCalendarWidget(
      {Key? key, this.showCloseButton = true, this.releasesLoader})
      : super(key: key);

  @override
  State<AnimeCalendarWidget> createState() => _AnimeCalendarWidgetState();
}

class _AnimeCalendarWidgetState extends State<AnimeCalendarWidget> {
  late Future<List<UpcomingRelease>> _releases;

  void onClose() => Navigator.pop(context);

  @override
  void initState() {
    super.initState();
    _setFutures();
  }

  _setFutures([bool fromCache = true]) {
    if (widget.releasesLoader != null) {
      _releases = widget.releasesLoader!();
      return;
    }
    HiemalApi.i.resetScheduleForMalIds();
    _releases = _loadReleases(fromCache);
  }

  // Schedule view, independent of the notification toggle/permission:
  // same release computation as the episode-alert planner (LiveChart
  // preferred, MAL broadcast fallback), from MAL watching + plan-to-watch
  // (plan-to-watch included because it costs one more call on the same
  // fetch and the legacy calendar listed it) plus local-profile entries.
  // No anti-spam shaping: every release in the horizon is listed.
  Future<List<UpcomingRelease>> _loadReleases(bool fromCache) async {
    await LocalProfileService.i.load();
    final localOnly = LocalProfileService.i.useLocal;
    var schedule = <int, ScheduleData>{};
    try {
      schedule = await HiemalApi.i.scheduleForMalIds;
    } catch (e) {
      logHiemal(e);
    }
    final nodeById = <int, Node>{};
    final localIds = <int>{};
    var loadedAny = false;
    if (!localOnly) {
      for (final status in const ['watching', 'plan_to_watch']) {
        try {
          final result = await MalUser.getMyContentList(
              category: 'anime',
              status: status,
              limit: 1000,
              fromCache: fromCache);
          loadedAny = true;
          for (final e in result.data ?? []) {
            final content = e.content;
            if (content is Node && content.id != null) {
              // List nodes can arrive without a status; the sheet's
              // Watching/PTW filter reads it, so backfill the requested one.
              final mls = content.myListStatus;
              final hasStatus =
                  mls is MyAnimeListStatus && mls.status != null;
              nodeById[content.id!] = hasStatus
                  ? content
                  : content.copyWith(
                      myListStatus: MyAnimeListStatus(status: status));
            }
          }
        } catch (e) {
          logHiemal(e);
        }
      }
    }
    if (LocalProfileService.i.hasProfile) loadedAny = true;
    for (final status in const ['watching', 'plan_to_watch']) {
      for (final entry in LocalProfileService.i.entriesByStatus(status)) {
        if (entry['category'] == 'manga') continue;
        final id = int.tryParse('${entry['id']}');
        if (id == null || nodeById.containsKey(id)) continue;
        localIds.add(id);
        nodeById[id] = Node(
          id: id,
          title: entry['title'] as String?,
          nodeCategory: 'anime',
          myListStatus: MyAnimeListStatus(status: status),
          mainPicture: entry['picture'] != null
              ? Picture(large: '${entry['picture']}')
              : null,
        );
      }
    }
    // Every source failed: surface the error/retry state, not empty copy.
    if (!loadedAny && nodeById.isEmpty) {
      throw StateError('watching list unavailable');
    }
    return buildUpcomingReleases(
      nodes: nodeById.values,
      scheduleById: schedule,
      now: DateTime.now(),
      broadcastForMissing: (id) async {
        if (!localIds.contains(id)) return null;
        final detailed = await MalApi.getAnimeDetails(id,
            fields: ['broadcast', 'title'], fromCache: true);
        return detailed.broadcast;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<UpcomingRelease>>(
      future: _releases,
      builder: (context, snapshot) {
        final reduce = HiemalMotion.reduceMotion(context);
        Widget body;
        if (snapshot.hasError) {
          body = KeyedSubtree(
            key: const ValueKey('calendar-error'),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  title(S.current.Error_Loading_Content, fontSize: 16.0),
                  SB.h20,
                  ShadowButton(
                    onPressed: () => setState(() => _setFutures(false)),
                    child: Text(S.current.refresh),
                  ),
                ],
              ),
            ),
          );
        } else if (!snapshot.hasData) {
          body = const KeyedSubtree(
            key: ValueKey('calendar-loading'),
            child: _CalendarSkeleton(),
          );
        } else {
          body = KeyedSubtree(
            key: const ValueKey('calendar-schedule'),
            child: _buildScheduleTree(snapshot.data!),
          );
        }
        // One Scaffold/AppBar stays mounted; only the body crossfades from
        // skeleton to schedule. The skeleton is a local blur/fade, not a
        // second full page tree, so it cannot replay page animations.
        return _scaffoldWrapper(
          AnimatedSwitcher(
            duration: reduce ? Duration.zero : HiemalMotion.standard,
            switchInCurve: HiemalMotion.enter,
            switchOutCurve: HiemalMotion.air,
            transitionBuilder: HiemalFadeBlur.switcher,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: [
                ...previousChildren,
                if (currentChild != null) currentChild,
              ],
            ),
            child: body,
          ),
          onClose: onClose,
          onRefesh: () => setState(() => _setFutures(false)),
        );
      },
    );
  }

  Widget _buildScheduleTree(List<UpcomingRelease> releases) {
    final schedulesList = releases
        .map((r) => SchduledNode(r.airTime.weekday, r.scheduleData, r.node))
        .toList();
    if (schedulesList.isNotEmpty) {
      schedulesList.add(SchduledNode._currentDayNode());
    }
    schedulesList
        .sort((a, b) => a.scheduleData.timestamp! - b.scheduleData.timestamp!);
    // Keyed by local calendar day (epoch seconds at midnight), not weekday,
    // so today and the same weekday next week stay separate groups.
    final dayMap = <int, List<SchduledNode>>{};
    for (final sch in schedulesList) {
      final d = DateTime.fromMillisecondsSinceEpoch(
          sch.scheduleData.timestamp! * 1000);
      final key =
          DateTime(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 1000;
      dayMap.putIfAbsent(key, () => []).add(sch);
    }
    return _buildCustomScrollView(dayMap);
  }

  Widget _buildCustomScrollView(Map<int, List<SchduledNode>> map) {
    if (map.isEmpty) {
      final palette = HiemalPalette.of(context);
      return CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_available_outlined,
                        size: 42, color: palette.flurry),
                    SB.h15,
                    title(S.current.No_Scheduled_Notificatons,
                        fontSize: 16.0),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    return _ScheduleCustomList(scheduleNodeData: map);
  }

  Widget _scaffoldWrapper(
    Widget child, {
    VoidCallback? onClose,
    VoidCallback? onRefesh,
  }) {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    return Scaffold(
      backgroundColor: isDesktop ? Colors.transparent : null,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(S.current.AnimeCalendar),
        actions: _actions(
          onClose: onClose,
          onRefesh: onRefesh,
          showCloseButton: widget.showCloseButton,
        ),
      ),
      body: child,
    );
  }

}

List<Widget> _actions({
  VoidCallback? onClose,
  VoidCallback? onRefesh,
  bool showCloseButton = true,
}) {
  return [
    IconButton(
      onPressed: onRefesh,
      icon: Icon(Icons.refresh),
    ),
    if (showCloseButton)
      IconButton(
        onPressed: onClose,
        icon: Icon(Icons.close),
      )
  ];
}

/// Schedule-shaped loading state: one shimmer ticker over filter chips, day
/// headings and poster/title rows. No spinner and no image work while the
/// watching/PTW schedule is being assembled.
class _CalendarSkeleton extends StatelessWidget {
  const _CalendarSkeleton();

  @override
  Widget build(BuildContext context) {
    return SkeletonShimmer(
      CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 600;
                Widget row() => wide
                    ? const Row(children: [
                        Expanded(child: _CalendarSkeletonCard()),
                        SizedBox(width: 10),
                        Expanded(child: _CalendarSkeletonCard()),
                      ])
                    : const _CalendarSkeletonCard();
                return Padding(
                  padding: const EdgeInsets.fromLTRB(15, 10, 15, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        SkeletonBox(width: 58, height: 32, radius: 16),
                        SizedBox(width: 8),
                        SkeletonBox(width: 112, height: 32, radius: 16),
                        SizedBox(width: 8),
                        SkeletonBox(width: 86, height: 32, radius: 16),
                      ]),
                      const SizedBox(height: 20),
                      for (var day = 0; day < 2; day++) ...[
                        const SkeletonBox(width: 190, height: 18, radius: 9),
                        const SizedBox(height: 12),
                        row(),
                        const SizedBox(height: 10),
                        row(),
                        const SizedBox(height: 22),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarSkeletonCard extends StatelessWidget {
  const _CalendarSkeletonCard();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 64, height: 94, radius: 14),
          SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 14, radius: 7),
                SizedBox(height: 7),
                FractionallySizedBox(
                  widthFactor: 0.7,
                  alignment: Alignment.centerLeft,
                  child: SkeletonBox(height: 14, radius: 7),
                ),
                SizedBox(height: 14),
                SkeletonBox(width: 132, height: 24, radius: 12),
                SizedBox(height: 10),
                SkeletonBox(width: 44, height: 12, radius: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hover surface for a schedule row: fill and outline settle like the wide
/// profile cards, without a magnetic tilt on a dense list.
class _CalendarCardSurface extends StatefulWidget {
  const _CalendarCardSurface({required this.child});
  final Widget child;

  @override
  State<_CalendarCardSurface> createState() => _CalendarCardSurfaceState();
}

class _CalendarCardSurfaceState extends State<_CalendarCardSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : HiemalMotion.micro,
        curve: HiemalMotion.air,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _hovered ? palette.snowbank : palette.drift,
          borderRadius: HiemalShape.tile,
          border: Border.all(color: _hovered ? palette.rimeStrong : palette.rime),
        ),
        child: widget.child,
      ),
    );
  }
}

class _ScheduleCustomList extends StatefulWidget {
  final Map<int, List<SchduledNode>> scheduleNodeData;
  final Widget Function()? header;

  const _ScheduleCustomList({
    Key? key,
    required this.scheduleNodeData,
    this.header,
  }) : super(key: key);

  @override
  State<_ScheduleCustomList> createState() => __ScheduleCustomListState();
}

class __ScheduleCustomListState extends State<_ScheduleCustomList> {
  final _filters = [
    _Filter(
        displayText: S.current.All,
        value: 'all',
        isAll: true,
        isApplied: false),
    _Filter(displayText: S.current.Plan_To_Watch, value: 'plan_to_watch'),
    _Filter(displayText: S.current.Watching, value: 'watching'),
  ];

  bool get _isAllSelected => _filters.any((e) => e.isAll && e.isApplied);

  List<String> get _selectedFilters => _filters
      .where((e) => !e.isAll && e.isApplied)
      .map((e) => e.value)
      .toList();

  static const _weekdaysMap = {
    1: 'monday',
    2: 'tuesday',
    3: 'wednesday',
    4: 'thursday',
    5: 'friday',
    6: 'saturday',
    7: 'sunday'
  };
  StreamListener<int> _streamListener = StreamListener<int>();

  List<SchduledNode> _currentDayNodes(int weekIndex) {
    return _mapAtIndex(weekIndex).value.where(_filterScheduleNode).toList();
  }

  MapEntry<int, List<SchduledNode>> _mapAtIndex(int weekIndex) {
    return widget.scheduleNodeData.entries.elementAt(weekIndex);
  }

  @override
  void initState() {
    super.initState();
    _setupCurrentDayUpdater();
  }

  void _setupCurrentDayUpdater() {
    Future.doWhile(() => Future.delayed(Duration(seconds: 1), () {
          if (mounted) {
            _streamListener.controller
                .add(DateTime.now().millisecondsSinceEpoch ~/ 1000);
            return true;
          }
          return false;
        }));
  }

  @override
  Widget build(BuildContext context) {
    final map = widget.scheduleNodeData;
    return CustomScrollWrapper([
      if (widget.header != null) ...[
        SB.lh30,
        widget.header!(),
      ],
      _buildFilterHeader,
      if (ShellScope.of(context))
        SliverToBoxAdapter(child: _weekBoard())
      else for (int index = 0; index < map.length; ++index) ..._weekChildren(index)
    ]);
  }

  /// Desktop: the coming week side by side, today first.
  Widget _weekBoard() {
    final palette = HiemalPalette.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    // Calendar arithmetic, not +24h: a clock change must not skip a day.
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(today.year, today.month, today.day + i),
    ];
    final byDay = <DateTime, List<SchduledNode>>{};
    for (final entry in widget.scheduleNodeData.entries) {
      final day = DateUtils.dateOnly(
          DateTime.fromMillisecondsSinceEpoch(entry.key * 1000));
      byDay.putIfAbsent(day, () => []).addAll(
          entry.value.where((e) => !e.currentDay && _filterScheduleNode(e)));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      child: LayoutBuilder(builder: (context, box) {
        const gap = 14.0;
        final columns =
            ((box.maxWidth + gap) / (104 + gap)).floor().clamp(2, 7);
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        Widget dayColumn(DateTime day, int index) {
          final isToday = day == today;
          final nodes = byDay[day] ?? const <SchduledNode>[];
          return SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 1.5,
                  color: isToday ? palette.ice : palette.rime,
                ),
                const SizedBox(height: 10),
                Text(
                  isToday ? 'Today' : DateFormat.EEEE().format(day),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isToday ? palette.glacier : palette.lantern,
                  ),
                ),
                Text(
                  DateFormat.MMMd().format(day),
                  style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 12,
                      color: palette.flurry),
                ),
                const SizedBox(height: 14),
                if (nodes.isEmpty)
                  Text(
                    'Nothing airs',
                    style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12,
                        color: palette.flurry),
                  ),
                for (final node in nodes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: HiemalStagger(
                      index: index.clamp(0, HiemalMotion.staggerMaxItems),
                      child: SizedBox(
                        height: width * 1.42 + kPosterCaption,
                        child: _boardCard(node, width),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        return Wrap(
          spacing: gap,
          runSpacing: 24,
          children: [
            for (final (index, day) in days.indexed) dayColumn(day, index),
          ],
        );
      }),
    );
  }

  Widget _boardCard(SchduledNode node, double width) {
    final timestamp = node.scheduleData.timestamp!;
    final episode = node.scheduleData.episode;
    final url = node.anime.mainPicture?.large ?? '';
    return PosterCard(
      title: node.anime.title ?? '',
      meta: [
        _hourMinText(timestamp),
        if (episode != null) 'Ep $episode',
      ].join('  ·  '),
      actionIcon: Icons.add_alert_outlined,
      editLabel: S.current.Add_To_Calendar_Prompt,
      onEdit: () => _addToCalendar(node),
      art: HiemalHover(
        child: InkWell(
          onTap: () => gotoPage(
              context: context,
              newPage: ContentDetailedScreen(node: node.anime)),
          child: url.isEmpty
              ? const Center(child: Icon(Icons.movie_outlined))
              : SizedBox.expand(
                  child: CachedNetworkImage(
                    imageUrl: url,
                    fit: BoxFit.cover,
                    memCacheWidth: decodeWidthFor(context, width: width),
                    placeholder: (_, __) => const SizedBox.shrink(),
                    errorWidget: (_, __, ___) =>
                        const Center(child: Icon(Icons.movie_outlined)),
                  ),
                ),
        ),
      ),
      overlays: [
        Positioned(
          left: 8,
          top: 8,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xCC000000),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                untilLabel(
                    DateTime.fromMillisecondsSinceEpoch(timestamp * 1000),
                    DateTime.now()),
                style: const TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _weekChildren(int weekIndex) {
    final mapEntry = _mapAtIndex(weekIndex);
    final filteredNodes = mapEntry.value.where(_filterScheduleNode).toList();
    final itemCount = filteredNodes.where((e) => !e.currentDay).length;

    final dayDate = DateTime.fromMillisecondsSinceEpoch(mapEntry.key * 1000);
    final label =
        '${_weekdaysMap[dayDate.weekday]!.capitalize()} · ${DateFormat.yMMMd().format(dayDate)} ($itemCount)';
    final now = DateTime.now();
    final isToday = dayDate.year == now.year &&
        dayDate.month == now.month &&
        dayDate.day == now.day;
    return [
      SliverWrapper(
        Accordion(
          // Today is the inverted pill (ice ink on frost canvas, so it
          // inverts correctly in both palettes); other days stay plain.
          title: isToday ? _todayPill(label) : label,
          isOpen: true,
          titlePadding:
              const EdgeInsets.symmetric(horizontal: 15.0, vertical: 10.0),
          // No per-second StreamBuilder here: countdown tiles tick via
          // their own timers and the current-time chip has its own stream
          // (see _buildCurrentDayTile), so rebuilding the whole day each
          // second only recreated every tile.
          child: _buildDayContent(filteredNodes, weekIndex),
        ),
      ),
    ];
  }

  Widget _todayPill(String label) {
    final palette = HiemalPalette.of(context);
    return Container(
      key: const ValueKey('animeCalendarTodayPill'),
      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: palette.ice,
        borderRadius: HiemalShape.pill,
      ),
      child: Text(
        label,
        style: TextStyle(color: palette.frost, fontSize: 16.0),
      ),
    );
  }

  Widget _buildDayContent(List<SchduledNode> nodes, int weekIndex) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Use 2 columns on larger screens (≥600px)
        final isLargeScreen = constraints.maxWidth >= 600;

        if (!isLargeScreen) {
          // Single column layout for smaller screens
          return Column(
            children: nodes
                .mapIndexed((i, n) => _buildAnimeListTile(i, n, weekIndex))
                .toList(),
          );
        }

        // Two column grid layout for larger screens
        final List<Widget> rows = [];
        for (int i = 0; i < nodes.length; i++) {
          final node = nodes[i];
          if (node.currentDay) {
            // Current day tile spans full width
            rows.add(_buildAnimeListTile(i, node, weekIndex));
          } else {
            // Find next non-current-day node for pairing
            final nextIndex = i + 1;
            if (nextIndex < nodes.length && !nodes[nextIndex].currentDay) {
              rows.add(Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildAnimeListTile(i, node, weekIndex)),
                  Expanded(
                      child: _buildAnimeListTile(
                          nextIndex, nodes[nextIndex], weekIndex)),
                ],
              ));
              i++; // Skip the next node since we already processed it
            } else {
              // Odd item, place it alone
              rows.add(Row(
                children: [
                  Expanded(child: _buildAnimeListTile(i, node, weekIndex)),
                  const Expanded(child: SizedBox.shrink()),
                ],
              ));
            }
          }
        }
        return Column(children: rows);
      },
    );
  }

  bool _filterScheduleNode(SchduledNode e) {
    if (e.currentDay) return true;
    // When "All" is selected, show all anime without status filtering
    if (_isAllSelected) return true;
    return _selectedFilters
        .contains((e.anime.myListStatus as MyAnimeListStatus?)?.status);
  }

  Widget _buildAnimeListTile(int index, SchduledNode node, int dayIndex) {
    if (node.currentDay) {
      return _buildCurrentDayTile(node, index);
    }
    final palette = HiemalPalette.of(context);
    final labelSmall = Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(fontSize: 11, color: palette.flurry);
    final timestamp = node.scheduleData.timestamp!;
    // Episode is only known from a future LiveChart entry; the MAL
    // broadcast fallback has none, so omit the segment instead of '?'.
    final episode = node.scheduleData.episode;
    final epsWidget = Text(
        episode == null
            ? _hourMinText(timestamp)
            : 'Episode $episode · ${_hourMinText(timestamp)}',
        style: labelSmall);
    final imageUrl = node.anime.mainPicture?.large ?? '';
    return HiemalStagger(
      index: index.clamp(0, HiemalMotion.staggerMaxItems),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
        child: HiemalPressable(
          borderRadius: HiemalShape.tile,
          semanticLabel: node.anime.title,
          onTap: () => gotoPage(
              context: context,
              newPage: ContentDetailedScreen(
                node: node.anime,
              )),
          child: _CalendarCardSurface(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: imageUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: imageUrl,
                          width: 64,
                          height: 94,
                          fit: BoxFit.cover,
                          memCacheWidth: decodeWidthFor(
                            context,
                            width: 64,
                            height: 94,
                          ),
                          placeholder: (_, __) =>
                              ColoredBox(color: palette.snowbank),
                          errorWidget: (_, __, ___) => ColoredBox(
                            color: palette.snowbank,
                            child: Icon(Icons.movie_outlined,
                                size: 22, color: palette.flurry),
                          ),
                        )
                      : ColoredBox(
                          color: palette.snowbank,
                          child: SizedBox(
                            width: 64,
                            height: 94,
                            child: Icon(Icons.movie_outlined,
                                size: 22, color: palette.flurry),
                          ),
                        ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        node.anime.title ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 15.5,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: palette.glacier,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: CountDownWidget(
                              timestamp: timestamp,
                              elevation: 0,
                              prefix: epsWidget,
                              style: labelSmall,
                            ),
                          ),
                          IconButton(
                            tooltip: S.current.Add_To_Calendar_Prompt,
                            onPressed: () => _addToCalendar(node),
                            icon: const Icon(Icons.add_alert_outlined, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget get _buildFilterHeader {
    return SliverWrapper(
      Padding(
        padding: const EdgeInsets.fromLTRB(15, 12, 15, 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _filters.map(_buildFilter).toList(),
        ),
      ),
    );
  }

  Widget _buildFilter(_Filter filter) {
    final palette = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    return Semantics(
      button: true,
      selected: filter.isApplied,
      child: InkWell(
        borderRadius: HiemalShape.pill,
        onTap: () {
          if (mounted)
            setState(() {
              if (filter.isAll) {
                // When "All" is toggled on, disable other filters
                filter.isApplied = !filter.isApplied;
                if (filter.isApplied) {
                  for (final f in _filters) {
                    if (!f.isAll) f.isApplied = false;
                  }
                }
              } else {
                // When a specific filter is toggled
                filter.isApplied = !filter.isApplied;
                // If user disabled all specific filters, enable "All"
                final anySpecificApplied =
                    _filters.any((f) => !f.isAll && f.isApplied);
                final allFilter = _filters.firstWhere((f) => f.isAll);
                if (!anySpecificApplied) {
                  allFilter.isApplied = true;
                } else {
                  // If a specific filter is enabled, disable "All"
                  allFilter.isApplied = false;
                }
              }
            });
        },
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : HiemalMotion.fast,
          curve: HiemalMotion.inOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: filter.isApplied
                ? palette.ice
                : palette.drift.withValues(alpha: .72),
            borderRadius: HiemalShape.pill,
            border: Border.all(
              color: filter.isApplied ? palette.ice : palette.rime,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (filter.isApplied) ...[
                Icon(Icons.close, size: 14, color: palette.frost),
                const SizedBox(width: 5),
              ],
              Text(
                filter.displayText,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 12,
                  fontWeight: filter.isApplied ? FontWeight.w700 : FontWeight.w500,
                  color: filter.isApplied ? palette.frost : palette.glacier,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentDayTile(SchduledNode node, int index) {
    return StreamBuilder<int>(
        stream: _streamListener.stream,
        builder: (context, snapshot) {
          node.scheduleData.timestamp =
              snapshot.data ?? node.scheduleData.timestamp;
          // Recomputed per tick (was recomputed by the whole-day rebuild):
          // the tapped next show must not go stale between rebuilds.
          final freshNextNode = _getNextClosestNode(node);
          return Container(
            height: 50.0,
            padding: const EdgeInsets.symmetric(horizontal: 25.0),
            child: Stack(
              children: [
                Center(
                  child: Divider(thickness: 2),
                ),
                Center(
                  child: ToolTipButton(
                    message: '',
                    onTap: () {
                      if (freshNextNode != null) {
                        _showShowSnack(S.current.NextShow, freshNextNode);
                      }
                    },
                    padding: EdgeInsets.zero,
                    child: _currentTime(node),
                  ),
                ),
              ],
            ),
          );
        });
  }

  void _showShowSnack(String message, SchduledNode nextNode) {
    final timestamp = _timeStampText(nextNode.scheduleData.timestamp!);
    String nextShowMsg =
        '$message: ${nextNode.anime.title} at ${timestamp.join(' ')}';
    showSnackBar(Text(nextShowMsg));
  }

  Widget _currentTime(SchduledNode node) {
    final texts = _timeStampText(node.scheduleData.timestamp!);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 5.0),
        child: RichText(
            text: TextSpan(children: [
          TextSpan(
            text: texts[0],
            style: TextStyle(
              fontSize: 16.0,
            ),
          ),
          TextSpan(
            text: ' (${texts[1]})',
            style: TextStyle(
              fontSize: 10.0,
              color:
                  Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(.7),
            ),
          ),
        ])),
      ),
    );
  }

  List<String> _timeStampText(int stamp) {
    final timestamp = DateTime.fromMillisecondsSinceEpoch(stamp * 1000);
    String hourMinText = _hourMinText(stamp);
    String timezoneText =
        '${timestamp.timeZoneName} ${timestamp.timeZoneOffset.isNegative ? '-' : '+'}${timestamp.timeZoneOffset.inHours}:${timestamp.timeZoneOffset.inMinutes.remainder(60).toString().padLeft(2, '0')}';
    return [hourMinText, timezoneText];
  }

  String _hourMinText(int stamp) {
    final timestamp = DateTime.fromMillisecondsSinceEpoch(stamp * 1000);
    return '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
  }

  SchduledNode? _getNextClosestNode(SchduledNode node) {
    var list = widget.scheduleNodeData.values.flattened
        .where(_filterScheduleNode)
        .toList();
    list.sort((a, b) => a.scheduleData.timestamp! - b.scheduleData.timestamp!);
    final index = list.indexOf(node);
    return list.tryAt(index + 1);
  }

  void _addToCalendar(SchduledNode node) {
    _showAddToCalendarSheet(node);
  }

  void _showAddToCalendarSheet(SchduledNode node) {
    final anime = node.anime;
    final schedule = node.scheduleData;
    final startDate =
        DateTime.fromMillisecondsSinceEpoch(schedule.timestamp! * 1000);
    final endDate = startDate.add(Duration(minutes: 25));
    final canRecurring = anime.numEpisodes != null && anime.numEpisodes != 0;

    showCustomSheet(
      context: context,
      child: SafeArea(
        child: StatefulBuilder(
          builder: (context, setSheetState) {
            bool recurring = canRecurring;
            return _AddToCalendarSheetContent(
              animeTitle: anime.title ?? '',
              startDate: startDate,
              endDate: endDate,
              canRecurring: canRecurring,
              initialRecurring: recurring,
              onConfirm: (useRecurring) {
                _createCalendarEvent(node, startDate, endDate,
                    useRecurring: useRecurring);
              },
              onDownloadICS: (useRecurring) => _downloadICS(node, useRecurring),
              onShareICS: Platform.isLinux
                  ? null
                  : (useRecurring) => _shareICS(node, useRecurring),
            );
          },
        ),
      ),
    );
  }

  void _createCalendarEvent(
    SchduledNode node,
    DateTime startDate,
    DateTime endDate, {
    required bool useRecurring,
  }) {
    final anime = node.anime;
    final schedule = node.scheduleData;

    Recurrence? recurrence;
    if (useRecurring && anime.numEpisodes != null && schedule.episode != null) {
      final total = anime.numEpisodes!;
      final nextEp = schedule.episode!;
      int occurrences = total - nextEp + 1;
      if (occurrences < 1) occurrences = 1;
      recurrence = Recurrence(
        frequency: Frequency.weekly,
        ocurrences: occurrences,
      );
    }

    final Event event = Event(
      title: _getCalendarTitle(schedule, anime, recurrence),
      description: _getAnimeDescription(anime, schedule),
      startDate: startDate,
      endDate: endDate,
      iosParams: IOSParams(
        reminder: Duration(minutes: 10),
        url: anime.mainPicture?.large ?? '',
      ),
      androidParams: AndroidParams(
        emailInvites: [],
      ),
      recurrence: recurrence,
    );

    Add2Calendar.addEvent2Cal(event).then((result) {
      if (result) {
        showSnackBar(Text(S.current.Event_Added_To_Calendar));
      } else {
        showSnackBar(Text(S.current.Error_Adding_Event_To_Calendar));
      }
    }).catchError((e) {
      logHiemal('Error adding event to calendar: $e');
      showSnackBar(Text(S.current.Error_Adding_Event_To_Calendar));
    });
  }

  String _getCalendarTitle(
      ScheduleData schedule, Node anime, Recurrence? recurrence,
      [int? episode]) {
    return recurrence != null
        ? '${anime.title} Episode Release Reminder'
        : 'Ep ${episode ?? schedule.episode ?? '?'} - ${anime.title}';
  }

  _getAnimeDescription(Node anime, ScheduleData schedule,
      [int? episode, int? timestamp]) {
    final title =
        '${anime.title} - Episode ${episode ?? schedule.episode ?? '?'}';
    final stamp = timestamp ?? schedule.timestamp;
    final airDate = stamp != null
        ? DateFormat.yMMMd()
            .format(DateTime.fromMillisecondsSinceEpoch(stamp * 1000))
        : '?';
    final relatedLinks = schedule.relatedLinks;
    final linksBuffer = StringBuffer();

    if (relatedLinks != null) {
      void appendLink(String? label, String? url) {
        if (url != null && url.isNotEmpty) {
          linksBuffer.writeln('$label: $url');
        }
      }

      appendLink('Website', relatedLinks.website);
      appendLink('Twitter', relatedLinks.twitter);
      appendLink('AniList', relatedLinks.anilist);
      appendLink('MyAnimeList', relatedLinks.mal);
      appendLink('AniDB', relatedLinks.anidb);
      appendLink('AnimePlanet', relatedLinks.animePlanet);
      appendLink('AniSearch', relatedLinks.anisearch);
      appendLink('Kitsu', relatedLinks.kitsu);
      appendLink('Crunchyroll', relatedLinks.crunchyroll);
      appendLink('Hidive', relatedLinks.hidive);
      appendLink('Netflix', relatedLinks.netflix);
    }

    return '$title\nAir Date: $airDate\n\nLinks:\n${linksBuffer.toString()}\n'
        'This is a reminder for the scheduled episode of $title. \n\n Generated by Hiemal.';
  }

  void _shareICS(SchduledNode node, bool useRecurring) async {
    Navigator.of(context).pop();
    final file = await _generateICSFile(node, useRecurring);
    if (file != null) {
      Share.shareXFiles([XFile(file.path)]);
    }
  }

  void _downloadICS(SchduledNode node, bool useRecurring) async {
    Navigator.of(context).pop();
    final file = await _generateICSFile(node, useRecurring);
    if (file != null) {
      showToast(S.current.File_Saved);
    }
  }

  Future<File?> _generateICSFile(SchduledNode node, bool useRecurring) async {
    final anime = node.anime;
    final schedule = node.scheduleData;
    final startDate =
        DateTime.fromMillisecondsSinceEpoch(schedule.timestamp! * 1000);
    final endDate = startDate.add(Duration(minutes: 25));

    final buffer = StringBuffer();
    buffer.writeln('BEGIN:VCALENDAR');
    buffer.writeln('VERSION:2.0');
    buffer.writeln('PRODID:-//Hiemal//NONSGML v1.0//EN');

    // Check if we should generate a recurring event instead of multiple events
    bool canGenerateRecurring =
        useRecurring && anime.numEpisodes != null && schedule.episode != null;

    if (canGenerateRecurring) {
      // Generate a single recurring event
      final total = anime.numEpisodes!;
      final nextEp = schedule.episode!;
      int occurrences = total - nextEp + 1;
      if (occurrences < 1) occurrences = 1;

      final description = _getAnimeDescription(anime, schedule).toString();
      final title = _getCalendarTitle(schedule, anime, null);

      buffer.write(_generateRecurringEventString(
          title, description, startDate, endDate, occurrences));
    } else {
      // Generate multiple individual events (existing behavior)
      int occurrences = 1;
      if (useRecurring &&
          anime.numEpisodes != null &&
          schedule.episode != null) {
        final total = anime.numEpisodes!;
        final nextEp = schedule.episode!;
        occurrences = total - nextEp + 1;
        if (occurrences < 1) occurrences = 1;
      }

      for (int i = 0; i < occurrences; i++) {
        final ep = (schedule.episode ?? 1) + i;
        final start = startDate.add(Duration(days: 7 * i));
        final end = endDate.add(Duration(days: 7 * i));
        final timestamp = start.millisecondsSinceEpoch ~/ 1000;

        final description =
            _getAnimeDescription(anime, schedule, ep, timestamp).toString();
        final title = _getCalendarTitle(schedule, anime, null, ep);

        buffer.write(_generateEventString(title, description, start, end));
      }
    }

    buffer.writeln('END:VCALENDAR');

    final fileName = '${anime.title ?? "anime"}_calendar.ics'
        .replaceAll(RegExp(r'[^\w\s\.]'), '');

    try {
      return await FileStorage.writeFile(buffer.toString(), fileName);
    } catch (e) {
      logHiemal(e);
      showToast(S.current.Error_Saving_File);
      return null;
    }
  }

  String _generateEventString(
      String title, String description, DateTime start, DateTime end) {
    final dateFormat = DateFormat("yyyyMMdd'T'HHmmss'Z'");
    final buffer = StringBuffer();
    buffer.writeln('BEGIN:VEVENT');
    buffer.writeln(
        'UID:${start.millisecondsSinceEpoch}-${title.hashCode}@hiemal');
    buffer.writeln('DTSTAMP:${dateFormat.format(DateTime.now().toUtc())}');
    buffer.writeln('DTSTART:${dateFormat.format(start.toUtc())}');
    buffer.writeln('DTEND:${dateFormat.format(end.toUtc())}');
    buffer.writeln('SUMMARY:$title');
    buffer.writeln('DESCRIPTION:${description.replaceAll('\n', '\\n')}');
    buffer.writeln('END:VEVENT');
    return buffer.toString();
  }

  String _generateRecurringEventString(String title, String description,
      DateTime start, DateTime end, int occurrences) {
    final dateFormat = DateFormat("yyyyMMdd'T'HHmmss'Z'");
    final buffer = StringBuffer();
    buffer.writeln('BEGIN:VEVENT');
    buffer.writeln(
        'UID:${start.millisecondsSinceEpoch}-${title.hashCode}@hiemal');
    buffer.writeln('DTSTAMP:${dateFormat.format(DateTime.now().toUtc())}');
    buffer.writeln('DTSTART:${dateFormat.format(start.toUtc())}');
    buffer.writeln('DTEND:${dateFormat.format(end.toUtc())}');
    buffer.writeln('SUMMARY:$title');
    buffer.writeln('DESCRIPTION:${description.replaceAll('\n', '\\n')}');
    buffer.writeln('RRULE:FREQ=WEEKLY;COUNT=$occurrences');
    buffer.writeln('END:VEVENT');
    return buffer.toString();
  }
}

class _AddToCalendarSheetContent extends StatefulWidget {
  final String animeTitle;
  final DateTime startDate;
  final DateTime endDate;
  final bool canRecurring;
  final bool initialRecurring;
  final ValueChanged<bool> onConfirm;
  final ValueChanged<bool>? onDownloadICS;
  final ValueChanged<bool>? onShareICS;

  const _AddToCalendarSheetContent({
    Key? key,
    required this.animeTitle,
    required this.startDate,
    required this.endDate,
    required this.canRecurring,
    required this.initialRecurring,
    required this.onConfirm,
    this.onDownloadICS,
    this.onShareICS,
  }) : super(key: key);

  @override
  State<_AddToCalendarSheetContent> createState() =>
      _AddToCalendarSheetContentState();
}

class _AddToCalendarSheetContentState
    extends State<_AddToCalendarSheetContent> {
  late bool _recurring;

  @override
  void initState() {
    super.initState();
    _recurring = widget.initialRecurring;
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat.yMMMd().add_Hm().format(widget.startDate);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_available),
              SB.w10,
              Expanded(
                child: title(
                  S.current.Add_To_Calendar_Prompt,
                  fontSize: 22,
                ),
              ),
            ],
          ),
          SB.h30,
          title(
            widget.animeTitle,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          SB.h10,
          iconAndText(Icons.access_time, timeStr, fontSize: 13),
          if (widget.canRecurring) ...[
            SB.h20,
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(S.current.Add_Recurring_Event),
              subtitle: Text(S.current.Add_Recurring_Event_Desc),
              value: _recurring,
              onChanged: (v) => setState(() => _recurring = v),
            ),
          ],
          SB.h20,
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (widget.onShareICS != null)
                PlainButton(
                  onPressed: () =>
                      widget.onShareICS!(_recurring && widget.canRecurring),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.share, size: 18),
                      SB.w10,
                      Text(S.current.Share_ICS),
                    ],
                  ),
                ),
              if (widget.onDownloadICS != null)
                PlainButton(
                  onPressed: () =>
                      widget.onDownloadICS!(_recurring && widget.canRecurring),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.download, size: 18),
                      SB.w10,
                      Text(S.current.Download_ICS),
                    ],
                  ),
                ),
            ],
          ),
          SB.h20,
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PlainButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(S.current.Cancel),
              ),
              SB.w10,
              ShadowButton(
                onPressed: () =>
                    widget.onConfirm(_recurring && widget.canRecurring),
                child: Text(S.current.Add),
              ),
            ],
          ),
          SB.h20,
        ],
      ),
    );
  }
}
