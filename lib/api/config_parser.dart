import 'dart:convert';

import 'package:hiemal/api/credmal.dart';
import 'package:hiemal_commons/commons.dart';

Servers parseServersConfig(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) return Servers.fromJson(decoded);
  } catch (_) {}
  return Servers.fromJson(jsonDecode(CredMal.defaultConfig));
}
