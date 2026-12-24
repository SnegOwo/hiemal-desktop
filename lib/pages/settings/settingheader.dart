import 'dart:io';
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/widgets/background.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:flutter/material.dart';

class SettingsViewport extends StatelessWidget {
  const SettingsViewport({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDesktop = !kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    // Desktop-wide only (ResponsiveHelper ScreenSize.large, >=1200): 1000dp
    // tablets keep the frost surface.
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final desktopWide = isDesktop && wide;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Solid frost (+ grain) in both brightnesses: never a photo behind
        // the glass, so light mode gets no dark band. Glass off just drops
        // the blur layer and leaves the solid frost surface.
        RepaintBoundary(
          child: Background(context: context, forceFrost: !desktopWide),
        ),
        if (user.pref.glassEnabled)
          // The blur only frosts the static background, so keep it in its own
          // repaint boundary below the content: inside the scrolling child it
          // re-blurred the whole viewport every frame.
          RepaintBoundary(
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class SettingHeader extends StatelessWidget {
  const SettingHeader(this.label, {super.key, this.inset = 16});
  final String label;
  final double inset;

  @override
  Widget build(BuildContext context) {
    // Expanded section headers step down to 13sp w600; phone keeps 17/w700.
    final expanded = MediaQuery.sizeOf(context).width >= 840;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(inset, 12, 0, 10),
      child: Text(label, style: TextStyle(fontFamily: 'Geist',
          fontSize: expanded ? 13 : 17,
          fontWeight: expanded ? FontWeight.w600 : FontWeight.w700,
          letterSpacing: .2,
          color: HiemalPalette.of(context).flurry)),
    );
  }
}

class SettingsSliverHeader extends StatelessWidget {
  final VoidCallback? onPressed;
  final String? title;
  final PreferredSizeWidget? bottom;
  final bool showBackButton;
  const SettingsSliverHeader({
    Key? key,
    this.title,
    this.showBackButton = true,
    this.bottom,
    this.onPressed,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Two-pane (>=840dp): left-aligned title, no leading back button —
    // the sidebar is the navigation. Below that, centered with back.
    final expanded = MediaQuery.sizeOf(context).width >= 840;
    // The opaque band has to go on the wide desktop layout so the animated
    // background shows, but a phone-width window on a desktop host still
    // scrolls tiles under the title row and needs it.
    final isDesktop = !kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    // Desktop-wide only (ResponsiveHelper ScreenSize.large, >=1200): 1000dp
    // tablets keep the frost bands.
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final desktopWide = isDesktop && wide;
    return WillPopWidget(
      onWillPop: () async {
        if (onPressed != null) {
          onPressed!();
        }
        return true;
      },
      child: SliverAppBar(
        automaticallyImplyLeading:
            showBackButton && !expanded && !ShellScope.of(context),
        pinned: true,
        // Static pinned (no expandedHeight/collapse), like the other
        // tabs. Backdrop spans the FULL pinned bar height and ends flush
        // with the first content sliver (no seam, no dead gap).
        // Title lives in the toolbar slot, NOT FlexibleSpaceBar.title:
        // that title is anchored 16dp above the bar's bottom edge, i.e.
        // inside the bottom fade strip, and AppBar paints `bottom`
        // AFTER the flexible space, so the frost fade painted over the
        // glyphs below the toolbar bottom (only the strip above it was
        // visible on device). The toolbar slot ends at the toolbar
        // bottom, above the fade, so no glyph can be covered by it.
        title: Text(
          title ?? '',
          textAlign: expanded ? TextAlign.start : TextAlign.center,
          style: TextStyle(fontFamily: 'Geist', fontSize: 22,
              fontWeight: FontWeight.w700, color: HiemalPalette.of(context).glacier),
        ),
        centerTitle: !expanded,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: desktopWide
            ? bottom
            : bottom == null
                ? HiemalFadeStrip.bottomFade()
                : PreferredSize(
                    preferredSize: Size(double.infinity,
                        bottom!.preferredSize.height +
                            HiemalFadeStrip.defaultTail),
                    child: HiemalFadeStrip(
                      pinned: true,
                      edgeFade: false,
                      child: SizedBox(
                          height: bottom!.preferredSize.height, child: bottom!),
                    ),
                  ),
        flexibleSpace: FlexibleSpaceBar(
          background: Stack(children: [
            if (!desktopWide)
              HiemalTitleRowBackdrop(
                height: MediaQuery.paddingOf(context).top +
                    kToolbarHeight +
                    (bottom == null
                        ? HiemalFadeStrip.defaultTail
                        : bottom!.preferredSize.height +
                            HiemalFadeStrip.defaultTail),
              ),
          ]),
        ),
      ),
    );
  }
}
