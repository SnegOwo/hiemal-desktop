import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/tray/continue_watching_popup.dart';

void main() {
  group('knownTotalEpisodes', () {
    test('reads a stored total', () {
      expect(knownTotalEpisodes({'totalEpisodes': 24}), 24);
      expect(knownTotalEpisodes({'num_episodes': 12}), 12);
    });

    test('is null when no total was stored (the normal local entry)', () {
      expect(knownTotalEpisodes({'episodes': 5}), isNull);
      expect(knownTotalEpisodes({'totalEpisodes': 0}), isNull);
      expect(knownTotalEpisodes({}), isNull);
    });
  });

  group('advanceWatchingEntry', () {
    test('increments and stays watching without a known total', () {
      final result =
          advanceWatchingEntry({'episodes': 5, 'status': 'watching'});
      expect(result?.episodes, 6);
      expect(result?.status, 'watching');
    });

    test('completes when the increment reaches a known total', () {
      final result = advanceWatchingEntry(
          {'episodes': 23, 'status': 'watching', 'totalEpisodes': 24});
      expect(result?.episodes, 24);
      expect(result?.status, 'completed');
    });

    test('refuses to go past a known total', () {
      expect(
        advanceWatchingEntry(
            {'episodes': 24, 'status': 'watching', 'totalEpisodes': 24}),
        isNull,
      );
    });

    test('treats a missing episode count as zero', () {
      final result = advanceWatchingEntry({'status': 'watching'});
      expect(result?.episodes, 1);
      expect(result?.status, 'watching');
    });
  });
}
