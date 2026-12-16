import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/util/local_profile_service.dart';

class LocalSyncResult {
  final int pushed;
  final int failed;
  const LocalSyncResult(this.pushed, this.failed);
  int get total => pushed + failed;
}

/// One-way bridge: a local-profile user connects MAL, so their local
/// library is pushed to their MAL list, then the local flag is cleared
/// (MAL mode). The local files stay on disk, so disconnecting restores
/// local mode. Records carry no type field today (see recordWatched),
/// so this syncs anime only.
class LocalMalSync {
  /// Local default status 'watched' (and anything non-canonical) is not
  /// a MAL status; a watched show is a completed one.
  static String _malStatus(Map entry) {
    final status = LocalProfileService.statusOf(entry);
    return LocalProfileService.statusOrder.contains(status)
        ? status
        : 'completed';
  }

  static Future<LocalSyncResult> syncLocalToMal() async {
    final service = LocalProfileService.i;
    if (!service.useLocal) {
      return const LocalSyncResult(0, 0);
    }
    if (service.watchedCount == 0) {
      // Only called after a successful MAL auth: nothing to push, so
      // MAL mode wins — clear the flag (files stay on disk) or every
      // useLocal gate keeps showing the local profile forever.
      await service.clearLocalChoice();
      return const LocalSyncResult(0, 0);
    }
    // Backup first, flag untouched: the export file on disk is what makes
    // the switch reversible. export()'s share step is skipped on purpose.
    await service.writeExport();

    var pushed = 0, failed = 0;
    for (final raw in service.watched.entries) {
      final entry =
          raw.value is Map ? Map<String, dynamic>.from(raw.value as Map) : null;
      final id = entry == null
          ? 0
          : (entry['id'] as num?)?.toInt() ?? int.tryParse(raw.key) ?? 0;
      if (entry == null || id <= 0) {
        failed++;
        continue;
      }
      final score = (entry['score'] as num?)?.toInt() ?? 0;
      final episodes = (entry['episodes'] as num?)?.toInt() ?? 0;
      try {
        // Per-entry failure returns null / throws here without stopping
        // the rest of the library.
        final result = await MalUser.updateMyAnimeListStatus(
          id,
          status: _malStatus(entry),
          score: score > 0 ? score : null,
          numEpisodesWatched: episodes,
        );
        if (result != null) {
          pushed++;
        } else {
          failed++;
        }
      } catch (e) {
        logHiemal(e);
        failed++;
      }
    }

    if (pushed > 0) await service.clearLocalChoice();
    if (pushed + failed > 0) {
      showToast(failed == 0
          ? 'synced $pushed from your local library 🐧'
          : 'synced $pushed, $failed didn\'t make it — your local copy is still here 🐧');
    }
    return LocalSyncResult(pushed, failed);
  }
}
