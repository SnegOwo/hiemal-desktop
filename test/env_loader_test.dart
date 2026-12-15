import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/env_loader.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dotenv.testLoad(fileInput: '');
    dir = await Directory.systemTemp.createTemp('env_loader_test');
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test('loads the first existing file and ignores later ones', () async {
    final first = File('${dir.path}/first.env')
      ..writeAsStringSync('MAL_CLIENT_ID=one');
    final second = File('${dir.path}/second.env')
      ..writeAsStringSync('MAL_CLIENT_ID=two');
    final missing = '${dir.path}/missing.env';

    final loaded = await loadEnvFrom([missing, first.path, second.path]);

    expect(loaded, first.path);
    expect(dotenv.env['MAL_CLIENT_ID'], 'one');
  });

  test('returns null when no candidate exists', () async {
    expect(await loadEnvFrom(['${dir.path}/missing.env']), isNull);
  });
}
