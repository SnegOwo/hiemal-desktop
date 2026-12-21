import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/single_instance.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';

void main() {
  const back = 'com.sneg.hiemal://anilist-callback';
  late Directory dir;
  late File file;
  late SingleInstance first;
  var shown = 0;
  var panels = 0;

  /// What the launcher does for a second copy; the answer it gets.
  Future<String> launch({String link = '', String? key}) async {
    final parts = (await file.readAsString()).split(' ');
    final socket = await Socket.connect(
        InternetAddress.loopbackIPv4, int.parse(parts[0]));
    socket.writeln(jsonEncode({'key': key ?? parts[1], 'link': link}));
    await socket.flush();
    return (await utf8.decoder.bind(socket).join()).trim();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hiemal_instance');
    file = File('${dir.path}/instance');
    shown = 0;
    panels = 0;
    first = SingleInstance(
        file: file, onShow: () => shown++, onPanel: () => panels++);
    await first.listen();
  });

  tearDown(() async {
    await first.close();
    await dir.delete(recursive: true);
  });

  test('a second launch brings the first one forward', () async {
    expect(await launch(), 'ok');
    expect((shown, panels), (1, 0));
  });

  test('--tray opens the panel instead', () async {
    expect(await launch(link: SingleInstance.panelFlag), 'ok');
    expect((shown, panels), (0, 1));
  });

  test('the sign-in link reaches the copy waiting for it, fragment and all',
      () async {
    final never = Completer<void>();
    final link = first.waitForLink(back, cancel: never.future);
    expect(await launch(link: '$back#access_token=x'), 'ok');
    expect((await link)?.fragment, 'access_token=x');
  });

  test('the panel sits by the tray icon, whatever edge the taskbar is on', () {
    const size = Size(300, 500);
    const area = Rect.fromLTWH(0, 0, 1000, 800);
    Offset at(Offset icon) => WindowsDesktopHelper.panelPlace(size, area, icon);
    expect(at(const Offset(960, 820)), const Offset(688, 288));
    expect(at(const Offset(960, -20)), const Offset(688, 12));
    expect(at(const Offset(-20, 780)), const Offset(12, 288));
  });

  test('a link nobody asked for is dropped', () async {
    expect(await launch(link: '$back#access_token=evil'), 'ok');
    final cancel = Completer<void>();
    final link = first.waitForLink(back, cancel: cancel.future);
    expect(await launch(link: 'https://example.com/#t'), 'ok');
    cancel.complete();
    expect(await link, isNull);
  });

  test('without the key nothing gets through', () async {
    final never = Completer<void>();
    var got = false;
    unawaited(first
        .waitForLink(back, cancel: never.future)
        .then((_) => got = true));
    expect(await launch(key: 'guess', link: '$back#access_token=x'), isEmpty);
    expect((got, shown), (false, 0));
    never.complete();
  });
}