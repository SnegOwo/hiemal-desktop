import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/anilist/anilist_client.dart';
import 'package:hiemal/api/anilist/anilist_models.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One list entry reduced to the fields both services understand.
class _SyncEntry {
  final int malId;
  final String? status;
  final int? score;
  final int? progress;
  final int? volumes;
  final bool repeating;
  final int? repeat;
  final String? notes;
  final DateTime? startDate;
  final DateTime? finishDate;
  final DateTime? updatedAt;

  _SyncEntry({
    required this.malId,
    required this.status,
    required this.score,
    required this.progress,
    required this.volumes,
    required this.repeating,
    required this.repeat,
    required this.notes,
    required this.startDate,
    required this.finishDate,
    required this.updatedAt,
  });
}

String? _statusOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.status;
  if (status is MyMangaListStatus) return status.status;
  return null;
}

int? _scoreOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.score;
  if (status is MyMangaListStatus) return status.score;
  return null;
}

int? _progressOf(MyListStatus? status, String category) {
  if (category == 'manga') {
    return status is MyMangaListStatus ? status.numChaptersRead : null;
  }
  return status is MyAnimeListStatus ? status.numEpisodesWatched : null;
}

int? _volumesOf(MyListStatus? status) =>
    status is MyMangaListStatus ? status.numVolumesRead : null;

bool _repeatingOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.isRewatching == true;
  if (status is MyMangaListStatus) return status.isRereading == true;
  return false;
}

int? _repeatCountOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.numTimesRewatched;
  if (status is MyMangaListStatus) return status.numTimesReread;
  return null;
}

String? _notesOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.comments;
  if (status is MyMangaListStatus) return status.comments;
  return null;
}

DateTime? _startOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.startDate;
  if (status is MyMangaListStatus) return status.startDate;
  return null;
}

DateTime? _finishOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.finishDate;
  if (status is MyMangaListStatus) return status.finishDate;
  return null;
}

DateTime? _updatedAtOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.updatedAt;
  if (status is MyMangaListStatus) return status.updatedAt;
  return null;
}

DateTime? _parseFuzzy(Object? raw) {
  if (raw is! Map) return null;
  final value = fuzzyDateToMalString(Map<String, dynamic>.from(raw));
  return value == null ? null : DateTime.tryParse(value);
}

_SyncEntry? _fromMalNode(BaseNode node, String category) {
  final id = node.content?.id;
  if (id == null) return null;
  final status = node.myListStatus;
  return _SyncEntry(
    malId: id,
    status: _statusOf(status),
    score: _scoreOf(status),
    progress: _progressOf(status, category),
    volumes: _volumesOf(status),
    repeating: _repeatingOf(status),
    repeat: _repeatCountOf(status),
    notes: _notesOf(status),
    startDate: _startOf(status),
    finishDate: _finishOf(status),
    updatedAt: _updatedAtOf(status),
  );
}

_SyncEntry? _fromAniListEntry(
    Map<String, dynamic> entry, String category, String scoreFormat) {
  final media = entry['media'];
  if (media is! Map) return null;
  final idMal = media['idMal'];
  if (idMal is! num) return null;
  final status = anilistStatusToMalStatus(
      entry['status'] is String ? entry['status'] as String : null, category);
  final score = anilistScoreToMal(
      entry['score'] is num ? entry['score'] as num : null, scoreFormat);
  final updatedAt = entry['updatedAt'];
  return _SyncEntry(
    malId: idMal.toInt(),
    status: status,
    score: score,
    progress: entry['progress'] is num ? (entry['progress'] as num).toInt() : null,
    volumes: entry['progressVolumes'] is num
        ? (entry['progressVolumes'] as num).toInt()
        : null,
    repeating: entry['status'] == 'REPEATING',
    repeat: entry['repeat'] is num ? (entry['repeat'] as num).toInt() : null,
    notes: entry['notes'] is String ? entry['notes'] as String : null,
    startDate: _parseFuzzy(entry['startedAt']),
    finishDate: _parseFuzzy(entry['completedAt']),
    updatedAt: updatedAt is num
        ? DateTime.fromMillisecondsSinceEpoch(updatedAt.toInt() * 1000,
            isUtc: true)
            .toLocal()
        : null,
  );
}

String? _formatDate(DateTime? date) {
  if (date == null) return null;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-${two(date.month)}-${two(date.day)}';
}

bool _sameDate(DateTime? a, DateTime? b) =>
    _formatDate(a) == _formatDate(b);

/// AniList fills in today's date by itself when an entry is saved without one.
/// When MAL already had the entry in that state and knows no date, a date from
/// the very day AniList was written to is that guess, not a memory.
_SyncEntry _withoutGuesses(_SyncEntry ani, _SyncEntry mal) {
  bool guessed(DateTime? theirs, DateTime? ours) =>
      ours == null &&
      theirs != null &&
      ani.status == mal.status &&
      ani.updatedAt != null &&
      _nearDay(theirs, ani.updatedAt!);
  final start = guessed(ani.startDate, mal.startDate);
  final finish = guessed(ani.finishDate, mal.finishDate);
  if (!start && !finish) return ani;
  return _SyncEntry(
    malId: ani.malId,
    status: ani.status,
    score: ani.score,
    progress: ani.progress,
    volumes: ani.volumes,
    repeating: ani.repeating,
    repeat: ani.repeat,
    notes: ani.notes,
    startDate: start ? null : ani.startDate,
    finishDate: finish ? null : ani.finishDate,
    updatedAt: ani.updatedAt,
  );
}

/// The same day, or one next to it: AniList's day is not everybody's.
bool _nearDay(DateTime a, DateTime b) =>
    DateTime.utc(a.year, a.month, a.day)
        .difference(DateTime.utc(b.year, b.month, b.day))
        .inDays
        .abs() <=
    1;

bool _sameEntry(_SyncEntry a, _SyncEntry b, String category) {
  if (a.status != b.status || a.score != b.score || a.repeating != b.repeating) {
    return false;
  }
  if ((a.progress ?? 0) != (b.progress ?? 0)) return false;
  if ((a.repeat ?? 0) != (b.repeat ?? 0)) return false;
  if ((a.notes ?? '') != (b.notes ?? '')) return false;
  if (!_sameDate(a.startDate, b.startDate)) return false;
  if (!_sameDate(a.finishDate, b.finishDate)) return false;
  if (category == 'manga' && (a.volumes ?? 0) != (b.volumes ?? 0)) return false;
  return true;
}

/// True when the AniList entry is newer; false when MAL is newer; null when
/// the timestamps are missing or equal (caller falls back to the active
/// profile).
bool? _aniListIsNewer(_SyncEntry a, _SyncEntry m) {
  final at = a.updatedAt;
  final mt = m.updatedAt;
  if (at != null && mt != null) {
    if (at.isAfter(mt)) return true;
    if (mt.isAfter(at)) return false;
    return null;
  }
  if (at != null) return true;
  if (mt != null) return false;
  return null;
}

enum _SyncOp { writeMal, writeAniList }

enum _SyncWriteOutcome { ok, failed, skipped }

bool _isManga(String category) => category == 'manga';

Future<bool> _writeMal(_SyncEntry e, String category) async {
  final start = _formatDate(e.startDate);
  final finish = _formatDate(e.finishDate);
  if (_isManga(category)) {
    final result = await MalUser.updateMyMangaListStatusMal(
      e.malId,
      status: e.status,
      score: e.score,
      numVolumesRead: e.volumes,
      isRereading: e.repeating,
      numChaptersRead: e.progress,
      numTimesReread: e.repeat,
      comments: e.notes,
      startDate: start,
      endDate: finish,
    );
    return result != null;
  }
  final result = await MalUser.updateMyAnimeListStatusMal(
    e.malId,
    status: e.status,
    score: e.score,
    isRewatching: e.repeating,
    numEpisodesWatched: e.progress,
    numTimesRewatched: e.repeat,
    comments: e.notes,
    startDate: start,
    endDate: finish,
  );
  return result != null;
}

Future<bool> _writeAniList(_SyncEntry e, String category) async {
  final start = _formatDate(e.startDate);
  final finish = _formatDate(e.finishDate);
  if (_isManga(category)) {
    final result = await AniListUser.updateMyMangaListStatus(
      e.malId,
      status: e.status,
      score: e.score,
      numVolumesRead: e.volumes,
      isRereading: e.repeating,
      numChaptersRead: e.progress,
      numTimesReread: e.repeat,
      comments: e.notes,
      startDate: start,
      endDate: finish,
      exactDates: true,
      throwOnRateLimit: true,
      throwOnNotFound: true,
    );
    return result != null;
  }
  final result = await AniListUser.updateMyAnimeListStatus(
    e.malId,
    status: e.status,
    score: e.score,
    isRewatching: e.repeating,
    numEpisodesWatched: e.progress,
    numTimesRewatched: e.repeat,
    comments: e.notes,
    startDate: start,
    endDate: finish,
    exactDates: true,
    throwOnRateLimit: true,
    throwOnNotFound: true,
  );
  return result != null;
}

class _PlannedWrite {
  final String category;
  final _SyncEntry entry;
  final _SyncOp op;
  _PlannedWrite(this.category, this.entry, this.op);
}

/// Reconciles the MAL and AniList lists. Entry-level winner = most recently
/// updated; entries only on one side are added to the other.
class AccountSync extends ChangeNotifier {
  static const _dirtyKey = 'accountSyncDirty';

  /// Set once the owner of these two accounts agreed to merge them.
  static const _agreedKey = 'accountSyncAgreed';
  static final AccountSync instance = AccountSync._();
  AccountSync._();

  bool running = false;
  int total = 0;
  int done = 0;
  int failed = 0;
  int skipped = 0;
  String? message;
  DateTime? lastFinished;

  Future<void>? _inFlight;

  double get progress => total == 0 ? 0 : done / total;

  Future<void> syncNow() {
    if (_inFlight != null) return _inFlight!;
    final future = _run();
    _inFlight = future.whenComplete(() => _inFlight = null);
    return _inFlight!;
  }

  Future<void> syncIfDirty() async {
    if (!user.hasBothAccounts || !user.syncBothAccounts) return;
    final prefs = await SharedPreferences.getInstance();
    // Catching up is a full merge. Nobody gets one they did not agree to.
    if (prefs.getBool(_dirtyKey) != true) return;
    if (prefs.getBool(_agreedKey) != true) return;
    await syncNow();
  }

  static Future<void> agree() async =>
      (await SharedPreferences.getInstance()).setBool(_agreedKey, true);

  /// Another pair of accounts, or a no: what was left to catch up on, and the
  /// permission to do so, belonged to the old one.
  static Future<void> forget() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_dirtyKey);
    await prefs.remove(_agreedKey);
  }

  static Future<void> markDirty() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dirtyKey, true);
  }

  Future<void> _waitForAniListLimit(AniListException err) async {
    final waitSeconds = (err.retryAfterSeconds ?? 30).clamp(1, 120);
    message = 'AniList rate limit reached - waiting ${waitSeconds}s...';
    notifyListeners();
    await Future<void>.delayed(Duration(seconds: waitSeconds + 1));
  }

  /// AniList answers a burst with 429 plus Retry-After. Wait out the window
  /// and retry the same write; the caller keeps the sync dirty so an app
  /// restart resumes the same plan if the wait is interrupted.
  Future<_SyncWriteOutcome> _writeAniListResilient(
      _SyncEntry e, String category) async {
    while (true) {
      try {
        return await _writeAniList(e, category)
            ? _SyncWriteOutcome.ok
            : _SyncWriteOutcome.failed;
      } on AniListException catch (err) {
        if (err.statusCode == 404) {
          logHiemal('sync: skipped ${e.malId} ($category): no accessible '
              'AniList entry');
          return _SyncWriteOutcome.skipped;
        }
        if (err.statusCode != 429) {
          logHiemal(err);
          return _SyncWriteOutcome.failed;
        }
        await _waitForAniListLimit(err);
        if (!user.hasBothAccounts || !user.syncBothAccounts) {
          message = 'Sync paused because list sync was turned off.';
          notifyListeners();
          return _SyncWriteOutcome.failed;
        }
      } catch (err) {
        logHiemal(err);
        return _SyncWriteOutcome.failed;
      }
    }
  }

  Future<void> _prefetchAniListIdsResilient(
      List<int> ids, String category) async {
    while (true) {
      try {
        await AniListUser.prefetchMediaIdsForSync(ids, category);
        return;
      } on AniListException catch (err) {
        if (err.statusCode != 429) {
          logHiemal(err);
          return;
        }
        await _waitForAniListLimit(err);
        if (!user.hasBothAccounts || !user.syncBothAccounts) return;
      } catch (err) {
        logHiemal(err);
        return;
      }
    }
  }

  Future<void> _run() async {
    if (!user.hasBothAccounts || !user.syncBothAccounts) {
      message = 'Connect both accounts and enable list sync first.';
      notifyListeners();
      return;
    }
    running = true;
    failed = 0;
    skipped = 0;
    total = 0;
    done = 0;
    message = 'Preparing sync…';
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      // Mark the job dirty before writing: if the app is killed mid-merge,
      // the next launch resumes from the (idempotent) diff instead of losing
      // the user's confirmed merge.
      await prefs.setBool(_dirtyKey, true);
      final plans = <_PlannedWrite>[];
      for (final category in const ['anime', 'manga']) {
        final malResult = await MalUser.getAllUserListMal('@me', category,
            fromCache: false);
        final aniEntries =
            await AniListUser.fetchEntriesForSync(category, forceRefresh: true);
        final scoreFormat = await AniListUser.viewerScoreFormat;

        final malMap = <int, _SyncEntry>{};
        for (final node in malResult.data ?? const <BaseNode>[]) {
          final entry = _fromMalNode(node, category);
          if (entry != null) malMap[entry.malId] = entry;
        }
        final aniMap = <int, _SyncEntry>{};
        for (final raw in aniEntries) {
          final entry = _fromAniListEntry(raw, category, scoreFormat);
          if (entry != null) aniMap[entry.malId] = entry;
        }

        final ids = {...malMap.keys, ...aniMap.keys};
        for (final id in ids) {
          final malEntry = malMap[id];
          var aniEntry = aniMap[id];
          if (malEntry != null && aniEntry != null) {
            aniEntry = _withoutGuesses(aniEntry, malEntry);
          }
          if (malEntry == null && aniEntry == null) continue;
          if (malEntry != null && aniEntry != null) {
            if (_sameEntry(malEntry, aniEntry, category)) continue;
            final aniNewer = _aniListIsNewer(aniEntry, malEntry) ??
                (user.provider == AccountProvider.anilist);
            if (aniNewer) {
              plans.add(_PlannedWrite(category, aniEntry, _SyncOp.writeMal));
            } else {
              plans.add(_PlannedWrite(category, malEntry, _SyncOp.writeAniList));
            }
          } else if (malEntry != null) {
            plans.add(_PlannedWrite(category, malEntry, _SyncOp.writeAniList));
          } else if (aniEntry != null) {
            plans.add(_PlannedWrite(category, aniEntry, _SyncOp.writeMal));
          }
        }
      }

      var completedAll = true;
      final prefetch = <String, Set<int>>{};
      for (final plan in plans) {
        if (plan.op == _SyncOp.writeAniList) {
          prefetch.putIfAbsent(plan.category, () => <int>{}).add(plan.entry.malId);
        }
      }
      for (final item in prefetch.entries) {
        if (!user.hasBothAccounts || !user.syncBothAccounts) {
          completedAll = false;
          message = 'Sync paused because list sync was turned off.';
          notifyListeners();
          break;
        }
        await _prefetchAniListIdsResilient(item.value.toList(), item.key);
      }
      total = plans.length;
      done = 0;
      if (completedAll && total > 0) {
        message = 'Syncing 0 / $total…';
      }
      notifyListeners();
      if (completedAll) {
        for (final plan in plans) {
          if (!user.hasBothAccounts || !user.syncBothAccounts) {
            completedAll = false;
            message = 'Sync paused because list sync was turned off.';
            notifyListeners();
            break;
          }
          // Batch-resolve the AniList media ids above, leaving one write per
          // entry. Pace those at ~60/minute, under AniList's ~90/minute
          // ceiling; any 429 is handled with its Retry-After window. MAL
          // allows ~3 writes/second.
          await Future<void>.delayed(Duration(
              milliseconds: plan.op == _SyncOp.writeAniList ? 1000 : 340));
          final outcome = switch (plan.op) {
            _SyncOp.writeMal => await _writeMal(plan.entry, plan.category)
                ? _SyncWriteOutcome.ok
                : _SyncWriteOutcome.failed,
            _SyncOp.writeAniList =>
              await _writeAniListResilient(plan.entry, plan.category),
          };
          if (outcome == _SyncWriteOutcome.failed) {
            failed++;
            logHiemal('sync: ${plan.op.name} failed for '
                '${plan.category} MAL id ${plan.entry.malId}');
          } else if (outcome == _SyncWriteOutcome.skipped) {
            skipped++;
          }
          done++;
          message = 'Syncing $done / $total…';
          notifyListeners();
        }
      }
      if (completedAll && failed == 0) {
        await prefs.setBool(_dirtyKey, false);
      } else {
        await prefs.setBool(_dirtyKey, true);
      }
      if (completedAll) {
        if (failed == 0) {
          if (skipped > 0) {
            message = '$skipped could not be added to AniList '
                '(not found or adult). Everything else is in sync.';
          } else {
            message = total == 0 ? 'Already in sync.' : 'Synced $total entries.';
          }
        } else {
          message = 'Synced ${done - failed - skipped} of $done; $failed failed'
              '${skipped > 0 ? ', $skipped skipped' : ''}. Try again.';
        }
      }
      lastFinished = DateTime.now();
      user.notifyProfileChanged();
    } catch (e) {
      logHiemal(e);
      failed++;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_dirtyKey, true);
      } catch (_) {}
      message = 'Sync failed: $e';
    } finally {
      running = false;
      notifyListeners();
    }
  }
}
