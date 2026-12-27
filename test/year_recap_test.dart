import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/widgets/shell/year_in_ice.dart';
import 'package:hiemal/util/year_recap.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:shared_preferences/shared_preferences.dart';

BaseNode _done(
  int id, {
  DateTime? finished,
  DateTime? started,
  DateTime? changed,
  int score = 0,
  double mean = 7,
  int episodes = 12,
  String status = 'completed',
}) =>
    BaseNode(
      content: AnimeDetailed(
        id: id,
        title: 'A rather long title for show number $id',
        mean: mean,
        averageEpisodeDuration: 1440,
        myListStatus: MyAnimeListStatus(
          status: status,
          score: score,
          numEpisodesWatched: episodes,
          startDate: started,
          finishDate: finished,
          updatedAt: changed,
        ),
      ),
    );

List<BaseNode> _aYear() => [
      _done(1, finished: DateTime(2026, 1, 4), score: 8),
      _done(2, finished: DateTime(2026, 10, 2), score: 10, mean: 8.4),
      _done(3, finished: DateTime(2026, 10, 9), score: 10, mean: 9.1),
      _done(4, finished: DateTime(2026, 10, 30), score: 9, mean: 6.2),
      _done(5,
          started: DateTime(2026, 3, 1),
          finished: DateTime(2026, 3, 2),
          score: 7),
      _done(6, finished: DateTime(2025, 12, 31), score: 10),
      _done(7, finished: DateTime(2026, 5, 5), status: 'dropped', episodes: 2),
    ];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('only shows up around new year', () {
    expect(YearRecap.yearFor(DateTime(2026, 12, 9)), isNull);
    expect(YearRecap.yearFor(DateTime(2026, 12, 25)), 2026);
    expect(YearRecap.yearFor(DateTime(2027, 1, 31)), 2026);
    expect(YearRecap.yearFor(DateTime(2027, 2)), isNull);
  });

  test('counts what was watched that year and nothing else', () {
    final recap = YearRecap.from(_aYear(), 2026)!;
    expect(recap.titles.map((t) => t.id), [1, 5, 7, 2, 3, 4]);
    // The dropped one was watched as well.
    expect(recap.finished, 5);
    expect(recap.episodes, 62);
    expect(recap.hours, closeTo(24.8, .01));
    expect(recap.scored.map((t) => t.id), [3, 2, 4, 1, 5]);
    expect(recap.withScore(10), 2);
    expect(recap.usual, 10);
    expect(recap.averages!.$1, closeTo(8.8, .01));
    expect(recap.disagreement?.id, 4);
  });

  test('says nothing about a year with almost nothing in it', () {
    expect(YearRecap.from(_aYear().take(4), 2026), isNull);
  });

  test('a list imported in one go is not a marathon', () {
    final day = DateTime(2026, 6, 1, 12);
    final imported = [for (var i = 10; i < 60; i++) _done(i, changed: day)];
    expect(YearRecap.from(imported, 2026), isNull);
    // The same with a finish date that was filled in for all of them.
    expect(
        YearRecap.from([
          for (var i = 10; i < 60; i++) _done(i, started: day, finished: day)
        ], 2026),
        isNull);
    final recap = YearRecap.from([
      ..._aYear(),
      ...imported,
      _done(70, changed: DateTime(2026, 7, 2, 12)),
    ], 2026)!;
    expect(recap.titles.map((t) => t.id), contains(70));
    expect(recap.titles.length, 7);
  });

  test('a sync that dates half your list today does not fool it', () {
    final day = DateTime(2026, 12, 20);
    final recap = YearRecap.from([
      ..._aYear(),
      // Started years ago, or nobody knows when.
      for (var i = 20; i < 60; i++)
        _done(i,
            score: 10,
            started: i.isEven ? DateTime(2024, 10, 31) : null,
            finished: day),
      // Started this year, so finished this year whatever the day.
      _done(80, started: DateTime(2026, 4, 4), finished: day),
    ], 2026)!;
    expect(recap.titles.map((t) => t.id), [1, 5, 80, 7, 2, 3, 4]);
  });

  test('what the list was told counts where the dates are missing', () {
    final recap = YearRecap.from(
        [
          ..._aYear(),
          for (final id in [90, 91, 92]) _done(id),
        ],
        2026,
        added: {
          90: DateTime(2026, 2, 2),
          91: DateTime(2025, 6, 6),
          // Finished in another year, whenever it was put on the list.
          6: DateTime(2026, 1, 1),
        })!;
    expect(recap.titles.map((t) => t.id), [1, 90, 5, 7, 2, 3, 4]);
    expect(recap.unsure.map((t) => t.id), [91, 92]);
    final more = recap.including({92})!;
    expect(more.titles.map((t) => t.id), [1, 90, 5, 7, 2, 3, 4, 92]);
    // Still there, to take it back.
    expect(more.unsure.map((t) => t.id), containsAll([91, 92]));
    expect(more.including({})!.titles.length, 7);
  });

  Future<void> open(WidgetTester tester, List<BaseNode> list, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: RepaintBoundary(
        key: const Key('shot'),
        child: ColoredBox(
          color: Colors.black,
          child: YearInIcePage(
              year: 2026, load: (year) async => YearRecap.from(list, year)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(940, 640), Size(700, 500), Size(1500, 900)]) {
    testWidgets('break it, walk through it, every slide fits $size',
        (tester) async {
      await open(tester, _aYear(), size);
      final folder = Platform.environment['YEAR_SHOT'];
      Future<void> shot(String name) async {
        if (folder == null || size.width != 940) return;
        final box = tester
            .renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
        await tester.runAsync(() async {
          final image = await box.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$folder/year-$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
        });
      }

      expect(find.text('2026'), findsOneWidget);
      await tester.tap(find.byKey(const Key('year-frozen')));
      await tester.pumpAndSettle();
      expect(find.text('shows finished'), findsOneWidget);
      await shot('1');
      var slides = 1;
      while (find.text('Keep the picture').evaluate().isEmpty) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await shot('${++slides}');
        expect(slides, lessThan(8));
      }
      // Numbers, months, favourites, the odd one out, everything.
      expect(slides, 5);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('Keep the picture'), findsOneWidget);
    });
  }

  testWidgets('a hundred shows still fit on the last page', (tester) async {
    await open(
        tester,
        [
          for (var i = 0; i < 100; i++)
            _done(i + 1,
                finished: DateTime(2026, 1, 1 + i * 3), score: 5 + i % 5),
        ],
        const Size(940, 640));
    await tester.tap(find.byKey(const Key('year-frozen')));
    await tester.pumpAndSettle();
    while (find.text('Keep the picture').evaluate().isEmpty) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('too little to tell: says so', (tester) async {
    await open(
        tester, [_done(1, finished: DateTime(2026, 2))], const Size(700, 500));
    expect(find.textContaining('Not enough finished shows'), findsOneWidget);
  });
}
