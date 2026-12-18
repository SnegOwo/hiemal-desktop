import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/monthly_stats.dart';
import 'package:hiemal/widgets/user/monthly_stats_card.dart';

void main() {
  testWidgets('monthly card fits a phone width and steps between months',
      (tester) async {
    final data = MonthlyWatchStats.empty(
      category: 'anime',
      now: DateTime(2026, 12),
      count: 3,
    );
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 320, child: MonthlyStatsCard(data: data)),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('December 2026'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide monthly card splits summary and chart, and steps months',
      (tester) async {
    final data = MonthlyWatchStats.empty(
      category: 'anime',
      now: DateTime(2026, 12),
      count: 3,
    );
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 900, child: MonthlyStatsCard(data: data)),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('episodes watched'), findsOneWidget);
    expect(find.text('Nothing logged yet'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
