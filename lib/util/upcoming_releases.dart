import 'package:hiemal_commons/commons.dart';
import 'package:hiemal/util/episode_alert_planner.dart';

/// One upcoming episode release plus the node/schedule to display or
/// notify about. Shared by the notification planner and the calendar so
/// both compute releases identically; anti-spam shaping stays in
/// [planNewEpisodeNotifications] and is NOT applied here.
class UpcomingRelease {
  final Node node;
  final ScheduleData scheduleData;
  final DateTime airTime;
  final int? episode;
  const UpcomingRelease({
    required this.node,
    required this.scheduleData,
    required this.airTime,
    this.episode,
  });
}

/// Release computation (no anti-spam shaping): LiveChart
/// [scheduleById] (timestamp+episode) wins when it is in the future;
/// otherwise the MAL broadcast (Asia/Tokyo weekday+start time) is the
/// fallback. [broadcastForMissing] is consulted only for nodes with no
/// future LiveChart entry and no broadcast of their own (e.g. local
/// profile entries) — callers decide which ids qualify.
Future<List<UpcomingRelease>> buildUpcomingReleases({
  required Iterable<Node> nodes,
  required Map<int, ScheduleData> scheduleById,
  required DateTime now,
  Duration horizon = const Duration(days: 7),
  Future<Broadcast?> Function(int animeId)? broadcastForMissing,
}) async {
  final cutoff = now.add(horizon);
  final out = <UpcomingRelease>[];
  for (final node in nodes) {
    final id = node.id;
    if (id == null || node.title == null) continue;
    if (node.status?.equals('finished_airing') ?? false) continue;
    final sd = scheduleById[id];
    DateTime? air;
    int? episode;
    ScheduleData? schedule;
    if (sd?.timestamp != null) {
      final t = DateTime.fromMillisecondsSinceEpoch(sd!.timestamp! * 1000);
      if (t.isAfter(now)) {
        air = t;
        episode = sd.episode;
        schedule = sd;
      }
    }
    if (air == null) {
      var broadcast = node.broadcast;
      if (broadcast == null && broadcastForMissing != null) {
        try {
          broadcast = await broadcastForMissing(id);
        } catch (_) {
          broadcast = null;
        }
      }
      if (broadcast != null) {
        air = nextBroadcastLocalTime(
          weekday: broadcast.dayOfTheWeek,
          startTime: broadcast.startTime,
          now: now,
        );
        if (air != null) {
          schedule = ScheduleData(
            timestamp: air.millisecondsSinceEpoch ~/ 1000,
            episode: episode,
          );
        }
      }
    }
    if (air == null || schedule == null) continue;
    if (!air.isAfter(now) || air.isAfter(cutoff)) continue;
    if (episode != null &&
        node.numEpisodes != null &&
        node.numEpisodes! > 0 &&
        episode > node.numEpisodes!) {
      continue;
    }
    out.add(UpcomingRelease(
      node: node,
      scheduleData: schedule,
      airTime: air,
      episode: episode,
    ));
  }
  out.sort((a, b) => a.airTime.compareTo(b.airTime));
  return out;
}

/// Group releases by local calendar day (midnight), chronological.
Map<DateTime, List<UpcomingRelease>> groupUpcomingByDay(
    List<UpcomingRelease> releases) {
  final out = <DateTime, List<UpcomingRelease>>{};
  for (final r in releases) {
    final day = DateTime(r.airTime.year, r.airTime.month, r.airTime.day);
    out.putIfAbsent(day, () => []).add(r);
  }
  return out;
}
