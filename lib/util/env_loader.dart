import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Loads the first existing env file from [candidates] into [dotenv].
/// Credentials are never bundled with the app; they live in env.local on
/// disk (next to the executable, %APPDATA%\hiemal\env.local, or the working
/// directory). Returns the path that was loaded, or null.
Future<String?> loadEnvFrom(List<String> candidates) async {
  if (!dotenv.isInitialized) {
    // Empty bundled defaults; env.local below overrides them.
    await dotenv.load(fileName: 'assets/env.example', isOptional: true);
  }
  for (final path in candidates) {
    final file = File(path);
    if (!await file.exists()) continue;
    dotenv.env.addAll(Parser().parse(await file.readAsLines()));
    return path;
  }
  return null;
}
