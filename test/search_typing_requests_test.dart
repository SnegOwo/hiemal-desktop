import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('typing in the search box requests live suggestions',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    StreamUtils.i.init();

    final requests = <Uri>[];
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const GeneralSearchScreen(autoFocus: false),
      ));
      await tester.pump(const Duration(seconds: 1));
      tester.takeException();

      final baseline = requests.length;
      final field = find.byType(TextFormField);
      for (final text in ['n', 'na', 'nar', 'naru', 'narut', 'naruto']) {
        await tester.enterText(field, text);
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 2));
      tester.takeException();

      expect(requests.length, greaterThan(baseline),
          reason: 'typing should request live suggestions');
      expect(
          requests
              .map((u) => u.toString())
              .where((u) => u.contains('limit=31')),
          isEmpty,
          reason: 'suggestions must not trigger the full search request');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      tester.takeException();
    }, () {
      return MockClient((request) async {
        requests.add(request.url);
        return http.Response('{}', 404);
      });
    });
  });
}
