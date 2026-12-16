import 'dart:io';

import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/animedetailed/media_platforms.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/autosize_copy_text.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('320dp detail keeps long titles beside the poster',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        home: ContentDetailedScreen(
          category: 'anime',
          id: 1,
          node:
              Node(id: 1, title: 'Rascal Does Not Dream of Bunny Girl Senpai'),
        ),
      ));
      await tester.pump();
      final poster = find.byWidgetPredicate(
          (w) => w is SizedBox && w.width == 128 && w.height == 192);
      expect(tester.getRect(poster).left, 12);
      // Rendered size, not just the SizedBox props: must stay exact 2:3.
      expect(tester.getRect(poster).size, const Size(128, 192));
      // Expanded: the whole poster sits inside the header sheet, above the
      // tab strip (here its skeleton fade strip), never straddling it.
      final tabStrip = find.descendant(
        of: find.byType(SliverPersistentHeader),
        matching: find.byType(HiemalFadeStrip),
      );
      expect(tester.getRect(poster).bottom,
          lessThanOrEqualTo(tester.getRect(tabStrip).top));
      expect(tester.getRect(find.byType(AutoSizeCopyText).first).left, 156);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      expect(tester.takeException(), isNull);
    }, () => MockClient((_) async => throw const SocketException('offline')));
  });

  testWidgets('media omits placeholders and duplicate names', (tester) async {
    user = User.fromJson({});
    AnimeLink link(String name) => AnimeLink(
          name: name,
          url: 'https://example.com',
          linkType: LinkType.streaming,
        );
    expect(
        AddtionalMediaPlatforms([link('?'), link('link')]).hasLinks, isFalse);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: AddtionalMediaPlatforms(
          [link('?'), link('Crunchyroll'), link('crunchyroll')]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('crunchyroll'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz), findsNothing);
  });

  testWidgets('media overflow pill scrolls inline after the last chip',
      (tester) async {
    user = User.fromJson({});
    await S.load(const Locale('en'));
    AnimeLink link(String name, LinkType type) => AnimeLink(
          name: name,
          url: 'https://example.com',
          linkType: type,
        );
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      home: Scaffold(
        body: AddtionalMediaPlatforms([
          link('Crunchyroll', LinkType.streaming),
          link('Amazon', LinkType.availableAt),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    final lastChip = tester.getRect(find.text('crunchyroll'));
    final overflow = tester.getRect(find.byIcon(Icons.more_horiz));
    expect(overflow.left, greaterThanOrEqualTo(lastChip.right));
  });
}
