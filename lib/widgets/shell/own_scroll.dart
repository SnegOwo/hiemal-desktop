import 'package:flutter/material.dart';

/// Gives [child]'s list its own scroll controller. Panes shown side by side
/// would otherwise all take the window's one controller and fight over it.
class OwnScroll extends StatefulWidget {
  const OwnScroll({super.key, required this.child});
  final Widget child;

  @override
  State<OwnScroll> createState() => _OwnScrollState();
}

class _OwnScrollState extends State<OwnScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PrimaryScrollController(
        controller: _controller,
        automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
        child: widget.child,
      );
}