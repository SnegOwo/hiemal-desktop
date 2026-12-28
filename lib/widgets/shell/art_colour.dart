import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// The colour a picture is mostly about, dark enough for white words on it.
/// [rgba] is raw pixels. Grey when the picture has no colour to speak of.
Color colourOf(Uint8List rgba) {
  const grey = Color(0xFF242424);
  const bins = 18;
  final weight = List.filled(bins, 0.0);
  final hue = List.filled(bins, 0.0);
  final saturation = List.filled(bins, 0.0);
  var all = 0.0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final pixel = HSVColor.fromColor(
        Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]));
    all++;
    // Ink, paper and skin say little about a poster.
    var loud = pixel.saturation * pixel.value;
    if (loud < .2) continue;
    // Dark orange is brown. Any other colour in there suits a field better.
    if (pixel.hue > 14 && pixel.hue < 75) loud *= .3;
    final bin = (pixel.hue / 360 * bins).floor() % bins;
    weight[bin] += loud;
    hue[bin] += loud * pixel.hue;
    saturation[bin] += loud * pixel.saturation;
  }
  var best = 0;
  for (var i = 1; i < bins; i++) {
    if (weight[i] > weight[best]) best = i;
  }
  if (all == 0 || weight[best] / all < .02) return grey;
  return HSLColor.fromAHSL(1, (hue[best] / weight[best]) % 360,
          (saturation[best] / weight[best] * .62).clamp(.22, .5), .235)
      .toColor();
}

/// A plain field in the colour of [url]'s picture. No blur, no fade.
class ArtColour extends StatefulWidget {
  const ArtColour({super.key, required this.url});
  final String? url;

  @override
  State<ArtColour> createState() => _ArtColourState();
}

class _ArtColourState extends State<ArtColour> {
  static final Map<String, Color> _known = {};
  static const _unknown = Color(0xFF1C1C1C);

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(ArtColour old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _look();
  }

  void _look() {
    final url = widget.url;
    if (url == null || url.isEmpty || _known.containsKey(url)) return;
    final stream = ResizeImage(CachedNetworkImageProvider(url), width: 32)
        .resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) async {
      stream.removeListener(listener);
      final bytes =
          await info.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      info.dispose();
      if (bytes == null) return;
      _known[url] = colourOf(bytes.buffer.asUint8List());
      if (mounted) setState(() {});
    }, onError: (_, __) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: HiemalMotion.reduceMotion(context)
            ? Duration.zero
            : HiemalMotion.large,
        color: _known[widget.url] ?? _unknown,
      );
}
