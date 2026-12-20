import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/single_instance.dart';

void main() {
  const back = 'com.sneg.hiemal://anilist-callback';
  late Directory dir;
  late File file;
  late SingleInstance first;
  var shown = 0;

  SingleInstance another() => SingleInstance(file: file, onShow: () {});

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hiemal_instance');
    file = File('${dir.path}/instance');
    shown = 0;
    first = SingleInstance(file: file, onShow: () => shown++);
    expect(await first.claim(), isTrue);
  });

  tearDown(() async {
    await first.close();
    await dir.delete(recursive: true);
  });

  test('a second launch brings the first one forward and gives up', () async {
    expect(await another().claim(), isFalse);
    expect(shown, 1);
  });

  test('a leftover file from a copy that is gone does not block', () async {
    await first.close();
    await file.writeAsString('1 nobody');
    final next = another();
    expect(await next.claim(), isTrue);
    await next.close();
  });

  test('the sign-in link reaches the copy waiting for it, fragment and all',
      () async {
    final never = Completer<void>();
    final link = first.waitForLink(back, cancel: never.future);
    expect(await another().claim(link: '$back#access_token=x'), isFalse);
    expect((await link)?.fragment, 'access_token=x');
  });

  test('a link nobody asked for is dropped', () async {
    expect(await another().claim(link: '$back#access_token=evil'), isFalse);
    final cancel = Completer<void>();
    final link = first.waitForLink(back, cancel: cancel.future);
    expect(await another().claim(link: 'https://example.com/#t'), isFalse);
    cancel.complete();
    expect(await link, isNull);
  });

  test('without the key nothing gets through', () async {
    final never = Completer<void>();
    var got = false;
    unawaited(first
        .waitForLink(back, cancel: never.future)
        .then((_) => got = true));
    final port = int.parse((await file.readAsString()).split(' ').first);
    final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
    socket.writeln(jsonEncode({'key': 'guess', 'link': '$back#access_token=x'}));
    await socket.flush();
    expect(await utf8.decoder.bind(socket).join(), isEmpty);
    expect((got, shown), (false, 0));
    never.complete();
  });
}