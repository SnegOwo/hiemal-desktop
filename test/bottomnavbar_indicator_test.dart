import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  Future<void> pumpNav(WidgetTester tester, double width,
      {int startIndex = 0, bool reduceMotion = false}) async {
    Widget nav = BottomNavBar(startIndex: startIndex, onChanged: (_) {});
    if (reduceMotion) {
      nav = MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: nav,
      );
    }
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: nav),
        ),
      ),
    ));
  }

  double indicatorX(WidgetTester tester) => tester
      .getTopLeft(find.descendant(
        of: find.byType(AnimatedPositioned),
        matching: find.byType(Container),
      ))
      .dx;

  for (final width in [360.0, 500.0]) {
    testWidgets('indicator slides to item 3 and settles under it ($width)',
        (tester) async {
      await pumpNav(tester, width);
      // minus outer 18dp margins and the row's 8dp side padding (the rime
      // border is foreground-only now, it takes no layout width)
      final slot = (width - 36 - 16) / 5;
      final start = indicatorX(tester);

      await tester.tap(find
          .descendant(
            of: find.byType(BottomNavBar),
            matching: find.byType(GestureDetector),
          )
          .at(3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));

      final mid = indicatorX(tester);
      expect(mid, greaterThan(start), reason: 'moves right mid-animation');
      expect(mid, lessThan(start + 3 * slot), reason: 'still animating');

      await tester.pumpAndSettle();
      expect(indicatorX(tester) - start, closeTo(3 * slot, 0.01));
    });
  }

  testWidgets('follows a programmatic startIndex change', (tester) async {
    await pumpNav(tester, 400);
    final start = indicatorX(tester);
    await pumpNav(tester, 400, startIndex: 3);
    await tester.pumpAndSettle();
    expect(indicatorX(tester) - start, closeTo(3 * (400 - 52) / 5, 0.01));
  });

  testWidgets('reduce motion jumps instantly', (tester) async {
    await pumpNav(tester, 400, reduceMotion: true);
    final start = indicatorX(tester);
    final positioned =
        tester.widget<AnimatedPositioned>(find.byType(AnimatedPositioned));
    expect(positioned.duration, Duration.zero);

    await tester.tap(find
        .descendant(
          of: find.byType(BottomNavBar),
          matching: find.byType(GestureDetector),
        )
        .at(3));
    await tester.pump();
    expect(indicatorX(tester) - start, closeTo(3 * (400 - 52) / 5, 0.01));
  });

  testWidgets('indicator is a 20x3 glacier bar', (tester) async {
    await pumpNav(tester, 400);
    final bar = tester.widget<Container>(find.descendant(
      of: find.byType(AnimatedPositioned),
      matching: find.byType(Container),
    ));
    expect(bar.constraints!.maxWidth, 20);
    expect(bar.constraints!.maxHeight, 3);
    expect((bar.decoration as BoxDecoration).color,
        HiemalPalette.light.glacier);
  });
}
