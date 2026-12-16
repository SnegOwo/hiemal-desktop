import 'dart:io';

import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/widgets/user/contenteditwidget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('local mode: add-to-list CTA saves locally, episode +1 and score persist',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_add_test_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      await LocalProfileService.i.createProfile(name: 'adder');
    });
    expect(LocalProfileService.i.useLocal, isTrue);

    user = User.fromJson({});
    user.status = AuthStatus.UNAUTHENTICATED;

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: Scaffold(
          body: ContentEditWidget(
            category: 'anime',
            isCacheRefreshed: true,
            contentDetailed: AnimeDetailed.fromJson({
              'id': 42,
              'title': 'Local Show',
              'num_episodes': 12,
              'genres': [
                {'id': 1, 'name': 'Action'}
              ],
            }),
          ),
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // Local CTA: plain "Add to List", never the sign-in label.
      expect(find.text(S.current.Add_to_List), findsOneWidget);
      expect(find.text(S.current.Login_Add_to_List), findsNothing);

      await tester.tap(find.text(S.current.Add_to_List));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final state = tester.state(find.byType(ContentEditWidget)) as dynamic;
      // recordWatched does real file IO: it must run outside fake async.
      await tester.runAsync(() async {
        await state.updateEpisodeCount(add: 1);
        await state.updateRatingStatus(8);
      });
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((_) async => http.Response('{}', 404)));

    final entry = LocalProfileService.i.watched['42'];
    expect(entry, isA<Map>());
    expect(entry!['status'], 'watching');
    expect(entry['episodes'], 1);
    expect(entry['score'], 8);
    expect((entry['genres'] as List).cast<String>(), contains('Action'));

    final stats = LocalProfileService.i.stats();
    expect(stats.totalEntries, 1);
    expect(stats.totalEpisodes, 1);
    expect(stats.statusCounts['watching'], 1);
    expect(stats.meanScore, 8.0);
    expect(stats.genreCounts['Action'], 1);
  });
}
