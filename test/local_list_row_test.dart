import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/local_profile_screen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/widgets/user/contenteditwidget.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _mockLocalStore(WidgetTester tester, String prefix) async {
  await tester.runAsync(() async {
    final tmp = await Directory.systemTemp.createTemp(prefix);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tmp.path,
    );
    await LocalProfileService.i.createProfile(name: 'rowtester');
  });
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
    user.status = AuthStatus.UNAUTHENTICATED;
  });

  testWidgets('local list rows render poster, title and meta (with and '
      'without a stored picture)', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _mockLocalStore(tester, 'hiemal_row_test_');
    await tester.runAsync(() async {
      await LocalProfileService.i.recordWatched(
        201,
        'Poster Show',
        episodes: 6,
        status: 'watching',
        score: 10,
        picture: 'https://example.test/poster.jpg',
        category: 'anime',
      );
      await LocalProfileService.i.recordWatched(
        202,
        'No Poster Show',
        episodes: 2,
        status: 'watching',
        score: 7,
      );
      // A later save without a picture must not wipe the stored one.
      await LocalProfileService.i.recordWatched(
        201,
        'Poster Show',
        episodes: 7,
        status: 'watching',
        score: 10,
      );
    });
    expect(LocalProfileService.i.watched['201']!['picture'],
        'https://example.test/poster.jpg');

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const LocalProfileScreen(listOnly: true),
      ));
      for (var i = 0; i < 20 && find.text('Poster Show').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      tester.takeException();
      expect(find.text('Poster Show'), findsOneWidget);
      expect(find.text('No Poster Show'), findsOneWidget);
      expect(find.textContaining('7 eps'), findsWidgets);
      expect(
        find.byWidgetPredicate((w) =>
            w is CachedNetworkImage &&
            w.imageUrl == 'https://example.test/poster.jpg'),
        findsOneWidget,
      );
      // Entries stored before pictures existed fall back to the placeholder.
      expect(find.byIcon(Icons.movie_outlined), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((_) async => http.Response('{}', 404)));
  });

  testWidgets('edit sheet: selected score pill stands out, descriptor '
      'follows the selected value', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    await _mockLocalStore(tester, 'hiemal_score_test_');

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: Scaffold(
          body: ContentEditWidget(
            category: 'manga',
            isCacheRefreshed: true,
            contentDetailed: MangaDetailed.fromJson({
              'id': 301,
              'title': 'Score Show',
              'my_list_status': {
                'status': 'reading',
                'score': 3,
                'is_rereading': false,
                'num_chapters_read': 0,
                'num_volumes_read': 0,
              },
            }),
          ),
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 100));

      // MAL scale: 3 is "Very Bad" (1 is "Appalling") — descriptor must
      // describe the selected value, not a neighbouring pill.
      expect(find.textContaining('Very Bad'), findsOneWidget);

      const palette = HiemalPalette.light;
      ElevatedButton buttonFor(String label) => tester.widget<ElevatedButton>(
            find.ancestor(
              of: find.text(label),
              matching: find.byType(ElevatedButton),
            ),
          );
      Color bgOf(ElevatedButton b) =>
          b.style!.backgroundColor!.resolve(<WidgetState>{})!;
      BorderSide sideOf(ElevatedButton b) => (b.style!.shape!
              .resolve(<WidgetState>{})! as RoundedRectangleBorder)
          .side;

      final selected = buttonFor('3');
      expect(bgOf(selected), palette.glacier);
      expect(sideOf(selected).color, palette.ice);
      expect(sideOf(selected).width, 1.5);
      expect(tester.widget<Text>(find.text('3')).style!.color, palette.frost);

      final unselected = buttonFor('4');
      expect(bgOf(unselected), palette.drift);
      expect(sideOf(unselected).color, palette.rime);
      expect(tester.widget<Text>(find.text('4')).style!.color, palette.flurry);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((_) async => http.Response('{}', 404)));
  });
}
