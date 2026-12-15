import 'dart:convert';

import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Realistic MAL v2 mangalist shape: node carries only requested manga
// fields; list_status carries status/score/progress + requested extras.
const _mangaList = '''
{"data": [
  {"node": {"id": 11, "title": "Manga Alpha",
    "main_picture": {"medium": "https://x.test/a.jpg", "large": "https://x.test/a.jpg"},
    "alternative_titles": {"synonyms": [], "en": "", "ja": "A"},
    "start_date": "2001-01-01", "status": "publishing", "mean": 8.5,
    "num_list_users": 1000,
    "genres": [{"id": 1, "name": "Action"}],
    "media_type": "manga", "num_volumes": 12, "num_chapters": 100},
   "list_status": {"status": "reading", "score": 9, "num_chapters_read": 40,
    "num_volumes_read": 3, "is_rereading": false, "updated_at": "2026-01-01T00:00:00+00:00",
    "num_times_reread": 0, "reread_value": 0, "priority": 0,
    "start_date": "2025-01-01", "finish_date": null, "tags": [], "comments": ""}},
  {"node": {"id": 12, "title": "Manga Beta",
    "main_picture": {"medium": "https://x.test/b.jpg", "large": "https://x.test/b.jpg"},
    "alternative_titles": {"synonyms": [], "en": "", "ja": "B"},
    "start_date": "2002-01-01", "status": "finished", "mean": 8.0,
    "num_list_users": 2000,
    "genres": [{"id": 2, "name": "Drama"}],
    "media_type": "manga", "num_volumes": 5, "num_chapters": 50},
   "list_status": {"status": "completed", "score": 8, "num_chapters_read": 50,
    "num_volumes_read": 5, "is_rereading": false, "updated_at": "2026-01-02T00:00:00+00:00",
    "num_times_reread": 0, "reread_value": 0, "priority": 0,
    "start_date": "2025-01-01", "finish_date": "2025-06-01", "tags": [], "comments": ""}}
], "paging": {}}''';

const _animeList = '''
{"data": [
  {"node": {"id": 21, "title": "Anime Alpha",
    "main_picture": {"medium": "https://x.test/c.jpg", "large": "https://x.test/c.jpg"},
    "num_episodes": 12, "media_type": "tv",
    "broadcast": {"day_of_the_week": "monday", "start_time": "17:00"}},
   "list_status": {"status": "watching", "score": 8, "num_episodes_watched": 3,
    "is_rewatching": false, "updated_at": "2026-01-01T00:00:00+00:00"}}
], "paging": {}}''';

void main() {
  testWidgets('self manga switch renders entries and non-zero counts',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'token',
      tokenType: 'Bearer',
      expiresIn: 100000,
      createdTime: DateTime.now(),
    );
    StreamUtils.i.init();
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    http.Response jikanProfile() => http.Response(
          jsonEncode({
            'data': {
              'mal_id': 7,
              'username': 'me',
              'statistics': {
                'anime': {
                  'watching': 4,
                  'completed': 10,
                  'on_hold': 1,
                  'dropped': 0,
                  'plan_to_watch': 2,
                  'total_entries': 17,
                },
                'manga': {
                  'reading': 2,
                  'completed': 6,
                  'on_hold': 1,
                  'dropped': 0,
                  'plan_to_read': 3,
                  'total_entries': 12,
                },
              },
            }
          }),
          200,
          headers: {'content-type': 'application/json'},
        );

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const Scaffold(body: UserPage()),
      ));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      while (tester.takeException() != null) {}
      expect(find.text('Anime Alpha'), findsWidgets);

      await tester.tap(find.text('manga'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      while (tester.takeException() != null) {}
      expect(find.textContaining('reading ('), findsWidgets);
      expect(find.text('Manga Alpha'), findsWidgets);
      expect(find.text('Manga Beta'), findsWidgets);
      expect(find.textContaining('reading (2)'), findsWidgets);
      expect(find.textContaining('all (2)'), findsWidgets);
      // body must sit on frost, never a grey placeholder surface
      final boxes = tester
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .map((b) => b.color);
      expect(boxes, contains(const Color(0xFF000000)));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((request) async {
          final url = request.url.toString();
          if (url.contains('/mangalist')) {
            return http.Response(_mangaList, 200,
                headers: {'content-type': 'application/json'});
          }
          if (url.contains('/animelist')) {
            return http.Response(_animeList, 200,
                headers: {'content-type': 'application/json'});
          }
          if (url.contains('jikan.moe')) return jikanProfile();
          if (url.contains('/users/@me')) {
            return http.Response(
                '{"id": 7, "name": "me", "picture": "https://x.test/p.jpg",'
                '"anime_statistics": {"num_items_watching": 4,'
                '"num_items_completed": 10, "num_items_on_hold": 1,'
                '"num_items_dropped": 0, "num_items_plan_to_watch": 2}}',
                200,
                headers: {'content-type': 'application/json'});
          }
          return http.Response('{}', 404);
        }));
  });
}
