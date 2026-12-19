import 'package:flutter/foundation.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/main.dart' show user;
import 'package:hiemal/user/user.dart' show AuthStatus;
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

/// Total episode count for a local entry, when one was ever stored.
/// Local entries normally carry no total (recordWatched has no such field),
/// in which case this is null and no cap applies.
int? knownTotalEpisodes(Map<String, dynamic> entry) {
  for (final key in const [
    'totalEpisodes',
    'numEpisodes',
    'num_episodes',
    'total',
  ]) {
    final value = (entry[key] as num?)?.toInt();
    if (value != null && value > 0) return value;
  }
  return null;
}

/// The entry after one "+1 episode" tap: episodes + 1, completed when that
/// reaches a known total, still watching otherwise. Null when already at
/// (or past) a known total.
({int episodes, String status})? advanceWatchingEntry(
    Map<String, dynamic> entry) {
  final current = (entry['episodes'] as num?)?.toInt() ?? 0;
  final next = current + 1;
  final total = knownTotalEpisodes(entry);
  if (total != null && next > total) return null;
  final status = (total != null && next == total)
      ? 'completed'
      : (entry['status'] as String?) ?? 'watching';
  return (episodes: next, status: status);
}

/// One show being watched, from the local profile or from MAL. [localEntry]
/// is the stored map for local shows (recordWatched rebuilds from it).
class WatchEntry {
  WatchEntry({
    required this.id,
    required this.title,
    required this.picture,
    required this.episodes,
    required this.total,
    required this.isMal,
    this.localEntry,
    this.node,
    this.updatedAt,
  });

  final int id;
  final String title;
  final String? picture;
  int episodes;
  final int? total;
  final bool isMal;
  final Map<String, dynamic>? localEntry;
  final Node? node;
  final DateTime? updatedAt;

  bool get atCap => total != null && episodes >= total!;
  double? get progress =>
      total == null ? null : (episodes / total!).clamp(0.0, 1.0);

  Node get detailNode =>
      node ??
      Node(
        id: id,
        title: title,
        mainPicture: Picture(large: picture, medium: picture),
      );
}

int? _intOf(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('$value');
}

String? _pictureOf(dynamic value) {
  if (value is! String || value.isEmpty || value == 'null') return null;
  return value;
}

/// Genre names as recordWatched stores them (List<String>); older entries
/// may hold maps, so read both shapes the way contenteditwidget does.
List<String>? _entryGenres(Map<String, dynamic> entry) {
  final stored = entry['genres'];
  if (stored is! List) return null;
  return [
    for (final g in stored) g is Map ? '${g['name']}' : '$g',
  ];
}

/// True when MAL is the active library: authenticated and not in the
/// local-only gate (mirrors the startup gate in notifservice).
bool get malLibraryActive {
  if (LocalProfileService.i.useLocal) return false;
  try {
    return user.status == AuthStatus.AUTHENTICATED;
  } catch (_) {
    return false;
  }
}

List<WatchEntry> localWatching() {
  final rows = <WatchEntry>[];
  for (final entry in LocalProfileService.i.entriesByStatus('watching')) {
    if (entry['category'] == 'manga') continue;
    final id = _intOf(entry['id']);
    if (id == null) continue;
    rows.add(WatchEntry(
      id: id,
      title: '${entry['title'] ?? 'entry #$id'}',
      picture: _pictureOf(entry['picture']),
      episodes: _intOf(entry['episodes']) ?? 0,
      total: knownTotalEpisodes(entry),
      isMal: false,
      localEntry: entry,
    ));
  }
  return rows;
}

/// [local] plus the MAL watching list; the local copy wins on a shared id.
Future<List<WatchEntry>> mergeMalWatching(
  List<WatchEntry> local, {
  bool fromCache = true,
}) async {
  final result = await MalUser.getMyContentList(
    category: 'anime',
    status: 'watching',
    limit: 1000,
    fromCache: fromCache,
  );
  final seen = local.map((row) => row.id).toSet();
  final merged = [...local];
  for (final nodeEntry in result.data ?? []) {
    final node = nodeEntry.content;
    final id = node?.id;
    if (node == null || id == null || !seen.add(id)) continue;
    final status = nodeEntry.myListStatus;
    final mine = status is MyAnimeListStatus ? status : null;
    final total = node.numEpisodes;
    merged.add(WatchEntry(
      id: id,
      title: node.title ?? 'entry #$id',
      picture: _pictureOf(node.mainPicture?.large) ??
          _pictureOf(node.mainPicture?.medium),
      episodes: mine?.numEpisodesWatched ?? 0,
      total: total != null && total > 0 ? total : null,
      isMal: true,
      node: node,
      updatedAt: mine?.updatedAt,
    ));
  }
  return merged;
}

/// Persists [episodes] for [row]. Returns false when MAL refuses, so the
/// caller can roll back.
Future<bool> saveWatchProgress(
    WatchEntry row, int episodes, String status) async {
  if (row.isMal) {
    final result = await MalUser.updateMyAnimeListStatus(
      row.id,
      numEpisodesWatched: episodes,
      status: status,
    );
    return result != null;
  }
  final entry = row.localEntry;
  await LocalProfileService.i.recordWatched(
    row.id,
    entry?['title'] as String?,
    episodes: episodes,
    status: status,
    score: (entry?['score'] as num?)?.toInt(),
    genres: entry == null ? null : _entryGenres(entry),
    picture: row.picture,
    category: entry?['category'] as String?,
  );
  return true;
}

/// What you are watching right now, most recent first, shared by the
/// sidebar and the Home hero so both move together on "+1".
class WatchingNow extends ChangeNotifier {
  WatchingNow._();
  static final WatchingNow i = WatchingNow._();

  List<WatchEntry> entries = [];
  bool loaded = false;
  Future<void>? _inFlight;
  DateTime? _freshAt;

  static const Duration _staleAfter = Duration(minutes: 2);

  /// Cached list first so something shows at once, then MAL's own when the
  /// last answer is older than [_staleAfter]. Cheap to call often.
  Future<void> refresh() async {
    if (!loaded) await load();
    final fresh = _freshAt;
    if (fresh != null && DateTime.now().difference(fresh) < _staleAfter) {
      return;
    }
    await load(fromCache: false);
  }

  Future<void> load({bool fromCache = true}) =>
      _inFlight ??= _load(fromCache).whenComplete(() => _inFlight = null);

  Future<void> _load(bool fromCache) async {
    var rows = localWatching();
    try {
      if (malLibraryActive) {
        rows = await mergeMalWatching(rows, fromCache: fromCache);
      }
    } catch (e) {
      debugPrint('watching list failed: $e');
      if (loaded) return;
    }
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    // Local shows keep their stored order on top; sort is stable per key.
    rows.sort((a, b) =>
        (b.updatedAt ?? epoch).compareTo(a.updatedAt ?? epoch));
    // MAL keeps a show under watching after its last episode (rewatches,
    // forgotten status); there is no next episode to offer for those.
    entries = rows.where((row) => !row.atCap).toList();
    loaded = true;
    if (!fromCache) _freshAt = DateTime.now();
    notifyListeners();
  }

  /// One more (or, with -1, one less) episode. Shows it at once and rolls
  /// back when saving fails; returns whether it was saved.
  Future<bool> step(WatchEntry entry, [int delta = 1]) async {
    final before = entry.episodes;
    final next = before + delta;
    if (next < 0 || (entry.total != null && next > entry.total!)) return false;
    entry.episodes = next;
    notifyListeners();
    try {
      final status = entry.total != null && next >= entry.total!
          ? 'completed'
          : 'watching';
      if (await saveWatchProgress(entry, next, status)) return true;
    } catch (e) {
      debugPrint('episode update failed: $e');
    }
    entry.episodes = before;
    notifyListeners();
    return false;
  }
}