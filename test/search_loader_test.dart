import 'dart:async';

import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/hiemal/skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _page(String title) => '''
<html><body>
<article>
  <div class="list">
    <div class="picSurround">
      <a href="https://myanimelist.net/anime/20/x"><img data-src="https://cdn.myanimelist.net/images/anime/1/1.jpg"/></a>
    </div>
    <div class="information"><a href="https://myanimelist.net/anime/20/x">$title</a></div>
  </div>
</article>
</body></html>
''';

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField).first, query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump(const Duration(milliseconds: 100));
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
    await StreamUtils.i.init();
  });

  testWidgets('search shows a skeleton first, then keeps old results',
      (tester) async {
    final first = Completer<http.Response>();
    final second = Completer<http.Response>();
    var searchCalls = 0;

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const GeneralSearchScreen(autoFocus: false),
      ));
      await tester.pump(const Duration(seconds: 1));

      await _search(tester, 'naruto');
      expect(find.byType(HiemalSkeletonShimmer), findsWidgets,
          reason: 'a true first load shows the results skeleton');
      expect(find.text('Result for naruto'), findsNothing);

      first.complete(http.Response(_page('Result for naruto'), 200));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Result for naruto'), findsWidgets);
      expect(find.byType(HiemalSkeletonShimmer), findsNothing);

      // A second search keeps the old results visible while it loads.
      await _search(tester, 'bleach');
      expect(find.text('Result for naruto'), findsWidgets,
          reason: 'previous results stay until the new ones arrive');
      expect(find.byType(HiemalSkeletonShimmer), findsNothing);

      second.complete(http.Response(_page('Result for bleach'), 200));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Result for bleach'), findsWidgets);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () {
      return MockClient((request) async {
        if (request.url.host == 'myanimelist.net' &&
            request.url.path.contains('search/all')) {
          searchCalls++;
          if (searchCalls == 1) return first.future;
          if (searchCalls == 2) return second.future;
        }
        return http.Response('{}', 404);
      });
    });
    tester.takeException();
  }, timeout: const Timeout(Duration(seconds: 60)));
}
