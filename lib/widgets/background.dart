import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/theme/theme.dart';
import 'package:flutter/material.dart';

import 'fadingeffect.dart';

class Background extends StatelessWidget {
  final BuildContext context;
  final String? url;
  final double? height;
  final double? width;
  final bool isNetworkImage;
  final bool showLocalFile;
  final bool forceBg;
  final Color? bgColor;

  /// Solid palette frost canvas (+ grain), ignoring every image source.
  /// Settings surfaces use this so light mode never shows a dark photo.
  final bool forceFrost;
  const Background({
    required this.context,
    this.url,
    this.height,
    this.showLocalFile = false,
    this.forceBg = false,
    this.forceFrost = false,
    this.bgColor,
    this.isNetworkImage = true,
    this.width = double.infinity,
  });
  /// Width to decode the image at, in whole 256 px steps so resizing the
  /// window does not decode it again for every pixel of change.
  int get _decodeWidth {
    final screen = MediaQuery.sizeOf(context);
    final boxWidth = (width != null && width!.isFinite) ? width! : screen.width;
    final boxHeight = showLocalFile ? 0.0 : (height ?? screen.height / 1.9);
    final pixels = max(boxWidth, boxHeight * 1.5) *
        MediaQuery.devicePixelRatioOf(context);
    return ((pixels / 256).ceil() * 256).clamp(256, 2048).toInt();
  }

  @override
  Widget build(BuildContext c) {
    final decodeWidth = _decodeWidth;
    final frost = HiemalPalette.of(context).frost;
    final grain = user.pref.grainEnabled
        ? _GrainPainter(Theme.of(context).colorScheme.onSurface)
        : null;
    final baseColor = bgColor ?? Theme.of(context).scaffoldBackgroundColor;
    // No-image base only: on desktop, transparent (unless caller passed an
    // explicit bgColor) so AmbientBackground shows through. The image and
    // forceFrost paths are unchanged.
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: forceFrost
              ? RepaintBoundary(
                  child: CustomPaint(
                    isComplex: grain != null,
                    willChange: false,
                    foregroundPainter: grain,
                    child: Container(color: frost),
                  ),
                )
              : (user.pref.showBg || forceBg || showLocalFile)
                  ? Stack(
                      children: [
                        Container(
                            color: isDesktop &&
                                    bgColor == null &&
                                    url == null &&
                                    !showLocalFile
                                ? Colors.transparent
                                : baseColor),
                        Container(
                          width: width,
                          height: showLocalFile
                              ? null
                              : (height ??
                                  MediaQuery.of(context).size.height / 1.9),
                          child: CustomPaint(
                            foregroundPainter: FadingEffect(
                              color: baseColor,
                              start: 200,
                              end: 255,
                            ),
                            child: showLocalFile
                                ? Image.file(
                                    File(url!),
                                    fit: BoxFit.cover,
                                    cacheWidth: decodeWidth,
                                    errorBuilder: (_, __, ___) =>
                                        const SizedBox.shrink(),
                                  )
                                : url == null || !isNetworkImage
                                    ? Image.asset(
                                        url ??
                                            backgroundMap[
                                                user.theme.background] ??
                                            "assets/images/fall.jpg",
                                        fit: BoxFit.cover,
                                        cacheWidth: decodeWidth,
                                      )
                                    : CachedNetworkImage(
                                        imageUrl: url!,
                                        fit: BoxFit.cover,
                                        memCacheWidth: decodeWidth,
                                      ),
                          ),
                        ),
                        // Custom image sits dimmed behind the canvas so
                        // text over it stays readable in both brightnesses.
                        if (showLocalFile)
                          Positioned.fill(
                            child: Container(
                              color: frost.withValues(alpha: .72),
                            ),
                          ),
                      ],
                    )
                  : RepaintBoundary(
                      child: CustomPaint(
                        isComplex: grain != null,
                        willChange: false,
                        foregroundPainter: grain,
                        child: Container(
                            color: isDesktop && bgColor == null
                                ? Colors.transparent
                                : baseColor),
                      ),
                    ),
        ),
      ],
    );
  }
}

/// Very subtle ordered-dither vignette plus sparse flecks, so the flat black
/// background has some texture without becoming a gradient.
class _GrainPainter extends CustomPainter {
  final Color color;
  _GrainPainter(this.color);

  static const _bayer = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
  ];

  static const double _bucket = 32;
  static ui.Image? _cachedImage;
  static Size? _cachedSize;
  static Color? _cachedColor;

  Size? _paintedSize;

  static Size _bucketSizeFor(Size size) => Size(
        (size.width / _bucket).ceil() * _bucket,
        (size.height / _bucket).ceil() * _bucket,
      );

  ui.Picture _pictureFor(Size size) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint();

    // faint dot grid, the brand's snowfield at rest
    const spacing = 26.0;
    final dotPaint = Paint()..color = color.withValues(alpha: 0.02);
    for (double y = spacing / 2; y < size.height; y += spacing) {
      for (double x = spacing / 2; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), 0.9, dotPaint);
      }
    }

    const cell = 4.0;
    final cols = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        final dx = (col * cell - size.width / 2).abs() / (size.width / 2);
        final dy = (row * cell - size.height / 2).abs() / (size.height / 2);
        final edge = max(dx, dy);
        final intensity = (edge - 0.6).clamp(0.0, 1.0) * 0.2;
        final threshold = (_bayer[row % 4][col % 4] + 0.5) / 16;
        if (intensity > threshold) {
          paint.color = color.withValues(alpha: 0.015);
          canvas.drawRect(
              Rect.fromLTWH(col * cell, row * cell, cell, cell), paint);
        }
      }
    }
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _paintedSize = size;
    final bucketSize = _bucketSizeFor(size);
    var image = _cachedImage;
    if (image == null || _cachedSize != bucketSize || _cachedColor != color) {
      final picture = _pictureFor(bucketSize);
      final next = picture.toImageSync(
        bucketSize.width.toInt(),
        bucketSize.height.toInt(),
      );
      picture.dispose();
      final old = _cachedImage;
      _cachedImage = next;
      _cachedSize = bucketSize;
      _cachedColor = color;
      old?.dispose();
      image = next;
    }
    canvas.drawImageRect(
      image,
      Offset.zero & bucketSize,
      Offset.zero & size,
      Paint(),
    );
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate._paintedSize != _paintedSize;
}
