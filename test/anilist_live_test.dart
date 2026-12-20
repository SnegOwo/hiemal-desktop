import 'dart:io';

import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    app.user = User.fromJson({
      'auth_status': AuthStatus.UNAUTHENTICATED.index,
      'provider': 'anilist',
      'preferences': <String, dynamic>{},
    });
  });

  // Opt-in network check: run with ANILIST_LIVE_TEST=1 flutter test
  // test/anilist_live_test.dart. Skipped by default so the normal suite
  // stays offline-safe.
  test('live public AniList list and profile mapping (user tam0)', () async {
    final info =
        await AniListUser.getUserInfo(username: 'tam0', fromCache: false);
    // ignore: avoid_print
    print('profile name=${info.name} anime=${info.animeStatistics?.numItems} '
        'manga=${info.mangaStatistics?.numItems} '
        'mean=${info.animeStatistics?.meanScore}');
    expect(info.name, 'tam0');
    expect(info.animeStatistics?.numItems, greaterThan(0));

    final list =
        await AniListUser.getAllUserList('tam0', 'anime', fromCache: false);
    // ignore: avoid_print
    print('anime entries=${list.data?.length}');
    expect(list.data, isNotNull);
    expect(list.data!.length, greaterThan(0));
    final first = list.data!.first;
    final firstStatus = first.myListStatus;
    // ignore: avoid_print
    print('first title=${first.content?.title} id=${first.content?.id} '
        'picture=${first.content?.mainPicture?.large} '
        'status=${firstStatus is MyAnimeListStatus ? firstStatus.status : null} '
        'progress=${firstStatus is MyAnimeListStatus ? firstStatus.numEpisodesWatched : null}');
    expect(first.content?.id, isNotNull);
    expect(first.content?.title, isNotEmpty);
    expect(firstStatus, isA<MyAnimeListStatus>());
    expect((firstStatus as MyAnimeListStatus).status, isNotNull);

    final sorted = await AniListUser.getAllUserList('tam0', 'anime',
        sortType: 'list_score', fromCache: true);
    final scores = sorted.data!
        .map((n) => n.myListStatus is MyAnimeListStatus
            ? (n.myListStatus as MyAnimeListStatus).score
            : null)
        .whereType<int>()
        .toList();
    // ignore: avoid_print
    print('sorted scores head=${scores.take(5).toList()}');
    expect(scores.length, greaterThan(1));
    for (var i = 1; i < scores.length; i++) {
      expect(scores[i - 1] >= scores[i], true,
          reason: 'scores must be descending');
    }

    final filtered = await AniListUser.getAllUserList('tam0', 'anime',
        status: 'completed', fromCache: true);
    // ignore: avoid_print
    print('completed entries=${filtered.data?.length}');
    expect(filtered.data!.length, greaterThan(0));
    for (final node in filtered.data!) {
      expect((node.myListStatus as MyAnimeListStatus).status, 'completed');
    }

    final manga =
        await AniListUser.getAllUserList('tam0', 'manga', fromCache: false);
    // ignore: avoid_print
    print('manga entries=${manga.data?.length}');
    expect(manga.data!.length, greaterThan(0));
    expect(manga.data!.first.myListStatus, isA<MyMangaListStatus>());

    final trending = await AniListUser.getContentSuggestions(limit: 5);
    // ignore: avoid_print
    print('trending=${trending.data?.length} '
        'first=${trending.data?.first.content?.title}');
    expect(trending.data!.length, 5);
    expect(trending.data!.first.content?.title, isNotEmpty);
  },
      skip: Platform.environment['ANILIST_LIVE_TEST'] != '1',
      timeout: const Timeout(Duration(minutes: 2)));
}
