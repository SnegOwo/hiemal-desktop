import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/home/nodebadge.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Brightness brightness, Widget child) => MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(body: child),
    );

Finder _containerWith(Color color) => find.byWidgetPredicate((w) =>
    w is Container &&
    w.decoration is BoxDecoration &&
    (w.decoration as BoxDecoration).color == color);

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

  const statuses = {
    'watching': 'CW',
    'completed': 'CMP',
    'on_hold': 'OH',
    'dropped': 'DP',
    'plan_to_watch': 'PTW',
  };

  for (final bright in Brightness.values) {
    final palette =
        bright == Brightness.dark ? HiemalPalette.dark : HiemalPalette.light;
    testWidgets('status chip is glacier on frost (${bright.name})',
        (tester) async {
      for (final entry in statuses.entries) {
        final nsv = NodeStatusValue.fromString(entry.key);
        await tester.pumpWidget(_host(
          bright,
          Builder(builder: (context) => statusBadge(context, nsv)),
        ));
        expect(_containerWith(palette.glacier), findsOneWidget,
            reason: '${entry.value} fill in ${bright.name}');
        final text = tester.widget<Text>(find.text(entry.value));
        expect(text.style!.color, palette.frost,
            reason: '${entry.value} text in ${bright.name}');
        expect(text.style!.color, isNot(palette.glacier));
      }
      // Same pairing on the poster badge.
      await tester.pumpWidget(_host(
        bright,
        StatusBadge(NodeStatusValue.fromString('watching')),
      ));
      expect(_containerWith(palette.glacier), findsOneWidget);
      expect(tester.widget<Text>(find.text('CW')).style!.color, palette.frost);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('progress bar stays inside poster bounds, clamped, 3dp',
      (tester) async {
    await tester.pumpWidget(_host(
      Brightness.dark,
      const SizedBox(
        width: 140,
        height: 200,
        child: Stack(children: [
          EpisodeWatchProgressBar(fraction: 1.5),
        ]),
      ),
    ));
    final bar = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 1.0, reason: 'fraction > 1 clamped');
    expect(bar.backgroundColor, HiemalPalette.dark.rime);
    expect(bar.valueColor!.value, HiemalPalette.dark.ice);
    final rect = tester.getRect(find.byType(LinearProgressIndicator));
    expect(rect.left, 8);
    expect(rect.right, 132);
    expect(rect.top, 0);
    expect(rect.height, 3);
    expect(rect.width, lessThan(140));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('progress bar clamps negative fraction to 0', (tester) async {
    await tester.pumpWidget(_host(
      Brightness.light,
      const SizedBox(
        width: 80,
        height: 120,
        child: Stack(children: [
          EpisodeWatchProgressBar(fraction: -0.5),
        ]),
      ),
    ));
    final bar = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 0.0);
    final rect = tester.getRect(find.byType(LinearProgressIndicator));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(80));
    await tester.pumpWidget(const SizedBox());
  });
}
