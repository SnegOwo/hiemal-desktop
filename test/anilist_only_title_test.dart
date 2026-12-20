import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/anilist/anilist_models.dart';

void main() {
  Map<String, dynamic> media(int? idMal) => {
        'id': 105398,
        'idMal': idMal,
        'title': {'romaji': 'A title'},
      };

  test('a title that is only on AniList never borrows a MyAnimeList id', () {
    expect(anilistMediaToMalNodeJson(media(30), 'manga')['id'], 30);
    expect(anilistMediaToMalNodeJson(media(null), 'manga')['id'], -105398);
    expect(jsonEncode(anilistMediaToMalNodeJson(media(null), 'manga')),
        isNot(contains('"id":105398')));
  });
}
