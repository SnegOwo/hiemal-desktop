import 'dart:math';

import 'package:hiemal/util/list_status.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart' show BaseNode;

/// One month of watch activity, derived from the profile history feed.
class MonthlyWatchStat {
  const MonthlyWatchStat({
    required this.month,
    required this.total,
    required this.items,
    this.favoriteId,
    this.favoriteTitle,
    this.favoritePicture,
    this.favoriteTotal = 0,
    this.guessed = false,
  });

  final DateTime month;

  /// Episodes (anime) or chapters (manga) logged that month.
  final int total;

  /// Distinct titles logged that month.
  final int items;

  final String? favoriteId;
  final String? favoriteTitle;
  final String? favoritePicture;
  final int favoriteTotal;

  /// Worked out from the dates on the list, not logged at the time.
  final bool guessed;

  bool get isEmpty => total == 0;
}

/// Whole years of months, ending with the current one.
class MonthlyWatchStats {
  const MonthlyWatchStats({required this.category, required this.months});

  final String category;

  /// Oldest to newest; the last entry is the current month.
  final List<MonthlyWatchStat> months;

  int get currentIndex => months.isEmpty ? 0 : months.length - 1;

  factory MonthlyWatchStats.empty({
    String category = 'anime',
    DateTime? now,
    int count = 12,
  }) {
    final base = DateTime(now?.year ?? DateTime.now().year,
        now?.month ?? DateTime.now().month);
    final months = <MonthlyWatchStat>[
      for (var i = count - 1; i >= 0; i--)
        MonthlyWatchStat(
          month: DateTime(base.year, base.month - i),
          total: 0,
          items: 0,
        ),
    ];
    return MonthlyWatchStats(category: category, months: months);
  }

  /// Builds the month window from MAL's profile history rows.
  ///
  /// Only rows that describe an episode/chapter change are counted. The
  /// history endpoint does not return posters, so [pictureById] is used to
  /// attach the current list's poster to the favourite title when available.
  factory MonthlyWatchStats.fromHistory(
    UserHistoryData? data,
    String category, {
    DateTime? now,
    int count = 12,
    Map<int, String?> pictureById = const {},
    Iterable<BaseNode> list = const [],
    Map<int, DateTime> added = const {},
  }) {
    final clock = now ?? DateTime.now();
    final base = DateTime(clock.year, clock.month);
    final dated = _fromDates(list, added, clock);
    if (dated.isNotEmpty) {
      final first = dated.keys.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
      final year = int.parse(first.substring(0, 4));
      final month = int.parse(first.substring(5));
      final back = (base.year - year) * 12 + base.month - month + 1;
      // Whole years, and nobody scrolls back further than ten.
      count = max(count, min(120, (back / 12).ceil() * 12));
    }

    final totals = <String, int>{};
    final perShow = <String, Map<String, _ShowTally>>{};

    for (final datum in data?.data ?? const <Datum>[]) {
      if (!_countsAsActivity(datum.history, category)) continue;
      final when = parseHistoryTimestamp(datum.time, now: clock) ?? clock;
      final month = DateTime(when.year, when.month);
      final key = _monthKey(month);
      final title = (datum.title ?? '').trim();
      if (title.isEmpty) continue;

      totals[key] = (totals[key] ?? 0) + 1;
      final bucket = perShow.putIfAbsent(key, () => {});
      final tally = bucket.putIfAbsent(title, () => _ShowTally(title));
      tally.count++;
      tally.id ??= datum.id;
    }

    final months = <MonthlyWatchStat>[];
    for (var i = count - 1; i >= 0; i--) {
      final month = DateTime(base.year, base.month - i);
      final key = _monthKey(month);
      var shows = perShow[key];
      var total = totals[key] ?? 0;
      // The history feed only knows the last weeks, and nothing from before
      // someone kept a list. Whichever knows more is closer to the truth.
      final planned = dated[key];
      final sum = planned?.values.fold(0.0, (sum, show) => sum + show.exact);
      final guessed = sum != null && sum.round() > total;
      if (guessed) {
        total = sum.round();
        shows = {
          for (final MapEntry(:key, value: show) in planned!.entries)
            key: show..count = max(1, show.exact.round()),
        };
      }
      _ShowTally? favorite;
      if (shows != null) {
        final sorted = shows.values.toList()
          ..sort((a, b) {
            final byCount = b.count.compareTo(a.count);
            if (byCount != 0) return byCount;
            return a.title.toLowerCase().compareTo(b.title.toLowerCase());
          });
        favorite = sorted.first;
      }
      final pictureId = int.tryParse(favorite?.id ?? '');
      months.add(MonthlyWatchStat(
        month: month,
        total: total,
        guessed: guessed,
        items: shows?.length ?? 0,
        favoriteId: favorite?.id,
        favoriteTitle: favorite?.title,
        favoritePicture: pictureId == null ? null : pictureById[pictureId],
        favoriteTotal: favorite?.count ?? 0,
      ));
    }
    return MonthlyWatchStats(category: category, months: months);
  }

  /// What was watched when, going by when things were started and finished:
  /// spread evenly over the days in between.
  static Map<String, Map<String, _ShowTally>> _fromDates(
      Iterable<BaseNode> list, Map<int, DateTime> added, DateTime clock) {
    final months = <String, Map<String, _ShowTally>>{};
    final shows = [
      for (final node in list)
        if (listStatusOf(node) case final status?)
          if (status.finished != null && status.watched > 0)
            (node: node, status: status),
    ];
    // Many on one day is a list being filled in or synced, not a day in front
    // of a screen. Even with a real start, that end says nothing.
    final sameDay = <DateTime, int>{};
    DateTime day(DateTime time) =>
        DateTime.utc(time.year, time.month, time.day);
    for (final show in shows) {
      sameDay.update(day(show.status.finished!), (n) => n + 1,
          ifAbsent: () => 1);
    }
    for (final (:node, :status) in shows) {
      final end = day(status.finished!);
      if (end.isAfter(clock) || end.year < 1960) continue;
      final from = status.started == null ? null : day(status.started!);
      final known = from != null && from.isBefore(end);
      if (sameDay[end]! > 4) continue;
      final start = known ? from : end;
      final days = end.difference(start).inDays + 1;
      final title = node.content?.title ?? '';
      if (title.isEmpty) continue;
      for (var month = DateTime.utc(start.year, start.month);
          !month.isAfter(end);
          month = DateTime.utc(month.year, month.month + 1)) {
        final next = DateTime.utc(month.year, month.month + 1);
        final first = month.isBefore(start) ? start : month;
        final last =
            next.isAfter(end) ? end.add(const Duration(days: 1)) : next;
        final tally = (months[_monthKey(month)] ??= {})
            .putIfAbsent(title, () => _ShowTally(title));
        tally
          ..id ??= '${node.content?.id ?? ''}'
          ..exact += status.watched * last.difference(first).inDays / days;
      }
    }
    // Finished without a date: around when it was put on the list.
    final around = <(DateTime, String, int, int)>[];
    for (final node in list) {
      final status = listStatusOf(node);
      final id = node.content?.id;
      if (status == null ||
          status.status != 'completed' ||
          status.watched < 1) {
        continue;
      }
      final end = status.finished;
      if (end != null && sameDay[day(end)]! <= 4) continue;
      final at = [
        if (status.started != null) day(status.started!),
        if (added[id] case final date?) day(date),
      ];
      final title = node.content?.title ?? '';
      if (at.isEmpty || title.isEmpty) continue;
      final when = at.reduce((a, b) => a.isAfter(b) ? a : b);
      if (when.isAfter(clock) || (end != null && when == day(end))) continue;
      around.add((when, title, id ?? 0, status.watched));
    }
    final together = <DateTime, int>{};
    for (final (date, _, _, _) in around) {
      together.update(date, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final (date, title, id, watched) in around) {
      if (together[date]! > 6) continue;
      (months[_monthKey(date)] ??= {})
          .putIfAbsent(title, () => _ShowTally(title))
        ..id ??= '$id'
        ..exact += watched;
    }
    return months;
  }

  static String _monthKey(DateTime month) =>
      '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';

  static bool _countsAsActivity(String? history, String category) {
    final text = history ?? '';
    if (text.trim().isEmpty) return false;
    final pattern = category == 'manga'
        ? RegExp(r'\b(?:ch|chap|chapter)\.?\s*\d+', caseSensitive: false)
        : RegExp(r'\b(?:ep|episode)\.?\s*\d+', caseSensitive: false);
    return pattern.hasMatch(text);
  }

  /// MAL history prints English dates relative to today ("Today, 1:20 PM",
  /// "Yesterday, ...", "Dec 16, 1:20 PM"). Missing years resolve to the
  /// current year, rolling back one year when the month would be in the
  /// future.
  static DateTime? parseHistoryTimestamp(String? raw, {DateTime? now}) {
    if (raw == null) return null;
    final value = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (value.isEmpty) return null;
    final clock = now ?? DateTime.now();
    final lower = value.toLowerCase();

    if (lower.startsWith('today')) {
      return DateTime(clock.year, clock.month, clock.day);
    }
    if (lower.startsWith('yesterday')) {
      final y = clock.subtract(const Duration(days: 1));
      return DateTime(y.year, y.month, y.day);
    }

    const monthNames = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    int? monthOf(String name) =>
        monthNames[name.toLowerCase().substring(0, 3)];

    // "Dec 30, 10:00 AM" / "Dec 30, 2026" / "December 30"
    final monthFirst =
        RegExp(r'^([A-Za-z]{3,9})\s+(\d{1,2})(?:,\s*|\s+)?(\d{4})?')
            .firstMatch(value);
    if (monthFirst != null) {
      final month = monthOf(monthFirst.group(1)!);
      if (month != null) {
        final day = int.parse(monthFirst.group(2)!);
        final explicitYear = int.tryParse(monthFirst.group(3) ?? '');
        return _resolveYearMonthDay(month, day, explicitYear, clock);
      }
    }

    // "30 Dec 2026" / "30 December"
    final dayFirst =
        RegExp(r'^(\d{1,2})\s+([A-Za-z]{3,9})(?:,\s*|\s+)?(\d{4})?')
            .firstMatch(value);
    if (dayFirst != null) {
      final month = monthOf(dayFirst.group(2)!);
      if (month != null) {
        final day = int.parse(dayFirst.group(1)!);
        final explicitYear = int.tryParse(dayFirst.group(3) ?? '');
        return _resolveYearMonthDay(month, day, explicitYear, clock);
      }
    }

    final iso = DateTime.tryParse(value);
    if (iso != null) return iso;
    return null;
  }

  static DateTime _resolveYearMonthDay(
      int month, int day, int? explicitYear, DateTime clock) {
    var year = explicitYear ?? clock.year;
    if (explicitYear == null && month > clock.month) year--;
    return DateTime(year, month, day.clamp(1, 31));
  }
}

class _ShowTally {
  _ShowTally(this.title);
  final String title;
  String? id;
  int count = 0;
  double exact = 0;
}
