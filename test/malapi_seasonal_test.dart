import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/malapi.dart';

void main() {
  test('seasonal long runners are relative to the requested year', () {
    BaseNode show(int year, int? episodes,
            {String status = 'currently_airing'}) =>
        BaseNode(
            content: AnimeDetailed(
          startDate: DateTime(year),
          numEpisodes: episodes,
          status: status,
        ));

    final longRunner = show(1999, 1140);
    expect(MalApi.isSeasonalLongRunner(longRunner, 2026), isTrue);
    expect(MalApi.isSeasonalLongRunner(longRunner, 1999), isFalse);
    expect(MalApi.isSeasonalLongRunner(show(2026, 12), 2026), isFalse);
    expect(MalApi.isSeasonalLongRunner(show(2024, 26), 2026), isFalse);
    expect(MalApi.isSeasonalLongRunner(show(2026, 100), 2026), isFalse);
    expect(MalApi.isSeasonalLongRunner(show(2025, 100), 2026), isTrue);
    expect(MalApi.isSeasonalLongRunner(show(2025, 0), 2026), isFalse);
    for (final count in [50, 0, null]) {
      expect(MalApi.isSeasonalLongRunner(show(2024, count), 2026), isTrue);
    }
    final finished = show(1999, 1140, status: 'finished_airing');
    expect(MalApi.isSeasonalLongRunner(finished, 2026), isFalse);
    expect(MalApi.isSeasonalLongRunner(BaseNode(), 2026), isFalse);
  });
}
