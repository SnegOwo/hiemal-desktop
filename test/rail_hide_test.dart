import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/sidebar_rail.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _drain(WidgetTester tester) {
  while (tester.takeException() != null) {}
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    user.pref.firstTime = false;
    user.pref.firstTimePref.bg = false;
    user.pref.firstTimePref.news = false;
    user.pref.firstTimePref.homePageSize = false;
    user.pref.firstTimePref.prefferedTitle = false;
    user.pref.firstTimePref.startUpPage = false;
    user.pref.firstTimePref.themeV3 = false;
  });

  testWidgets('hiding the sidebar removes it and the edge handle restores it',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      home: const HomeScreen(),
    ));
    for (var i = 0;
        i < 50 && find.byType(HiemalPillRail).evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    _drain(tester);
    expect(find.byType(HiemalPillRail), findsOneWidget);
    expect(find.byKey(const Key('rail-reveal-button')), findsNothing);

    await tester.tap(find.byKey(const Key('rail-collapse-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    _drain(tester);

    expect(find.byType(HiemalPillRail), findsNothing);
    expect(find.byKey(const ValueKey('rail-item-0')), findsNothing);
    expect(find.byKey(const Key('rail-reveal-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('rail-reveal-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    _drain(tester);

    expect(find.byType(HiemalPillRail), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-item-0')), findsOneWidget);
    expect(find.byKey(const Key('rail-reveal-button')), findsNothing);
  });
}
