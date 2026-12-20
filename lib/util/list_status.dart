import 'package:hiemal_commons/hiemal_commons.dart';

/// Where an entry stands on a list. The status sits on the entry or on the
/// title inside it depending on who answered, and the other one can be there
/// but empty.
({
  String? status,
  int score,
  int watched,
  DateTime? started,
  DateTime? finished,
  DateTime? changed
})? listStatusOf(BaseNode node) {
  for (final status in [node.myListStatus, node.content?.myListStatus]) {
    if (status is MyAnimeListStatus && status.status != null) {
      return (
        status: status.status,
        score: status.score ?? 0,
        watched: status.numEpisodesWatched ?? 0,
        started: status.startDate,
        finished: status.finishDate,
        changed: status.updatedAt,
      );
    }
    if (status is MyMangaListStatus && status.status != null) {
      return (
        status: status.status,
        score: status.score ?? 0,
        watched: status.numChaptersRead ?? 0,
        started: status.startDate,
        finished: status.finishDate,
        changed: status.updatedAt,
      );
    }
  }
  return null;
}
