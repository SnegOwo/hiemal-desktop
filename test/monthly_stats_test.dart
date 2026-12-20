import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/monthly_stats.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart'
    show AnimeDetailed, BaseNode, MyAnimeListStatus;

Datum _d(String title, String history, String time, {String? id}) => Datum(
      id: id,
      title: title,
      history: history,
      category: Category.ANIME,
      time: time,
    );

void main() {
  final now = DateTime(2026, 12, 17, 12);

  test('groups episode rows into months and picks the most-watched title', () {
    final data = UserHistoryData(data: [
      _d('A', 'Ep 1', 'Dec 2, 10:00 AM', id: '1'),
      _d('A', 'Ep 2', 'Dec 3, 10:00 AM', id: '1'),
      _d('B', 'Ep 1', 'Dec 4, 10:00 AM', id: '2'),
      _d('C', 'Ep 1', 'Nov 9, 10:00 AM', id: '3'),
      _d('D', 'Rated 8', 'Dec 5, 10:00 AM'),
    ]);
    final stats = MonthlyWatchStats.fromHistory(
      data,
      'anime',
      now: now,
      count: 3,
      pictureById: {1: 'https://example.test/a.jpg'},
    );

    expect(stats.months.length, 3);
    final dec = stats.months.last;
    expect(dec.month, DateTime(2026, 12));
    expect(dec.total, 3);
    expect(dec.items, 2);
    expect(dec.favoriteTitle, 'A');
    expect(dec.favoriteTotal, 2);
    expect(dec.favoritePicture, 'https://example.test/a.jpg');

    final nov = stats.months[1];
    expect(nov.total, 1);
    expect(nov.favoriteTitle, 'C');
    expect(stats.months.first.total, 0);
  });

  test('handles relative and year-less history timestamps', () {
    expect(MonthlyWatchStats.parseHistoryTimestamp('Today, 10:00 AM', now: now),
        DateTime(2026, 12, 17));
    expect(
        MonthlyWatchStats.parseHistoryTimestamp('Yesterday, 10:00 AM',
            now: now),
        DateTime(2026, 12, 16));
    // December rows read in January belong to the previous year.
    expect(
        MonthlyWatchStats.parseHistoryTimestamp('Dec 30, 10:00 AM',
            now: DateTime(2027, 1, 2)),
        DateTime(2026, 12, 30));
  });

  test('manga counts chapters only', () {
    final data = UserHistoryData(data: [
      _d('Manga', 'Ch 4', 'Dec 2, 10:00 AM', id: '9'),
      _d('Anime', 'Ep 4', 'Dec 2, 10:00 AM', id: '1'),
    ]);
    final stats =
        MonthlyWatchStats.fromHistory(data, 'manga', now: now, count: 1);
    expect(stats.months.single.total, 1);
    expect(stats.months.single.favoriteTitle, 'Manga');
  });

  test('history cache payload round-trips through JSON', () {
    final data = UserHistoryData(
      lastUpdated: now,
      data: [
        _d('Cached', 'Ep 1', 'Dec 2, 10:00 AM', id: '5'),
        _d('Cached', 'Ep 2', 'Dec 3, 10:00 AM', id: '5'),
      ],
    );
    final copy = UserHistoryData.fromJson(data.toJson());
    final stats = MonthlyWatchStats.fromHistory(
      copy,
      'anime',
      now: now,
      count: 1,
      pictureById: {5: 'https://example.test/cached.jpg'},
    );
    expect(stats.months.single.total, 2);
    expect(stats.months.single.favoriteTitle, 'Cached');
    expect(
        stats.months.single.favoritePicture, 'https://example.test/cached.jpg');
  });

  BaseNode show(int id, int episodes, {DateTime? from, required DateTime to}) =>
      BaseNode(
        content: AnimeDetailed(
          id: id,
          title: 'show $id',
          myListStatus: MyAnimeListStatus(
            status: 'completed',
            numEpisodesWatched: episodes,
            startDate: from,
            finishDate: to,
          ),
        ),
      );

  test('months from before the history come from the dates on the list', () {
    final stats = MonthlyWatchStats.fromHistory(
      UserHistoryData(data: [
        for (var i = 1; i < 6; i++)
          _d('A', 'Ep $i', 'Dec 2, 10:00 AM', id: '1'),
      ]),
      'anime',
      now: now,
      pictureById: {2: 'https://example.test/b.jpg'},
      list: [
        // Half of it in each month.
        show(2, 24, from: DateTime(2024, 3, 22), to: DateTime(2024, 4, 10)),
        show(3, 6, to: DateTime(2024, 4, 30)),
        // Less than the history knows about the same month.
        show(4, 2, to: DateTime(2026, 12, 3)),
      ],
    );
    MonthlyWatchStat of(int year, int month) =>
        stats.months.singleWhere((stat) => stat.month == DateTime(year, month));
    expect(stats.months.length, 36);
    expect(stats.months.last.month, DateTime(2026, 12));
    expect(of(2024, 3).total, 12);
    expect(of(2024, 4).total, 18);
    expect(of(2024, 4).guessed, isTrue);
    expect(of(2024, 4).items, 2);
    expect(of(2024, 4).favoriteTitle, 'show 2');
    expect(of(2024, 4).favoritePicture, 'https://example.test/b.jpg');
    expect(of(2024, 5).total, 0);
    expect(of(2026, 12).total, 5);
    expect(of(2026, 12).guessed, isFalse);
  });

  test('a list filled in on one day is not a month of watching', () {
    final stats = MonthlyWatchStats.fromHistory(
      null,
      'anime',
      now: now,
      list: [
        for (var i = 0; i < 40; i++)
          show(i, 12,
              from: i.isEven ? DateTime(2026, 3, 1) : null,
              to: DateTime(2026, 5, 9)),
      ],
    );
    expect(stats.months.every((month) => month.total == 0), isTrue);
  });
}
