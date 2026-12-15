class PlannedAlert {
  final int index;
  final int episode;
  final DateTime date;

  const PlannedAlert(this.index, this.episode, this.date);
}

/// One upcoming episode release, before anti-spam shaping.
class EpisodeRelease {
  final int animeId;
  final String title;
  final int? episode;
  final DateTime airTime;
  const EpisodeRelease({
    required this.animeId,
    required this.title,
    required this.airTime,
    this.episode,
  });
}

/// One notification to schedule: a single release, or a digest of several.
class PlannedNotification {
  final int id;
  final DateTime date;
  final List<EpisodeRelease> releases;
  final bool isDigest;
  const PlannedNotification({
    required this.id,
    required this.date,
    required this.releases,
    required this.isDigest,
  });
  String get title {
    if (isDigest) return '${releases.length} new episodes are out';
    final r = releases.first;
    return r.episode != null
        ? 'Episode ${r.episode} of ${r.title} is out'
        : 'A new episode of ${r.title} is out';
  }

  String get body {
    if (isDigest) {
      final names = releases.take(3).map((r) =>
          r.episode != null ? '${r.title} — Ep ${r.episode}' : r.title).join(', ');
      final extra = releases.length > 3 ? ', +${releases.length - 3} more' : '';
      return '$names$extra';
    }
    return 'now available to watch';
  }
}

int _stableHash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

/// Stable per (title, episode#): rescheduling replaces, never duplicates.
int stableNotificationId(int animeId, int? episode) =>
    _stableHash('hiemal:$animeId:${episode ?? 0}');

const _weekdayMap = {
  'monday': 1,
  'tuesday': 2,
  'wednesday': 3,
  'thursday': 4,
  'friday': 5,
  'saturday': 6,
  'sunday': 7,
};

/// Next future local wall-time for a MAL broadcast (weekday + HH:mm in
/// Asia/Tokyo, UTC+9, no DST). UTC math internally so the Tokyo weekday
/// is honoured before conversion; [localOffsetMinutes] is injectable
/// for deterministic tests. `now` must be a local DateTime.
DateTime? nextBroadcastLocalTime({
  required String? weekday,
  required String? startTime,
  required DateTime now,
  int broadcastOffsetMinutes = 9 * 60,
  int? localOffsetMinutes,
}) {
  final target = _weekdayMap[weekday?.toLowerCase()];
  if (target == null || startTime == null) return null;
  final parts = startTime.split(':');
  if (parts.length < 2) return null;
  final hh = int.tryParse(parts[0]);
  final mm = int.tryParse(parts[1]);
  if (hh == null || mm == null || hh < 0 || mm < 0 || mm > 59) return null;
  final localOffset = localOffsetMinutes ?? now.timeZoneOffset.inMinutes;
  final nowUtc = now.toUtc();
  final tokyoNow = nowUtc.add(Duration(minutes: broadcastOffsetMinutes));
  for (var delta = 0; delta <= 7; delta++) {
    final day = DateTime.utc(tokyoNow.year, tokyoNow.month, tokyoNow.day + delta);
    if (day.weekday != target) continue;
    final tokyoWall = day.add(Duration(hours: hh, minutes: mm));
    final instantUtc = tokyoWall.subtract(Duration(minutes: broadcastOffsetMinutes));
    if (!instantUtc.isAfter(nowUtc)) continue;
    final wall = instantUtc.add(Duration(minutes: localOffset));
    return DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute);
  }
  return null;
}

bool _inQuietHours(DateTime t) => t.hour >= 23 || t.hour < 8;

/// 23:00-07:59 folds to 08:00 (same morning, or next day after 23:00).
DateTime deferQuietHours(DateTime t) {
  if (t.hour >= 23) return DateTime(t.year, t.month, t.day + 1, 8);
  if (t.hour < 8) return DateTime(t.year, t.month, t.day, 8);
  return t;
}

String _hourKey(DateTime t) =>
    '${t.year}-${t.month}-${t.day} ${t.hour}';

/// Anti-spam shaping: drop past/out-of-horizon, dedupe (title, episode),
/// quiet-hours deferral, coalesce >=3 in one hour into a digest,
/// max 3 notifications per local day (a digest counts as one).
List<PlannedNotification> planNewEpisodeNotifications(
  List<EpisodeRelease> releases, {
  required DateTime now,
  Duration horizon = const Duration(days: 7),
  int maxPerDay = 3,
}) {
  final cutoff = now.add(horizon);
  final byKey = <String, EpisodeRelease>{};
  for (final r in releases) {
    if (!r.airTime.isAfter(now) || r.airTime.isAfter(cutoff)) continue;
    final key = '${r.animeId}:${r.episode ?? 0}';
    final prev = byKey[key];
    if (prev == null || r.airTime.isBefore(prev.airTime)) byKey[key] = r;
  }
  final buckets = <String, List<EpisodeRelease>>{};
  final effective = <EpisodeRelease, DateTime>{};
  for (final r in byKey.values) {
    final eff = deferQuietHours(r.airTime);
    effective[r] = eff;
    buckets.putIfAbsent(_hourKey(eff), () => []).add(r);
  }
  final planned = <PlannedNotification>[];
  for (final entry in buckets.entries) {
    final members = entry.value
      ..sort((a, b) => effective[a]!.compareTo(effective[b]!));
    final quietBucket = members.any((r) => _inQuietHours(r.airTime));
    if (members.length >= 3 || (quietBucket && members.length > 1)) {
      final key =
          'digest:${entry.key}:${members.map((r) => '${r.animeId}:${r.episode ?? 0}').join(',')}';
      planned.add(PlannedNotification(
        id: _stableHash(key),
        date: effective[members.first]!,
        releases: List.unmodifiable(members),
        isDigest: true,
      ));
    } else {
      for (final r in members) {
        planned.add(PlannedNotification(
          id: stableNotificationId(r.animeId, r.episode),
          date: effective[r]!,
          releases: [r],
          isDigest: false,
        ));
      }
    }
  }
  planned.sort((a, b) => a.date.compareTo(b.date));
  final perDay = <String, int>{};
  final out = <PlannedNotification>[];
  for (final p in planned) {
    final day = '${p.date.year}-${p.date.month}-${p.date.day}';
    final count = perDay[day] ?? 0;
    if (count >= maxPerDay) continue;
    perDay[day] = count + 1;
    out.add(p);
  }
  return out;
}

List<PlannedAlert> planEpisodeAlerts({
  required int nextEpisode,
  required DateTime nextAirDate,
  required DateTime now,
  int? totalEpisodes,
  int horizon = 4,
}) {
  final alerts = <PlannedAlert>[];
  for (var i = 0; i < horizon; i++) {
    final episode = nextEpisode + i;
    if (totalEpisodes != null && totalEpisodes > 0 && episode > totalEpisodes) {
      break;
    }
    final date = nextAirDate.add(Duration(days: 7 * i));
    if (date.isBefore(now)) continue;
    alerts.add(PlannedAlert(i, episode, date));
  }
  return alerts;
}
