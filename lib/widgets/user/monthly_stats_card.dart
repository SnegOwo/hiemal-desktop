import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/monthly_stats.dart';
import 'package:hiemal/widgets/hiemal/fade_blur.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _monthName(DateTime month, {bool short = false}) {
  final name = _monthNames[month.month - 1];
  return short ? name.substring(0, 3) : name;
}

/// Swipeable month strip: a bar chart for the last 12 months plus the
/// selected month's episode total and favourite title.
class MonthlyStatsCard extends StatefulWidget {
  const MonthlyStatsCard({super.key, required this.data});

  final MonthlyWatchStats data;

  @override
  State<MonthlyStatsCard> createState() => _MonthlyStatsCardState();
}

class _MonthlyStatsCardState extends State<MonthlyStatsCard> {
  late int _index;
  int _from = 0;
  int _to = 0;

  @override
  void initState() {
    super.initState();
    _index = widget.data.currentIndex;
  }

  @override
  void didUpdateWidget(covariant MonthlyStatsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.category != widget.data.category ||
        _index >= widget.data.months.length) {
      _index = widget.data.currentIndex;
    }
  }

  void _select(int index) {
    final next = index.clamp(0, widget.data.months.length - 1);
    if (next != _index) setState(() => _index = next);
  }

  void _step(int delta) => _select(_index + delta);

  @override
  Widget build(BuildContext context) {
    final months = widget.data.months;
    if (months.isEmpty) return const SizedBox.shrink();
    final p = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    final stat = months[_index.clamp(0, months.length - 1)];
    // A year at a time, counted back from now; the arrows walk into older ones.
    _to = months.length - ((months.length - 1 - _index) ~/ 12) * 12;
    _from = math.max(0, _to - 12);
    final maxTotal = months.sublist(_from, _to).fold<int>(0, (m, s) => math.max(m, s.total));
    final unit = widget.data.category == 'manga' ? 'chapters' : 'episodes';
    final monthLabel = '${_monthName(stat.month)} ${stat.month.year}';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: reduce
          ? null
          : (details) {
              final v = details.primaryVelocity ?? 0;
              if (v > 180) _step(-1);
              if (v < -180) _step(1);
            },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 720;
          return Container(
            padding: wide
                ? const EdgeInsets.fromLTRB(24, 16, 24, 18)
                : const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              color: ShellScope.of(context) ? p.drift : p.drift.withValues(alpha: .88),
              borderRadius: HiemalShape.card,
              border: ShellScope.of(context) ? null : Border.all(color: p.rime),
            ),
            child: wide
                ? _buildWide(months, stat, maxTotal, monthLabel, unit, p,
                    reduce)
                : _buildNarrow(months, stat, maxTotal, monthLabel, unit, p,
                    reduce),
          );
        },
      ),
    );
  }

  Widget _monthHeader(
      List<MonthlyWatchStat> months, String monthLabel, HiemalPalette p) {
    return Row(
      children: [
        Icon(Icons.auto_graph_rounded, size: 16, color: p.flurry),
        const SizedBox(width: 8),
        Text(
          'MONTHLY',
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: p.flurry,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            monthLabel,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: p.glacier,
            ),
          ),
        ),
        _monthArrow(
          icon: Icons.chevron_left_rounded,
          enabled: _index > 0,
          onTap: () => _step(-1),
          color: p,
        ),
        _monthArrow(
          icon: Icons.chevron_right_rounded,
          enabled: _index < months.length - 1,
          onTap: () => _step(1),
          color: p,
        ),
      ],
    );
  }

  Widget _buildNarrow(
    List<MonthlyWatchStat> months,
    MonthlyWatchStat stat,
    int maxTotal,
    String monthLabel,
    String unit,
    HiemalPalette p,
    bool reduce,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _monthHeader(months, monthLabel, p),
        const SizedBox(height: 8),
        SizedBox(
          height: 64,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = _from; i < _to; i++)
                Expanded(
                  child: _monthBar(months[i], i, maxTotal, p, reduce, unit),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 76,
          child: AnimatedSwitcher(
            duration: reduce ? Duration.zero : HiemalMotion.standard,
            switchInCurve: HiemalMotion.enter,
            switchOutCurve: HiemalMotion.air,
            transitionBuilder: HiemalFadeBlur.switcher,
            child: _MonthDetail(
              key: ValueKey(
                  '${stat.month.year}-${stat.month.month}-${widget.data.category}'),
              stat: stat,
              unit: unit,
              palette: p,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWide(
    List<MonthlyWatchStat> months,
    MonthlyWatchStat stat,
    int maxTotal,
    String monthLabel,
    String unit,
    HiemalPalette p,
    bool reduce,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _monthHeader(months, monthLabel, p),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: SizedBox(
                height: 160,
                child: AnimatedSwitcher(
                  duration: reduce ? Duration.zero : HiemalMotion.standard,
                  switchInCurve: HiemalMotion.enter,
                  switchOutCurve: HiemalMotion.air,
                  transitionBuilder: HiemalFadeBlur.switcher,
                  child: _WideMonthBody(
                    key: ValueKey(
                        'wide-${stat.month.year}-${stat.month.month}-${widget.data.category}'),
                    stat: stat,
                    unit: unit,
                    palette: p,
                  ),
                ),
              ),
            ),
            Container(
              width: 1,
              height: 160,
              color: p.rime.withValues(alpha: .7),
            ),
            const SizedBox(width: 27),
            Expanded(
              flex: 7,
              child: SizedBox(
                height: 160,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = _from; i < _to; i++)
                      Expanded(
                        child: _monthBar(
                          months[i],
                          i,
                          maxTotal,
                          p,
                          reduce,
                          unit,
                          maxBarHeight: 124,
                          labelSize: 11,
                          selectedWidth: 11,
                          width: 7,
                          slotHeight: 152,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _monthArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
    required HiemalPalette color,
  }) {
    return Semantics(
      button: true,
      label: icon == Icons.chevron_left_rounded ? 'Previous month' : 'Next month',
      child: InkResponse(
        onTap: enabled ? onTap : null,
        radius: 18,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            icon,
            size: 20,
            color: enabled ? color.glacier : color.rimeStrong,
          ),
        ),
      ),
    );
  }

  Widget _monthBar(
      MonthlyWatchStat stat,
      int index,
      int maxTotal,
      HiemalPalette p,
      bool reduce,
      String unit, {
      double maxBarHeight = 48,
      double selectedWidth = 8,
      double width = 5,
      double labelSize = 9,
      double slotHeight = 64,
  }) {
    final selected = index == _index;
    final fraction = maxTotal <= 0 ? 0.0 : stat.total / maxTotal;
    return Tooltip(
      message:
          '${_monthName(stat.month, short: true)} ${stat.month.year} — ${stat.total} $unit',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(index),
        child: SizedBox(
          height: slotHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Use the height left after the label; short slots must
                    // not push the chart over its flex.
                    final barMax = math.min(
                      maxBarHeight,
                      math.max(0.0, constraints.maxHeight),
                    );
                    final height = stat.total == 0
                        ? 2.0
                        : math.max(4.0, barMax * fraction);
                    return Center(
                      // A faint full-height track keeps the 12-month rhythm
                      // readable even when most months have little data.
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          Container(
                            width: selectedWidth,
                            height: barMax,
                            decoration: BoxDecoration(
                              color: p.rime.withValues(
                                  alpha: selected ? .46 : .3),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                  bottom: Radius.circular(2)),
                            ),
                          ),
                          AnimatedContainer(
                            duration: reduce
                                ? Duration.zero
                                : HiemalMotion.standard,
                            curve: HiemalMotion.inOut,
                            width: selected ? selectedWidth : width,
                            height: height,
                            decoration: BoxDecoration(
                              color: selected
                                  ? p.glacier
                                  : p.flurry.withValues(
                                      alpha: stat.total == 0 ? .35 : .6),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                  bottom: Radius.circular(2)),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _monthName(stat.month, short: true),
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: labelSize,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? p.glacier : p.flurry,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wide-screen summary beside the 12-month strip: big monthly count and the
/// favourite title, separated from the chart by a hairline.
class _WideMonthBody extends StatelessWidget {
  const _WideMonthBody({
    super.key,
    required this.stat,
    required this.unit,
    required this.palette,
  });

  final MonthlyWatchStat stat;
  final String unit;
  final HiemalPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final poster = stat.favoritePicture;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${stat.guessed ? '~' : ''}${stat.total}',
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 52,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.9,
                color: p.glacier,
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Text(
                '$unit watched',
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: p.flurry,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: stat.favoriteTitle == null
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Nothing logged yet',
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.flurry,
                    ),
                  ),
                )
              : Row(
                  children: [
                    if (poster != null && poster.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: CachedNetworkImage(
                          imageUrl: poster,
                          width: 46,
                          height: 63,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => ColoredBox(color: p.snowbank),
                          errorWidget: (_, __, ___) => ColoredBox(
                            color: p.snowbank,
                            child: Icon(Icons.movie_outlined,
                                size: 20, color: p.flurry),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stat.favoriteTitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 14,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              color: p.glacier,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'favorite of the month'
                            '${stat.favoriteTotal > 0 ? ' · ${stat.favoriteTotal}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: p.flurry,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _MonthDetail extends StatelessWidget {
  const _MonthDetail({
    super.key,
    required this.stat,
    required this.unit,
    required this.palette,
  });

  final MonthlyWatchStat stat;
  final String unit;
  final HiemalPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final poster = stat.favoritePicture;
    return Row(
      children: [
        SizedBox(
          width: 86,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${stat.guessed ? '~' : ''}${stat.total}',
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 38,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                    color: p.glacier,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$unit watched',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: p.flurry,
                ),
              ),
            ],
          ),
        ),
        Container(width: 1, height: 44, color: p.rime),
        const SizedBox(width: 12),
        Expanded(
          child: stat.favoriteTitle == null
              ? Text(
                  'Nothing logged yet',
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: p.flurry,
                  ),
                )
              : Row(
                  children: [
                    if (poster != null && poster.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: CachedNetworkImage(
                          imageUrl: poster,
                          width: 38,
                          height: 52,
                          fit: BoxFit.cover,
                          placeholder: (_, __) =>
                              ColoredBox(color: p.snowbank),
                          errorWidget: (_, __, ___) => ColoredBox(
                              color: p.snowbank,
                              child: Icon(Icons.movie_outlined,
                                  size: 18, color: p.flurry)),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stat.favoriteTitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 13,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              color: p.glacier,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'favorite of the month'
                            '${stat.favoriteTotal > 0 ? ' · ${stat.favoriteTotal}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: p.flurry,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
