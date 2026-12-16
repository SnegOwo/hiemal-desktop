import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('only the tapped duplicate flies to the pinned header', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    final node = Node(id: 1, title: 'Example', mainPicture: Picture(large: 'https://example.test/poster.jpg'));
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        home: Scaffold(body: Builder(builder: (context) => Row(children: [
          for (var i = 0; i < 2; i++)
            AnimeGridCard(node: node, onTap: () => Navigator.push(context,
              MaterialPageRoute<void>(builder: (_) => ContentDetailedScreen(category: 'anime', node: node, id: 1)))),
        ]))),
      ));
      final source = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage).last);
      await tester.tap(find.byType(CachedNetworkImage).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byWidgetPredicate((w) => w is CachedNetworkImage && w.fit == BoxFit.cover && w.memCacheWidth == source.memCacheWidth && w.fadeInDuration == Duration.zero && w.imageUrl == source.imageUrl), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getSize(find.byType(Hero)), const Size(128, 192));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      expect(tester.takeException(), isNull);
    }, () => MockClient((_) async => throw const SocketException('offline')));
  });
}
