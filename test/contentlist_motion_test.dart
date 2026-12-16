import 'dart:convert';

import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

BaseNode _node(String status, int episodes) => BaseNode(
      content: AnimeDetailed(id: 1, title: 'Naruto', numEpisodes: 12),
      myListStatus: MyAnimeListStatus(
          status: status, numEpisodesWatched: episodes),
    );

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: reduceMotion
            ? MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: child,
              )
            : child,
      ),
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
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'test-token',
      tokenType: 'Bearer',
      expiresIn: 3600,
      createdTime: DateTime.now(),
    );
  });

  final mockClient = MockClient((request) async {
    if (request.method == 'PUT') {
      return http.Response(
          jsonEncode({'status': 'watching', 'num_episodes_watched': 4}), 200);
    }
    return http.Response('{}', 404);
  });

  testWidgets('episode + tap slides the new count up into place',
      (tester) async {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    await http.runWithClient(() async {
      await tester.pumpWidget(_host(buildBaseNodePageItem(
        'anime',
        PageItem<BaseNode>([_node('watching', 3)]),
        0,
        DisplayType.list_vert,
        gridAxisCount: 1,
        gridHeight: 200,
      )));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('3 Eps'), findsOneWidget);
      expect(find.byType(AnimatedSwitcher), findsWidgets);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();

      expect(find.text('4 Eps'), findsOneWidget);
      final incoming = tester.widget<SlideTransition>(find
          .ancestor(
              of: find.text('4 Eps'), matching: find.byType(SlideTransition))
          .first);
      expect(incoming.position.value.dy, greaterThan(0),
          reason: 'an increase enters from below');

      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('3 Eps'), findsNothing);
      expect(find.text('4 Eps'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => mockClient);
  });

  testWidgets('status chip pops on a status change', (tester) async {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    var node = _node('watching', 3);
    late StateSetter rebuild;
    await http.runWithClient(() async {
      await tester.pumpWidget(_host(StatefulBuilder(builder: (context, setState) {
        rebuild = setState;
        return buildBaseNodePageItem(
          'anime',
          PageItem<BaseNode>([node]),
          0,
          DisplayType.list_vert,
          gridAxisCount: 1,
          gridHeight: 200,
        );
      })));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('CW'), findsOneWidget);

      rebuild(() => node = _node('completed', 3));
      await tester.pump();

      final scaleFinder = find.ancestor(
          of: find.text('CMP'), matching: find.byType(ScaleTransition));
      expect(scaleFinder, findsWidgets);
      expect(tester.widget<ScaleTransition>(scaleFinder.first).scale.value,
          lessThan(1),
          reason: 'the chip starts shrunk and pops back to 1');

      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.widget<ScaleTransition>(scaleFinder.first).scale.value,
          closeTo(1, 0.01));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => mockClient);
  });

  testWidgets('reduce-motion: no chip pop, count still updates',
      (tester) async {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    var node = _node('watching', 3);
    late StateSetter rebuild;
    await http.runWithClient(() async {
      await tester.pumpWidget(_host(
        StatefulBuilder(builder: (context, setState) {
          rebuild = setState;
          return buildBaseNodePageItem(
            'anime',
            PageItem<BaseNode>([node]),
            0,
            DisplayType.list_vert,
            gridAxisCount: 1,
            gridHeight: 200,
          );
        }),
        reduceMotion: true,
      ));
      await tester.pump(const Duration(milliseconds: 200));

      rebuild(() => node = _node('completed', 4));
      await tester.pump();
      expect(
          find.ancestor(
              of: find.text('CMP'), matching: find.byType(ScaleTransition)),
          findsNothing);
      expect(find.text('4 Eps'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => mockClient);
  });

  const longTitle =
      'Seishun Buta Yarou wa Bunny Girl Senpai no Yume wo Minai';

  BaseNode titledNode(String title, {AlternateTitles? alternateTitles}) =>
      BaseNode(
        content: AnimeDetailed(
          id: 1,
          title: title,
          numEpisodes: 13,
          mean: 8.5,
          alternateTitles: alternateTitles,
          mainPicture: Picture(large: 'https://example.invalid/1.jpg'),
        ),
        myListStatus:
            MyAnimeListStatus(status: 'watching', numEpisodesWatched: 3),
      );

  Future<void> pumpTileAt360(WidgetTester tester, BaseNode node) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(buildBaseNodePageItem(
      'anime',
      PageItem<BaseNode>([node]),
      0,
      DisplayType.list_vert,
      gridAxisCount: 1,
      gridHeight: 200,
    )));
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('long result title is left-aligned and stays in the tile',
      (tester) async {
    await pumpTileAt360(tester, titledNode(longTitle));

    final titleWidget =
        tester.widget<Text>(find.text(longTitle));
    expect(titleWidget.textAlign, TextAlign.left);
    expect(titleWidget.maxLines, 2);
    expect(titleWidget.overflow, TextOverflow.ellipsis);
    expect(titleWidget.style?.fontSize, 16);
    // Default test theme is light.
    expect(titleWidget.style?.color, HiemalPalette.light.glacier);

    final tileRect = tester.getRect(find.byType(ContentAllWidget));
    final titleRect = tester.getRect(find.text(longTitle));
    expect(titleRect.left, greaterThanOrEqualTo(tileRect.left));
    expect(titleRect.right, lessThanOrEqualTo(tileRect.right + 0.5));
    expect(titleRect.top, greaterThanOrEqualTo(tileRect.top));
    expect(titleRect.bottom, lessThanOrEqualTo(tileRect.bottom + 0.5));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('alternative title sits below, smaller, same left edge',
      (tester) async {
    user.pref.preferredAnimeTitle = TitleLang.en;
    addTearDown(() => user.pref.preferredAnimeTitle = TitleLang.ro);
    const enTitle = 'Rascal Does Not Dream of Bunny Girl Senpai';
    await pumpTileAt360(
      tester,
      titledNode(longTitle,
          alternateTitles: AlternateTitles(en: enTitle)),
    );

    final mainTitle = tester.widget<Text>(find.text(enTitle));
    expect(mainTitle.textAlign, TextAlign.left);
    expect(mainTitle.style?.fontSize, 16);

    final altTitle = tester.widget<Text>(find.text(longTitle));
    expect(altTitle.textAlign, TextAlign.left);
    expect(altTitle.style?.fontSize, lessThan(16));
    expect(altTitle.style?.color, HiemalPalette.light.flurry);
    expect(tester.getRect(find.text(longTitle)).left,
        closeTo(tester.getRect(find.text(enTitle)).left, 1));
    expect(tester.getRect(find.text(longTitle)).top,
        greaterThan(tester.getRect(find.text(enTitle)).bottom - 1));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
