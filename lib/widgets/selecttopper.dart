import 'dart:ui' show ImageFilter;

import 'package:hiemal/constant.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

import '../main.dart';

Widget _fadeTransition(Widget child, Animation<double> anim) {
  return FadeTransition(
    opacity: Tween<double>(begin: 0, end: 1).animate(anim),
    child: child,
  );
}

Widget _slideTransition(Widget child, Animation<double> anim) {
  return SlideTransition(
    position: Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(anim),
    child: child,
  );
}

Widget _scaleTransition(Widget child, Animation<double> anim) {
  return ScaleTransition(
    // opacity: ,
    scale: Tween<double>(begin: 0, end: 1).animate(anim),
    child: child,
  );
}

/// Sheet entrance: scales .96→1 on [HiemalMotion.sheetSpring] about the
/// top edge; reduced motion renders the child unchanged (route fade only).
class _SheetEntrance extends StatefulWidget {
  const _SheetEntrance({required this.child});
  final Widget child;
  @override
  State<_SheetEntrance> createState() => _SheetEntranceState();
}

class _SheetEntranceState extends State<_SheetEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController.unbounded(vsync: this, value: 0.96);

  @override
  void initState() {
    super.initState();
    _controller.animateWith(SpringSimulation(
      HiemalMotion.sheetSpring,
      0.96,
      1,
      0,
    ));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (HiemalMotion.reduceMotion(context)) return widget.child;
    return ScaleTransition(
      scale: _controller,
      alignment: Alignment.topCenter,
      child: widget.child,
    );
  }
}

void showTopSheet({required BuildContext context, required Widget child}) {
  showGeneralDialog(
    barrierLabel: "Barrier",
    barrierDismissible: true,
    context: context,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, __, ___) {
      final glass = user.pref.glassEnabled;
      final surface = Theme.of(context).colorScheme.surfaceContainerHigh;
      return Align(
        alignment: Alignment.topCenter,
        child: _SheetEntrance(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(HiemalShape.radiusCard),
            child: Stack(
              children: [
                if (glass)
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                Card(
                  color: glass ? surface.withValues(alpha: .92) : null,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      return (_fadeTransition(child, anim));
    },
  );
}

class SelectTopper extends StatefulWidget {
  final List<String> options;
  final List<String>? displayValues;
  final String? selectedOption;
  final Function(String)? onChanged;
  final String? popupText;
  const SelectTopper({
    Key? key,
    required this.options,
    this.displayValues,
    this.selectedOption,
    this.onChanged,
    this.popupText,
  }) : super(key: key);

  @override
  _SelectTopperState createState() => _SelectTopperState();
}

class _SelectTopperState extends State<SelectTopper> {
  String? option;

  @override
  void initState() {
    super.initState();
    option = widget.selectedOption;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        if (widget.popupText != null)
          Padding(
            padding: EdgeInsets.only(top: 30),
            child:
                title(widget.popupText, align: TextAlign.center, fontSize: 22),
          ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 30, horizontal: 15),
          child: Wrap(
            alignment: WrapAlignment.center,
            children: widget.options.asMap().entries.map((e) {
              String displayText = widget.displayValues == null
                  ? widget.options.elementAt(e.key)
                  : widget.displayValues!.elementAt(e.key);
              bool isSelected = (option != null &&
                  option!.equals(widget.options.elementAt(e.key)));
              return Padding(
                padding: const EdgeInsets.all(4.0),
                child: ShadowButton(
                  onPressed: () {
                    widget.onChanged!(widget.options.elementAt(e.key));
                    option = widget.options.elementAt(e.key);
                    Navigator.pop(context);
                  },
                  elevation: isSelected ? null : 0.0,
                  backgroundColor: isSelected ? null : Colors.transparent,
                  child: Text(
                    displayText,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.color
                            ?.withOpacity(isSelected ? 1.0 : 0.5)),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
