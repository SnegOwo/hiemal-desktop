import 'package:hiemal/util/list_status.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One anime watched during the year.
class RecapTitle {
  const RecapTitle({
    required this.id,
    required this.title,
    required this.finished,
    this.poster,
    this.mine = 0,
    this.mean = 0,
    this.episodes = 0,
    this.minutes = 0,
    this.started,
    this.aired,
    this.genres = const [],
    this.done = true,
  });

  final int id;
  final String title;
  final DateTime finished;
  final String? poster;
  final int mine;
  final double mean;
  final int episodes;
  final double minutes;
  final DateTime? started;

  /// The year it came out.
  final int? aired;

  /// Finished, and not just started or dropped.
  final bool done;

  /// In small letters: 'romance'.
  final List<String> genres;

  int? get days {
    final from = started;
    if (from == null || from.isAfter(finished)) return null;
    // Calendar days, whatever the clocks did in between.
    return DateTime.utc(finished.year, finished.month, finished.day)
            .difference(DateTime.utc(from.year, from.month, from.day))
            .inDays +
        1;
  }
}

/// A year of finished anime, worked out on the device from the list alone.
class YearRecap {
  YearRecap._(this.year, this.titles, this.unsure, this.including);

  final int year;

  /// In the order they were finished.
  final List<RecapTitle> titles;

  /// Finished, but nobody knows when: the ones added last come first.
  final List<RecapTitle> unsure;

  /// The same year, with some of the unsure ones in it after all.
  final YearRecap? Function(Set<int> picked) including;

  /// With fewer than this there is no story to tell.
  static const least = 5;

  static String _pickedKey(int year) => 'recap_picked_$year';

  static Future<Set<int>> picked(int year) async => {
        for (final id in (await SharedPreferences.getInstance())
                .getStringList(_pickedKey(year)) ??
            const <String>[])
          int.parse(id),
      };

  static Future<void> pick(int year, Set<int> ids) async =>
      (await SharedPreferences.getInstance())
          .setStringList(_pickedKey(year), [for (final id in ids) '$id']);

  /// The year to look back on, or null when it isn't the season for it.
  static int? yearFor(DateTime now) {
    if (now.month == 12 && now.day >= 10) return now.year;
    return now.month == 1 ? now.year - 1 : null;
  }

  static bool _planned(String? status) =>
      status == null || status.startsWith('plan_to');

  /// Everything watched counts, like on MyAnimeList's own look back: also what
  /// was dropped or isn't over yet.
  ///
  /// [added] is when something was put on the list, and [picked] what somebody
  /// said they watched this year.
  static YearRecap? from(Iterable<BaseNode> nodes, int year,
      {Map<int, DateTime> added = const {}, Set<int> picked = const {}}) {
    final done = [
      for (final node in nodes)
        if (node.content case final AnimeDetailed anime when anime.id != null)
          if (listStatusOf(node) case final status?
              when status.status == 'completed' ||
                  (status.watched > 0 && !_planned(status.status)))
            (anime: anime, status: status),
    ];
    // Nobody finishes five anime in a day. A pile like that is a list being
    // filled in, imported or synced, and its dates say nothing.
    String day(DateTime date) => '${date.year}-${date.month}-${date.day}';
    final perDay = <String, int>{};
    for (final (anime: _, :status) in done) {
      final date = status.finished ?? status.changed?.toLocal();
      if (date != null)
        perDay.update(day(date), (n) => n + 1, ifAbsent: () => 1);
    }
    bool piled(DateTime? date) => date != null && perDay[day(date)]! > 4;

    final titles = <RecapTitle>[];
    final unsure = <RecapTitle>[];
    for (final (:anime, :status) in done) {
      final id = anime.id!;
      final over = status.status == 'completed';
      final finished = piled(status.finished) ? null : status.finished;
      final started = status.finished != null &&
              status.started != null &&
              piled(status.finished) &&
              day(status.started!) == day(status.finished!)
          ? null
          : status.started;
      final aired = DateTime.tryParse('${anime.startDate ?? ''}');
      final changed = status.changed?.toLocal();
      // What was started, came out or was put on the list this year, and is
      // finished, was finished this year.
      final signs = [
        for (final sign in [
          started,
          aired,
          added[id],
          if (status.finished == null && !piled(changed)) changed,
        ])
          if (sign != null && sign.year == year) sign,
      ];
      DateTime? when = finished;
      if (when == null && signs.isNotEmpty) {
        when = signs.reduce((a, b) => a.isAfter(b) ? a : b);
      }
      if (when == null && picked.contains(id)) when = DateTime(year, 12, 31);
      // Of something long that goes on for years, nobody knows how much of it
      // was this one.
      final episodes =
          over || [finished, started, aired, added[id]].any((sign) => sign?.year == year)
              ? status.watched
              : 0;
      final title = RecapTitle(
        id: id,
        title: anime.title ?? '',
        finished: when ?? added[id] ?? DateTime(1970),
        poster: anime.mainPicture?.large ?? anime.mainPicture?.medium,
        mine: status.score,
        mean: anime.mean ?? 0,
        episodes: episodes,
        done: over,
        minutes: episodes * (anime.averageEpisodeDuration ?? 24 * 60) / 60,
        started: started,
        aired: aired?.year,
        genres: [
          for (final genre in anime.genres ?? const [])
            '${genre.name ?? ''}'.toLowerCase(),
        ],
      );
      if (when == null) {
        unsure.add(title);
      } else if (when.year == year) {
        titles.add(title);
        // Can be taken back.
        if (picked.contains(id) && signs.isEmpty && finished == null) {
          unsure.add(title);
        }
      }
    }
    titles.sort((a, b) => a.finished.compareTo(b.finished));
    unsure.sort((a, b) => b.finished.compareTo(a.finished));
    return titles.length < least
        ? null
        : YearRecap._(
            year,
            titles,
            unsure,
            (picked) => from(nodes, year, added: added, picked: picked),
          );
  }

  late final int finished = titles.where((t) => t.done).length;
  late final int episodes = titles.fold(0, (sum, t) => sum + t.episodes);
  late final double hours = titles.fold(0.0, (sum, t) => sum + t.minutes) / 60;

  /// Best first: your score, then what everyone thought.
  late final List<RecapTitle> scored = titles.where((t) => t.mine > 0).toList()
    ..sort((a, b) =>
        a.mine != b.mine ? b.mine.compareTo(a.mine) : b.mean.compareTo(a.mean));

  /// Everybody, the ones you loved in front.
  late final List<RecapTitle> cast = [
    ...scored,
    ...titles.where((t) => t.mine == 0),
  ];

  int withScore(int score) => scored.where((t) => t.mine == score).length;

  /// The score you gave the most, the higher one when it's a tie.
  late final int usual = [for (var s = 10; s > 0; s--) s]
      .reduce((a, b) => withScore(b) > withScore(a) ? b : a);

  /// What you gave on average, and what everyone else gave the same titles.
  late final (double, double)? averages = () {
    final both = scored.where((t) => t.mean > 0).toList();
    if (both.length < least) return null;
    double mean(num Function(RecapTitle) of) =>
        both.fold(0.0, (sum, t) => sum + of(t)) / both.length;
    return (mean((t) => t.mine), mean((t) => t.mean));
  }();

  /// Where you and everyone else disagree the most.
  late final RecapTitle? disagreement = () {
    RecapTitle? found;
    double gap(RecapTitle t) => (t.mine - t.mean).abs();
    for (final t in titles) {
      if (t.mine == 0 || t.mean == 0 || gap(t) < 1.5) continue;
      if (found == null || gap(t) > gap(found)) found = t;
    }
    return found;
  }();
}
