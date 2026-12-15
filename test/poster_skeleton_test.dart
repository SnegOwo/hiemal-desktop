import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:shimmer/shimmer.dart';

Widget _host({bool reduceMotion = false}) {
  return MaterialApp(
    theme: ThemeData(brightness: Brightness.dark),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(
        body: Builder(
          builder: (context) => posterSkeleton(context, height: 200, width: 140),
        ),
      ),
    ),
  );
}

Finder get _driftBox => find.byWidgetPredicate((w) =>
    w is Container &&
    w.decoration is BoxDecoration &&
    (w.decoration as BoxDecoration).color == HiemalPalette.dark.drift);

void main() {
  testWidgets('poster skeleton is a drift box that shimmers', (tester) async {
    await tester.pumpWidget(_host());
    expect(_driftBox, findsOneWidget);
    expect(find.byType(Shimmer), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('poster skeleton is static when motion is reduced',
      (tester) async {
    await tester.pumpWidget(_host(reduceMotion: true));
    expect(_driftBox, findsOneWidget);
    expect(find.byType(Shimmer), findsNothing);
  });
}
