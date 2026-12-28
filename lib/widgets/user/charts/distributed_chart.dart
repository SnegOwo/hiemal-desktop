import 'dart:collection';

import 'package:collection/collection.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/util/insight_service.dart';
import 'package:hiemal/widgets/barchart.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/hiemal/fade_blur.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/selectbottom.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

/// Table width under which the rows-per-page selector is dropped from the
/// pagination footer: the label alone is ~174dp at this theme's text size.
const double _rowsPerPageMinWidth = 600;

class ScoreItemDistributionWidget extends StatefulWidget {
  final Map<String, Map<String, ScoreItem>> scoreItemMap;
  final List<String> titleList;
  final List<String> availableFilters;
  final String category;
  final String title;
  final String notEnoughDataMsg;
  final bool Function(ScoreItem item, String selectedFilter)? onItemFilter;
  final String? Function(ScoreItem item) onItemName;
  final String itemColumnName;
  final void Function(ScoreItem item)? onItemPress;

  /// Wide desktop side-by-side embedding (hover card in ExpandedCard).
  final bool wide;
  const ScoreItemDistributionWidget({
    required this.scoreItemMap,
    required this.titleList,
    required this.category,
    this.availableFilters = const [],
    required this.title,
    this.onItemFilter,
    required this.notEnoughDataMsg,
    required this.onItemName,
    this.onItemPress,
    required this.itemColumnName,
    this.wide = false,
  });

  @override
  State<ScoreItemDistributionWidget> createState() =>
      _ScoreItemDistributionWidgetState();
}

class _ScoreItemDistributionWidgetState
    extends State<ScoreItemDistributionWidget> {
  int _selectedDataSetIndex = -1;
  int _rowsPerPage = 5;
  bool _sortAscending = false;
  int _sortColumnIndex = 2;
  late List<String> _availableFilters;
  String _selectedFilter = S.current.Select;
  late Set<String> _uniqueItemNameSet;
  late Map<String, Map<String, ScoreItem>> _scoreItemMap;

  @override
  void initState() {
    super.initState();
    _availableFilters = [...widget.availableFilters];
    if (_availableFilters.isNotEmpty) {
      _availableFilters.insert(0, S.current.Select);
    }
    _setScoreItemMap();
    _scoreItemMap['completed']
        ?.values
        .where((e) => !_uniqueItemNameSet.contains(e.genre?.name))
        .toList();
  }

  void _setScoreItemMap() {
    if (S.current.Select.equals(_selectedFilter)) {
      _scoreItemMap = _copyMap(widget.scoreItemMap);
      _setUniqueItemNames(_scoreItemMap);
      _scoreItemMap = _sortMapAscending(_scoreItemMap);
    } else {
      final copyMap = _copyMap(widget.scoreItemMap);
      final map = Map.fromEntries(
        copyMap.entries.expand<MapEntry<String, Map<String, ScoreItem>>>((e) {
          final list = e.value.entries.expand<MapEntry<String, ScoreItem>>((f) {
            final item = f.value;
            if (widget.onItemFilter != null) {
              if (widget.onItemFilter!(item, _selectedFilter)) {
                return [f];
              }
            }
            return [];
          }).toList();
          if (list.isEmpty) {
            return [];
          } else {
            return [MapEntry(e.key, Map.fromEntries(list))];
          }
        }),
      );
      _setUniqueItemNames(map);
      _scoreItemMap = _sortMapAscending(map);
    }
  }

  void _setUniqueItemNames(Map<String, Map<String, ScoreItem>> map) {
    _uniqueItemNameSet = {};
    final Set<String> uniqueItemNameSet = SplayTreeSet();
    for (var mapE in map.entries) {
      for (final element in mapE.value.entries) {
        var name = widget.onItemName(element.value);
        if (name != null) uniqueItemNameSet.add(name);
      }
    }
    _uniqueItemNameSet.addAll(uniqueItemNameSet);
    for (final entry in map.entries) {
      for (final name in _uniqueItemNameSet) {
        entry.value.putIfAbsent(name, () => ScoreItem(0, 0, 0.0));
      }
    }
  }

  Map<String, Map<String, ScoreItem>> _copyMap(
      Map<String, Map<String, ScoreItem>> map) {
    return Map.fromEntries(map.entries.map((e) => MapEntry(
        e.key,
        Map.fromEntries(
            e.value.entries.map((f) => MapEntry(f.key, f.value))))));
  }

  Map<String, Map<String, ScoreItem>> _sortMapAscending(
      Map<String, Map<String, ScoreItem>> map) {
    return Map.fromEntries(
      map.entries.map(
        (e) => MapEntry(
          e.key,
          SplayTreeMap.from(Map.fromEntries(
            e.value.entries.map((f) => MapEntry(f.key, f.value)),
          )),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var length = _uniqueItemNameSet.length;
    final rows = length.clamp(0, 8) + (length > 8 ? 1 : 0);
    return ExpandedCard(
      title: widget.title,
      // The bars are 33 tall each; more leaves a hole under the title.
      height: length < 3
          ? 180
          : ShellScope.of(context)
              ? rows * 33.0 + 8
              : rows * 36.0 + 16,
      useCard: false,
      wide: widget.wide,
      child: _uniqueItemNameSet.length >= 3
          ? _rankedBars()
          : Padding(
              padding: const EdgeInsets.all(12.0),
              child: Text(widget.notEnoughDataMsg),
            ),
      bottom: _bottomWidget(),
      expandedChild: _dataTable(),
      actions: [
        if (_availableFilters.isNotEmpty)
          SelectButton(
            selectedOption: _selectedFilter,
            options: _availableFilters,
            showSelectWhenNull: true,
            child: S.current.Select.equals(_selectedFilter)
                ? Icon(Icons.filter_alt)
                : Icon(Icons.filter_alt_off),
            onChanged: _onFilterChange,
          ),
      ],
    );
  }

  _onFilterChange(String value) {
    _selectedFilter = value;
    _selectedDataSetIndex = -1;
    _setScoreItemMap();
    setState(() {});
  }

  Widget _rankedBars() {
    // Full-list counts summed across statuses (or the tapped status only).
    final totals = <String, RankedBarEntry>{};
    for (final status in _scoreItemMap.entries) {
      if (_selectedDataSetIndex != -1 &&
          NodeStatusValue.fromString(status.key).index !=
              _selectedDataSetIndex) {
        continue;
      }
      for (final item in status.value.values) {
        final name = widget.onItemName(item)?.standardize();
        if (name == null || name.isEmpty) continue;
        final prev = totals[name];
        totals[name] = RankedBarEntry(
          name,
          (prev?.count ?? 0) + item.count,
          item: prev?.item ?? item,
        );
      }
    }
    return AnimatedSwitcher(
      duration: HiemalMotion.reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      switchInCurve: Curves.easeInOut,
      switchOutCurve: Curves.easeInOut,
      transitionBuilder: HiemalFadeBlur.switcher,
      child: RankedBars(
        key: ValueKey('ranked-$_selectedFilter-$_selectedDataSetIndex'),
        entries: totals.values.toList(),
        othersLabel: S.current.Others,
        onTap: widget.onItemPress == null
            ? null
            : (item) => widget.onItemPress!(item),
      ),
    );
  }

  Widget _dataTable() {
    // One row per studio. The map holds a bucket per (studio, status), so a
    // studio the user has in several statuses used to be listed once per
    // status; sum those buckets and take the mean over scored entries only,
    // dropping studios with no scored entry (they had no mean to show).
    final totals = <String, ScoreItem>{};
    for (final item in _scoreItemMap.entries
        .where((e) =>
            _selectedDataSetIndex == -1 ||
            NodeStatusValue.fromString(e.key).index == _selectedDataSetIndex)
        .map((e) => e.value)
        .expand((element) => element.values)) {
      final name = widget.onItemName(item);
      if (name == null || name.trim().isEmpty) continue;
      final key = name.trim().toLowerCase();
      final prev = totals[key];
      if (prev == null) {
        totals[key] = ScoreItem(item.count, item.sum, 0.0,
            studio: item.studio, author: item.author)
          ..scored = item.scored;
      } else {
        prev.count += item.count;
        prev.sum += item.sum;
        prev.scored += item.scored;
      }
    }
    for (final item in totals.values) {
      item.mean = item.scored > 0 ? item.sum / item.scored : 0.0;
    }
    var items = totals.values.where((e) => e.scored > 0);
    if (_sortColumnIndex != -1) {
      items = items.sorted((a, b) {
        int comparison;
        if (_sortColumnIndex == 1) {
          comparison = a.mean.compareTo(b.mean);
        } else {
          comparison = a.count.compareTo(b.count);
        }
        return _sortAscending ? comparison : -comparison;
      });
    }
    final onItemPress = widget.onItemPress;
    final dataRows = items.map((e) {
      final itemName = widget.onItemName(e)?.standardize();
      final _itemText = Text(
        '$itemName',
        textAlign: TextAlign.start,
      );
      return DataRow(
        cells: [
          DataCell(onItemPress == null
              ? _itemText
              : PlainButton(
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                  onPressed: () => onItemPress(e),
                  child: _itemText,
                )),
          DataCell(Text('${e.mean.toStringAsFixed(2)}')),
          DataCell(Text('${e.count}')),
        ],
      );
    }).toList();
    // The M3 footer scrolls horizontally (reverse: true), which clipped the
    // "Rows per page" label off the left edge on phones. Dropping the
    // selector leaves the range + arrows, which fit any phone width.
    return LayoutBuilder(builder: (context, constraints) {
      final showRowsPerPage = constraints.maxWidth >= _rowsPerPageMinWidth;
      return PaginatedDataTable(
        columns: [
          DataColumn(
            label: Text(widget.itemColumnName),
          ),
          DataColumn(
            label: Text(S.current.Mean_Score),
            onSort: _onSort,
          ),
          DataColumn(
            label: Text(S.current.Count),
            onSort: _onSort,
          ),
        ],
        sortAscending: _sortAscending,
        sortColumnIndex: _sortColumnIndex,
        horizontalMargin: 12,
        columnSpacing: 16,
        source: _DataSource(
          dataRows: dataRows,
        ),
        rowsPerPage: _rowsPerPage,
        availableRowsPerPage: [5, 10, 20, 50],
        onRowsPerPageChanged: showRowsPerPage
            ? (newRowsPerPage) {
                setState(() {
                  if (newRowsPerPage != null) _rowsPerPage = newRowsPerPage;
                });
              }
            : null,
      );
    });
  }

  void _onSort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
    });
  }

  void _onIndexChange(int index) {
    _selectedDataSetIndex = index;
    setState(() {});
  }

  Widget _bottomWidget() {
    return Wrap(
      children: widget.titleList
          .asMap()
          .map((index, value) {
            final isSelected = index == _selectedDataSetIndex;
            final color = Color(getStatusColor(index));
            return MapEntry(
              index,
              GestureDetector(
                onTap: () => _onIndexChange((_selectedDataSetIndex == -1 ||
                        _selectedDataSetIndex != index)
                    ? index
                    : -1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  height: 26,
                  decoration: BoxDecoration(
                    color: isSelected ? color : Colors.transparent,
                    borderRadius: BorderRadius.circular(46),
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeInToLinear,
                        padding: EdgeInsets.all(isSelected ? 8 : 6),
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.white : color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInToLinear,
                        style: TextStyle(
                            // color: isSelected ? Theme.of(context).textTheme. : Colors.blue,
                            ),
                        child: Text(value),
                      ),
                    ],
                  ),
                ),
              ),
            );
          })
          .values
          .toList(),
    );
  }
}

/// One ranked-bar row: [label], full-list [count], optional tap payload.
class RankedBarEntry {
  const RankedBarEntry(this.label, this.count, {this.item});
  final String label;
  final int count;
  final ScoreItem? item;
}

/// Sorted desc by count (label breaks ties); rows past [top] fold into one
/// trailing Others entry. Zero-count rows drop out.
List<RankedBarEntry> rankTopWithOthers(List<RankedBarEntry> input,
    {int top = 8, String othersLabel = 'Others'}) {
  final sorted = input.where((e) => e.count > 0).toList()
    ..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.label.compareTo(b.label);
    });
  if (sorted.length <= top) return sorted;
  return [
    ...sorted.take(top),
    RankedBarEntry(othersLabel, sorted.skip(top).map((e) => e.count).sum),
  ];
}

/// Instantly readable replacement for the radial/radar spoke chart:
/// ranked horizontal bars, top 8 + Others, count and % at each bar end.
class RankedBars extends StatelessWidget {
  const RankedBars(
      {super.key,
      required this.entries,
      this.othersLabel = 'Others',
      this.onTap});
  final List<RankedBarEntry> entries;
  final String othersLabel;
  final void Function(ScoreItem item)? onTap;

  @override
  Widget build(BuildContext context) {
    final rows = rankTopWithOthers(entries, othersLabel: othersLabel);
    final total = rows.map((e) => e.count).sum;
    if (total == 0) return const SizedBox.shrink();
    final max = rows.first.count;
    final p = HiemalPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, row) in rows.indexed)
          _RankedBarRow(
            key: ValueKey('ranked-bar-${row.label}'),
            label: row.label,
            count: row.count,
            fraction: max == 0 ? 0 : row.count / max,
            percent: total == 0 ? 0 : (100 * row.count / total).round(),
            index: i,
            color: Color.lerp(p.glacier, p.rimeStrong,
                rows.length <= 1 ? 0 : i / (rows.length - 1))!,
            isOthers: row.label == othersLabel,
            onTap: row.item == null || onTap == null
                ? null
                : () => onTap!(row.item!),
          ),
      ],
    );
  }
}

class _RankedBarRow extends StatefulWidget {
  const _RankedBarRow({
    super.key,
    required this.label,
    required this.count,
    required this.fraction,
    required this.percent,
    required this.index,
    required this.color,
    required this.isOthers,
    this.onTap,
  });
  final String label;
  final int count;
  final double fraction;
  final int percent;
  final int index;
  final Color color;
  final bool isOthers;
  final VoidCallback? onTap;

  @override
  State<_RankedBarRow> createState() => _RankedBarRowState();
}

class _RankedBarRowState extends State<_RankedBarRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void initState() {
    super.initState();
    if (HiemalMotion.reduceMotionGlobal) {
      _c.value = 1;
    } else {
      Future.delayed(Duration(milliseconds: 40 * widget.index), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void didUpdateWidget(covariant _RankedBarRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Data switch under a surviving row: regrow from 0 over 300ms.
    if (oldWidget.fraction != widget.fraction ||
        oldWidget.count != widget.count) {
      if (HiemalMotion.reduceMotionGlobal) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final textStyle = TextStyle(
      fontFamily: 'Geist',
      fontSize: 13,
      fontWeight: widget.isOthers ? FontWeight.w500 : FontWeight.w700,
      color: widget.isOthers ? p.flurry : p.glacier,
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(spacing: 8, children: [
        SizedBox(
          width: 104,
          child: Text(widget.label,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: textStyle),
        ),
        Expanded(
          child: SizedBox(
            height: 14,
            child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(
                  decoration: BoxDecoration(
                      color: p.rime, borderRadius: BorderRadius.circular(999))),
              AnimatedBuilder(
                animation: _c,
                builder: (_, __) => Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    key: ValueKey('ranked-bar-fill-${widget.label}'),
                    widthFactor:
                        (widget.fraction * Curves.easeOut.transform(_c.value))
                            .clamp(0.0, 1.0),
                    child: Container(
                      height: 14,
                      decoration: BoxDecoration(
                          color: widget.color,
                          borderRadius: BorderRadius.circular(999)),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
        SizedBox(
          width: 72,
          child: Text('${widget.count} · ${widget.percent}%',
              maxLines: 1,
              textAlign: TextAlign.right,
              style: textStyle.copyWith(
                  fontWeight: FontWeight.w500, color: p.flurry)),
        ),
      ]),
    );
    if (widget.onTap == null) return row;
    return GestureDetector(onTap: widget.onTap, child: row);
  }
}

class _DataSource extends DataTableSource {
  final List<DataRow> dataRows;

  _DataSource({
    required this.dataRows,
  });

  @override
  DataRow? getRow(int index) {
    return dataRows[index];
  }

  @override
  int get rowCount => dataRows.length;

  @override
  bool get isRowCountApproximate => false;

  @override
  int get selectedRowCount => 0;

  @override
  void sort<T>(Comparable<T> getField(DataRow row), bool ascending) {
    dataRows.sort((a, b) {
      final aValue = getField(a);
      final bValue = getField(b);
      return ascending
          ? Comparable.compare(aValue, bValue)
          : Comparable.compare(bValue, aValue);
    });
  }
}
