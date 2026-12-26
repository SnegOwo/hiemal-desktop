import 'dart:convert';

import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/main.dart' show user;
import 'package:hiemal_commons/hiemal_commons.dart' show logHiemal;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// When things were put on a MyAnimeList list. The API keeps that to itself,
/// the page of the list doesn't. For a show without dates it is the only thing
/// anybody knows.
class AddedDates {
  AddedDates._();

  static const _page = 300;
  static String _key(String category) => 'mal_added_$category';

  /// Of [username]'s own list, by MyAnimeList id. Empty when the list is
  /// private. On AniList what MyAnimeList said last still counts: the ids are
  /// the same.
  static Future<Map<int, DateTime>> of(String username, String category) async {
    final prefs = await SharedPreferences.getInstance();
    final kept = prefs.getString(_key(category));
    if (user.provider == AccountProvider.mal) {
      try {
        final fresh = await _ask(username, category);
        if (fresh.isNotEmpty) {
          await prefs.setString(
              _key(category),
              jsonEncode({
                for (final MapEntry(:key, :value) in fresh.entries)
                  '$key': value,
              }));
          return _believable(fresh);
        }
      } catch (e) {
        logHiemal(e);
      }
    }
    if (kept == null) return const {};
    return _believable({
      for (final MapEntry(:key, :value)
          in (jsonDecode(kept) as Map<String, dynamic>).entries)
        int.parse(key): value as int,
    });
  }

  static Future<Map<int, int>> _ask(String username, String category) async {
    final added = <int, int>{};
    for (var offset = 0; offset < 6000; offset += _page) {
      final answer = await http
          .get(Uri.https(
              'myanimelist.net', '/${category}list/$username/load.json', {
            'status': '7',
            'offset': '$offset',
          }))
          .timeout(const Duration(seconds: 8));
      if (answer.statusCode != 200) break;
      final rows = jsonDecode(utf8.decode(answer.bodyBytes));
      if (rows is! List) break;
      for (final row in rows) {
        final id = row['${category}_id'], at = row['created_at'];
        if (id is int && at is int && at > 0) added[id] = at;
      }
      if (rows.length < _page) break;
    }
    return added;
  }

  /// Many on one day is a list being moved in, and says nothing.
  static Map<int, DateTime> _believable(Map<int, int> added) {
    final dates = added.map((id, at) =>
        MapEntry(id, DateTime.fromMillisecondsSinceEpoch(at * 1000)));
    final perDay = <String, int>{};
    String day(DateTime date) => '${date.year}-${date.month}-${date.day}';
    for (final date in dates.values) {
      perDay.update(day(date), (n) => n + 1, ifAbsent: () => 1);
    }
    return dates..removeWhere((_, date) => perDay[day(date)]! > 6);
  }
}
