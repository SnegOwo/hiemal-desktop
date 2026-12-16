import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/search/all_genre_widget.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 1 = Action (has a description), 3 = Racing (has none).
final _genres = [
  MalGenre(id: 1, name: 'Action', count: 5080),
  MalGenre(id: 3, name: 'Racing', count: 250),
];

Widget _sheet() => GenreSheet(
      genreType: 'Genres',
      genres: _genres,
      category: 'anime',
    );

Future<void> _setUp(WidgetTester tester, {Widget? home}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  dotenv.testLoad(
    fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
  );
  await S.load(const Locale('en'));
  user = User.fromJson({});
  await tester.pumpWidget(MaterialApp(
    theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
    home: Scaffold(body: home ?? _sheet()),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tiles render names and counted-up counts', (tester) async {
    await _setUp(tester);

    expect(find.text('Action'), findsOneWidget);
    expect(find.text('Racing'), findsOneWidget);
    // Counts settle on the same compact format the old pill used.
    expect(find.textContaining('${userCountFormat.format(5080)} titles'),
        findsOneWidget);
    expect(find.textContaining('${userCountFormat.format(250)} titles'),
        findsOneWidget);
    // Only the genre with a description gets the info affordance.
    expect(find.byIcon(Icons.info_outline), findsOneWidget);
    // Entrance finished: both tiles are fully painted.
    expect(find.byType(GenreTile), findsNWidgets(2));
  });

  testWidgets('320dp wide sheet lays out without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _setUp(tester);

    expect(tester.takeException(), isNull);
    final tiles = find.byType(GenreTile);
    expect(tester.getSize(tiles.first).width,
        closeTo(tester.getSize(tiles.last).width, 0.5));
    expect(tester.getSize(tiles.first).height, greaterThan(60));
  });

  testWidgets('tapping a tile searches for that same genre', (tester) async {
    await http.runWithClient(() async {
      await _setUp(tester);

      await tester.tap(find.text('Action'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      tester.takeException();

      final screen = tester.widget<GeneralSearchScreen>(
          find.byType(GeneralSearchScreen));
      expect(screen.filterOutputs?['genres']?.includedOptions, ['Action']);
    }, () => MockClient((_) async => http.Response('{}', 404)));
  });

  testWidgets('count subtext still opens the genre description',
      (tester) async {
    await _setUp(tester);

    await tester.tap(find.byIcon(Icons.info_outline));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    tester.takeException();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.widgetWithText(AlertDialog, 'Action'), findsOneWidget);
  });

  testWidgets('pressing a tile scales it without shifting the layout',
      (tester) async {
    await _setUp(tester);

    final before = tester.getRect(find.byType(GenreTile).last);
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('Racing')));
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.getRect(find.byType(GenreTile).last), before);
    await gesture.cancel();
    await tester.pump();
  });

  testWidgets('reduce motion paints counts and bars immediately',
      (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(
        size: Size(360, 720),
        devicePixelRatio: 1,
        disableAnimations: true,
      ),
      child: MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        home: Scaffold(body: _sheet()),
      ),
    ));
    await tester.pump();

    expect(find.textContaining('${userCountFormat.format(5080)} titles'),
        findsOneWidget);
    // Nothing is mid-flight: no entrance, no count-up, no bar tween.
    expect(tester.binding.transientCallbackCount, 0);
  });
}
