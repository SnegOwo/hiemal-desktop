import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/anilist/anilist_client.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    app.user = User.fromJson({});
  });

  test('a 429 waits for Retry-After and then retries the query', () async {
    var calls = 0;
    final result = await http.runWithClient(
      () => AniListClient.query('query { Viewer { id } }'),
      () => MockClient((request) async {
        calls++;
        if (calls == 1) {
          return http.Response('', 429, headers: {'retry-after': '0'});
        }
        return http.Response(jsonEncode({'data': {'Viewer': {'id': 1}}}), 200);
      }),
    );
    expect(calls, 2);
    expect(result['Viewer'], {'id': 1});
  });

  test('a persistent 429 exposes the Retry-After window', () async {
    var calls = 0;
    await expectLater(
      http.runWithClient(
        () => AniListClient.query('query { Viewer { id } }'),
        () => MockClient((request) async {
          calls++;
          return http.Response('', 429, headers: {'retry-after': '0'});
        }),
      ),
      throwsA(isA<AniListException>()
          .having((e) => e.statusCode, 'status', 429)
          .having((e) => e.retryAfterSeconds, 'retryAfter', 1)),
    );
    expect(calls, 2);
  });
}
