import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/insight_service.dart';
import 'package:hiemal/widgets/user/charts/distributed_chart.dart';

BaseNode _node(int id, String status, int score, List<AnimeStudio> studios) =>
    BaseNode(
      content: AnimeDetailed(id: id, mediaType: 'tv', studios: studios),
      myListStatus: MyAnimeListStatus(status: status, score: score),
    );

ScoreItem _item(String studio, int count, int sum, int scored,
        {int? id, String? status}) =>
    ScoreItem(count, sum, 0.0,
        studio: AnimeStudio(id: id, name: studio), status: status)
      ..scored = scored;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  test('studios bucket on MAL id, one bucket per studio', () {
    final insights = UserInsights([
      // Two entries, same studio id, name written differently.
      _node(1, 'watching', 8, [AnimeStudio(id: 1, name: 'CloverWorks')]),
      _node(2, 'watching', 6, [AnimeStudio(id: 1, name: 'CloverWorks ')]),
      // Co-production: counted in both studios.
      _node(3, 'completed', 7, [
        AnimeStudio(id: 1, name: 'CloverWorks'),
        AnimeStudio(id: 2, name: 'Aniplex'),
      ]),
    ], 'anime');

    final watching =
        insights.distributionMap[Distribution.studio_author]!['watching']!;
    expect(watching.keys, containsAll(<String>['1']));
    final clover = watching['1']!;
    expect(clover.count, 2);
    expect(clover.scored, 2);
    expect(clover.mean, 7.0);
    final completed =
        insights.distributionMap[Distribution.studio_author]!['completed']!;
    expect(completed.map((k, v) => MapEntry(k, v.count)),
        {'1': 1, '2': 1});
  });

  test('fallback key trims and folds case when MAL has no id', () {
    final insights = UserInsights([
      _node(1, 'watching', 8, [AnimeStudio(name: 'Wit Studio')]),
      _node(2, 'watching', 6, [AnimeStudio(name: ' wit studio ')]),
    ], 'anime');

    final watching =
        insights.distributionMap[Distribution.studio_author]!['watching']!;
    expect(watching.length, 1);
    expect(watching['wit studio']!.count, 2);
  });

  test('studio mean is over scored entries; unscored do not zero it', () {
    final insights = UserInsights([
      _node(1, 'watching', 8, [AnimeStudio(id: 1, name: 'CloverWorks')]),
      _node(2, 'watching', 0, [AnimeStudio(id: 1, name: 'CloverWorks')]),
      // Only unscored entries: no mean to show.
      _node(3, 'watching', 0, [AnimeStudio(id: 9, name: 'Zero Studio')]),
    ], 'anime');

    final watching =
        insights.distributionMap[Distribution.studio_author]!['watching']!;
    expect(watching['1']!.count, 2);
    expect(watching['1']!.scored, 1);
    expect(watching['1']!.mean, 8.0);
    expect(watching['9']!.count, 1);
    expect(watching['9']!.scored, 0);
  });

  testWidgets('mean-score table lists one row per studio, scored rows only',
      (tester) async {
    // Same studio in two statuses (the two CloverWorks rows in the report),
    // plus a studio whose only entry is unscored (the 0.00 row).
    final map = <String, Map<String, ScoreItem>>{
      'watching': {
        '1': _item('CloverWorks', 1, 8, 1, id: 1, status: 'watching'),
        '9': _item('Zero Studio', 1, 0, 0, id: 9, status: 'watching'),
      },
      'completed': {
        '1': _item('CloverWorks', 1, 6, 1, id: 1, status: 'completed'),
      },
    };
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ScoreItemDistributionWidget(
            scoreItemMap: map,
            titleList: const ['Watching', 'CMPL'],
            category: 'anime',
            title: 'Studio Distribution',
            notEnoughDataMsg: 'not enough',
            onItemName: (i) => i.studio?.name?.trim(),
            itemColumnName: 'Studios',
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final table = find.byType(PaginatedDataTable);
    final inTable = find.descendant(of: table, matching: find.text('CloverWorks'));
    expect(inTable, findsOneWidget); // was once per status
    expect(find.descendant(of: table, matching: find.text('7.00')),
        findsOneWidget); // (8 + 6) / 2 scored
    expect(find.descendant(of: table, matching: find.text('2')), findsOneWidget);
    // No 0.00 row and no studio without a scored entry.
    expect(find.descendant(of: table, matching: find.text('0.00')), findsNothing);
    expect(find.descendant(of: table, matching: find.text('Zero Studio')),
        findsNothing);
  });

  testWidgets('bar scale: max single studio, Others capped at full width',
      (tester) async {
    // Others (217) dwarfs every studio; bars scale to the largest single
    // studio (12) and Others is clamped rather than stretching the scale.
    final entries = [
      RankedBarEntry('Wit Studio', 12),
      RankedBarEntry('A', 9),
      RankedBarEntry('B', 8),
      RankedBarEntry('C', 7),
      RankedBarEntry('D', 6),
      RankedBarEntry('E', 5),
      RankedBarEntry('F', 4),
      RankedBarEntry('G', 3),
      for (var i = 0; i < 20; i++) RankedBarEntry('t$i', 1), // Others = 20
    ];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: SizedBox(
          width: 320,
          child: SingleChildScrollView(child: RankedBars(entries: entries)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    double fill(String label) => tester
        .widget<FractionallySizedBox>(
            find.byKey(ValueKey('ranked-bar-fill-$label')))
        .widthFactor!;

    expect(tester.takeException(), isNull);
    expect(fill('Wit Studio'), closeTo(1.0, 0.01));
    expect(fill('Others'), closeTo(1.0, 0.01)); // 20 > max 12, capped
    expect(fill('D'), closeTo(6 / 12, 0.01)); // scaled to the biggest studio
  });

  testWidgets('pagination footer fits a 320dp phone', (tester) async {
    final map = <String, Map<String, ScoreItem>>{
      'watching': {
        for (var i = 0; i < 12; i++)
          '$i': _item('Studio $i', 3, 21, 3, id: i, status: 'watching'),
      },
    };
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ScoreItemDistributionWidget(
            scoreItemMap: map,
            titleList: const ['Watching'],
            category: 'anime',
            title: 'Studio Distribution',
            notEnoughDataMsg: 'not enough',
            onItemName: (i) => i.studio?.name,
            itemColumnName: 'Studios',
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final table = tester.getRect(find.byType(PaginatedDataTable));
    // Footer range + arrows stay on screen (the label used to run off the
    // left edge once the footer scrolled).
    final range = tester.getRect(find.textContaining('of 12'));
    expect(range.left, greaterThanOrEqualTo(0));
    expect(range.right, lessThanOrEqualTo(320));
    expect(range.left, greaterThanOrEqualTo(table.left - 2));
    for (final icon in [Icons.chevron_left, Icons.chevron_right]) {
      final rect = tester.getRect(find.byIcon(icon));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    // The per-page selector is dropped where it cannot fit.
    expect(find.text('Rows per page:'), findsNothing);
  });

  testWidgets('pagination footer keeps the per-page selector when wide',
      (tester) async {
    final map = <String, Map<String, ScoreItem>>{
      'watching': {
        for (var i = 0; i < 12; i++)
          '$i': _item('Studio $i', 3, 21, 3, id: i, status: 'watching'),
      },
    };
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ScoreItemDistributionWidget(
            scoreItemMap: map,
            titleList: const ['Watching'],
            category: 'anime',
            title: 'Studio Distribution',
            notEnoughDataMsg: 'not enough',
            onItemName: (i) => i.studio?.name,
            itemColumnName: 'Studios',
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Rows per page:'), findsOneWidget);
    final table = tester.getRect(find.byType(PaginatedDataTable));
    final label = tester.getRect(find.text('Rows per page:'));
    expect(label.left, greaterThanOrEqualTo(table.left));
  });
}
