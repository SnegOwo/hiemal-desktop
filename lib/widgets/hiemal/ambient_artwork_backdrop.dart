import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/image_decode.dart';

/// Artwork-derived ambient wash: a heavily blurred copy of [url] filling
/// the available box, with a frost overlay so text over it stays readable.
///
/// Only a static raster is blurred (sigma [blurSigma]) and cached in a
/// [RepaintBoundary], like `FrostCollapseArtwork`. There is no live
/// full-screen `BackdropFilter` and no perpetual drift animation: the
/// layer sits still at the midpoint of its former scale range so the
/// window does not repaint at 60fps while idle.
///
/// Fallback, mirroring `Background.forceFrost`: a null/empty [url], a
/// failed image, or a caller passing `enabled: false` (background pref
/// off) paints solid frost instead.
class AmbientArtworkBackdrop extends StatelessWidget {
  const AmbientArtworkBackdrop({
    super.key,
    required this.url,
    this.enabled = true,
  });

  final String? url;

  /// Background-pref gate from the caller, shown as solid frost when false.
  final bool enabled;

  static const double blurSigma = 28;

  static const double scaleMin = 1.06;
  static const double scaleMax = 1.10;

  bool get _hasArtwork => enabled && url != null && url!.isNotEmpty;

  Widget _frostFallback(HiemalPalette palette) => RepaintBoundary(
        child: ColoredBox(color: palette.frost),
      );

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    if (!_hasArtwork) return _frostFallback(palette);
    final imageUrl = url!;
    final overlayAlpha =
        Theme.of(context).brightness == Brightness.dark ? 0.60 : 0.75;
    // Cost: one pane-width decode plus a sigma-28 raster cached in a RepaintBoundary; the static scale only transforms that layer, never re-blurs.
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : MediaQuery.sizeOf(context).width;
            final height = constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : width;
            // decodeWidthFor buckets in 64px steps, Background in 256px
            // screen steps, so the pane copy is one extra decode (bounded
            // by pane width, clamped to 2048px by the helper).
            final blurred = RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: blurSigma,
                      sigmaY: blurSigma,
                    ),
                    child: CachedNetworkImage(
                      imageUrl: imageUrl,
                      memCacheWidth: decodeWidthFor(context,
                          width: width, height: height),
                      fit: BoxFit.cover,
                      fadeInDuration: Duration.zero,
                      fadeOutDuration: Duration.zero,
                      placeholder: (_, __) =>
                          ColoredBox(color: palette.frost),
                      errorWidget: (_, __, ___) =>
                          ColoredBox(color: palette.frost),
                    ),
                  ),
                  ColoredBox(
                    color: palette.frost.withValues(alpha: overlayAlpha),
                  ),
                ],
              ),
            );
            return ClipRect(
              child: Transform.scale(
                scale: (scaleMin + scaleMax) / 2,
                child: blurred,
              ),
            );
          },
        ),
      ),
    );
  }
}
