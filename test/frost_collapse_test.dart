import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/widgets/home/animecard.dart';

Widget _host(ValueNotifier<double> collapse, {bool reduceMotion = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(
        body: SizedBox(
          width: 200,
          height: 100,
          child: FrostCollapseArtwork(
            url: 'https://example.test/art.jpg',
            collapse: collapse,
            child: const ColoredBox(color: Colors.grey),
          ),
        ),
      ),
    ),
  );
}

double? _blurOpacity(WidgetTester tester) {
  final opacity = find.descendant(
    of: find.byType(FrostCollapseArtwork),
    matching: find.byType(Opacity),
  );
  if (opacity.evaluate().isEmpty) return null;
  return tester.widget<Opacity>(opacity).opacity;
}

void main() {
  testWidgets('collapse fraction drives the blurred layer opacity',
      (tester) async {
    final collapse = ValueNotifier<double>(0);
    addTearDown(collapse.dispose);
    await tester.pumpWidget(_host(collapse));
    expect(find.byType(ImageFiltered), findsNothing);

    collapse.value = 0.5;
    await tester.pump();
    expect(_blurOpacity(tester), 0.5);
    // One fixed-sigma blur over the pre-decoded artwork.
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.byType(RepaintBoundary), findsWidgets);

    collapse.value = 1;
    await tester.pump();
    expect(_blurOpacity(tester), 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion snaps to frost without a crossfade',
      (tester) async {
    final collapse = ValueNotifier<double>(0.5);
    addTearDown(collapse.dispose);
    await tester.pumpWidget(_host(collapse, reduceMotion: true));
    expect(_blurOpacity(tester), 1);
    await tester.pumpWidget(const SizedBox());
  });
}
