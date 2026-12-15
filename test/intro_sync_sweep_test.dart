import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/intro/introscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    user = User.fromJson({});
  });

  // index 1 lands on the connect page (pageIndex 2) with the MAL sign-in card.
  Future<void> pumpConnectPage(WidgetTester tester, {bool reduce = false}) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await S.load(const Locale('en'));
    await tester.pumpWidget(MaterialApp(
      home: const IntroScreen(index: 1),
      builder: reduce
          ? (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: true),
                child: child!,
              )
          : null,
    ));
    await tester.pump();
  }

  testWidgets('connect card has a sweeping light band that advances',
      (tester) async {
    await pumpConnectPage(tester);

    expect(find.text('myanimelist'), findsOneWidget);
    final band = find.byKey(const ValueKey('sync-sweep-band'));
    expect(band, findsOneWidget);

    final decoration = tester.widget<Container>(band).decoration;
    expect(decoration, isA<BoxDecoration>());
    final gradient = (decoration! as BoxDecoration).gradient;
    expect(gradient, isA<LinearGradient>());
    final peak = (gradient! as LinearGradient).colors[1];
    expect([peak.r, peak.g, peak.b], [1.0, 1.0, 1.0]);
    expect(peak.a, closeTo(0.12, 0.01));

    final before = tester.getTopLeft(band).dx;
    await tester.pump(const Duration(milliseconds: 250));
    final after = tester.getTopLeft(band).dx;
    expect(after, greaterThan(before));
  });

  testWidgets('connect card is static under reduce-motion', (tester) async {
    await pumpConnectPage(tester, reduce: true);

    expect(find.text('myanimelist'), findsOneWidget);
    expect(find.byKey(const ValueKey('sync-sweep-band')), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('sync-sweep-band')), findsNothing);
  });
}
