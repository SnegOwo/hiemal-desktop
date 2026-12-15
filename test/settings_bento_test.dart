import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/optiontile.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/user/user.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host() => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: const SettingsPage(),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=x');
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  testWidgets('bento settings fit 320dp wide with no overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    // Wide feature tile + paired compact entries all render once.
    expect(find.text(S.current.Theme_Settings), findsOneWidget);
    expect(find.text(S.current.Dub_Settings), findsOneWidget);
    expect(find.text(S.current.Replay_onboarding), findsOneWidget);
    expect(find.text(S.current.Backup_And_Restore), findsOneWidget);
    // Disc-leading list-heavy rows render their full-width tiles.
    expect(
        find.byWidgetPredicate(
            (w) => w is OptionTile && w.discLeading && w.text != null),
        findsNWidgets(3));
  });
}
