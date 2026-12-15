import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/local_profile_service.dart';

void main() {
  final watched = <String, dynamic>{
    '1': {
      'id': 1,
      'title': 'a',
      'episodes': 12,
      'status': 'completed',
      'score': 9,
      'genres': ['Action', 'Drama'],
      'updatedAt': '2026-01-01T00:00:00.000',
    },
    '2': {
      'id': 2,
      'title': 'b',
      'episodes': 3,
      'status': 'watching',
      'score': 7,
      'genres': ['Action'],
      'updatedAt': '2026-01-02T00:00:00.000',
    },
    '3': {
      'id': 3,
      'title': 'c',
      'episodes': 0,
      'status': 'watching',
      'updatedAt': '2026-01-03T00:00:00.000',
    },
  };

  test('stats are computed from local entries', () {
    final stats = LocalProfileService.computeStats(watched);
    expect(stats.totalEntries, 3);
    expect(stats.statusCounts, {'completed': 1, 'watching': 2});
    expect(stats.meanScore, 8.0); // (9 + 7) / 2, unscored entry excluded
    expect(stats.unranked, 1);
    expect(stats.totalEpisodes, 15);
    expect(stats.scoreDistribution[9], 1);
    expect(stats.scoreDistribution[7], 1);
    expect(stats.genreCounts, {'Action': 2, 'Drama': 1});
    expect(
      LocalProfileService.entriesForStatus(watched, 'watching')
          .map((e) => e['title']),
      ['c', 'b'], // most recently updated first
    );
  });

  test('export payload shape holds profile, library and stats', () {
    final payload = LocalProfileService.buildExport(
      profile: {'name': 'you'},
      watched: watched,
    );
    expect(payload['schema'], 1);
    expect(payload['exportedAt'], isA<String>());
    expect(payload['profile'], {'name': 'you'});
    expect(payload['watched'], watched);
    final stats = payload['stats'] as Map<String, dynamic>;
    expect(stats['totalEntries'], 3);
    expect(stats['meanScore'], 8.0);
    expect(stats['genreCounts'], {'Action': 2, 'Drama': 1});
  });
}
