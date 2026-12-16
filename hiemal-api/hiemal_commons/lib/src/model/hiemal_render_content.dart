// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';

import 'package:hiemal_commons/hiemal_commons.dart';

class HiemalRenderContent {
  dynamic api;
  AnimeDetailedHtml? html;
  FeaturedResult? news;
  FeaturedResult? featured;
  DateTime? lastUpdated;

  HiemalRenderContent({
    this.api,
    this.html,
    this.news,
    this.featured,
    this.lastUpdated,
  });

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'api': api?.toJson(),
      'html': html?.toJson(),
      'news': news?.toJson(),
      'featured': featured?.toJson(),
      'lastUpdated': (lastUpdated ?? DateTime.now()).toString()
    };
  }

  factory HiemalRenderContent.fromMap(Map<String, dynamic>? map, String category) {
    if (map == null) return HiemalRenderContent();
    return HiemalRenderContent(
      api: category.equals('anime')
          ? AnimeDetailed.fromJson(map['api'])
          : MangaDetailed.fromJson(map['api']),
      html: AnimeDetailedHtml.fromJson(map['html']),
      news: FeaturedResult.fromMap(map['news']),
      featured: FeaturedResult.fromMap(map['featured']),
      lastUpdated: DateTime.tryParse(map['lastUpdated']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => toMap();

  factory HiemalRenderContent.fromJson(String source, String category) =>
      HiemalRenderContent.fromMap(
        json.decode(source) as Map<String, dynamic>,
        category,
      );

  @override
  String toString() {
    return 'HiemalRenderContent(api: $api, html: $html, news: $news, featured: $featured)';
  }
}
