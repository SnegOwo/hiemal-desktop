import 'package:hiemal/api/anilist/anilist_client.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/util/list_status.dart';

/// A finish date nobody ever gave.
class MadeUpDate {
  const MadeUpDate(this.category, this.malId, this.title, this.date);

  final String category;
  final int malId;
  final String title;
  final DateTime date;
}

/// Until 0.2.0 a sync could give half a list the day of the sync as its finish
/// date: AniList wrote down today when it wasn't told, and that was copied to
/// MyAnimeList. This finds those dates and takes them out again on both sides.
class MadeUpDates {
  MadeUpDates._();

  /// Fewer than this on one day could be a very good day.
  static const _pile = 5;

  static Future<List<MadeUpDate>> find() async {
    final found = <MadeUpDate>[];
    for (final category in const ['anime', 'manga']) {
      final mal =
          await MalUser.getAllUserListMal('@me', category, fromCache: false);
      final ani = {
        for (final entry in await AniListUser.fetchEntriesForSync(category,
            forceRefresh: true))
          if (entry['media'] is Map && entry['media']['idMal'] is num)
            (entry['media']['idMal'] as num).toInt(): entry,
      };
      final piles = <DateTime, List<MadeUpDate>>{};
      for (final node in mal.data ?? const []) {
        final id = node.content?.id, status = listStatusOf(node);
        final entry = ani[id];
        final finished = status?.finished, changed = status?.changed;
        final written = entry?['updatedAt'];
        if (id == null || finished == null || changed == null) continue;
        if (status?.status != 'completed' || written is! num) continue;
        final date = DateTime(finished.year, finished.month, finished.day);
        final theirs = DateTime.fromMillisecondsSinceEpoch(
            written.toInt() * 1000,
            isUtc: true);
        // AniList has the very same day, it is the day AniList was written to,
        // and MyAnimeList only got it after that.
        if (_date(entry!['completedAt']) != date) continue;
        if (theirs.difference(date).inHours.abs() > 48) continue;
        if (!changed.isAfter(theirs)) continue;
        piles
            .putIfAbsent(date, () => [])
            .add(MadeUpDate(category, id, node.content?.title ?? '', date));
      }
      for (final pile in piles.values) {
        if (pile.length >= _pile) found.addAll(pile);
      }
    }
    return found;
  }

  static DateTime? _date(Object? fuzzy) {
    if (fuzzy is! Map || fuzzy['year'] == null) return null;
    return DateTime(fuzzy['year'] as int, (fuzzy['month'] as int?) ?? 1,
        (fuzzy['day'] as int?) ?? 1);
  }

  /// Takes the date out on both sides and checks that it is gone. Everything
  /// else about the entry stays as it is.
  static Future<bool> remove(MadeUpDate it) async {
    while (true) {
      try {
        if (!await AniListUser.clearFinishDate(it.malId, it.category)) {
          return false;
        }
        break;
      } on AniListException catch (e) {
        if (e.statusCode != 429) rethrow;
        await Future<void>.delayed(
            Duration(seconds: (e.retryAfterSeconds ?? 30).clamp(1, 120) + 1));
      }
    }
    if (it.category == 'manga') {
      final left =
          await MalUser.updateMyMangaListStatusMal(it.malId, endDate: '');
      return left != null && left.finishDate == null;
    }
    final left =
        await MalUser.updateMyAnimeListStatusMal(it.malId, endDate: '');
    return left != null && left.finishDate == null;
  }
}
