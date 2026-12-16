import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webviewtube/webviewtube.dart';

class VideoTile {
  final String? title;
  final String? url;
  final String? imageUrl;
  VideoTile(this.title, this.url, this.imageUrl);
}

class VideosWidget extends StatefulWidget {
  final ExternalAnimeVideo? videos;
  final double horizPadding;
  final List<ThemeSong>? openingSongs;
  final List<ThemeSong>? endingSongs;
  final String? fallbackImageUrl;
  const VideosWidget({
    required this.horizPadding,
    this.videos,
    Key? key,
    this.openingSongs,
    this.endingSongs,
    this.fallbackImageUrl,
  }) : super(key: key);

  @override
  State<VideosWidget> createState() => _VideosWidgetState();
}

class _VideosWidgetState extends State<VideosWidget> {
  late List<String> tabs;
  int pageIndex = 0;
  bool hasPromos = false;
  bool hasMusicVideos = false;
  bool hasEpisodes = false;
  bool hasOpenings = false;
  bool hasEnding = false;
  @override
  void initState() {
    super.initState();
    hasPromos = !nullOrEmpty(widget.videos?.promo);
    hasMusicVideos = !nullOrEmpty(widget.videos?.musicVideos);
    hasEpisodes = !nullOrEmpty(widget.videos?.episodes);
    hasOpenings = !nullOrEmpty(widget.openingSongs);
    hasEnding = !nullOrEmpty(widget.endingSongs);
    tabs = [
      if (hasPromos) S.current.Promotional,
      if (hasMusicVideos) S.current.Music_Videos,
      if (hasEpisodes) S.current.Episodes,
      if (hasOpenings) S.current.Opening_Songs,
      if (hasEnding) S.current.Ending_Songs,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tabBar,
          SB.h20,
          IndexedStack(index: pageIndex, children: [
            if (hasPromos) promoWidget,
            if (hasMusicVideos) musicVidoeWidget,
            if (hasEpisodes) episodesWidget,
            if (hasOpenings) themesWidget(widget.openingSongs!),
            if (hasEnding) themesWidget(widget.endingSongs!),
          ]),
        ],
      ),
    );
  }

  Widget get promoWidget {
    return videoTiles(widget.videos!.promo
            ?.map((e) => VideoTile(
                  e.title,
                  e.trailer?.url ?? e.trailer?.embedUrl,
                  e.trailer?.images?.largeImageUrl ?? widget.fallbackImageUrl,
                ))
            .toList() ??
        []);
  }

  Widget get musicVidoeWidget {
    return videoTiles(widget.videos?.musicVideos
            ?.map((e) => VideoTile(
                  e.title,
                  e.video?.url,
                  e.video?.images?.largeImageUrl,
                ))
            .toList() ??
        []);
  }

  Widget get episodesWidget {
    return videoTiles(
        widget.videos!.episodes
                ?.map((e) => VideoTile(
                    '${e.episode}: ${e.title}', e.url, e.images?.jpg?.imageUrl))
                .toList() ??
            []);
  }

  Widget videoTiles(List<VideoTile> tiles) {
    BorderRadius borderRadius = BorderRadius.circular(6);
    return LayoutBuilder(builder: (context, constraints) {
      final isTablet = ResponsiveHelper.isTabletOrLarger(context);
      final hPad = widget.horizPadding + 10;
      var tileWidth = 200.0;
      var tileHeight = 140.0;
      if (isTablet && constraints.maxWidth.isFinite) {
        tileWidth =
            ((constraints.maxWidth - 2 * hPad) / 3 - 14).clamp(200.0, 320.0);
        tileHeight = tileWidth * 140 / 200;
      }
      return Container(
        height: isTablet ? tileHeight + 30 : 170,
        child: ListView.builder(
          itemCount: tiles.length,
          padding: EdgeInsets.only(
              left: hPad, right: hPad + (isTablet ? 8 : 0)),
          scrollDirection: Axis.horizontal,
          itemBuilder: (_, i) => HiemalStagger(
              index: i,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                child: Container(
                  width: tileWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: tileHeight,
                        child: HiemalHover(
                          child: HiemalPressable(
                        borderRadius: borderRadius,
                        onTap: tiles[i].url == null
                            ? () {}
                            : () {
                                showYouTubeVideo(
                                    url: tiles[i].url!, context: context);
                              },
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: borderRadius,
                          child: Ink(
                            decoration: BoxDecoration(
                              borderRadius: borderRadius,
                              image: DecorationImage(
                                image: ResizeImage.resizeIfNeeded(
                                  decodeWidthFor(context, width: tileWidth),
                                  null,
                                  CachedNetworkImageProvider(
                                      tiles[i].imageUrl ?? ''),
                                ),
                                fit: BoxFit.cover,
                              ),
                            ),
                            child: Stack(
                              children: [
                                Center(child: _videoIconWidget()),
                                if (tiles[i].url != null) _copyButton(tiles, i),
                              ],
                            ),
                            ),
                          ),
                        ),
                      ),
                      ),
                      SB.h10,
                      title(tiles[i].title, textOverflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              )),
          ),
        );
      });
  }

  Positioned _copyButton(List<VideoTile> tiles, int i) {
    return Positioned(
      top: 5.0,
      left: 5.0,
      child: SizedBox(
        height: 30.0,
        width: 30.0,
        child: HiemalPressScale(
            child: IconButton.filledTonal(
          onPressed: () => Clipboard.setData(
            ClipboardData(text: tiles[i].url!),
          ),
          icon: Icon(Icons.copy),
          iconSize: 14.0,
        )),
      ),
    );
  }

  Container _videoIconWidget() {
    final palette = HiemalPalette.of(context);
    return Container(
      height: 50,
      width: 50,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: palette.frost.withValues(alpha: 0.7),
      ),
      child: Icon(Icons.play_arrow_rounded, size: 32, color: palette.ice),
    );
  }

  Widget get _tabBar => TabBar(
        isScrollable: true,
        onTap: (index) {
          if (mounted)
            setState(() {
              pageIndex = index;
            });
        },
        tabAlignment: TabAlignment.start,
        padding: EdgeInsets.symmetric(horizontal: widget.horizPadding),
        tabs: tabs
            .map((e) => Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                  child: Text(
                    e,
                    style: TextStyle(fontSize: 13.0),
                  ),
                ))
            .toList(),
      );

  Widget themesWidget(List<ThemeSong> data) {
    final isTablet = ResponsiveHelper.isTabletOrLarger(context);
    return Container(
      height: 170,
      child: GridView.builder(
        itemCount: data.length,
        scrollDirection: Axis.horizontal,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          childAspectRatio: .3,
          mainAxisSpacing: 2,
          crossAxisSpacing: 0,
          maxCrossAxisExtent: 81,
        ),
        padding: EdgeInsets.only(
            left: widget.horizPadding + 10,
            right: widget.horizPadding + 10 + (isTablet ? 8 : 0),
            top: 4,
            bottom: 4),
        itemBuilder: (context, index) => HiemalStagger(
            index: index, child: _buildThemeSongTile(data[index])),
      ),
    );
  }

  Widget _buildThemeSongTile(ThemeSong song) {
    return HiemalHover(
      child: Card(
        child: HiemalPressable(
        onTap: () {
          var songname = getSongName(song.name);
          launchURLWithConfirmation(
              'https://www.youtube.com/results?search_query=' +
                  (songname == null ? song.name! : songname),
              context: context);
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _videoIconWidget(),
              SB.w10,
              Expanded(
                child: title(
                  song.name ?? '',
                  textOverflow: TextOverflow.fade,
                  selectable: false,
                ),
              ),
              HiemalPressScale(
                  child: ToolTipButton(
                onTap: () => Clipboard.setData(ClipboardData(text: song.name!)),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                usePadding: true,
                child: Icon(
                  Icons.copy,
                  size: 16,
                ),
                message: S.current.Copy,
              ))
            ],
          ),
          ),
        ),
      ),
    );
  }

  String? getSongName(String? text) {
    try {
      text = text?.substring(text.indexOf('"') + 1) ?? '';
      return text.substring(0, text.indexOf('"'));
    } catch (e) {}
    return null;
  }
}

Future<void> showYouTubeVideo({
  required String url,
  required BuildContext context,
}) async {
  if (user.pref.allowYoutubePlayer) {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      final queryParameters = uri.queryParameters;
      if (queryParameters.containsKey('v')) {
        await showDialog(
          context: context,
          builder: (_) {
            final aspectRatio = MediaQuery.of(context).size.aspectRatio;
            final landscapeRadius = RoundedRectangleBorder(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                bottomLeft: Radius.circular(20),
              ),
            );
            final portraitRadius = RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            );

            final closeButton = ShadowButton(
              padding: const EdgeInsets.all(10),
              shape: aspectRatio > 1 ? landscapeRadius : portraitRadius,
              child: Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            );
            return SizedBox(
              height: MediaQuery.of(context).size.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WebviewtubePlayer(
                    videoId: queryParameters['v']!,
                  ),
                  if (aspectRatio > 1)
                    Positioned(
                      top: MediaQuery.of(context).size.height * .5,
                      right: 0,
                      child: closeButton,
                    )
                  else
                    Positioned(
                      right: 10,
                      bottom: 60,
                      child: closeButton,
                    ),
                ],
              ),
            );
          },
        );
        return;
      }
    }
  }
  launchURLWithConfirmation(url, context: context);
}
