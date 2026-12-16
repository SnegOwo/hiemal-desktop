import 'dart:math';

import 'package:collection/collection.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/loading/expandedwidget.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal/widgets/togglebutton.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class AnimeMangaPlayingChart extends StatefulWidget {
  final UserProf userProf;
  final String category;
  final ExternalUserProfile? externalUser;
  final bool isSelf;

  /// Wide desktop embedding: bare widget (no sliver padding) for a
  /// flex row, wider rods, hover border/fill. Narrow path unchanged.
  final bool wide;

  const AnimeMangaPlayingChart({
    super.key,
    required this.userProf,
    required this.category,
    this.externalUser,
    required this.isSelf,
    this.wide = false,
  });

  @override
  State<AnimeMangaPlayingChart> createState() => _AnimeMangaPlayingChartState();
}

class _AnimeMangaPlayingChartState extends State<AnimeMangaPlayingChart> {
  final Duration _animDuration = const Duration(milliseconds: 120);
  bool _isPlaying = false;
  bool _isExpanded = false;
  bool _hovered = false;
  int _chartTouchIndex = -1;
  String _animeStatSelected = S.current.Status;
  NumberFormat _statFormat = NumberFormat.compact();

  List<double?> _daysData(UserProf userProf) => [
        userProf.animeStatistics?.numDaysWatching,
        userProf.animeStatistics?.numDaysCompleted,
        userProf.animeStatistics?.numDaysOnHold,
        userProf.animeStatistics?.numDaysDropped,
      ];

  final mangaList = [S.current.Reading, 'CMPL', 'On Hold', 'Dropped', 'PTR'];
  final animeList = [S.current.Watching, 'CMPL', 'On Hold', 'Dropped', 'PTW'];

  List<String> _daysTitle = [
    'Watching',
    'Completed',
    'On-Hold',
    'Dropped',
  ];

  @override
  initState() {
    super.initState();
  }

  List<String> titleList(String category) =>
      (category.equals("anime") ? animeList : mangaList).toList();

  bool _isAnimeStatusSelected() => _animeStatSelected.equals(S.current.Status);
  bool get _isAnimeSelected => widget.category.equals('anime');

  UserProf get userProf => widget.userProf;
  String get category => widget.category;
  ExternalUserProfile? get externalUser => widget.externalUser;

  Future<dynamic> _refreshState() async {
    setState(() {});
    await Future<dynamic>.delayed(
      _animDuration + const Duration(milliseconds: 50),
    );
    if (_isPlaying) {
      await _refreshState();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _statusDayChart();
  }

  Widget _statusDayChart() {
    final entryData =
        userStatusData(category, externalUser, userProf, widget.isSelf);
    final dayData = _daysData(userProf);
    final mangaSelected = category.notEquals('anime');
    final List<num> statusData =
        ((_isAnimeStatusSelected() || mangaSelected) ? entryData : dayData)
            .map((e) => e ?? 0)
            .toList();
    final sorted = statusData.sorted((a, b) => (b - a).toInt());
    final max = sorted.firstOrNull ?? 0;
    final sum = sorted.sum;
    final body = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SB.h10,
                SizedBox(
                  width: double.infinity,
                  child: Text(
                      mangaSelected
                          ? S.current.Manga_Stats
                          : S.current.Anime_Statistics,
                      textAlign: TextAlign.center),
                ),
                SB.h20,
                SizedBox(
                  height: 180.0,
                  child: widget.wide
                      ? LayoutBuilder(builder: (context, c) {
                          // Rod scales with the wide column (40dp at
                          // 1024dp viewport, capped at 48dp).
                          final rodWidth =
                              (c.maxWidth * 0.065).clamp(40.0, 48.0).toDouble();
                          return _barChart(statusData, max, category, sum,
                              rodWidth: rodWidth);
                        })
                      : _barChart(statusData, max, category, sum),
                ),
                SB.h10,
                _chartButton(max > 10),
                SB.h10,
                ExpandedSection(
                  expand: _isExpanded,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 5, 20, 15),
                    child: AnimatedSwitcher(
                      duration: HiemalMotion.reduceMotion(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      switchInCurve: Curves.easeInOut,
                      switchOutCurve: Curves.easeInOut,
                      transitionBuilder: (child, anim) =>
                          FadeTransition(opacity: anim, child: child),
                      child: Column(
                        key: ValueKey('legend-$category-$_animeStatSelected'),
                        children: titleList(category)
                          .mapIndexed(
                            (index, status) => _statusField(
                              index,
                              status,
                              _isPlaying
                                  ? Random().nextInt(max.toInt())
                                  : entryData[index] ?? 0,
                              _isPlaying
                                  ? Random().nextInt(max.toInt()).toDouble()
                                  : dayData.tryAt(index),
                              !_isAnimeStatusSelected() && !mangaSelected,
                            ),
                          )
                          .toList(),
                      ),
                    ),
                  ),
                )
              ],
            );
    if (!widget.wide) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        sliver: SliverWrapper(HiemalStagger(
          key: ValueKey('chart-$category'),
          index: 2,
          child: Card(
            elevation: 0,
            color: HiemalPalette.of(context).drift,
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: body,
            ),
          ),
        )),
      );
    }
    final p = HiemalPalette.of(context);
    return HiemalStagger(
      key: ValueKey('chart-$category'),
      index: 2,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (e) {
          if (e.kind == PointerDeviceKind.mouse && !_hovered) {
            setState(() => _hovered = true);
          }
        },
        onExit: (e) {
          if (e.kind == PointerDeviceKind.mouse && _hovered) {
            setState(() => _hovered = false);
          }
        },
        child: AnimatedContainer(
          duration: HiemalMotion.micro,
          curve: HiemalMotion.air,
          padding: const EdgeInsets.all(8.0),
          decoration: BoxDecoration(
            color: _hovered ? p.snowbank : p.drift,
            border: Border.all(color: _hovered ? p.rimeStrong : p.rime),
            borderRadius: HiemalShape.card,
          ),
          child: body,
        ),
      ),
    );
  }

  BarChart _barChart(List<num> statusData, num max, String category, num sum,
      {double rodWidth = 25}) {
    final p = HiemalPalette.of(context);
    percentage(num value) => (sum != 0 && value != 0)
        ? ' - ${((value / sum) * 100).toStringAsFixed(2)}%'
        : '';
    final reduce = HiemalMotion.reduceMotion(context);
    return BarChart(
      // Keyed by mode: status/days switch remounts so bars regrow from 0
      // over the swap duration instead of snapping to the new data.
      key: ValueKey('status-bars-$category-$_animeStatSelected'),
      swapAnimationDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 300),
      swapAnimationCurve: Curves.easeInOut,
      BarChartData(
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (group) => p.snowbank,
            getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                BarTooltipItem(
              '${_statusTitle(category, groupIndex)}${percentage(statusData[groupIndex])}',
              (Theme.of(context).textTheme.bodySmall ?? const TextStyle())
                  .copyWith(color: p.glacier),
            ),
          ),
          touchCallback: (FlTouchEvent event, barTouchResponse) {
            setState(() {
              if (!event.isInterestedForInteractions ||
                  barTouchResponse == null ||
                  barTouchResponse.spot == null) {
                _chartTouchIndex = -1;
                return;
              }
              _chartTouchIndex = barTouchResponse.spot!.touchedBarGroupIndex;
            });
          },
        ),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) => bottomTitleWidgets(
                value,
                meta,
                statusData.tryAt(value.toInt()),
                category,
                max,
              ),
              reservedSize: 42,
            ),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(
              showTitles: false,
            ),
          ),
        ),
        borderData: FlBorderData(
          show: false,
        ),
        barGroups: statusData
            .mapIndexed((index, value) => _makeGroupData(
                index, value.toDouble(),
                width: rodWidth,
                maxY: max.toDouble(), isTouched: (_chartTouchIndex) == index))
            .toList(),
        gridData: const FlGridData(show: false),
      ),
    );
  }

  BarChartGroupData _makeGroupData(
    int x,
    double y, {
    bool isTouched = false,
    double width = 25,
    double maxY = 20,
  }) {
    final isPlaying = _isPlaying;
    final p = HiemalPalette.of(context);
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: isPlaying
              ? (Random().nextInt(maxY.toInt()).toDouble())
              : isTouched
                  ? y + 1
                  : y,
          color: isTouched ? p.glacier : _seriesColor(x),
          width: width,
          borderSide: isTouched ? BorderSide(color: p.rimeStrong) : BorderSide.none,
          backDrawRodData: BackgroundBarChartRodData(
            show: true,
            toY: maxY,
            color: p.rime,
          ),
        ),
      ],
      showingTooltipIndicators: isTouched ? [0] : null,
    );
  }

  Widget bottomTitleWidgets(
      double value, TitleMeta meta, num? tryAt, String category, num max) {
    String textValue = _statusTitle(category, value);
    final p = HiemalPalette.of(context);
    final style = Theme.of(context).textTheme.labelSmall;
    return SideTitleWidget(
      axisSide: meta.axisSide,
      space: 10,
      child: Column(
        children: [
          Text(textValue, style: style?.copyWith(color: p.flurry)),
          Text(
              _isPlaying
                  ? Random().nextInt(max.toInt()).toString()
                  : _statFormat.format((tryAt ?? 0)),
              style: style?.copyWith(color: p.glacier))
        ],
      ),
    );
  }

  String _statusTitle(String category, num value) {
    return (_isAnimeStatusSelected() || category.notEquals('anime'))
        ? titleList(category)[value.toInt()]
        : _daysTitle[value.toInt()];
  }

  Color _seriesColor(int index) {
    final p = HiemalPalette.of(context);
    return Color.lerp(p.glacier, p.rimeStrong, index / 4)!;
  }

  Row _chartButton(bool hasPlayingBtn) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        IconButton.filledTonal(
            onPressed: () {
              _isExpanded = !_isExpanded;
              _chartTouchIndex = -1;
              setState(() {});
            },
            icon: Icon(_isExpanded
                ? Icons.keyboard_arrow_up
                : Icons.keyboard_arrow_down)),
        if (hasPlayingBtn)
          IconButton.filled(
              onPressed: _onPlay,
              icon: Icon(!_isPlaying ? Icons.play_arrow : Icons.pause)),
        Expanded(child: SB.z),
        if (_isAnimeSelected && widget.isSelf)
          ButtonSwitch(
            leftText: S.current.Status,
            rightText: S.current.Days,
            isLeftSelected: _isAnimeStatusSelected(),
            onLeft: () => _changeStatus(S.current.Status),
            onRight: () => _changeStatus(S.current.Days),
          )
      ],
    );
  }

  void _changeStatus(String status) {
    _animeStatSelected = status;
    _chartTouchIndex = -1;
    setState(() {});
  }

  void _onPlay() {
    _chartTouchIndex = -1;
    _isPlaying = !_isPlaying;
    _refreshState();
    setState(() {});
  }

  Widget _statusField(
      int index, String status, int entries, double? days, bool showDays) {
    final p = HiemalPalette.of(context);
    return GestureDetector(
      onTap: () {
        setState(() {
          if (_chartTouchIndex == index) {
            _chartTouchIndex = -1;
          } else {
            _chartTouchIndex = index;
          }
        });
      },
      child: Padding(
        padding: const EdgeInsets.all(6.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    height: 15,
                    width: 15,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _seriesColor(index),
                    ),
                  ),
                  SB.w10,
                  Flexible(
                    child: Text(status,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: TextStyle(color: p.flurry)),
                  ),
                ],
              ),
            ),
            SB.w20,
            Text(
              showDays
                  ? '${(days ?? 0)} ${S.current.Days}'
                  : '$entries ${entries > 1 ? S.current.Entries : S.current.Entry}',
              style: TextStyle(color: p.glacier),
            ),
          ],
        ),
      ),
    );
  }
}
