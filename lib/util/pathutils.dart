import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/anilist/anilist_auth.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/screens/characterscreen.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/featurescreen.dart';
import 'package:hiemal/screens/forumposts.dart';
import 'package:hiemal/screens/forumtopicsscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/screens/intro/introscreen.dart';
import 'package:hiemal/screens/openscreen.dart';
import 'package:hiemal/screens/unhandled_link_screen.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/widgets.dart';

import '../constant.dart';

enum HiemalSubType { relations, reviews, userrecs, characters, forum, stacks }

class HiemalNode {
  final String category;
  final int? id;
  final int? topicid;
  final int? boardid;
  final int? subBoardid;
  final String? title;
  final HiemalSubType? hiemalSubType;
  final Map<String, dynamic>? queryParams;
  HiemalNode({
    required this.category,
    this.id,
    this.topicid,
    this.boardid,
    this.subBoardid,
    this.title,
    this.hiemalSubType,
    this.queryParams,
  });

  String toUrl() {
    return HiemalPathUtils.browserUrl(this);
  }
}

class HiemalPathUtils {
  static String browserUrl(HiemalNode node) {
    String url = CredMal.htmlEnd;
    String category = node.category;
    switch (category) {
      case 'character':
      case 'people':
      case 'anime':
      case 'manga':
        if (node.hiemalSubType != null) {
          switch (node.hiemalSubType) {
            case HiemalSubType.relations:
              url =
                  '${CredMal.dbChangesEnd}?${buildQueryParams(node.queryParams!..['t'] = HiemalSubType.relations.name)}';
              break;
            case HiemalSubType.stacks:
            case HiemalSubType.forum:
            case HiemalSubType.characters:
            case HiemalSubType.userrecs:
            case HiemalSubType.reviews:
              url += '${node.category}/${node.id}/_/${node.hiemalSubType!.name}';
              break;
            default:
          }
        } else {
          url += '$category/${node.id}/${node.title ?? "_"}';
        }
        break;
      case 'stacks':
        url += 'stacks/${node.id}';
        break;
      case 'forum':
        url += '';
        break;
      case 'news':
      case 'featured':
        url += '';
        break;
      case 'search':
        url += '';
        break;
    }
    return url;
  }

  static void launchNodeInBrowser(HiemalNode node, BuildContext context) {
    launchURLWithConfirmation(browserUrl(node), context: context);
  }

  static Future<Widget?> handleUri(Uri? uri, [BuildContext? context]) async {
    Widget? widget;
    if (uri != null) {
      final marked = uri.pathSegments.tryAt() == 'anilist';
      if (marked || uri.host.endsWith('anilist.co')) {
        final malUri = await _malUriForAniList(marked
            ? Uri(pathSegments: uri.pathSegments.skip(1))
            : uri);
        if (malUri != null) return _contentDetailed(malUri);
        // No page for it here, or no answer: its name is in the link.
        final path = uri.pathSegments.skip(marked ? 1 : 0).toList();
        final name = path.tryAt(2)?.replaceAll('-', ' ').trim() ?? '';
        return name.isEmpty ? null : GeneralSearchScreen(searchQuery: name);
      }
      switch (uri.pathSegments.tryAt()) {
        case 'anime':
        case 'manga':
          widget = _contentDetailed(uri);
          break;
        case 'forum':
          widget = _forumPage(uri);
          break;
        case 'news':
        case 'featured':
          widget = _handleNewsFeatured(uri);
          break;
        case 'character':
        case 'people':
          widget = _handleCharacterPeople(uri);
          break;
        case 'search':
          widget = GeneralSearchScreen(searchQuery: uri.pathSegments[1]);
          break;
        case 'profile':
          final username = uri.pathSegments.tryAt(1);
          if (username != null) {
            widget = UserPopSlideOpenPage(username: username, isSelf: false);
          }
        default:
          if (await AniListAuth.checkIfSignIn(uri)) {
            if (user.pref.firstTime) {
              return IntroScreen(index: 1);
            } else {
              return HomeScreen(pageIndex: userIndex);
            }
          }
          if (await MalAuth.checkIfSignIn(uri)) {
            if (user.pref.firstTime) {
              return IntroScreen(index: 1);
            } else {
              return HomeScreen(pageIndex: userIndex);
            }
          } else {
            showToast("that link didn't make sense 🐧");
          }
          break;
      }
    }
    return widget;
  }

  /// Pages here are keyed by MAL id, AniList links carry AniList's own.
  static Future<Uri?> _malUriForAniList(Uri uri) async {
    final kind = uri.pathSegments.tryAt();
    final id = int.tryParse(uri.pathSegments.tryAt(1) ?? '');
    if (id == null || (kind != 'anime' && kind != 'manga')) return null;
    try {
      final malId = await AniListUser.malIdOf(id, category: kind!);
      if (malId != null) return Uri(pathSegments: [kind, '$malId']);
      showToast("that one isn't on MyAnimeList");
    } catch (e) {
      logHiemal(e);
      showToast(S.current.Couldnt_connect_network);
    }
    return null;
  }

  static Future<Widget> resolveRoute(
    String? name, {
    required bool fromExistingScreen,
  }) async {
    Widget? widget;
    try {
      widget = await handleUri(Uri.tryParse(name ?? ''));
    } catch (e) {
      logHiemal(e);
    }
    if (fromExistingScreen) {
      return widget ?? const UnhandledLinkScreen();
    }
    return OpenScreen(loadWidget: widget);
  }

  static Future<void> navigateByNode(Node node) async {
    await Navigator.pushNamed(
      MyApp.navigatorKey.currentContext!,
      '${node.nodeCategory}/${node.id}/${node.title}',
      arguments: [true],
    );
  }

  static int? getId(Uri? uri) {
    int? id;
    if (uri?.pathSegments != null && uri!.pathSegments.isNotEmpty) {
      switch (uri.pathSegments.first) {
        case 'anime':
        case 'manga':
        case 'news':
        case 'featured':
        case 'character':
        case 'people':
          id = int.tryParse(uri.pathSegments[1] ?? "");
          break;
        case 'forum':
          id = int.tryParse(uri.queryParameters["topicid"] ?? "");
          break;
        default:
          break;
      }
    }
    return id;
  }

  static Widget? _contentDetailed(Uri uri) {
    try {
      final id =
          uri.pathSegments.length > 1 ? int.tryParse(uri.pathSegments[1]) : null;
      if (id == null) return null;
      return ContentDetailedScreen(
        category: uri.pathSegments.first,
        id: id,
        node: Node(
            id: id,
            title:
                uri.pathSegments.length > 2 ? uri.pathSegments[2] : null),
      );
    } catch (e) {
      logHiemal(e);
    }
    return null;
  }

  static Widget _forumPage(Uri uri) {
    Widget widget = HomeScreen(pageIndex: forumIndex);
    try {
      var topicid = int.tryParse(uri.queryParameters["topicid"] ?? "");
      var boardid = int.tryParse((uri.queryParameters["board"] ?? ""));
      var subBoardid = int.tryParse((uri.queryParameters["subboard"] ?? ""));
      if (topicid != null) {
        widget = ForumPostsScreen(topic: ForumTopicsData(id: topicid));
      } else if (boardid != null) {
        widget = ForumTopicsScreen(boardId: boardid);
      } else if (subBoardid != null) {
        widget = ForumTopicsScreen(subBoardId: subBoardid);
      }
    } catch (e) {
      logHiemal(e);
    }
    return widget;
  }

  static Widget _handleNewsFeatured(Uri uri) {
    Widget widget = HomeScreen(pageIndex: exploreIndex);
    try {
      var _id = int.tryParse(uri.pathSegments[1] ?? "");
      if (_id != null) {
        widget = FeaturedScreen(
          category: uri.pathSegments.first,
          id: _id,
        );
      }
    } catch (e) {
      logHiemal(e);
    }
    return widget;
  }

  static Widget? _handleCharacterPeople(Uri uri) {
    Widget? widget;
    try {
      var _id = int.tryParse(uri.pathSegments[1] ?? "");
      if (_id != null) {
        widget = CharacterScreen(
          charaCategory: uri.pathSegments.first,
          id: _id,
        );
      }
    } catch (e) {
      logHiemal(e);
    }
    return widget;
  }
}
