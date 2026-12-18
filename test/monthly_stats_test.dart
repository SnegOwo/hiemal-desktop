import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/monthly_stats.dart';
import 'package:hiemal_commons/commons.dart';

Datum _d(String title, String history, String time, {String? id}) =>
    Datum(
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
        MonthlyWatchStats.parseHistoryTimestamp(
            'Yesterday, 10:00 AM', now: now),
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
    final stats = MonthlyWatchStats.fromHistory(data, 'manga', now: now, count: 1);
    expect(stats.months.single.total, 1);
    expect(stats.months.single.favoriteTitle, 'Manga');
  });
}
