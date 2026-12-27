import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// The one fade treatment for every horizontal tab/chip strip.
///
/// Pinned strips sit over scrolling content: a vertical frost→transparent
/// gradient stays opaque behind the strip itself and fades through the
/// [tail] below it, so content dissolves under the strip instead of being
/// cut by a solid bar. The gradient layer is IgnorePointer and the empty
/// tail has no hit target, so touches reach the content beneath the fade.
/// Horizontally scrollable strips additionally fade [fade] dp at the
/// left/right edges via a [ShaderMask], so chips dissolve at the edges
/// instead of clipping hard. Frost comes from the palette, so light mode
/// fades white→transparent, never hardcoded black.
///
/// Pinned top/tab bars must NOT ghost-fade horizontally: use
/// [HiemalFadeStrip.pinnedBar] (or `pinned: true, edgeFade: false,
/// fullWidthBehindTitle: true`), which keeps frost solid edge-to-edge
/// behind the strip and only fades vertically below it. The profile tab
/// strip is the one exemption and keeps its own treatment.
class HiemalFadeStrip extends StatelessWidget {
  const HiemalFadeStrip({
    super.key,
    required this.child,
    this.pinned = false,
    this.fadeBelowOnly = false,
    this.edgeFade = true,
    this.fullWidthBehindTitle = false,
    this.tail = defaultTail,
    this.fade = defaultFade,
    this.solidToBottom = false,
  });

  /// Pinned-bar variant: frost opaque full-width behind the strip/title
  /// row (no artwork showing through), no horizontal edge fade, and only
  /// the vertical frost→transparent tail below the bar.
  const HiemalFadeStrip.pinnedBar({
    super.key,
    required this.child,
    this.tail = defaultTail,
    this.solidToBottom = false,
  })  : pinned = true,
        fadeBelowOnly = false,
        edgeFade = false,
        fullWidthBehindTitle = true,
        fade = defaultFade;

  final Widget child;

  /// Vertical frost→transparent background with a [tail] below the strip.
  final bool pinned;

  /// Clear-bar variant (Explore top bar): no fill behind the strip itself,
  /// so the page background (starry texture, image) shows through; frost
  /// only ramps up just below the strip's last element and fades out over
  /// the [tail], dissolving scrolled content without a solid band.
  final bool fadeBelowOnly;

  /// Horizontal edge fades for scrollable strips.
  final bool edgeFade;

  /// Frost stays solid edge-to-edge behind the title/strip row: the
  /// clear-bar variant ([fadeBelowOnly]) is overridden and the backing
  /// gradient paints full width. Pinned bars set this (see [pinnedBar]);
  /// pair with a [HiemalTitleRowBackdrop] in the app bar's flexible space
  /// so the toolbar row itself is covered too.
  final bool fullWidthBehindTitle;
  final double tail;
  final double fade;

  /// Keep frost opaque edge-to-edge down to the strip's bottom edge instead
  /// of fading out inside [tail]. Use when a [HiemalBelowBarFade] continues
  /// the fade below the bar: its first pixel is opaque frost, so a strip that
  /// already faded to transparent there would jump 0 → 1 alpha at the shared
  /// edge, drawing a hard frost line across whatever scrolls past it.
  final bool solidToBottom;

  static const double defaultTail = 36;
  static const double defaultFade = 24;

  /// Shorter tail for the profile tab strip: its hosts also overlay a
  /// below-bar fade over a separate body viewport, so the in-strip tail
  /// and the overlay stack. 20dp each keeps the wash over scrolled
  /// content at 20dp (40dp stacked) instead of 36+36.
  static const double profileTail = 20;

  /// Frost opaque through the strip, transparent at the bottom of the tail.
  /// [opaqueFraction] is where the fade starts (strip height / total height).
  static LinearGradient pinnedGradient(Color frost,
          {double opaqueFraction = 0.65}) =>
      LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [frost, frost, frost.withValues(alpha: 0)],
        stops: [0, opaqueFraction.clamp(0.0, 1.0), 1],
      );

  /// Transparent through the strip, frost just below it, transparent again
  /// at the tail's end: content dissolves under a clear bar.
  static LinearGradient belowBarGradient(Color frost,
      {double opaqueFraction = 0.65}) {
    final clear = frost.withValues(alpha: 0);
    final peak = (opaqueFraction + 0.06).clamp(0.2, 0.85);
    final ramp = (peak - 0.18).clamp(0.0, peak);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [clear, clear, frost, clear],
      stops: [0, ramp, peak, 1],
    );
  }

  /// Tail-only strip for pinned toolbar-only bars (no tab/chip row): the
  /// whole fade sits below the toolbar. Use as a SliverAppBar `bottom`
  /// with a transparent app-bar background.
  static PreferredSize bottomFade() => PreferredSize(
        preferredSize: Size(double.infinity, defaultTail),
        child: HiemalFadeStrip(
          pinned: true,
          edgeFade: false,
          // Full-width child: the pinned Stack sizes to its
          // non-positioned child, so a shrink child collapses the
          // strip (and its gradient) to zero width — the fade would
          // paint nothing over scrolling content.
          child: SizedBox(width: double.infinity, height: 0),
        ),
      );

  @override
  Widget build(BuildContext context) {
    Widget result = child;
    // Only the strip's own ends fade. The backing stays whole, or whatever
    // scrolls past shows through at the sides.
    if (edgeFade) {
      result = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) {
          final f = rect.width > 0 ? (fade / rect.width).clamp(0.0, 0.45) : 0.0;
          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: const [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0, f, 1 - f, 1],
          ).createShader(rect);
        },
        child: result,
      );
    }
    if (pinned) {
      final strip = result;
      final frost = HiemalPalette.of(context).frost;
      result = LayoutBuilder(
        builder: (context, constraints) {
          final h = constraints.maxHeight;
          final opaque = solidToBottom
              ? 1.0
              : (h.isFinite && h > tail)
                  ? (h - tail) / h
                  : 0.65;
          final gradient = fadeBelowOnly && !fullWidthBehindTitle
              ? belowBarGradient(frost, opaqueFraction: opaque)
              : pinnedGradient(frost, opaqueFraction: opaque);
          return Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: gradient),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: tail),
                child: strip,
              ),
            ],
          );
        },
      );
    }
    return result;
  }
}

/// Solid frost band covering a pinned bar's toolbar/title row edge-to-edge,
/// so no artwork shows through behind the title. Stack-only (it returns a
/// [Positioned]): place it in the `SliverAppBar` flexible-space background
/// Stack, after the artwork and before nothing else — the title paints
/// above the flexible space. With [collapseDriven] its opacity tracks the
/// collapse fraction (0 expanded → 1 at the collapsed extent, exactly when
/// the collapsed title appears); otherwise it is statically [opacity],
/// for bars that are always pinned.
class HiemalTitleRowBackdrop extends StatelessWidget {
  const HiemalTitleRowBackdrop({
    super.key,
    required this.height,
    this.opacity = 1,
    this.collapseDriven = false,
  });

  /// Band height: status-bar inset + toolbar height, or the full static
  /// bar height (inset + toolbar + bottom strip) when the band must also
  /// make the bar's bottom edge opaque frost, matching the first pixel
  /// of a [HiemalBelowBarFade] placed flush there (zero seam).
  final double height;
  final double opacity;
  final bool collapseDriven;

  @override
  Widget build(BuildContext context) {
    var o = opacity.clamp(0.0, 1.0);
    if (collapseDriven) {
      final bar =
          context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
      if (bar != null) {
        o = bar.maxExtent > bar.minExtent
            ? ((bar.maxExtent - bar.currentExtent) /
                    (bar.maxExtent - bar.minExtent))
                .clamp(0.0, 1.0)
            : 1.0;
      }
    }
    final frost = HiemalPalette.of(context).frost;
    final softEdge = (1 - o) * HiemalFadeStrip.defaultTail;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(
        child: Opacity(
          opacity: o,
          // While the band is still translucent its bottom edge is a straight
          // line over the artwork behind it; soften that edge by exactly the
          // opacity it lacks, so it vanishes as the band goes solid. At full
          // opacity the fade is zero wide and the band stays flush solid.
          child: softEdge <= 0.5 || height <= softEdge
              ? ColoredBox(color: frost)
              : DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [frost, frost, frost.withValues(alpha: 0)],
                      stops: [0, 1 - softEdge / height, 1],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Frost→transparent overlay that must sit in a Stack DIRECTLY OVER the
/// scrolling body, starting at [top] (the pinned bar's bottom edge,
/// including its fade tail): hosts whose body is a separate viewport
/// (NestedScrollView bodies, SliverFillRemaining PageViews) clip their
/// content at the bar's bottom, so the in-strip tail only paints over
/// the page background there and content is sliced at the clip edge.
/// This overlay repeats the fade over the first [height] dp of body
/// content, so it dissolves to frost under the bar instead. IgnorePointer:
/// touches and scrolls pass through to the body beneath.
///
/// [top] must be flush with the bar's real bottom at EVERY scroll offset
/// and its first pixel (opaque frost) must match the bar background
/// there — a static pinned bar (no floating/expanded shrink; a
/// pinned+floating bar with a bottom collapses its toolbar to 0) plus a
/// full-height [HiemalTitleRowBackdrop] gives both. A [top] even a few
/// dp inside the body puts the opaque edge mid-content: a straight line
/// slicing whatever scrolls under it.
///
/// [overlap] paints that same opaque frost a few dp ABOVE [top], over the
/// bar's bottom edge (invisible there: opaque on opaque). Without it, a
/// fractional-pixel bar bottom (non-integer inset × device pixel ratio)
/// anti-aliases both layers against the page behind them and leaves a
/// bright slit row at the joint while content scrolls past. The widget's
/// own rect still starts exactly at [top]; only the paint overflows up.
class HiemalBelowBarFade extends StatelessWidget {
  const HiemalBelowBarFade({
    super.key,
    required this.top,
    this.height = HiemalFadeStrip.defaultTail,
    this.overlap = 0,
  });

  /// Distance from the Stack's top to the pinned bar's bottom edge.
  final double top;

  /// Fade extent over the body; hosts whose strip already renders a tail
  /// pass a shorter height (e.g. [HiemalFadeStrip.profileTail]).
  final double height;

  /// How far the opaque head of the fade paints above [top], over the
  /// bar's bottom edge. 0 (default) keeps the paint flush at [top].
  final double overlap;

  @override
  Widget build(BuildContext context) {
    final frost = HiemalPalette.of(context).frost;
    final paintedHeight = height + overlap;
    Widget painted = SizedBox(
      height: paintedHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: HiemalFadeStrip.pinnedGradient(
            frost,
            opaqueFraction:
                paintedHeight > 0 ? overlap / paintedHeight : 0,
          ),
        ),
      ),
    );
    if (overlap > 0) {
      painted = OverflowBox(
        minHeight: paintedHeight,
        maxHeight: paintedHeight,
        alignment: Alignment.bottomCenter,
        child: painted,
      );
    }
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(child: painted),
    );
  }
}
