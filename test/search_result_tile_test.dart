import 'dart:io';

import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const longTitle = 'Seishun Buta Yarou wa Bunny Girl Senpai no Yume wo Minai';
const enTitle = 'Rascal Does Not Dream of Bunny Girl Senpai';

Widget _host(Widget child) => MaterialApp(
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(body: child),
    );

// The actual ranked-search tile: GeneralSearchScreen._contentTypesList ->
// ContentListWithDisplayType -> buildBaseNodePageItem(list_vert) ->
// ContentAllWidget, whose display subtype picks the tile builder.
Widget _searchTile(DisplaySubType sub, BaseNode node) =>
    buildBaseNodePageItem(
      'anime',
      PageItem<BaseNode>([node]),
      0,
      DisplayType.list_vert,
      gridAxisCount: 1,
      gridHeight: 200,
      showIndex: true,
      showEdit: true,
      displaySubType: sub,
    );

BaseNode _node({AlternateTitles? alternateTitles}) => BaseNode(
      content: AnimeDetailed(
        id: 1,
        title: longTitle,
        numEpisodes: 13,
        mean: 8.47,
        numListUsers: 900000,
        mediaType: 'tv',
        status: 'finished_airing',
        alternateTitles: alternateTitles,
        mainPicture: Picture(large: 'https://example.invalid/1.jpg'),
      ),
    );

void main() {
  setUp(() async {
    // The poster cache manager completes async during golden capture;
    // without a path_provider handler it throws after the test ends.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => Directory.systemTemp.path);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  Future<void> pumpAt360(WidgetTester tester, Widget tile) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is NetworkImageLoadException) return;
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    await tester.pumpWidget(_host(tile));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> drain(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  final mockClient = MockClient((_) async => http.Response('{}', 404));

  testWidgets('spacious search tile: long title left, capped, unclipped (golden)',
      (tester) async {
    await http.runWithClient(() async {
      await pumpAt360(tester, _searchTile(DisplaySubType.spacious, _node()));

      final titleWidget = tester.widget<Text>(find.text(longTitle));
      expect(titleWidget.textAlign, TextAlign.left);
      expect(titleWidget.maxLines, 2);
      expect(titleWidget.overflow, TextOverflow.ellipsis);
      expect(titleWidget.style?.fontSize, 16);
      expect(titleWidget.style?.color, HiemalPalette.dark.glacier);

      final titleRect = tester.getRect(find.text(longTitle));
      expect(titleRect.left, greaterThanOrEqualTo(100));
      expect(titleRect.right, lessThanOrEqualTo(360.5),
          reason: 'title must not run past the tile edge');
      expect(tester.takeException(), isNull);

      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/search_tile_spacious.png'));
      await drain(tester);
    }, () => mockClient);
  });

  testWidgets('spacious search tile: alt title below on the same left edge',
      (tester) async {
    user.pref.preferredAnimeTitle = TitleLang.en;
    addTearDown(() => user.pref.preferredAnimeTitle = TitleLang.ro);
    await http.runWithClient(() async {
      await pumpAt360(
          tester,
          _searchTile(DisplaySubType.spacious,
              _node(alternateTitles: AlternateTitles(en: enTitle))));

      final mainTitle = tester.widget<Text>(find.text(enTitle));
      expect(mainTitle.textAlign, TextAlign.left);
      expect(mainTitle.maxLines, 2);
      expect(mainTitle.style?.fontSize, 16);
      expect(mainTitle.style?.color, HiemalPalette.dark.glacier);

      final altTitle = tester.widget<Text>(find.text(longTitle));
      expect(altTitle.textAlign, TextAlign.left);
      expect(altTitle.style?.fontSize, 12);
      expect(altTitle.style?.color, HiemalPalette.dark.flurry);
      expect(tester.getRect(find.text(longTitle)).left,
          closeTo(tester.getRect(find.text(enTitle)).left, 1));
      expect(tester.getRect(find.text(longTitle)).top,
          greaterThan(tester.getRect(find.text(enTitle)).bottom - 1));
      expect(tester.takeException(), isNull);
      await drain(tester);
    }, () => mockClient);
  });

  testWidgets('comfortable search tile: title block already meets spec (golden)',
      (tester) async {
    await http.runWithClient(() async {
      await pumpAt360(tester, _searchTile(DisplaySubType.comfortable, _node()));

      final titleWidget = tester.widget<Text>(find.text(longTitle));
      expect(titleWidget.textAlign, TextAlign.left);
      expect(titleWidget.maxLines, 2);
      expect(titleWidget.overflow, TextOverflow.ellipsis);
      expect(titleWidget.style?.fontSize, 16);
      expect(titleWidget.style?.color, HiemalPalette.dark.glacier);

      final tileRect = tester.getRect(find.byType(ContentAllWidget));
      final titleRect = tester.getRect(find.text(longTitle));
      expect(titleRect.right, lessThanOrEqualTo(tileRect.right + 0.5));
      expect(titleRect.bottom, lessThanOrEqualTo(tileRect.bottom + 0.5));
      expect(tester.takeException(), isNull);

      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/search_tile_comfortable.png'));
      await drain(tester);
    }, () => mockClient);
  });
}
