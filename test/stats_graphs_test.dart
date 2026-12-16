import 'package:collection/collection.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/insight_service.dart';
import 'package:hiemal/widgets/user/charts/distributed_chart.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  test('rankTopWithOthers sorts desc and folds the tail into Others', () {
    final input = [
      RankedBarEntry('Low', 1),
      RankedBarEntry('Top', 90),
      RankedBarEntry('Zero', 0),
      for (var i = 0; i < 9; i++) RankedBarEntry('S$i', 10 - i),
    ];
    final rows = rankTopWithOthers(input);
    expect(rows.length, 9); // top 8 + Others, Zero dropped
    expect(rows.first.label, 'Top');
    expect(rows.take(8).map((e) => e.count),
        orderedEquals(rows.take(8).map((e) => e.count).sorted((a, b) => b - a)));
    expect(rows.last.label, 'Others');
    expect(rows.last.count, 6); // 3 + 2 + Low's 1 from the folded tail
  });

  testWidgets('studio bars sorted desc at 320dp, values labeled, no radar',
      (tester) async {
    ScoreItem item(int count, String studio) => ScoreItem(count, 0, 0,
        studio: AnimeStudio(name: studio));
    final totals = {'Bones': 20, 'Kyoto': 40, 'Madhouse': 10, 'A1': 5, 'WIT': 15, 'Ufotable': 30, 'MAPPA': 25, 'Trigger': 8, 'JCStaff': 3, 'Gainax': 1};
    final entries = [
      for (final e in totals.entries)
        RankedBarEntry(e.key, e.value, item: item(e.value, e.key)),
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

    expect(tester.takeException(), isNull);
    expect(find.byType(RadarChart), findsNothing);
    // Dominant row first, Others last, each value labeled count · %.
    final sortedLabels = ['Kyoto', 'Ufotable', 'MAPPA', 'Bones', 'WIT', 'Madhouse', 'Trigger', 'A1'];
    var prevDy = -1.0;
    for (final label in sortedLabels) {
      final dy = tester.getTopLeft(find.text(label)).dy;
      expect(dy, greaterThan(prevDy));
      prevDy = dy;
    }
    expect(tester.getTopLeft(find.text('Others')).dy, greaterThan(prevDy));
    expect(find.text('40 · 25%'), findsOneWidget); // 40 of 158
    expect(find.text('4 · 3%'), findsOneWidget); // Others = JCStaff 3 + Gainax 1
    // Top bar reaches full width after the 600ms ease-out.
    final fill = tester.widget<FractionallySizedBox>(
        find.byKey(const ValueKey('ranked-bar-fill-Kyoto')));
    expect(fill.widthFactor, closeTo(1.0, 0.01));
  });

  testWidgets('ScoreItemDistributionWidget renders bars, not radar spokes',
      (tester) async {
    ScoreItem item(int count, String studio) => ScoreItem(count, 0, 0,
        studio: AnimeStudio(name: studio), status: 'watching');
    final map = <String, Map<String, ScoreItem>>{
      'watching': {
        'Alpha Studio': item(30, 'Alpha Studio'),
        'Beta Studio': item(20, 'Beta Studio'),
        'Gamma Studio': item(10, 'Gamma Studio'),
        'Delta Studio': item(5, 'Delta Studio'),
      },
      'completed': {
        'Alpha Studio': item(10, 'Alpha Studio'),
        'Beta Studio': item(5, 'Beta Studio'),
      },
    };
    tester.view.physicalSize = const Size(360, 900);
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
            titleList: const ['Watching', 'CMPL', 'On Hold', 'Dropped', 'PTW'],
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

    expect(tester.takeException(), isNull);
    expect(find.byType(RadarChart), findsNothing);
    expect(find.byType(RankedBars), findsOneWidget);
    expect(find.text('Alpha Studio'), findsWidgets);
    expect(find.text('40 · 50%'), findsOneWidget); // 30 watching + 10 completed
    expect(
        tester.getTopLeft(find.text('Alpha Studio', skipOffstage: false).first).dy,
        lessThan(tester
            .getTopLeft(find.text('Beta Studio', skipOffstage: false).first)
            .dy));
  });

  testWidgets('donut center + legend rows fit 320dp, no overflow',
      (tester) async {
    final distribution = <String, Map<String, ScoreItem>>{
      'watching': {
        'TV': ScoreItem(50, 0, 0),
        'A_VERY_LONG_FORMAT_NAME_INDEED': ScoreItem(20, 0, 0),
        'OVA': ScoreItem(12, 0, 0),
        'ONA': ScoreItem(8, 0, 0),
      },
      'completed': {
        'MOVIE': ScoreItem(6, 0, 0),
        'SPECIAL': ScoreItem(4, 0, 0),
      },
    };
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: SizedBox(width: 320, child: FormatSummary(distribution)),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800)); // sweep/count-up done

    expect(tester.takeException(), isNull);
    expect(find.text('50%'), findsOneWidget); // dominant, in the hole
    expect(find.text('50 · 50%'), findsOneWidget); // legend row, right-aligned
    expect(find.text('OTHERS'), findsOneWidget); // MOVIE+SPECIAL folded in
  });
}
