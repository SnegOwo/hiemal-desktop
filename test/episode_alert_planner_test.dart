import 'package:hiemal/util/episode_alert_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  final firstAir = DateTime.utc(2026, 1, 3, 15);

  test('plans the next episodes one week apart with their own numbers', () {
    final alerts = planEpisodeAlerts(
      nextEpisode: 5,
      nextAirDate: firstAir,
      now: now,
    );

    expect(alerts.map((a) => a.episode), [5, 6, 7, 8]);
    expect(alerts.map((a) => a.index), [0, 1, 2, 3]);
    expect(alerts[1].date.difference(alerts[0].date), const Duration(days: 7));
  });

  test('never plans past the last episode of the show', () {
    final alerts = planEpisodeAlerts(
      nextEpisode: 11,
      nextAirDate: firstAir,
      now: now,
      totalEpisodes: 12,
    );

    expect(alerts.map((a) => a.episode), [11, 12]);
  });

  test('plans nothing once every episode has aired', () {
    final alerts = planEpisodeAlerts(
      nextEpisode: 13,
      nextAirDate: firstAir,
      now: now,
      totalEpisodes: 12,
    );

    expect(alerts, isEmpty);
  });

  test('treats an unknown episode count as open ended but bounded', () {
    for (final total in [null, 0]) {
      final alerts = planEpisodeAlerts(
        nextEpisode: 1,
        nextAirDate: firstAir,
        now: now,
        totalEpisodes: total,
      );
      expect(alerts, hasLength(4));
    }
  });

  test('skips alerts whose time has already passed', () {
    final alerts = planEpisodeAlerts(
      nextEpisode: 5,
      nextAirDate: firstAir,
      now: firstAir.add(const Duration(days: 8)),
    );

    expect(alerts.map((a) => a.episode), [7, 8]);
  });

  group('new-episode anti-spam planner', () {
    EpisodeRelease rel(int id, DateTime t, {int? ep}) =>
        EpisodeRelease(animeId: id, title: 'Show $id', airTime: t, episode: ep);

    test('broadcast Tokyo weekday converts to local, skipping past', () {
      // Wed 2026-01-07 10:00 at UTC+0. Tokyo Wed 23:00 = Wed 14:00 UTC.
      final now = DateTime.utc(2026, 1, 7, 10);
      final next = nextBroadcastLocalTime(
        weekday: 'wednesday',
        startTime: '23:00',
        now: now,
        localOffsetMinutes: 0,
      );
      expect(next, DateTime(2026, 1, 7, 14));
      // Already aired today in Tokyo (20:00 JST = 11:00 UTC < ... use 09:00 JST = 00:00)
      final past = nextBroadcastLocalTime(
        weekday: 'wednesday',
        startTime: '09:00',
        now: now,
        localOffsetMinutes: 0,
      );
      expect(past, DateTime(2026, 1, 14, 0));
      // Weekday shift: Sat 01:00 JST = Fri 16:00 UTC.
      final shifted = nextBroadcastLocalTime(
        weekday: 'saturday',
        startTime: '01:00',
        now: DateTime.utc(2026, 1, 7, 10),
        localOffsetMinutes: 0,
      );
      expect(shifted, DateTime(2026, 1, 9, 16));
      expect(nextBroadcastLocalTime(
              weekday: 'other', startTime: '10:00', now: now),
          isNull);
    });

    test('stable id is deterministic per title+episode', () {
      expect(stableNotificationId(21, 5), stableNotificationId(21, 5));
      expect(stableNotificationId(21, 5), isNot(stableNotificationId(21, 6)));
      expect(stableNotificationId(21, 5), isNot(stableNotificationId(22, 5)));
    });

    test('dedupe, past and horizon filtering', () {
      final now = DateTime(2026, 1, 7, 10);
      final p = planNewEpisodeNotifications([
        rel(1, now.subtract(const Duration(hours: 1)), ep: 3),
        rel(1, DateTime(2026, 1, 8, 12), ep: 3),
        rel(1, DateTime(2026, 1, 8, 13), ep: 3),
        rel(2, DateTime(2026, 1, 20, 12), ep: 1),
      ], now: now);
      expect(p, hasLength(1));
      expect(p.single.date, DateTime(2026, 1, 8, 12));
      expect(p.single.title, 'Episode 3 of Show 1 is out');
      expect(p.single.body, 'now available to watch');
    });

    test('single without episode number uses the generic title', () {
      final now = DateTime(2026, 1, 7, 10);
      final p = planNewEpisodeNotifications([
        rel(1, DateTime(2026, 1, 7, 15)),
      ], now: now);
      expect(p, hasLength(1));
      expect(p.single.title, 'A new episode of Show 1 is out');
      expect(p.single.body, 'now available to watch');
    });

    test('>=3 in one hour coalesce into one digest', () {
      final now = DateTime(2026, 1, 7, 10);
      final p = planNewEpisodeNotifications([
        rel(1, DateTime(2026, 1, 7, 15), ep: 1),
        rel(2, DateTime(2026, 1, 7, 15, 20), ep: 2),
        rel(3, DateTime(2026, 1, 7, 15, 50), ep: 1),
      ], now: now);
      expect(p, hasLength(1));
      expect(p.single.isDigest, isTrue);
      expect(p.single.date, DateTime(2026, 1, 7, 15));
      expect(p.single.title, '3 new episodes are out');
      expect(p.single.body,
          'Show 1 — Ep 1, Show 2 — Ep 2, Show 3 — Ep 1');
    });

    test('quiet hours fold into one 08:00 digest', () {
      final now = DateTime(2026, 1, 7, 10);
      final p = planNewEpisodeNotifications([
        rel(1, DateTime(2026, 1, 7, 23, 30), ep: 1),
        rel(2, DateTime(2026, 1, 8, 2), ep: 1),
        rel(3, DateTime(2026, 1, 8, 7, 15), ep: 1),
      ], now: now);
      expect(p, hasLength(1));
      expect(p.single.isDigest, isTrue);
      expect(p.single.date, DateTime(2026, 1, 8, 8));
      expect(deferQuietHours(DateTime(2026, 1, 8, 3)), DateTime(2026, 1, 8, 8));
      expect(deferQuietHours(DateTime(2026, 1, 8, 12)), DateTime(2026, 1, 8, 12));
    });

    test('max 3 notifications per day, digest counts as one', () {
      final now = DateTime(2026, 1, 7, 10);
      final p = planNewEpisodeNotifications([
        rel(1, DateTime(2026, 1, 7, 12), ep: 1),
        rel(2, DateTime(2026, 1, 7, 13), ep: 1),
        rel(3, DateTime(2026, 1, 7, 14), ep: 1),
        rel(4, DateTime(2026, 1, 7, 15), ep: 1),
        rel(5, DateTime(2026, 1, 7, 16), ep: 1),
      ], now: now);
      expect(p, hasLength(3));
      final digestDay = planNewEpisodeNotifications([
        rel(1, DateTime(2026, 1, 7, 15), ep: 1),
        rel(2, DateTime(2026, 1, 7, 15, 10), ep: 1),
        rel(3, DateTime(2026, 1, 7, 15, 20), ep: 1),
        rel(4, DateTime(2026, 1, 7, 18), ep: 1),
        rel(5, DateTime(2026, 1, 7, 19), ep: 1),
        rel(6, DateTime(2026, 1, 7, 20), ep: 1),
      ], now: now);
      // 1 digest + 2 singles = 3 (third single dropped by cap)
      expect(digestDay, hasLength(3));
      expect(digestDay.first.isDigest, isTrue);
    });
  });
}
