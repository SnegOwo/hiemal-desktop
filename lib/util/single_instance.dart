import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// Keeps Hiemal to one running copy, and lets a second launch hand something
/// to the first: "come to the front", or the link a browser opened to finish
/// signing in.
///
/// windows/runner/hand_over.cpp is the other end.
///
/// The running copy listens on a loopback port. Port and a random key sit in a
/// file only this Windows user can read, so web pages and other users cannot
/// talk to it. Links are never logged: they can carry a sign-in token.
class SingleInstance {
  SingleInstance({required this.file, required this.onShow, this.onPanel});

  final File file;

  /// Another launch wants the window.
  final void Function() onShow;

  /// Launched again with [panelFlag]: open the tray panel instead.
  final void Function()? onPanel;

  static const String panelFlag = '--tray';

  static SingleInstance? current;

  static File defaultFile() =>
      File('${Platform.environment['LOCALAPPDATA']}\\Hiemal\\instance');

  static const Duration _patience = Duration(seconds: 2);

  ServerSocket? _server;
  String? _key;
  ({String prefix, Completer<Uri> done})? _waiting;

  /// Starts listening. The launcher has already made sure no other copy is
  /// running (windows/runner/hand_over.cpp).
  Future<void> listen() async {
    try {
      final random = Random.secure();
      _key = base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
      final server =
          _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(_serve, onError: (_) {});
      await file.parent.create(recursive: true);
      await file.writeAsString('${server.port} $_key');
    } catch (e) {
      // Running without the channel only costs its conveniences.
      debugPrint('single instance unavailable: ${e.runtimeType}');
    }
  }

  Future<void> _serve(Socket socket) async {
    try {
      final line = await utf8.decoder
          .bind(socket)
          .transform(const LineSplitter())
          .first
          .timeout(_patience);
      final message = jsonDecode(line);
      if (message is! Map || message['key'] != _key) return;
      final link = message['link'];
      final waiting = _waiting;
      // Only while a sign-in is under way: any web page can open the link, and
      // must not be able to sign someone in to an account that isn't theirs.
      if (link is String &&
          waiting != null &&
          link.startsWith(waiting.prefix) &&
          !waiting.done.isCompleted) {
        waiting.done.complete(Uri.parse(link));
      }
      link == panelFlag && onPanel != null ? onPanel!() : onShow();
      socket.writeln('ok');
      await socket.flush();
    } catch (_) {
      // Not one of ours.
    } finally {
      socket.destroy();
    }
  }

  /// The next link starting with [prefix], until [cancel] or [timeout].
  Future<Uri?> waitForLink(
    String prefix, {
    required Future<void> cancel,
    Duration timeout = const Duration(minutes: 5),
  }) async {
    final done = Completer<Uri>();
    _waiting = (prefix: prefix, done: done);
    try {
      return await Future.any<Uri?>([
        done.future,
        cancel.then((_) => null),
        Future.delayed(timeout, () => null),
      ]);
    } finally {
      _waiting = null;
    }
  }

  Future<void> close() async {
    await _server?.close();
    try {
      await file.delete();
    } catch (_) {}
  }

  /// Tells Windows, for this user only, to open [scheme] links with this exe.
  static Future<void> registerScheme(String scheme) async {
    final root = 'HKCU\\Software\\Classes\\$scheme';
    Future<void> set(String key, List<String> value) async {
      final result =
          await Process.run('reg', ['add', key, ...value, '/f']);
      if (result.exitCode != 0) {
        throw StateError('could not register $scheme links');
      }
    }

    await set(root, ['/ve', '/d', 'URL:Hiemal']);
    await set(root, ['/v', 'URL Protocol', '/d', '']);
    await set('$root\\shell\\open\\command',
        ['/ve', '/d', '"${Platform.resolvedExecutable}" "%1"']);
  }
}