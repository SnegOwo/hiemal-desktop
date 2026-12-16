import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/seasonal_screen.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/user/prefvalue.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A 503 (not a SocketException) so MalConnect's retry never schedules timers.
MockClient offlineClient() =>
    MockClient((_) async => http.Response('offline', 503));

// Unmount and let any pushed screen's error path settle, so no timer or
// pending request outlives the test.
Future<void> pumpWidgetAway(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(seconds: 2));
  }
}

void main() {
  final node = AnimeDetailed(
    id: 42,
    title: 'Seasonal Test Show',
    mainPicture: Picture(large: 'https://example.test/poster.jpg'),
  );

  Future<void> pumpApp(WidgetTester tester, Widget Function() home) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(body: home()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('seasonal rail poster tap opens the detail screen',
      (tester) async {
    await http.runWithClient(() async {
      await pumpApp(
        tester,
        () => horizontalList(
          category: 'anime',
          items: [BaseNode(content: node)],
        ),
      );
      expect(find.byType(AnimeGridCard), findsOneWidget);
      await tester.tap(find.byType(AnimeGridCard).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ContentDetailedScreen), findsOneWidget);
      await pumpWidgetAway(tester);
    }, offlineClient);
  });

  testWidgets('seasonal section header tap opens the seasonal screen',
      (tester) async {
    await http.runWithClient(() async {
      await pumpApp(
        tester,
        () => HomePageTitleWidget(
          SearchResult(data: [BaseNode(content: node)]),
          HomePageApiPref.fromValues(
            contentType: HomePageType.seasonal_anime,
            value: PrefValue(auto: true, sortType: SortType.AnimeNumListUsers),
          ),
        ),
      );
      await tester.tap(find.byType(HomePageTitleWidget));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SeasonalScreen), findsOneWidget);
      await pumpWidgetAway(tester);
    }, offlineClient);
  });
}
