import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/pages/animedetailed/videoswidget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('video tiles decode near the size they are shown at',
      (tester) async {
    await S.load(const Locale('en'));
    tester.view.devicePixelRatio = 1;
    // Phone width: tiles keep their fixed 200dp size (tablet is 3-up).
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);

    final videos = ExternalAnimeVideo.fromJson({
      'promo': [
        {
          'title': 'PV',
          'trailer': {
            'url': 'https://youtube.test/watch?v=1',
            'images': {'large_image_url': 'https://x.test/thumb.jpg'},
          },
        },
      ],
    });

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: VideosWidget(horizPadding: 0, videos: videos),
      ),
    ));
    await tester.pump();

    final ink = tester.widgetList<Ink>(find.byType(Ink)).firstWhere(
          (i) => (i.decoration as BoxDecoration?)?.image != null,
        );
    final thumb = (ink.decoration as BoxDecoration).image!.image;
    expect(thumb, isA<ResizeImage>());
    expect((thumb as ResizeImage).width, lessThanOrEqualTo(256));

    final play = find.byIcon(Icons.play_arrow_rounded);
    expect(play, findsOneWidget);
    expect(find.byType(Image), findsNothing);

    final thumbRect =
        tester.getRect(find.ancestor(of: play, matching: find.byType(Ink)));
    expect(tester.getCenter(play).dx, moreOrLessEquals(thumbRect.center.dx));
    expect(tester.getRect(find.text('PV')).top,
        greaterThanOrEqualTo(thumbRect.bottom));
  });
}
