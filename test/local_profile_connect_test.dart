import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/local_profile_screen.dart';
import 'package:hiemal/user/user.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget home) => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: home,
    );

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

  testWidgets('full local profile shows the connect-MAL row above settings',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const LocalProfileScreen()));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(S.current.intro_connect_mal), findsOneWidget);
    expect(find.text('syncs your local list to MyAnimeList'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(S.current.intro_connect_mal)).dy,
      lessThan(tester.getTopLeft(find.text('settings')).dy),
    );
    final row = find.ancestor(
      of: find.text(S.current.intro_connect_mal),
      matching: find.byType(Container),
    );
    expect(tester.getSize(row.first).height, greaterThanOrEqualTo(48));
  });

  testWidgets('listOnly profile hides the connect-MAL row', (tester) async {
    await tester.pumpWidget(_host(const LocalProfileScreen(listOnly: true)));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(S.current.intro_connect_mal), findsNothing);
    expect(find.text('syncs your local list to MyAnimeList'), findsNothing);
  });

  testWidgets('tapping the connect row fires the sign-in callback',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(
        _host(LocalProfileScreen(onConnectTap: () => taps++)));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text(S.current.intro_connect_mal));
    await tester.pump(const Duration(milliseconds: 50));

    expect(taps, 1);
  });
}
