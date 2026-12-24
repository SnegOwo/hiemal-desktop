import 'package:flutter/material.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';

class SliverWrapper extends StatelessWidget {
  final Widget child;
  const SliverWrapper(this.child, {Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SliverList(
      delegate: SliverChildListDelegate([child]),
    );
  }
}

class SliverListWrapper extends StatelessWidget {
  final List<Widget> children;
  const SliverListWrapper(this.children, {Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SliverList(
      delegate: SliverChildListDelegate(children),
    );
  }
}

class CustomScrollWrapper extends StatelessWidget {
  final List<Widget> slivers;
  final bool shrink;
  final Axis scrollDirection;
  const CustomScrollWrapper(this.slivers,
      {Key? key, this.shrink = false, this.scrollDirection = Axis.vertical})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      shrinkWrap: shrink,
      physics: shrink ? const NeverScrollableScrollPhysics() : null,
      slivers: slivers,
      scrollDirection: scrollDirection,
    );
  }
}

class SliverAppBarWrapper extends StatelessWidget {
  final Color? backgroundColor;
  final Color? afterScrollBgColor;
  final double expandedHeight;
  final Widget? flexSpace;
  final PreferredSizeWidget? bottom;
  final Widget? title;
  final Widget? Function()? onScrollTitle;
  final bool implyLeading;
  final List<Widget>? actions;
  final double? toolbarHeight;
  final bool snap;
  const SliverAppBarWrapper({
    Key? key,
    this.backgroundColor,
    this.afterScrollBgColor,
    this.expandedHeight = 0,
    this.flexSpace,
    this.implyLeading = true,
    this.bottom,
    this.title,
    this.snap = false,
    this.toolbarHeight,
    this.actions,
    this.onScrollTitle,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return appbar;
  }

  SliverLayoutBuilder get appbar {
    // Pinned bottom strip fades into a tail below it; callers keep the
    // app-bar background transparent so the fade is not painted over.
    final fadedBottom = bottom == null
        ? null
        : PreferredSize(
            preferredSize: Size(double.infinity,
                bottom!.preferredSize.height + HiemalFadeStrip.defaultTail),
            // Genuinely pinned (seasonal/related bars): frost solid full
            // width behind the strip, no L/R edge fade, tail below only.
            child: HiemalFadeStrip.pinnedBar(
              child: SizedBox(
                  height: bottom!.preferredSize.height, child: bottom!),
            ),
          );
    return SliverLayoutBuilder(
      builder: (p0, c) => SliverAppBar(
        automaticallyImplyLeading: implyLeading && !ShellScope.of(p0),
        pinned: true,
        floating: true,
        snap: snap,
        title: onScrollTitle != null ? (c.scrollOffset > 0 ? onScrollTitle!() : null) : title,
        actions: actions,
        backgroundColor: afterScrollBgColor == null
            ? backgroundColor
            : (c.scrollOffset > 0 ? backgroundColor : afterScrollBgColor),
        toolbarHeight: toolbarHeight ?? kToolbarHeight,
        expandedHeight: expandedHeight,
        flexibleSpace: flexSpace != null
            ? FlexibleSpaceBar(
                collapseMode: CollapseMode.pin,
                background: flexSpace,
              )
            : null,
        bottom: fadedBottom,
      ),
    );
  }
}
