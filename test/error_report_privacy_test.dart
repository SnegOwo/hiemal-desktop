import 'dart:convert';

import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/error/error_reporting.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('error reports do not look up or include the username', () async {
    SharedPreferences.setMockInitialValues({});
    user = User.fromJson({});
    dotenv.testLoad(
        fileInput:
            'APP_CONFIG_URL=https://config.test\nERROR_REPORT_URL=https://errors.test');

    final previousPresentError = FlutterError.presentError;
    addTearDown(() => FlutterError.presentError = previousPresentError);
    FlutterError.presentError = (_) {};

    final config = CredMal.defaultConfig
        .replaceFirst('"errorLogging": false', '"errorLogging": true');
    final requests = <http.Request>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      if (const StringCodec().decodeMessage(message) != 'assets/serverConfig.json') {
        return null;
      }
      return const StringCodec().encodeMessage(config);
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    await http.runWithClient(() async {
      await ErrorReporting.reportError(StateError('boom'));
    }, () => MockClient((request) async {
          requests.add(request);
          return http.Response('{}', 200);
        }));

    final posts = requests.where((r) => r.method == 'POST').toList();
    expect(posts, hasLength(1));
    expect(jsonDecode(posts.single.body)['currentUser'], isNull);
    expect(requests.where((r) => r.url.host.contains('myanimelist')), isEmpty);
  });
}
