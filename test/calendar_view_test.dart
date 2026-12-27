import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/airing.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart' show TitleLang;
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/shell/calendar_view.dart';
import 'package:hiemal/widgets/shell/countdown.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A Sunday evening.
final now = DateTime(2026, 12, 27, 21, 4);
final today = DateTime(2026, 12, 27);

Airing airing(int id, String title, DateTime at,
        {int? episode, int? total, int popularity = 0}) =>
    Airing(
        id: id,
        title: title,
        at: at,
        episode: episode,
        total: total,
        popularity: popularity);

CalendarWeek sample(DateTime start) => CalendarWeek(start: start, mine: {
      1: 'watching',
      2: 'plan_to_watch',
      3: 'watching',
      4: 'watching',
    }, airings: [
      airing(
          1, 'Earlier today', dayAfter(start, 0).add(const Duration(hours: 17)),
          episode: 6, total: 12),
      airing(9, 'Not on my list',
          dayAfter(start, 0).add(const Duration(hours: 17)),
          episode: 40, popularity: 90),
      airing(4, 'Late tonight',
          dayAfter(start, 0).add(const Duration(hours: 23, minutes: 30)),
          episode: 12, total: 12),
      airing(2, 'Marriagetoxin 2nd Season',
          dayAfter(start, 2).add(const Duration(hours: 15)),
          episode: 1, total: 24),
      airing(
          3, 'Spirit Circle', dayAfter(start, 5).add(const Duration(hours: 15)),
          episode: 9, total: 12),
    ]);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('en_US', null);
    await S.load(const Locale('en', 'US'));
    app.user = User.fromJson({});
    WatchingNow.i.entries = [];
  });

  Future<void> show(WidgetTester tester, CalendarLoader load,
      {Size size = const Size(940, 680),
      bool light = false,
      DateTime Function()? clock}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: light ? ThemeData.light() : ThemeData.dark(),
      localizationsDelegates: const [S.delegate],
      home: RepaintBoundary(
        key: const Key('shot'),
        child: Scaffold(
          backgroundColor: light ? Colors.white : Colors.black,
          body: CalendarView(load: load, clock: clock ?? () => now),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<CalendarWeek> loadSample(DateTime start, {bool fresh = false}) async =>
      sample(start);

  testWidgets('my week: only my shows, what is next, and where now is',
      (tester) async {
    await show(tester, loadSample);
    expect(find.text('Not on my list'), findsNothing);
    expect(find.text('Earlier today'), findsOneWidget);
    expect(find.text('Aired'), findsOneWidget);
    // Watching comes before planned: the banner is tonight's finale.
    expect(find.text('Today at 23:30  ·  Finale'), findsOneWidget);
    expect(find.byType(Countdown), findsOneWidget);
    expect(find.text('21:04'), findsOneWidget);
    expect(find.text('15:00  ·  Premiere'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('everything: other shows too, busiest first, day by day',
      (tester) async {
    await show(tester, loadSample);
    await tester.tap(find.text('Everything'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final other = find.text('Not on my list');
    expect(other, findsOneWidget);
    expect(tester.getTopLeft(other).dx,
        lessThan(tester.getTopLeft(find.text('Earlier today')).dx));
    expect(find.text('Spirit Circle'), findsNothing);
    // Tonight's episode first, this afternoon's after it.
    expect(tester.getTopLeft(find.text('Late tonight')).dy,
        lessThan(tester.getTopLeft(find.text('Already out')).dy));
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Spirit Circle'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the arrows ask for other weeks and Today comes back',
      (tester) async {
    final asked = <DateTime>[];
    await show(tester, (start, {fresh = false}) async {
      asked.add(start);
      return sample(start);
    });
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await tap(find.byIcon(Icons.chevron_right));
    await tap(find.byIcon(Icons.chevron_left));
    await tap(find.byIcon(Icons.chevron_left));
    await tap(find.text('Today'));
    expect(asked, [
      today,
      DateTime(2027, 1, 3),
      today,
      DateTime(2026, 12, 20),
      today,
    ]);
  });

  testWidgets('left open overnight, it wakes up on the right day',
      (tester) async {
    addTearDown(() => WindowsDesktopHelper.focused.value = true);
    var time = now;
    final asked = <DateTime>[];
    await show(tester, (start, {fresh = false}) async {
      asked.add(start);
      return sample(start);
    }, clock: () => time);
    Future<void> away() async {
      WindowsDesktopHelper.focused.value = false;
      await tester.pump();
      WindowsDesktopHelper.focused.value = true;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await away();
    expect(asked, [today], reason: 'same day, nothing to ask');
    time = DateTime(2026, 12, 28, 9);
    await away();
    expect(asked, [today, DateTime(2026, 12, 28)]);
    expect(find.textContaining('Dec 28'), findsOneWidget);
  });

  testWidgets('between seasons: the banner and the row look further ahead',
      (tester) async {
    await show(
        tester,
        (start, {fresh = false}) async =>
            CalendarWeek(start: start, airings: const [], mine: const {
              2: 'plan_to_watch'
            }, upcoming: [
              airing(2, 'Marriagetoxin 2nd Season', DateTime(2027, 1, 5, 15),
                  episode: 1, total: 12),
            ]));
    expect(find.text('Coming up later'), findsOneWidget);
    expect(
        find.text('Tuesday, January 5 at 15:00  ·  Premiere'), findsOneWidget);
    expect(find.text('Jan 5'), findsOneWidget);
    expect(find.text('Marriagetoxin 2nd Season'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('one busy day: its posters sit side by side', (tester) async {
    await show(
        tester,
        (start, {fresh = false}) async =>
            CalendarWeek(start: start, mine: const {
              1: 'watching',
              2: 'watching'
            }, airings: [
              airing(1, 'One', DateTime(2026, 12, 27, 8), episode: 2),
              airing(2, 'Two', DateTime(2026, 12, 27, 10), episode: 3),
            ]));
    final one = tester.getTopLeft(find.text('One'));
    final two = tester.getTopLeft(find.text('Two'));
    expect(two.dy, one.dy);
    expect(two.dx, greaterThan(one.dx + 100));
    expect(tester.takeException(), isNull);
  });

  test('episodes released together are one entry', () {
    final at = DateTime(2026, 12, 27, 10);
    final list = Airing.batched([
      for (var i = 1; i <= 7; i++)
        airing(1, 'Batch', at, episode: i, total: 12),
      airing(2, 'Other', at, episode: 1, total: 12),
      airing(1, 'Batch', DateTime(2027, 1, 1), episode: 8, total: 12),
    ]);
    expect([for (final e in list) e.episodeLabel],
        ['Ep 1\u20137', 'Premiere', 'Ep 8']);
  });

  testWidgets('says so when nothing airs, and when nothing answers',
      (tester) async {
    await show(
        tester,
        (start, {fresh = false}) async =>
            CalendarWeek(start: start, airings: const [], mine: const {}));
    expect(find.text('A quiet week'), findsOneWidget);
    await show(tester, (start, {fresh = false}) async => throw 'offline');
    await tester.pumpWidget(const SizedBox());
    await show(tester, (start, {fresh = false}) async => throw 'offline');
    expect(find.text("The schedule didn't answer"), findsOneWidget);
  });

  testWidgets('fits a small window', (tester) async {
    await show(tester, loadSample, size: const Size(736, 560));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Everything'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  test('AniList answers become episodes', () {
    Map<String, dynamic> item(Map<String, dynamic> media) =>
        {'airingAt': 1798423200, 'episode': 3, 'media': media};
    final list = AiringSchedule.parse([
      item({
        'id': 10,
        'idMal': 20,
        'title': {'romaji': 'Ro', 'english': 'En'},
        'episodes': 3,
      }),
      item({
        'id': 11,
        'idMal': null,
        'title': {'romaji': 'Only there', 'english': null},
      }),
      item({
        'id': 12,
        'title': {'romaji': 'Adult'},
        'isAdult': true,
      }),
      {'airingAt': 'broken'},
      null,
    ], language: TitleLang.en);
    expect([for (final e in list) (e.id, e.title)],
        [(20, 'En'), (-11, 'Only there')]);
    expect(list.first.isFinale, isTrue);
  });

  test('a week is seven calendar days, clock change or not', () {
    expect(dayAfter(DateTime(2027, 3, 27), 1), DateTime(2027, 3, 28));
    expect(dayAfter(DateTime(2027, 3, 27), 2), DateTime(2027, 3, 29));
    expect(dayAfter(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
  });

  // CALENDAR_SHOT=<folder> writes what it looks like, without a window.
  final folder = Platform.environment['CALENDAR_SHOT'];
  testWidgets('pictures', skip: folder == null, (tester) async {
    await tester.runAsync(() async {
      for (final (family, files) in [
        ('Geist', ['Geist-Regular', 'Geist-SemiBold', 'Geist-Bold']),
        ('Poppins', ['Poppins-Bold']),
      ]) {
        final loader = FontLoader(family);
        for (final file in Directory('assets').listSync(recursive: true)) {
          if (files.any((f) => file.path.endsWith('$f.ttf'))) {
            loader.addFont(File(file.path)
                .readAsBytes()
                .then((b) => ByteData.view(b.buffer)));
          }
        }
        await loader.load();
      }
    });
    Future<void> shot(String name) async {
      final box = tester
          .renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
      await tester.runAsync(() async {
        final image = await box.toImage(pixelRatio: 1.25);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$folder/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    await show(tester, loadSample);
    await shot('cal-mine');
    await tester.tap(find.text('Everything'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await shot('cal-all');
    await tester.pumpWidget(const SizedBox());
    await show(tester, loadSample, light: true);
    await shot('cal-light');
    await tester.tap(find.text('Everything'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await shot('cal-light-all');
  });
}
