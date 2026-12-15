import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';

// B7: the search filter panel morphs (slide+fade, transform/opacity only)
// instead of the old ExpandedSection height animation. The morph is tested
// standalone here: pumping the full screen pulls in history/seasonal
// widgets and network-backed futures that never settle in a test.
Widget _app(bool open, {bool reduceMotion = false}) {
  Widget app = MaterialApp(
    home: Scaffold(
      body: FilterMorphPanel(
        open: open,
        child: const Text('panel-child'),
      ),
    ),
  );
  if (reduceMotion) {
    app = MediaQuery(
      data: const MediaQueryData(
        size: Size(360, 720),
        devicePixelRatio: 1,
        disableAnimations: true,
      ),
      child: app,
    );
  }
  return app;
}

Finder _morphOpacity() => find.ancestor(
      of: find.text('panel-child'),
      matching: find.byType(Opacity),
    );

void main() {
  testWidgets('filter morph fades/slides in, then out', (tester) async {
    await tester.pumpWidget(_app(false));
    await tester.pump();
    expect(find.text('panel-child'), findsNothing);

    await tester.pumpWidget(_app(true));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('panel-child'), findsOneWidget);
    final mid = tester.widget<Opacity>(_morphOpacity().first).opacity;
    expect(mid, greaterThan(0), reason: 'panel is mid-morph, not a hard cut');
    expect(mid, lessThan(1));

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('panel-child'), findsOneWidget);
    expect(tester.widget<Opacity>(_morphOpacity().first).opacity, 1);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_app(false));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('panel-child'), findsOneWidget,
        reason: 'panel animates out instead of vanishing');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('panel-child'), findsNothing);
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('reduced motion shows the filter panel instantly',
      (tester) async {
    await tester.pumpWidget(_app(false, reduceMotion: true));
    await tester.pump();
    expect(find.text('panel-child'), findsNothing);

    await tester.pumpWidget(_app(true, reduceMotion: true));
    await tester.pump();
    expect(find.text('panel-child'), findsOneWidget);
    expect(tester.widget<Opacity>(_morphOpacity().first).opacity, 1,
        reason: 'no fade/stagger/spin when animations are disabled');
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
