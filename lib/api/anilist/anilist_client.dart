import 'dart:async';
import 'dart:convert';

import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/credanilist.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:http/http.dart' as http;

class AniListException implements Exception {
  final String message;
  final int? statusCode;
  final int? retryAfterSeconds;
  AniListException(this.message, {this.statusCode, this.retryAfterSeconds});

  @override
  String toString() => 'AniListException(${statusCode ?? '?'}): $message';
}

/// Minimal AniList GraphQL transport. Authentication uses the implicit-grant
/// access token stored in [User.authResponse] while the active provider is
/// AniList; MAL requests never receive that token (see MalConnect guards).
class AniListClient {
  static const Duration _timeout = Duration(seconds: 20);
  static DateTime? _cooldownUntil;

  static String? get _token =>
      user.anilistAuthValid ? user.anilistAuthResponse?.accessToken : null;

  static Future<void> _waitForCooldown() async {
    final until = _cooldownUntil;
    if (until == null) return;
    final left = until.difference(DateTime.now());
    if (left > Duration.zero) {
      await Future<void>.delayed(left);
    }
  }

  /// Whose token this is, asked without storing it. Null when AniList does
  /// not accept it.
  static Future<String?> nameFor(String token) async {
    final data = await query('query { Viewer { name } }', null, token);
    final viewer = data['Viewer'];
    return viewer is Map ? viewer['name'] as String? : null;
  }

  static Future<Map<String, dynamic>> query(
    String query, [
    Map<String, dynamic>? variables,
    String? withToken,
  ]) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final token = withToken ?? _token;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final body = jsonEncode({
      'query': query,
      if (variables != null) 'variables': variables,
    });

    http.Response response;
    var attempt = 0;
    while (true) {
      await _waitForCooldown();
      response = await http
          .post(Uri.parse(CredAniList.apiEndPoint),
              headers: headers, body: body)
          .timeout(_timeout);
      if (response.statusCode != 429) break;
      // AniList sends the real reset window in Retry-After. Respect it for
      // every request, then retry once here; the account sync retries a
      // persistent 429 with the same window until the limit clears.
      final retryAfter = int.tryParse(response.headers['retry-after'] ?? '');
      final waitSeconds = (retryAfter ?? 30).clamp(1, 120);
      _cooldownUntil = DateTime.now().add(Duration(seconds: waitSeconds + 1));
      if (attempt == 0) {
        attempt++;
        continue;
      }
      throw AniListException('Too Many Requests',
          statusCode: 429, retryAfterSeconds: waitSeconds);
    }

    if (response.statusCode == 401) {
      if (withToken == null && _token != null) {
        // AniList has no refresh tokens: a rejected token means the one-year
        // session is over (or revoked). The account is disconnected; if MAL
        // is also connected it becomes the active profile.
        logHiemal('AniList session rejected (401)');
        user.markAccountUnavailable(AccountProvider.anilist);
      }
      throw AniListException('unauthorized', statusCode: 401);
    }

    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw AniListException('invalid response body (HTTP ${response.statusCode})',
          statusCode: response.statusCode);
    }

    final errors = decoded['errors'];
    if (errors is List && errors.isNotEmpty) {
      final first = errors.first;
      final message =
          first is Map ? '${first['message']}' : first.toString();
      final status = first is Map ? first['status'] as int? : null;
      throw AniListException(message, statusCode: status);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AniListException('HTTP ${response.statusCode}',
          statusCode: response.statusCode);
    }
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      throw AniListException('response has no data');
    }
    return data;
  }
}
