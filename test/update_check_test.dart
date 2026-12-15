import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/update/update_check.dart';

void main() {
  group('isNewerVersion', () {
    test('newer version wins on any segment', () {
      expect(isNewerVersion('0.1.2', '0.1.1'), isTrue);
      expect(isNewerVersion('0.2.0', '0.1.9'), isTrue);
      expect(isNewerVersion('1.0.0', '0.9.9'), isTrue);
    });

    test('same version is not newer', () {
      expect(isNewerVersion('0.1.1', '0.1.1'), isFalse);
    });

    test('older version is not newer', () {
      expect(isNewerVersion('0.1.0', '0.1.1'), isFalse);
      expect(isNewerVersion('0.0.9', '0.1.0'), isFalse);
    });

    test('missing segments count as zero', () {
      expect(isNewerVersion('0.2', '0.1.9'), isTrue);
      expect(isNewerVersion('0.1.1', '0.1.1.0'), isFalse);
      expect(isNewerVersion('0.1.1.1', '0.1.1'), isTrue);
    });

    test('suffix is ignored', () {
      expect(isNewerVersion('0.1.2-alpha', '0.1.1-alpha'), isTrue);
      expect(isNewerVersion('0.1.1-beta', '0.1.1-alpha'), isFalse);
    });
  });

  group('AppUpdate.fromJson', () {
    test('valid manifest', () {
      final update = AppUpdate.fromJson({
        'version': '0.1.2-alpha',
        'url': 'https://example.com/hiemal.exe',
        'notes': 'Fixed the thing',
      });
      expect(update, isNotNull);
      expect(update!.version, '0.1.2-alpha');
      expect(update.url, 'https://example.com/hiemal.exe');
      expect(update.notes, 'Fixed the thing');
    });

    test('notes default to empty', () {
      final update = AppUpdate.fromJson({
        'version': '0.1.2',
        'url': 'https://example.com',
      });
      expect(update?.notes, '');
    });

    test('missing version is rejected', () {
      expect(AppUpdate.fromJson({'url': 'https://example.com'}), isNull);
    });

    test('missing url is rejected', () {
      expect(AppUpdate.fromJson({'version': '0.1.2'}), isNull);
    });

    test('empty strings are rejected', () {
      expect(
        AppUpdate.fromJson({'version': '', 'url': 'https://example.com'}),
        isNull,
      );
      expect(AppUpdate.fromJson({'version': '0.1.2', 'url': ''}), isNull);
    });

    test('non-string fields are rejected', () {
      expect(AppUpdate.fromJson({'version': 1, 'url': 'https://example.com'}),
          isNull);
      expect(AppUpdate.fromJson({'version': '0.1.2', 'url': null}), isNull);
    });
  });
}
