import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/image_decode.dart';

/// The bare "hi" glyph in ink. The asset is a white glyph on opaque black, so
/// black is keyed to transparency through the red channel, then tinted.
class HiemalLogo extends StatelessWidget {
  const HiemalLogo({super.key, this.size = 24});

  final double size;

  static const _cutout = ColorFilter.matrix([
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    1, 0, 0, 0, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    // The glyph is 44.6% of the square's height and sits slightly high, so
    // the square is scaled up and its margin cropped away.
    final side = size / 0.446;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: OverflowBox(
          minWidth: side,
          maxWidth: side,
          minHeight: side,
          maxHeight: side,
          alignment: const Alignment(0, -0.03),
          child: ColorFiltered(
            colorFilter:
                ColorFilter.mode(HiemalPalette.of(context).ice, BlendMode.srcIn),
            child: ColorFiltered(
              colorFilter: _cutout,
              child: Image(
                  image: appLogoImage,
                  width: side,
                  height: side,
                  fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    );
  }
}