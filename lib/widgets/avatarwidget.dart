import 'dart:io';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/widgets/common/image_preview.dart';
import 'package:flutter/material.dart';
import '../constant.dart';

class AvatarWidget extends StatefulWidget {
  final double? height, width;
  final Function? onTap;
  final BorderRadius? radius;
  final String? url;
  final bool isNetworkImage;
  final bool? useUserImageOnError;
  final String? username;
  final BoxFit? fit;
  final bool? userRoundBorderforLoading;
  final VoidCallback? onLongPress;
  final bool enableZoom;
  const AvatarWidget({
    this.height = 100,
    this.width = 100,
    this.onTap,
    this.url,
    this.radius,
    this.onLongPress,
    this.fit = BoxFit.cover,
    this.userRoundBorderforLoading = true,
    this.username,
    this.useUserImageOnError = true,
    this.isNetworkImage = true,
    this.enableZoom = false,
  });
  @override
  State<AvatarWidget> createState() => _AvatarWidgetState();
}

class _AvatarWidgetState extends State<AvatarWidget> {
  // Hoisted out of build so rebuilds don't restart the prefs read; refreshed
  // when the username changes (the old rebuild-refetch case).
  late Future<String?> _userImageFuture;

  @override
  void initState() {
    super.initState();
    _userImageFuture = CacheManager.instance.getUserImage(widget.username);
  }

  @override
  void didUpdateWidget(AvatarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.username != widget.username) {
      _userImageFuture = CacheManager.instance.getUserImage(widget.username);
    }
  }

  @override
  Widget build(BuildContext context) {
    final username = widget.username;
    final url = widget.url;
    final height = widget.height;
    final width = widget.width;
    final onTap = widget.onTap;
    final radius = widget.radius;
    final isNetworkImage = widget.isNetworkImage;
    final useUserImageOnError = widget.useUserImageOnError;
    final fit = widget.fit;
    final userRoundBorderforLoading = widget.userRoundBorderforLoading;
    final onLongPress = widget.onLongPress;
    final enableZoom = widget.enableZoom;
    if (username != null && url != null) {
      CacheManager.instance.setUserImage(username, url);
    }
    final decodeWidth = decodeWidthFor(context, width: width, height: height);
    return Container(
        height: height,
        width: width,
        child: InkWell(
          onLongPress: onLongPress != null
              ? onLongPress
              : (url != null && enableZoom
                  ? () => zoomInImage(context, url, isNetworkImage)
                  : null),
          onTap: onTap == null
              ? null
              : () {
                  onTap();
                },
          customBorder: RoundedRectangleBorder(
              borderRadius: radius ?? BorderRadius.circular(28)),
          child: username != null && url == null
              ? FutureBuilder<String?>(
                  future: _userImageFuture,
                  builder: (_, snapshot) {
                    if (snapshot.hasData) {
                      return cachedImage(radius, snapshot.data,
                          decodeWidth: decodeWidth);
                    } else {
                      return url == null || !isNetworkImage
                          ? userImage(radius, url,
                              username: username, decodeWidth: decodeWidth)
                          : cachedImage(radius, url, decodeWidth: decodeWidth);
                    }
                  })
              : url == null || !isNetworkImage
                  ? userImage(
                      radius,
                      url,
                      useUserImageOnError: useUserImageOnError,
                      decodeWidth: decodeWidth,
                    )
                  : cachedImage(
                      radius,
                      url,
                      fit: fit,
                      useUserImageOnError: useUserImageOnError,
                      userRoundBorderforLoading: userRoundBorderforLoading,
                      decodeWidth: decodeWidth,
                    ),
        ));
  }
}

class AvatarAspect extends StatefulWidget {
  final double aspectRatio;
  final Function? onTap;
  final BorderRadius? radius;
  final String? url;
  final bool localFile;
  final bool isNetworkImage;
  final VoidCallback? onLongPress;
  final bool useUserImageOnError;
  final String? username;
  final bool userRoundBorderforLoading;

  AvatarAspect({
    this.onTap,
    this.url,
    this.aspectRatio = 1.0,
    this.radius,
    this.useUserImageOnError = true,
    this.username,
    this.localFile = false,
    this.onLongPress,
    this.isNetworkImage = true,
    this.userRoundBorderforLoading = false,
  });
  @override
  State<AvatarAspect> createState() => _AvatarAspectState();
}

class _AvatarAspectState extends State<AvatarAspect> {
  late Future<String?> _userImageFuture;

  @override
  void initState() {
    super.initState();
    _userImageFuture = CacheManager.instance.getUserImage(widget.username);
  }

  @override
  void didUpdateWidget(AvatarAspect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.username != widget.username) {
      _userImageFuture = CacheManager.instance.getUserImage(widget.username);
    }
  }

  @override
  Widget build(BuildContext context) {
    final username = widget.username;
    final url = widget.url;
    final aspectRatio = widget.aspectRatio;
    final onTap = widget.onTap;
    final radius = widget.radius;
    final localFile = widget.localFile;
    final isNetworkImage = widget.isNetworkImage;
    final useUserImageOnError = widget.useUserImageOnError;
    final userRoundBorderforLoading = widget.userRoundBorderforLoading;
    final onLongPress = widget.onLongPress;
    if (username != null && url != null) {
      CacheManager.instance.setUserImage(username, url);
    }
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius ?? BorderRadius.circular(28),
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  onTap();
                },
          onLongPress: onLongPress,
          customBorder: RoundedRectangleBorder(
              borderRadius: radius ?? BorderRadius.circular(28)),
          child: localFile
              ? Image.file(
                  File(url!),
                  fit: BoxFit.cover,
                )
              : LayoutBuilder(builder: (context, constraints) {
                  final decodeWidth = decodeWidthFor(
                    context,
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                  );
                  return (username != null && url == null)
                      ? FutureBuilder<String?>(
                          future: _userImageFuture,
                          builder: (_, snapshot) {
                            if (snapshot.hasData) {
                              return cachedImage(radius, snapshot.data,
                                  decodeWidth: decodeWidth);
                            } else {
                              return url == null || !isNetworkImage
                                  ? userImage(radius, url,
                                      useUserImageOnError: useUserImageOnError,
                                      decodeWidth: decodeWidth)
                                  : cachedImage(radius, url,
                                      useUserImageOnError: useUserImageOnError,
                                      decodeWidth: decodeWidth);
                            }
                          })
                      : url == null || !isNetworkImage
                          ? userImage(radius, url,
                              useUserImageOnError: useUserImageOnError,
                              username: username,
                              decodeWidth: decodeWidth)
                          : cachedImage(
                              radius,
                              url,
                              useUserImageOnError: useUserImageOnError,
                              userRoundBorderforLoading:
                                  userRoundBorderforLoading,
                              decodeWidth: decodeWidth,
                            );
                }),
        ),
      ),
    );
  }
}

/// Shared Hero tag for the friends-list → MAL profile avatar flight.
String malAvatarHeroTag(String username) => 'mal-avatar-$username';

/// Circle MAL avatar: network picture clipped to a circle, person icon on
/// error (and when [url] is null/empty). While the picture loads the
/// placeholder is a plain [placeholderColor] circle (person icon by default,
/// the surface colour in the bottom pill, where a glyph flash reads as a
/// flicker on every rebuild); no fade-in, so a cached picture paints at once.
class MalCircleAvatar extends StatelessWidget {
  final String? url;
  final double size;
  final bool enableZoom;
  final Color? placeholderColor;
  const MalCircleAvatar(
      {super.key,
      required this.url,
      required this.size,
      this.enableZoom = false,
      this.placeholderColor});
  @override
  Widget build(BuildContext context) {
    final fallback = Center(child: Icon(Icons.person, size: size * 0.62));
    final placeholder = placeholderColor != null
        ? ColoredBox(color: placeholderColor!)
        : fallback;
    final pic = url;
    final avatar = SizedBox.square(
        dimension: size,
        child: ClipOval(
            child: (pic == null || pic.isEmpty)
                ? fallback
                : CachedNetworkImage(
                    imageUrl: pic,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                    // Bound decode to ~2x the shown size (was a flat 96,
                    // which full-res-decoded large avatars on hidpi).
                    memCacheWidth: (size * 2).clamp(96, 192).toInt(),
                    placeholder: (_, __) => placeholder,
                    errorWidget: (_, __, ___) => fallback,
                  )));
    if (!enableZoom || pic == null || pic.isEmpty) return avatar;
    return GestureDetector(
        onLongPress: () => zoomInImage(context, pic, true), child: avatar);
  }
}

Color randomColor(String username) {
  final cd = username.hashCode;
  return Color.fromARGB(255, cd % 150, cd % 125, cd % 100);
}

Widget userImage(BorderRadius? radius, String? url,
    {useUserImageOnError = true, String? username, int? decodeWidth}) {
  if (useUserImageOnError && username != null) {
    username = username.toLowerCase();
    username = username.substring(0, username.length > 2 ? 2 : 1);
    return Container(
      child: Center(
        child: AutoSizeText(
          username,
          maxLines: 1,
          minFontSize: 10,
          style: TextStyle(
            fontSize: 22,
            color: Colors.white,
          ),
        ),
      ),
      decoration: BoxDecoration(
        color: randomColor(username),
        shape: BoxShape.circle,
      ),
    );
  }
  return Container(
    child: Ink(
      decoration: BoxDecoration(
        borderRadius: radius ?? BorderRadius.circular(28),
        image: DecorationImage(
          fit: BoxFit.cover,
          image: ResizeImage.resizeIfNeeded(
            decodeWidth ?? fallbackDecodeWidth,
            null,
            AssetImage(
              url ??
                  (useUserImageOnError
                      ? "assets/images/user-unknown.jpg"
                      : "assets/images/error_image.png"),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget cachedImage(
  BorderRadius? radius,
  String? url, {
  useUserImageOnError = true,
  BoxFit? fit = BoxFit.cover,
  userRoundBorderforLoading = true,
  int? decodeWidth,
}) {
  return CachedNetworkImage(
    imageUrl: url ?? '',
    fadeInDuration: Duration.zero,
    placeholder: (context, url) => cardLoading(
        borderRadius:
            userRoundBorderforLoading ? BorderRadius.circular(32) : radius),
    errorWidget: (context, url, error) {
      return Container(
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: radius ?? BorderRadius.circular(28),
            image: DecorationImage(
              fit: fit,
              image: ResizeImage.resizeIfNeeded(
                decodeWidth ?? fallbackDecodeWidth,
                null,
                AssetImage(
                  (useUserImageOnError
                      ? "assets/images/user-unknown.jpg"
                      : "assets/images/anime-collage.jpg"),
                ),
              ),
            ),
          ),
        ),
      );
    },
    // A custom imageBuilder gets the unresized provider, so resize it here.
    imageBuilder: (context, imageProvider) => Ink(
      decoration: BoxDecoration(
          borderRadius: radius ?? BorderRadius.circular(28),
          image: DecorationImage(
            fit: fit,
            image: ResizeImage.resizeIfNeeded(decodeWidth, null, imageProvider),
          )),
    ),
  );
}
