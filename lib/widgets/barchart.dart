import 'package:collection/collection.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/widgets/loading/expandedwidget.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:intl/intl.dart';

class ExpandedCard extends StatefulWidget {
  final String title;
  final Widget child;
  final Widget expandedChild;
  final Widget? bottom;
  /// Null: as tall as the child.
  final double? height;
  final double? width;
  final bool useCard;
  final List<Widget>? actions;

  /// Wide desktop side-by-side embedding: hover border/fill shell.
  /// Default false keeps every narrow caller byte-identical.
  final bool wide;
  const ExpandedCard({
    super.key,
    required this.title,
    required this.child,
    required this.expandedChild,
    this.height = 220.0,
    this.useCard = true,
    this.bottom,
    this.width,
    this.actions,
    this.wide = false,
  });

  @override
  State<ExpandedCard> createState() => _ExpandedCardState();
}

class _ExpandedCardState extends State<ExpandedCard> {
  bool isExpanded = false;
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    final bottom = widget.bottom;
    final shell = widget.wide && ShellScope.of(context);
    final content = conditional(
        on: widget.useCard && !shell,
        parent: (p0) => Card(child: p0),
        child: Padding(
          padding: EdgeInsets.all(shell ? 20 : 8),
          child: Column(
            children: [
              Padding(
                padding: shell
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(
                    horizontal: 12.0, vertical: 10.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (widget.actions != null) ...[
                      SB.w10,
                      ...widget.actions!,
                    ],
                  ],
                ),
              ),
              SB.h15,
              SizedBox(
                height: widget.height,
                width: widget.width,
                child: widget.child,
              ),
              if (bottom != null) ...[
                conditional(
                  on: widget.useCard && !shell,
                  parent: (p0) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: p0,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: bottom),
                      SB.w10,
                      _accordionIcon(),
                    ],
                  ),
                ),
                if (!shell) SB.h15,
              ],
              ExpandedSection(
                expand: isExpanded,
                child: widget.expandedChild,
              ),
            ],
          ),
        ),
    );
    if (!widget.wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        child: content,
      );
    }
    final p = HiemalPalette.of(context);
    if (shell) {
      return DecoratedBox(
        decoration:
            BoxDecoration(color: p.drift, borderRadius: HiemalShape.card),
        child: content,
      );
    }
    return MouseRegion(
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        child: AnimatedContainer(
          duration: HiemalMotion.micro,
          curve: HiemalMotion.air,
          padding: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            color: _hovered ? p.snowbank : p.drift,
            border: Border.all(color: _hovered ? p.rimeStrong : p.rime),
            borderRadius: HiemalShape.card,
          ),
          child: ClipRRect(
            borderRadius: HiemalShape.card,
            child: content,
          ),
        ),
      ),
    );
  }

  IconButton _accordionIcon() {
    return IconButton.filledTonal(
      onPressed: () {
        setState(() {
          isExpanded = !isExpanded;
        });
      },
      icon: Icon(
          isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
    );
  }
}

class BarChartWidget extends StatefulWidget {
  final List<List<num>> data;
  final Widget Function(double value, TitleMeta meta) getTitlesWidget;
  final Color Function(int outerIndex, int innerIndex) getColor;
  final BarTooltipItem? Function(BarChartGroupData, int, BarChartRodData, int)?
      getTooltipItem;

  const BarChartWidget({
    super.key,
    required this.getTitlesWidget,
    required this.data,
    required this.getColor,
    this.getTooltipItem,
  });

  @override
  State<BarChartWidget> createState() => _BarChartWidgetState();
}

class _BarChartWidgetState extends State<BarChartWidget> {
  int _touchIndex = -1;
  late num max;

  @override
  void initState() {
    super.initState();
    max = widget.data.expand((e) => e).max;
  }

  @override
  Widget build(BuildContext context) {
    return _barChart();
  }

  bool isShadowBar(int rodIndex) => rodIndex == 1;
  BarChart _barChart() {
    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.center,
        groupsSpace: 12,
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: widget.getTooltipItem,
            getTooltipColor: (group) => Theme.of(context).cardColor,
            direction: TooltipDirection.auto,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
          ),
          handleBuiltInTouches: false,
          touchCallback: _onTouchCallback,
        ),
        titlesData: _titlesData(),
        borderData: FlBorderData(
          show: false,
        ),
        barGroups: widget.data
            .mapIndexed((index, value) => _makeGroupData(index, value,
                maxY: max.toDouble(), isTouched: _touchIndex == index))
            .toList(),
        gridData: const FlGridData(show: false),
      ),
    );
  }

  void _onTouchCallback(FlTouchEvent event, barTouchResponse) {
    if (!event.isInterestedForInteractions ||
        barTouchResponse == null ||
        barTouchResponse.spot == null) {
      setState(() {
        _touchIndex = -1;
      });
      return;
    }
    final rodIndex = barTouchResponse.spot!.touchedRodDataIndex;
    if (isShadowBar(rodIndex)) {
      setState(() {
        _touchIndex = -1;
      });
      return;
    }
    setState(() {
      _touchIndex = barTouchResponse.spot!.touchedBarGroupIndex;
    });
  }

  FlTitlesData _titlesData() {
    return FlTitlesData(
      show: true,
      rightTitles: const AxisTitles(
        sideTitles: SideTitles(showTitles: false),
      ),
      topTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          getTitlesWidget: (value, meta) => SideTitleWidget(
            axisSide: meta.axisSide,
            space: 5,
            child: Text(
                NumberFormat.compact()
                    .format(_sumValues(widget.data[value.toInt()])),
                style: Theme.of(context).textTheme.labelSmall),
          ),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          getTitlesWidget: (value, meta) => widget.getTitlesWidget(
            value,
            meta,
          ),
          reservedSize: 42,
        ),
      ),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: false,
        ),
      ),
    );
  }

  BarChartGroupData _makeGroupData(
    int x,
    List<num> values, {
    bool isTouched = false,
    double width = 19,
    double maxY = 20,
  }) {
    double _fromY = 0;
    List<MapEntry<num, MapEntry<double, double>>> rodItems = [];
    values.forEach((e) {
      final toY = _fromY + e;
      rodItems.add(MapEntry(e, MapEntry(_fromY, toY)));
      _fromY = toY;
    });
    final sum = _sumValues(values);
    return BarChartGroupData(
      x: x,
      groupVertically: true,
      showingTooltipIndicators: isTouched ? [0] : [],
      barRods: [
        BarChartRodData(
          toY: sum,
          width: width,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(6),
          ),
          rodStackItems: rodItems.mapIndexed((index, e) {
            final barColor = widget.getColor(x, index.toInt());
            return BarChartRodStackItem(
              e.value.key,
              e.value.value,
              isTouched ? _lighten(barColor, 50) : barColor,
              BorderSide(
                color: isTouched
                    ? _lighten(Theme.of(context).dividerColor, 50)
                    : Colors.transparent,
                width: isTouched ? 2 : 0,
              ),
            );
          }).toList(),
          backDrawRodData: BackgroundBarChartRodData(
            show: true,
            toY: maxY,
            color: Theme.of(context).canvasColor,
          ),
        )
      ],
    );
  }

  double _sumValues(List<num> values) {
    return values
        .map((e) => e.toDouble())
        .reduce((value, element) => (value + element).toDouble());
  }

  Color _lighten(Color c, [int percent = 10]) {
    assert(1 <= percent && percent <= 100);
    var p = percent / 100;
    return Color.fromARGB(
        c.alpha,
        c.red + ((255 - c.red) * p).round(),
        c.green + ((255 - c.green) * p).round(),
        c.blue + ((255 - c.blue) * p).round());
  }
}

