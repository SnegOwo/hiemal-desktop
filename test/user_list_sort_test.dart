import 'dart:convert';

import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/generalsearchscreen.dart' show DisplayType, DisplaySubType;
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/listsortfilter.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Realistic animelist/mangalist JSON: node fields only, `num_list_users`
/// (members) present, `popularity` (global rank) NOT returned by the list
/// endpoint — exactly what the app's list fetch asks for.
const _animeList = '''
{"data": [
  {"node": {"id": 1, "title": "Zeta",
    "main_picture": {"medium": "https://x.test/1.jpg", "large": "https://x.test/1.jpg"},
    "num_episodes": 12, "media_type": "tv", "mean": 8.94, "num_list_users": 1200000},
   "list_status": {"status": "completed", "score": 9, "num_episodes_watched": 12,
    "is_rewatching": false, "updated_at": "2026-01-04T00:00:00+00:00"}},
  {"node": {"id": 2, "title": "Yotta",
    "main_picture": {"medium": "https://x.test/2.jpg", "large": "https://x.test/2.jpg"},
    "num_episodes": 11, "media_type": "tv", "mean": 8.49, "num_list_users": 3000000},
   "list_status": {"status": "completed", "score": 8, "num_episodes_watched": 11,
    "is_rewatching": false, "updated_at": "2026-01-03T00:00:00+00:00"}},
  {"node": {"id": 3, "title": "Xenon",
    "main_picture": {"medium": "https://x.test/3.jpg", "large": "https://x.test/3.jpg"},
    "num_episodes": 12, "media_type": "tv", "mean": 8.66, "num_list_users": 700000},
   "list_status": {"status": "completed", "score": 7, "num_episodes_watched": 12,
    "is_rewatching": false, "updated_at": "2026-01-02T00:00:00+00:00"}},
  {"node": {"id": 4, "title": "Alpha",
    "main_picture": {"medium": "https://x.test/4.jpg", "large": "https://x.test/4.jpg"},
    "num_episodes": 10, "media_type": "tv", "mean": 7.10, "num_list_users": 3000000},
   "list_status": {"status": "completed", "score": 6, "num_episodes_watched": 10,
    "is_rewatching": false, "updated_at": "2026-01-01T00:00:00+00:00"}},
  {"node": {"id": 5, "title": "Omega",
    "main_picture": {"medium": "https://x.test/5.jpg", "large": "https://x.test/5.jpg"},
    "num_episodes": 3, "media_type": "tv", "mean": 6.00},
   "list_status": {"status": "completed", "score": 5, "num_episodes_watched": 3,
    "is_rewatching": false, "updated_at": "2025-12-31T00:00:00+00:00"}}
], "paging": {}}''';

const _mangaList = '''
{"data": [
  {"node": {"id": 11, "title": "Manga Zeta",
    "main_picture": {"medium": "https://x.test/a.jpg", "large": "https://x.test/a.jpg"},
    "media_type": "manga", "mean": 8.5, "num_list_users": 1200000},
   "list_status": {"status": "completed", "score": 9, "num_chapters_read": 40,
    "num_volumes_read": 3, "is_rereading": false, "updated_at": "2026-01-02T00:00:00+00:00"}},
  {"node": {"id": 12, "title": "Manga Alpha",
    "main_picture": {"medium": "https://x.test/b.jpg", "large": "https://x.test/b.jpg"},
    "media_type": "manga", "mean": 8.0, "num_list_users": 3000000},
   "list_status": {"status": "completed", "score": 8, "num_chapters_read": 50,
    "num_volumes_read": 5, "is_rereading": false, "updated_at": "2026-01-01T00:00:00+00:00"}}
], "paging": {}}''';

SortFilterDisplay _display(String value, SortOrder order) => SortFilterDisplay(
      sort: SortOption(name: value, value: value, order: order),
      displayOption: const DisplayOption(
        displayType: DisplayType.list_vert,
        displaySubType: DisplaySubType.comfortable,
      ),
      filterOutputs: {},
    );

List<String> _titles(List<BaseNode> nodes) =>
    nodes.map((e) => e.content!.title!).toList();

Future<List<String>> _sorted(
  WidgetTester tester,
  String category,
  String json,
  String sortValue,
  SortOrder order,
) async {
  final result = SearchResult.fromJson(
      jsonDecode(json) as Map<String, dynamic>,
      category: category);
  final display = _display(sortValue, order);
  // This is the real path for these sorts: the list API cannot sort by them,
  // so the client fetches the whole list and orders it locally.
  expect(canBeFetchedFromAPI(category, display), isFalse,
      reason: '$sortValue is sorted client-side');
  late List<String> out;
  // The client-side sort also awaits the airing-schedule map (a network call),
  // so it must run outside the fake-async test zone.
  await tester.runAsync(() async {
    await http.runWithClient(() async {
      final nodes = await getSortedFilteredData(
          result.data, false, display, category);
      out = _titles(nodes);
    }, () => MockClient((_) async => http.Response('{}', 404)));
  });
  return out;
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
  });

  testWidgets('popularity sort orders by member count, asc is the reverse',
      (tester) async {
    final desc = await _sorted(
        tester, 'anime', _animeList, 'popularity', SortOrder.Descending);
    // Most members first; the 3M tie breaks by title.
    expect(desc, ['Alpha', 'Yotta', 'Zeta', 'Xenon', 'Omega']);
    expect(desc.first, isNot('Zeta'), reason: 'not the mid-popularity entry');
    expect(desc.last, 'Omega', reason: 'missing member count sorts last');

    final asc = await _sorted(
        tester, 'anime', _animeList, 'popularity', SortOrder.Ascending);
    // Fewest members first; the equal-member pair keeps its title order, and
    // rows without a member count stay last in both directions.
    expect(asc, ['Xenon', 'Zeta', 'Alpha', 'Yotta', 'Omega']);
    expect(asc.last, 'Omega', reason: 'missing member count sorts last asc too');
  });

  testWidgets('num_list_users sort orders by member count too', (tester) async {
    final desc = await _sorted(
        tester, 'anime', _animeList, 'num_list_users', SortOrder.Descending);
    expect(desc, ['Alpha', 'Yotta', 'Zeta', 'Xenon', 'Omega']);
  });

  testWidgets('score sort orders by mean score', (tester) async {
    final desc = await _sorted(
        tester, 'anime', _animeList, 'mean', SortOrder.Descending);
    expect(desc, ['Zeta', 'Xenon', 'Yotta', 'Alpha', 'Omega']);
    final asc =
        await _sorted(tester, 'anime', _animeList, 'mean', SortOrder.Ascending);
    expect(asc, ['Omega', 'Alpha', 'Yotta', 'Xenon', 'Zeta'],
        reason: 'lowest mean first');
  });

  testWidgets('manga popularity sort orders by member count', (tester) async {
    final desc = await _sorted(
        tester, 'manga', _mangaList, 'popularity', SortOrder.Descending);
    expect(desc, ['Manga Alpha', 'Manga Zeta']);
    final asc = await _sorted(
        tester, 'manga', _mangaList, 'popularity', SortOrder.Ascending);
    expect(asc, ['Manga Zeta', 'Manga Alpha']);
  });

  testWidgets('a sort change re-keys the list, so it refetches in place',
      (tester) async {
    // The list rebuilds off this key: it must differ between asc and desc,
    // otherwise toggling the arrow would keep the already-loaded order.
    expect(_display('popularity', SortOrder.Descending).refKey('k'),
        isNot(_display('popularity', SortOrder.Ascending).refKey('k')));
    expect(_display('popularity', SortOrder.Descending).refKey('k'),
        isNot(_display('mean', SortOrder.Descending).refKey('k')));
  });

  testWidgets('list fetch asks for the member count (sort data)', (tester) async {
    final urls = <String>[];
    await http.runWithClient(() async {
      await MalUser.getAllUserList('me', 'anime', fromCache: false);
      await MalUser.getAllUserList('me', 'manga', fromCache: false);
    }, () => MockClient((request) async {
          urls.add(request.url.toString());
          return http.Response('{"data": [], "paging": {}}', 200,
              headers: {'content-type': 'application/json'});
        }));
    expect(urls, hasLength(2));
    expect(urls[0], contains('num_list_users'), reason: 'anime fetch');
    expect(urls[1], contains('num_list_users'), reason: 'manga fetch');
  });
}
