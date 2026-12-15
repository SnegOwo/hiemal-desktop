import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pic = 'https://example.test/avatar.jpg';
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    final tmp = await Directory.systemTemp.createTemp('nav_avatar_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tmp.path,
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
  });

  testWidgets('profile-tab avatar is identical through every tab switch',
      (tester) async {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is NetworkImageLoadException) return;
      previous?.call(details);
    };
    await tester.runAsync(() => http.runWithClient(() async {
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(bottomNavigationBar: BottomNavBar()),
          ));
          for (var i = 0; i < 10; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            await tester.pump(const Duration(milliseconds: 30));
          }
        },
            () => MockClient((request) async {
                  if (request.url.path == '/v2/users/@me') {
                    return http.Response(
                      jsonEncode({'id': 7, 'name': 'tester', 'picture': _pic}),
                      200,
                      headers: {'content-type': 'application/json'},
                    );
                  }
                  if (request.url.toString() == _pic) {
                    return http.Response.bytes(_png, 200,
                        headers: {'content-type': 'image/png'});
                  }
                  return http.Response('{}', 404);
                })));
    tester.takeException();

    final picImage = find.byWidgetPredicate(
        (w) => w is CachedNetworkImage && w.imageUrl == _pic);
    expect(picImage, findsOneWidget);
    final avatarFinder = find.byWidgetPredicate((w) =>
        w is MalCircleAvatar && w.key == const ValueKey('nav-avatar-$_pic'));
    expect(avatarFinder, findsOneWidget);

    // Zero-duration pump right after each tap: the flicker showed the
    // placeholder (person icon, or no image at all) at exactly this point.
    for (var i = 0; i < 5; i++) {
      await tester.tap(find
          .descendant(
            of: find.byType(BottomNavBar),
            matching: find.byType(GestureDetector),
          )
          .at(i));
      await tester.pump();

      expect(picImage, findsOneWidget, reason: 'tab $i: image widget gone');
      expect(avatarFinder, findsOneWidget,
          reason: 'tab $i: avatar remounted under a new key');
      final image = tester.widget<CachedNetworkImage>(picImage);
      expect(image.fadeInDuration, Duration.zero,
          reason: 'tab $i: fade-in would flash from the placeholder');
      expect(image.fadeOutDuration, Duration.zero);
      // The placeholder shown while the image resolves must be a plain
      // surface circle, never the person fallback (the test-env image
      // error itself legitimately shows the fallback via errorWidget).
      final placeholder = image.placeholder!(tester.element(picImage), _pic);
      expect(placeholder, isA<ColoredBox>(),
          reason: 'tab $i: placeholder is not a plain surface circle');
    }
    FlutterError.onError = previous;
    tester.takeException();
  });
}
