import 'package:hiemal_commons/commons.dart';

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

  bool get isEmpty => total == 0;
}

/// A fixed-length window of months ending with the current one.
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
  }) {
    final clock = now ?? DateTime.now();
    final base = DateTime(clock.year, clock.month);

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
      final shows = perShow[key];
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
        total: totals[key] ?? 0,
        items: shows?.length ?? 0,
        favoriteId: favorite?.id,
        favoriteTitle: favorite?.title,
        favoritePicture: pictureId == null ? null : pictureById[pictureId],
        favoriteTotal: favorite?.count ?? 0,
      ));
    }
    return MonthlyWatchStats(category: category, months: months);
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
}
