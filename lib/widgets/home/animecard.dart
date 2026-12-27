import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart' show ValueListenable;

import 'package:auto_size_text/auto_size_text.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/widgets/shell/poster_veil.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/cache/dubinfomanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/icons/dub_icons.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/theme/theme.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/widgets/common/image_preview.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/home/nodebadge.dart';
import 'package:hiemal/widgets/shell/poster_card.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:shimmer/shimmer.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final NumberFormat userCountFormat = NumberFormat.compact();
final NumberFormat ratingFormat = NumberFormat.currency(name: "");

// A title can appear in several home rows. Only the tapped copy participates.
final _selectedPoster = Expando<ValueNotifier<Object?>>();

/// Poster placeholder: a `drift` skeleton that shimmers one grey step to
/// `snowbank`, static when motion is reduced. `cardLoading` paints the theme
/// canvas instead, which reads as a long black box while the poster loads.
Widget posterSkeleton(
  BuildContext context, {
  double radius = HiemalShape.radiusPoster,
  double? height,
  double? width,
}) {
  final palette = HiemalPalette.of(context);
  final skeleton = Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: palette.drift,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
  if (HiemalMotion.reduceMotion(context)) return skeleton;
  Widget shimmer(Widget child) => Shimmer.fromColors(
        child: child,
        baseColor: palette.drift,
        highlightColor: palette.snowbank,
      );
  final scrolling = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
  if (scrolling == null) return shimmer(skeleton);
  // Each shimmer is its own repeating controller and shader-mask repaint, so
  // while the grid scrolls the skeleton stays static instead.
  return ValueListenableBuilder<bool>(
    valueListenable: scrolling,
    child: skeleton,
    builder: (context, isScrolling, child) =>
        isScrolling ? child! : shimmer(child!),
  );
}

Widget posterHero(String tag, String url, Widget child) {
  return Hero(
    tag: tag,
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    flightShuttleBuilder: (context, animation, direction, from, to) {
      final card = direction == HeroFlightDirection.push ? from : to;
      var image = (card.widget as Hero).child;
      // The resting poster may sit inside tilt/magnetic/hover wrappers;
      // unwrap through all of them so the shuttle keeps the decoded image.
      while (image is HiemalPressScale ||
          image is HiemalMagnetic ||
          image is HiemalHover) {
        image = image is HiemalPressScale
            ? (image as HiemalPressScale).child
            : image is HiemalMagnetic
                ? (image as HiemalMagnetic).child
                : (image as HiemalHover).child;
      }
      final shuttle = ClipRRect(
        borderRadius: HiemalShape.poster,
        child: CachedNetworkImage(
          imageUrl: image is CachedNetworkImage ? image.imageUrl : url,
          memCacheWidth: image is CachedNetworkImage
              ? image.memCacheWidth
              // Dest size unknown mid-flight; full screen width (clamped
              // by the helper) can never undersize the flight.
              : decodeWidthFor(context,
                  width: MediaQuery.sizeOf(context).width),
          fit: BoxFit.cover,
          fadeInDuration: const Duration(milliseconds: 200),
          fadeOutDuration: Duration.zero,
          errorWidget: (_, __, ___) => const SizedBox.shrink(),
        ),
      );
      // Landing on the detail frost sheet settles 0.98 → 1.0 (B1); a pop
      // flight or reduced motion keeps the plain shuttle.
      if (direction != HeroFlightDirection.push ||
          HiemalMotion.reduceMotion(context)) {
        return shuttle;
      }
      return ScaleTransition(
        scale: animation.drive(Tween<double>(begin: 0.98, end: 1)
            .chain(CurveTween(curve: HiemalMotion.enter))),
        child: shuttle,
      );
    },
    child: child,
  );
}

/// B1 frost-collapse artwork: sharp [child] with one pre-blurred copy of
/// [url] crossfaded over it by [collapse] (0 expanded → 1 collapsed).
///
/// Perf: the blur sigma is fixed (18, the SettingsViewport value) inside its
/// own [RepaintBoundary, so it is rasterised once and cached; per-frame
/// collapse changes only the Opacity above the boundary, never re-blurring.
/// The blurred copy is pre-decoded at display width via [decodeWidthFor].
/// Reduced motion snaps straight to frost (opacity 1) instead of fading.
class FrostCollapseArtwork extends StatelessWidget {
  const FrostCollapseArtwork({
    super.key,
    required this.url,
    required this.child,
    required this.collapse,
  });

  final String url;
  final Widget child;
  final ValueListenable<double> collapse;

  static const double blurSigma = 18;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return child;
    final palette = HiemalPalette.of(context);
    final reduced = HiemalMotion.reduceMotion(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        ValueListenableBuilder<double>(
          valueListenable: collapse,
          builder: (context, value, _) {
            final f = value.clamp(0.0, 1.0);
            final opacity = reduced ? (f <= 0 ? 0.0 : 1.0) : f;
            if (opacity <= 0) return const SizedBox.shrink();
            return Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: opacity,
                  child: RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ImageFiltered(
                          imageFilter: ImageFilter.blur(
                              sigmaX: blurSigma, sigmaY: blurSigma),
                          child: CachedNetworkImage(
                            imageUrl: url,
                            memCacheWidth: decodeWidthFor(context,
                                width: MediaQuery.sizeOf(context).width),
                            fit: BoxFit.cover,
                            fadeInDuration: const Duration(milliseconds: 200),
                            fadeOutDuration: Duration.zero,
                            placeholder: (_, __) => const SizedBox.shrink(),
                            errorWidget: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                        ColoredBox(
                            color: palette.frost.withValues(alpha: 0.45)),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class AnimeGridCard extends StatelessWidget {
  final Node node;
  final String category;
  final Function? onTap;
  final bool showText;
  final bool showEdit;
  final bool showGenres;
  final double height;
  final double width;
  final double smallHeight;
  final double smallWidth;
  final double? aspectRatio;
  final bool updateCache;
  final double borderRadius;
  final bool showTime;
  final bool showMemberCount;
  final bool showRecommendations;
  final bool showCardBar;
  final VoidCallback? onEdit;
  final NodeStatusValue? parentNsv;
  final double horizPadding;
  final VoidCallback? onClose;
  final bool showSelfScoreInsteadOfStatus;
  final MyListStatus? myListStatus;
  final Widget? addtionalWidget;
  final HomePageTileSize? homePageTileSize;
  final DisplaySubType? displaySubType;
  final ScheduleData? scheduleData;
  final double? gridHeight;

  AnimeGridCard({
    required this.node,
    this.category = "anime",
    this.onTap,
    this.showText = true,
    this.showEdit = false,
    this.updateCache = false,
    this.height = 200,
    this.width = 140,
    this.showGenres = false,
    this.showTime = false,
    this.borderRadius = HiemalShape.radiusPoster,
    this.showCardBar = false,
    this.aspectRatio,
    this.smallHeight = 30,
    this.smallWidth = 30,
    this.showMemberCount = true,
    this.showRecommendations = false,
    this.onEdit,
    this.parentNsv,
    this.horizPadding = 5.0,
    this.onClose,
    this.showSelfScoreInsteadOfStatus = false,
    this.myListStatus,
    this.addtionalWidget,
    this.homePageTileSize,
    this.displaySubType,
    this.gridHeight,
    this.scheduleData,
  });
  @override
  Widget build(BuildContext context) {
    String nodeTitle = getNodeTitle(node);
    if (node?.mainPicture?.large == null) {
      logHiemal(node);
    }
    String? time;
    if (showTime && node.broadcast != null) {
      time = MalApi.getFormattedAiringDate(node.broadcast!);
    }

    if (_compact && ShellScope.of(context)) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: _posterCard(context, nodeTitle, time),
      );
    }

    if (_compact || _coverOnly) {
      return Padding(
        padding: const EdgeInsets.only(top: 4.0, left: 6.0, right: 6.0),
        child: cardWidget(context, nodeTitle,
            time: time, myListStatus: myListStatus),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizPadding),
      child: SizedBox(
        height: gridHeight,
        width: gridHeight == null ? width : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            conditional(
              on: gridHeight != null,
              parent: (child) => Expanded(child: child),
              child: _buildImage(context, nodeTitle, time),
            ),
            if (isEditable) _comfortableEdit(context),
            if (showText) _textWidget(nodeTitle),
            if (showGenres && (node is AnimeDetailed || node is MangaDetailed))
              genreWidget(context),
            if (gridHeight != null) SB.h5,
          ],
        ),
      ),
    );
  }

  Widget _posterCard(BuildContext context, String nodeTitle, String? time) {
    double? mean;
    int? members;
    if (node is AnimeDetailed || node is MangaDetailed) {
      final detailed = node as dynamic;
      mean = detailed.mean as double?;
      members = detailed.numListUsers as int?;
      if (showRecommendations) members = detailed.numRecommendations as int?;
    }
    final score = (myListStatus as dynamic)?.score as int?;
    return PosterCard(
      art: animePicture(context),
      title: nodeTitle,
      meta: [
        if (mean != null) mean.toStringAsFixed(2),
        if (members != null)
          showRecommendations
              ? '${userCountFormat.format(members)} recommend it'
              : '${userCountFormat.format(members)} members',
      ].join('  ·  '),
      ownScore: score != null && score > 0 ? score : null,
      progress: _watchFraction(myListStatus),
      veil: posterVeil((myListStatus as dynamic)?.status as String?, node.id),
      overlays: [
        _dubStatusIcon(),
        if (time != null) _timeCard(time),
        if (addtionalWidget != null) addtionalWidget!,
      ],
      onEdit: onClose ??
          (isEditable && showEdit ? () => _onEdit(context) : null),
      actionIcon: onClose == null ? Icons.edit_outlined : Icons.close,
      editLabel: onClose == null ? S.current.Edit : 'Remove',
    );
  }

  Widget _buildImage(BuildContext context, String nodeTitle, String? time) {
    if (aspectRatio != null || gridHeight == null)
      return AspectRatio(
        aspectRatio: aspectRatio ?? 1 / 1.4,
        child: cardWidget(context, nodeTitle,
            borderRadius: borderRadius, time: time),
      );
    else
      return Container(
        height: gridHeight != null ? null : height,
        width: gridHeight != null ? null : width,
        child: cardWidget(context, nodeTitle,
            borderRadius: borderRadius, time: time),
      );
  }

  Widget _textWidget(String nodeTitle) {
    return Container(
      width: width,
      padding: EdgeInsets.only(top: 10),
      child: ToolTipButton(
        message: nodeTitle,
        padding: EdgeInsets.zero,
        child: _title(nodeTitle),
      ),
    );
  }

  Text _title(String nodeTitle) {
    return Text(
      nodeTitle,
      textAlign: user.pref.isRtl ? TextAlign.right : TextAlign.left,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
          fontSize: user.pref.preferredAnimeTitle == TitleLang.ja ? 11 : 14),
    );
  }

  DisplaySubType get _displaySubType {
    if (displaySubType != null) {
      return displaySubType!;
    } else {
      return DisplaySubType.comfortable;
    }
  }

  bool get _compact => _displaySubType == DisplaySubType.compact;

  bool get _comfortable => _displaySubType == DisplaySubType.comfortable;

  bool get _coverOnly => _displaySubType == DisplaySubType.cover_only_grid;

  Widget _editAndText(
    BuildContext context,
    String nodeTitle,
    double borderRadius,
    MyListStatus? myListStatus,
  ) {
    final value = parentNsv ?? NodeStatusValue.fromStatus(node);
    final palette = HiemalPalette.of(context);
    return Align(
      alignment: AlignmentDirectional.bottomCenter,
      child: Row(
        mainAxisSize: MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 56.0),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                child: Text(
                  nodeTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 14,
                        color: palette.glacier,
                        fontWeight: FontWeight.w400,
                      ),
                ),
              ),
            ),
          ),
          SB.w10,
          if (isEditable)
            editIconButton(
                value, () => _onEdit(context), borderRadius, myListStatus),
        ],
      ),
    );
  }

  AnimeCardBar _comfortableEdit(BuildContext context) {
    return AnimeCardBar(
      radius: borderRadius,
      nsv: parentNsv ?? NodeStatusValue.fromStatus(node),
      node: node,
      showEdit: showEdit,
      smallHeight: smallHeight,
      smallWidth: width,
      showMemberCount: showMemberCount,
      homePageTileSize: homePageTileSize,
      showSelfScoreInsteadOfStatus: showSelfScoreInsteadOfStatus,
      myListStatus: myListStatus,
      onTap: () => _onEdit(context),
    );
  }

  void _onEdit(BuildContext context) {
    if (onEdit != null) {
      onEdit!();
    } else {
      showContentEditSheet(
        context,
        category,
        node,
        updateCache: updateCache,
      );
    }
  }

  DateTime? broadcastTime() {
    var broadcast = node.broadcast;
    if (broadcast?.startTime != null &&
        broadcast?.dayOfTheWeek != null &&
        broadcast?.dayOfTheWeek != 'other') {
      var weekday = MalApi.weekdaysOrderMap[broadcast!.dayOfTheWeek!]!;
      var timeSplit = broadcast!.startTime!.split(":");
      var hours = int.tryParse(timeSplit[0])!;
      var mins = int.tryParse(timeSplit[1])!;
      var nowDate = DateTime.now();
      var nextDate = nowDate.nextDate(weekday);
      return nextDate.add(
        Duration(
            hours: hours - 9, minutes: mins + nowDate.timeZoneOffset.inMinutes),
      );
    }
    return null;
  }

  Widget genreWidget(BuildContext context) {
    if (node is AnimeDetailed || node is MangaDetailed) {
      dynamic detailed = node;
      if (nullOrEmpty(detailed.genres)) return SB.z;
      final genreMap =
          category.equals("anime") ? Mal.animeGenres : Mal.mangaGenres;
      final content =
          detailed.genres.map((e) => genreMap[e.id] ?? e.name).join(", ");
      final int length = detailed.genres.length;

      return Container(
        width: width,
        child: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: ToolTipButton(
            message: content,
            padding: EdgeInsets.zero,
            child: Text(
              detailed.genres
                  .getRange(0, min(3, length))
                  .map((e) => genreMap[e.id] ?? e.name)
                  .join(", "),
              overflow: TextOverflow.ellipsis,
              textAlign: user.pref.isRtl ? TextAlign.right : TextAlign.left,
              style:
                  Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 9),
            ),
          ),
        ),
      );
    } else {
      return SB.z;
    }
  }

  Widget animePicture(BuildContext context,
      [double borderRadius = HiemalShape.radiusPoster]) {
    String? url = node.mainPicture?.large ?? node.mainPicture?.medium;
    final route = ModalRoute.of(context);
    final selected = route == null || node.id == null || url == null
        ? null
        : (_selectedPoster[route] ??= ValueNotifier<Object?>(null));
    return HiemalHover(
      enabled: url != null,
      child: InkWell(
        onTap: () {
          selected?.value = context;
          if (onTap != null) onTap!();
        },
        onLongPress: url == null ? null : () => zoomInImage(context, url),
        customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(borderRadius)),
        child: url != null
            ? LayoutBuilder(
                builder: (layoutContext, constraints) {
                  final decodeWidth = decodeWidthFor(
                    layoutContext,
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                  );
                  final image = CachedNetworkImage(
                    imageUrl: url,
                    memCacheWidth: decodeWidth,
                    placeholder: (context, url) {
                      // Every card style gets a poster-shaped skeleton
                      // instead of a spinner while its art streams in.
                      return posterSkeleton(context,
                          radius: borderRadius, height: height, width: width);
                    },
                    errorWidget: (context, url, error) => loadingError(context),
                    // A custom imageBuilder gets the unresized provider, so
                    // memCacheWidth would be ignored; resize it here.
                    imageBuilder: (context, imageProvider) => loadedImage(
                      ResizeImage.resizeIfNeeded(
                          decodeWidth, null, imageProvider),
                    ),
                  );
                  // Desktop cards keep nothing on the art, so it needs no
                  // darkening to stay readable.
                  final tinted = _compact && ShellScope.of(context)
                      ? SizedBox.expand(child: image)
                      : _PosterHoverTint(radius: borderRadius, child: image);
                  if (selected == null) {
                    return HiemalPressScale(tilt: false, child: tinted);
                  }
                  return ValueListenableBuilder<Object?>(
                    valueListenable: selected,
                    child: posterHero(
                      'poster-${node.id}',
                      url,
                      HiemalPressScale(tilt: false, child: tinted),
                    ),
                    builder: (_, active, child) => HeroMode(
                      enabled: active == context,
                      child: child!,
                    ),
                  );
                },
              )
            : Container(
                child: Center(
                    child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: 40,
                      width: 40,
                      child: Image.asset("assets/images/error_image.png"),
                    ),
                    SizedBox(
                      height: 5,
                    ),
                    Text(
                      S.current.No_Image,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                )),
              ),
      ),
    );
  }

  Widget cardWidget(
    BuildContext context,
    String nodeTitle, {
    double borderRadius = HiemalShape.radiusPoster,
    String? time,
    MyListStatus? myListStatus,
  }) {
    return Material(
      borderRadius: BorderRadius.circular(borderRadius),
      // Material defaults to Clip.none: square Stack children (error
      // widget, corner overlays) poked past the corners. Comfortable +
      // editable keeps Clip.none: loadedImage rounds only the top there
      // and the card bar below owns the bottom corners.
      clipBehavior: (isEditable && _comfortable) ? Clip.none : Clip.antiAlias,
      child: Stack(
        children: [
          aspectRatio != null
              ? AspectRatio(
                  aspectRatio: aspectRatio!,
                  child: animePicture(context, borderRadius),
                )
              : animePicture(context, borderRadius),
          if (_compact) ...[
            _blackBGforText(context, borderRadius),
            _editAndText(context, nodeTitle, borderRadius, myListStatus),
            _episodeWatchProgressBar(myListStatus),
            showRecommendations
                ? _recommendationBadge()
                : _memberCountMeanScore(context, time),
          ],
          _dubStatusIcon(),
          if (time != null) _timeCard(time),
          if (addtionalWidget != null && !_coverOnly) addtionalWidget!,
          _favoriteCountWidget(context),
        ],
      ),
    );
  }

  Positioned _blackBGforText(BuildContext context, double borderRadius) {
    final drift = HiemalPalette.of(context).drift;
    // Full-height ramp: a short scrim left a visible band edge mid-poster.
    // The smoothstep stops keep the transition gradient gradual end to end.
    return Positioned.fill(
      // Decorative only: a hit-testing scrim over the InkWell swallows the
      // poster's taps (Stack stops hit-testing at the first hit child).
      child: IgnorePointer(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.42, 0.5, 0.58, 0.66, 0.74, 0.82, 1],
                colors: [
                  drift.withValues(alpha: 0),
                  drift.withValues(alpha: 0),
                  drift.withValues(alpha: 0.10),
                  drift.withValues(alpha: 0.34),
                  drift.withValues(alpha: 0.61),
                  drift.withValues(alpha: 0.79),
                  drift.withValues(alpha: 0.82),
                  drift.withValues(alpha: 0.95),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _memberCountMeanScore(BuildContext context, String? time) {
    if (showMemberCount && (node is AnimeDetailed || node is MangaDetailed)) {
      final content = node as dynamic;
      final int? memberCount = content.numListUsers;
      final double? meanScore = content.mean;
      if (memberCount == null && meanScore == null) return SB.z;
      final palette = HiemalPalette.of(context);
      return Positioned(
        top: time != null ? 22 : 7,
        left: 5,
        child: Container(
          decoration: BoxDecoration(
            color: palette.drift,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Text(
            "${meanScore == null ? '' : meanScore.toStringAsFixed(2) + ' | '}${memberCount == null ? '' : userCountFormat.format(memberCount)}",
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.glacier,
              fontFamily: 'Geist',
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return SB.z;
  }

  Widget _dubStatusIcon() {
    if (!user.pref.showDubStatus || node is! AnimeDetailed) return SB.z;
    if (!category.equals("anime")) return SB.z;
    if (onClose != null) return SB.z;

    final content = node as dynamic;
    final int? id = content.id;
    if (id == null) return SB.z;

    IconData? icon;
    if (DubInfoManager().isDubbed(id)) {
      icon = DubIcons.preferredDubIcon;
    } else if (DubInfoManager().isPartial(id)) {
      icon = DubIcons.preferredPartialDubIcon;
    } else {
      return SB.z;
    }

    return Positioned(
      top: 7,
      right: 5,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.5),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: Padding(
          padding: DubIcons.preferredPadding,
          child: Center(
            child: Icon(
              icon,
              size: 14,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _recommendationBadge() {
    if (showRecommendations &&
        (node is AnimeDetailed || node is MangaDetailed)) {
      final content = node as dynamic;
      final int? recommendations = content.numRecommendations;

      return Positioned(
        top: 7,
        left: 5,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.5),
            borderRadius: BorderRadius.circular(borderRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.people, size: 14, color: Colors.white),
              const SizedBox(width: 4),
              Text(
                userCountFormat.format(recommendations),
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
            ],
          ),
        ),
      );
    }

    return SB.z;
  }

  double? _watchFraction(MyListStatus? myListStatus) {
    final episodes = scheduleData?.episode;
    if (node is AnimeDetailed) {
      final listStatus = myListStatus as MyAnimeListStatus?;
      final watched = listStatus?.numEpisodesWatched;
      int? numEpisodes = node.numEpisodes;
      if (episodes != null && episodes > 1) {
        numEpisodes = (episodes + 5);
      }
      if (watched != null && numEpisodes != null && numEpisodes > 0) {
        return watched / numEpisodes;
      }
    }
    return null;
  }

  Widget _episodeWatchProgressBar(MyListStatus? myListStatus) {
    final watchProgress = _watchFraction(myListStatus);
    if (watchProgress == null) return SB.z;
    return EpisodeWatchProgressBar(fraction: watchProgress);
  }

  Widget _favoriteCountWidget(BuildContext context) {
    if (node is AnimeDetailed || node is MangaDetailed) return SB.z;
    final dynamic detailed = node;
    final int? favorites = detailed.favorites;
    if (favorites == null) return SB.z;

    final palette = HiemalPalette.of(context);
    return Positioned(
      bottom: 5,
      left: 5,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: palette.drift,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              Icons.favorite,
              color: palette.glacier,
              size: 12,
              semanticLabel: '${userCountFormat.format(favorites)} favorites',
            ),
            SizedBox(width: 4),
            Text(
              userCountFormat.format(favorites),
              style: TextStyle(color: palette.glacier, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  bool get isEditable =>
      showCardBar && (category.equals('anime') || category.equals('manga'));

  loadedImage(
    ImageProvider<Object> imageProvider,
  ) {
    return Stack(
      children: [
        Ink(
          decoration: BoxDecoration(
              borderRadius: (isEditable && _comfortable)
                  ? BorderRadius.only(
                      topRight: Radius.circular(borderRadius),
                      topLeft: Radius.circular(borderRadius),
                    )
                  : BorderRadius.circular(borderRadius),
              image: DecorationImage(fit: BoxFit.cover, image: imageProvider)),
        ),
        if (onClose != null)
          // Desktop posters carry it on the hover button instead.
          Builder(
            builder: (context) => _compact && ShellScope.of(context)
                ? SB.z
                : Positioned(
                    right: 0,
                    child: IconButton.filled(
                        onPressed: onClose!, icon: Icon(Icons.clear)),
                  ),
          ),
      ],
    );
  }

  Widget _timeCard(String time) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        height: 20,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.5),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(borderRadius),
            topRight: Radius.circular(borderRadius),
          ),
        ),
        child: Center(
          child: AutoSizeText(
            time,
            textAlign: TextAlign.center,
            maxFontSize: 10.0,
            minFontSize: 7.0,
            style: TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Watched-episodes bar for compact posters. Inset 8dp left/right inside the
/// poster Stack so it can never be wider than the poster (the card's `width`
/// field can exceed the actual grid cell); fraction clamped to 0..1.
class EpisodeWatchProgressBar extends StatelessWidget {
  final double fraction;
  const EpisodeWatchProgressBar({super.key, required this.fraction});

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return Positioned(
      top: 0,
      left: 8,
      right: 8,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(HiemalShape.radiusPill),
        child: SizedBox(
          height: 3,
          child: LinearProgressIndicator(
            value: fraction.clamp(0.0, 1.0),
            minHeight: 3,
            backgroundColor: palette.rime,
            valueColor: AlwaysStoppedAnimation<Color>(palette.ice),
          ),
        ),
      ),
    );
  }
}

Widget editIconButton(
  NodeStatusValue? value,
  VoidCallback onEdit,
  double borderRadius, [
  dynamic myListStatus,
  OutlinedBorder? shape,
]) {
  Widget child;
  final score = myListStatus?.score as int?;
  final hasScore = score != null && score > 0;
  final bgColor = value?.color ?? Colors.black;
  final textColor = getTextColor(bgColor);
  if (hasScore) {
    child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.star, size: 16, color: textColor),
        Text(
          score.toString(),
          style: TextStyle(
            color: textColor,
            fontSize: 12,
          ),
        ),
      ],
    );
  } else {
    child = Icon(
      Icons.edit,
      size: 16,
      color: textColor,
    );
  }
  return SizedBox(
    width: hasScore ? 40 : 30,
    height: 30,
    child: ShadowButton(
      backgroundColor: bgColor,
      padding: EdgeInsets.zero,
      shape: shape ??
          RoundedRectangleBorder(
              borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(15),
            bottomRight: const Radius.circular(15),
          )),
      onPressed: onEdit,
      child: child,
    ),
  );
}

class NodeStatusValue {
  String? status;
  Color? color;
  int? index;

  NodeStatusValue({required status, color = Colors.transparent});

  NodeStatusValue.fromListStatus(myListStatus) {
    try {
      setDynStatus(myListStatus.status);
    } catch (e) {}
  }

  NodeStatusValue.fromStatus(dynamic node) {
    dynamic dynStatus;
    if (node.myListStatus is MyAnimeListStatus) {
      dynStatus = node.myListStatus as MyAnimeListStatus;
      dynStatus = dynStatus.status;
    } else if (node.myListStatus is MyMangaListStatus) {
      dynStatus = node.myListStatus as MyMangaListStatus;
      dynStatus = dynStatus.status;
    }
    setDynStatus(dynStatus);
    // logHiemal(status);
  }

  NodeStatusValue.fromString(String _status) {
    setDynStatus(_status);
  }

  setDynStatus(dynStatus) {
    if (dynStatus != null) {
      String lowStatus = dynStatus.toString().toLowerCase();
      if (lowStatus.equals("watching")) {
        status = "CW";
        index = 0;
      }
      if (lowStatus.equals("reading")) {
        status = "CR";
        index = 0;
      }

      if (lowStatus.equals("completed")) {
        status = "CMP";
        index = 1;
      }

      if (lowStatus.equals("on_hold")) {
        status = "OH";
        index = 2;
      }

      if (lowStatus.equals("dropped")) {
        status = "DP";
        index = 3;
      }

      if (lowStatus.equals("plan_to_watch")) {
        status = "PTW";
        index = 4;
      }

      if (lowStatus.equals("plan_to_read")) {
        status = "PTR";
        index = 4;
      }
      if (index != null) {
        color = Color(getStatusColor(index ?? 0));
      }
    }
  }
}

class PriorityBadge {
  String? status;
  Color? color;
}

/// Posters rest a little darker and come up to full colour on hover, so the
/// grid reads calm until the pointer picks one out.
class _PosterHoverTint extends StatefulWidget {
  const _PosterHoverTint({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  State<_PosterHoverTint> createState() => _PosterHoverTintState();
}

class _PosterHoverTintState extends State<_PosterHoverTint> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduce = HiemalMotion.reduceMotion(context);
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          IgnorePointer(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: AnimatedOpacity(
                opacity: _hovered ? 0 : 1,
                duration: reduce ? Duration.zero : HiemalMotion.standard,
                curve: HiemalMotion.air,
                child: const ColoredBox(color: Color(0x38000000)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
