import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal_api/handlers/handler_core.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart' as commons;
import 'package:flutter/foundation.dart' show compute;
import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:http/http.dart' as http;
import 'package:retry/retry.dart';

/// Top-level so `compute` can run it on a worker isolate.
dynamic _decodeJson(String source) => jsonDecode(source);

Future<dynamic> _decodeJsonLarge(String source) => source.length > 32 * 1024
    ? compute(_decodeJson, source)
    : Future.value(jsonDecode(source));

class MalConnect {
  static const _options = RetryOptions(maxAttempts: 8);
  static const _retryDuration = const Duration(seconds: 10);

  static Future<http.Response> retryGet(
    String url,
    Map<String, String> headers,
  ) async {
    final isHiemalLocal = url.startsWith('http://localhost:8080');
    final response = await _options.retry(
      // Make a GET request
      () async {
        if (isHiemalLocal) {
          var value = await HandlerCore()
              .handleRequestAsString(Uri.parse(url))
              .timeout(_retryDuration);
          return http.Response.bytes(utf8.encode(value ?? ''), 200, headers: {
            HttpHeaders.contentTypeHeader: 'application/json; charset=utf-8'
          });
        }
        return _get(url, headers).timeout(_retryDuration);
      },
      // Retry on SocketException or TimeoutException
      retryIf: (e) {
        logHiemal('retrying... on $e');
        return e is SocketException || e is TimeoutException;
      },
    );
    return response;
  }

  static Future<http.Response> retryGetNoH(String url) => retryGet(url, Map());

  /// Standard Http Get Request with Auth Header
  static Future<dynamic> httpGetAsync(String url,
      {Map<String, String>? headers, bool usePlainOld = false}) async {
    if (headers == null) {
      headers = new Map();
    }
    if (!usePlainOld) {
      headers["X-MAL-Client-ID"] = CredMal.clientId;
      headers["Accept"] = "application/json";
      if (user.status == AuthStatus.AUTHENTICATED) {
        try {
          if (MalAuth.checkIfTokenExpired(user.authResponse!)) {
            await MalAuth.refreshToken();
          }
        } catch (e) {
          logHiemal(e);
        }
        headers["Authorization"] = user.authResponse!.tokenType! +
            " " +
            user.authResponse!.accessToken!;
      }
    }

    return retryGet(url, headers);
  }

  /// Standard GetContent from Cache or API
  static Future<dynamic> getContent(
    String url, {
    Map<String, String>? headers,
    bool withNoHeaders = false,
    bool includeNsfw = true,
    bool forceNsfw = false,
    bool fromCache = true,
    bool retryOnFail = true,
    bool useTimeout = false,
    Duration? timeoutDuration,
    int? timeinHours,
  }) async {
    if (user?.pref?.nsfw != null && includeNsfw) {
      // forceNsfw: the user's own list must be complete — MAL drops entries
      // flagged grey/black when nsfw=0, so a show the user is watching
      // disappears from their list (Fool Night). Discovery keeps the pref.
      final nsfw = forceNsfw || user.pref.nsfw;
      // paging.next URLs echo the original nsfw=…, so drop it before adding ours.
      url = url.replaceAll(RegExp(r'[?&]nsfw=\d+'), '');
      String op = Uri.dataFromString(url).queryParameters.isEmpty ? "?" : "&";
      url = "$url${op}nsfw=${nsfw ? '1' : '0'}&fromCache=$fromCache";
    }
    final cacheKey = url.replaceFirst(RegExp(r'&fromCache=(true|false)$'), '');

    bool timeoutCache = false;
    dynamic cachedResult;

    if (fromCache) {
      logHiemal("Cache ->> $url");
      Map<String, dynamic>? _result =
          await CacheManager.instance.getCachedContent(cacheKey);
      if (_result != null) {
        cachedResult = _result;
        if (!shouldUpdateContent(
          result: _result,
          timeinHours: timeinHours ?? user.pref.cacheUpdateFrequency[homeIndex],
        )) {
          _result["url"] = url;
          _result["fromCache"] = true;
          return _result;
        }
      }
    }
    logHiemal("API ->> $url");
    if (headers == null) {
      headers = new Map();
    }
    if (!withNoHeaders) {
      headers["X-MAL-Client-ID"] = CredMal.clientId;
      headers["Accept"] = "application/json";
      if (user.status == AuthStatus.AUTHENTICATED) {
        try {
          if (MalAuth.checkIfTokenExpired(user.authResponse!)) {
            await MalAuth.refreshToken();
          }
          headers["Authorization"] = user.authResponse!.tokenType! +
              " " +
              user.authResponse!.accessToken!;
        } catch (e) {
          logHiemal(e);
        }
      }
    }
    http.Response response;
    try {
      response = await _getWithOptions(
        url,
        headers,
        retryOnFail: retryOnFail,
        useTimeout: useTimeout,
        timeoutDuration: timeoutDuration,
        onTimeout: () {
          timeoutCache = true;
        },
      );
      if (response.statusCode == 200) {
        if (timeoutCache) {
          logHiemal('from timeoutCache --> $url');
          return cachedResult;
        } else {
          Map<String, dynamic> result = timeoutCache
              ? cachedResult
              : await _decodeJsonLarge(response.body) ?? {};
          result["url"] = url;
          result["fromCache"] = false;
          CacheManager.instance
              .setCachedJson(cacheKey, result, allowFile: true);
          result["lastUpdated"] = DateTime.now().toString();
          return result;
        }
      } else {
        return null;
      }
    } catch (e) {
      logHiemal(e);
      return null;
    }
  }

  static Future<http.Response> _getWithOptions(
    String url,
    Map<String, String> headers, {
    required bool retryOnFail,
    required bool useTimeout,
    Duration? timeoutDuration,
    required Function() onTimeout,
  }) async {
    final isHiemalLocal = url.startsWith('http://0.0.0.0:8080');
    if (retryOnFail) {
      return retryGet(url, headers);
    } else if (isHiemalLocal) {
      var value = await HandlerCore()
          .handleRequestAsString(Uri.parse(url))
          .timeout(_retryDuration);
      return http.Response.bytes(utf8.encode(value ?? ''), 200, headers: {
        HttpHeaders.contentTypeHeader: 'application/json; charset=utf-8'
      });
    } else if (useTimeout) {
      return _get(url, headers).timeout(timeoutDuration!, onTimeout: () {
        onTimeout();
        return http.Response('cached', 200);
      });
    } else {
      return _get(url, headers).timeout(_retryDuration);
    }
  }

  static Future<http.Response> _get(
      String url, Map<String, String> headers) async {
    var response = await http.get(Uri.parse(url), headers: headers);
    // Jikan (manga statistics fallback) rate-limits like Tenrai did; a 429
    // there silently zeroed manga counts, so retry it once too.
    if (response.statusCode == 429 &&
        (url.startsWith(CredMal.externalApiUrl) || url.contains('jikan.moe'))) {
      await Future<void>.delayed(_retryAfter(response));
      response = await http.get(Uri.parse(url), headers: headers);
    }
    return response;
  }

  static Duration _retryAfter(http.Response response) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    return Duration(seconds: (seconds ?? 2).clamp(0, 5));
  }

  static Future<Map<String, String>> get _headers async {
    Map<String, String> headers = Map();
    headers["X-MAL-Client-ID"] = CredMal.clientId;
    headers["Accept"] = "application/json";
    if (user.status == AuthStatus.AUTHENTICATED) {
      try {
        if (MalAuth.checkIfTokenExpired(user.authResponse!)) {
          await MalAuth.refreshToken();
        }
      } catch (e) {
        logHiemal(e);
      }
      headers["Authorization"] =
          user.authResponse!.tokenType! + " " + user.authResponse!.accessToken!;
    }
    return headers;
  }

  /// Standard Http Put Request with Auth Header
  static Future<http.Response> httpPutAsync(String url,
      {Map<String, String>? headers, Map<String, dynamic>? body}) async {
    if (headers == null) {
      headers = new Map();
    }
    if (body == null) {
      body = new Map();
    }
    headers["X-MAL-Client-ID"] = CredMal.clientId;
    headers["Accept"] = "application/json";
    if (user.status == AuthStatus.AUTHENTICATED) {
      try {
        if (MalAuth.checkIfTokenExpired(user.authResponse!)) {
          await MalAuth.refreshToken();
        }
      } catch (e) {
        logHiemal(e);
      }
      headers["Authorization"] =
          user.authResponse!.tokenType! + " " + user.authResponse!.accessToken!;
    }
    return http.put(Uri.parse(url), body: body, headers: headers);
  }

  static Future<http.Response> delete(String url) async {
    return http.delete(Uri.parse(url), headers: await _headers);
  }

  static Future<SearchResult?> htmlListPage(
    String url,
    String nextUrl,
    Function(Document) fromHtml, {
    bool fromCache = false,
    List<int> validCodes = const [200],
  }) async {
    SearchResult? result;
    logHiemal('Html --> $url');
    var response = await retryGet(url, Map());
    if (response == null || !validCodes.contains(response.statusCode)) {
      logHiemal(response.body);
    } else {
      result = fromHtml(parse(response.body));
      result!.fromCache = false;
      if (result.data != null && result.data!.isNotEmpty) {
        result.paging = Paging(next: nextUrl, previous: url);
      } else {
        result.paging = Paging();
      }
    }

    return result;
  }

  static Future<commons.Node?> htmlPage(
      String url, commons.Node Function(Document) fromHtml,
      {bool fromCache = false}) async {
    commons.Node? result;
    logHiemal(url);
    var response = await retryGet(url, Map());
    if (response.statusCode != 200) {
      logHiemal(response.body);
    } else {
      result = fromHtml(parse(response.body));
      result.fromCache = false;
    }

    return result;
  }

  static Future<T?> cachedHtml<T>(
    String url,
    T Function(Document) fromHtml,
    T Function(Map<String, dynamic>) fromJson, {
    bool fromCache = true,
    int? timeinHours,
  }) async {
    T? result;
    if (fromCache) {
      Map<String, dynamic> _result =
          await CacheManager.instance.getCachedContent(url);
      if (_result != null) {
        if (!shouldUpdateContent(
          result: _result,
          timeinHours: timeinHours ?? user.pref.cacheUpdateFrequency[homeIndex],
        )) {
          logHiemal("Cache ->> $url");
          _result["url"] = url;
          _result["fromCache"] = true;
          return fromJson(_result);
        }
      }
    }
    logHiemal("Hitting ->> $url");
    var response = await retryGet(url, Map());
    if (response == null || response.statusCode != 200) {
      logHiemal(response.body);
    } else {
      result = fromHtml(parse(response.body));
    }

    return result;
  }
}
