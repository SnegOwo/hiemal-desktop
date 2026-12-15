import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:flutter/material.dart';

class PlainButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPressed;
  final Color? overlayColor;
  final Color? buttonColor;
  final EdgeInsets? padding;
  final ShapeBorder? shape;
  final AlignmentGeometry? alignment;

  const PlainButton({
    Key? key,
    this.onPressed,
    this.overlayColor,
    this.buttonColor,
    this.padding,
    this.shape,
    this.onLongPressed,
    required this.child,
    this.alignment,
  }) : super(key: key);
  @override
  Widget build(BuildContext context) {
    return HiemalPressScale(
      child: HiemalHover(
        enabled: onPressed != null,
        child: TextButton(
          onPressed: onPressed == null
              ? null
              : () {
                  HiemalHaptics.tap();
                  onPressed!();
                },
          onLongPress: onLongPressed,
          child: child,
          style: ButtonStyle(
            alignment: alignment,
            padding: MaterialStateProperty.all(
              padding ?? EdgeInsets.symmetric(horizontal: 30, vertical: 4),
            ),
            backgroundColor: MaterialStateProperty.all(
              (onPressed == null && buttonColor != null)
                  ? buttonColor?.withOpacity(.5)
                  : buttonColor,
            ),
            overlayColor: MaterialStateProperty.all(overlayColor),
            shape: MaterialStateProperty.all(shape as OutlinedBorder?),
          ),
        ),
      ),
    );
  }
}

class BorderButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final Color? overlayColor;
  final Color? borderColor;
  final Color? buttonColor;
  final BorderSide? borderSide;
  final EdgeInsets? padding;
  final double borderRadius;
  final double borderWidth;

  const BorderButton({
    Key? key,
    @required this.onPressed,
    required this.child,
    this.overlayColor,
    this.borderSide,
    this.buttonColor,
    this.padding,
    this.borderWidth = 2.0,
    this.borderRadius = HiemalShape.radiusTile,
    this.borderColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    BorderSide _borderSide;
    if (borderColor != null) {
      _borderSide = BorderSide(color: borderColor!, width: borderWidth);
    } else {
      _borderSide = BorderSide.none;
    }
    return PlainButton(
      child: child,
      buttonColor: buttonColor,
      onPressed: onPressed,
      overlayColor: overlayColor,
      padding: padding,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        side: borderSide ?? _borderSide,
      ),
    );
  }
}

class ShadowButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final FocusNode? focusNode;
  final bool autofocus;
  final Clip? clipBehavior;
  final Widget child;
  final OutlinedBorder? shape;
  final Color? backgroundColor;
  final Color? overlayColor;
  final EdgeInsets? padding;
  final double? elevation;
  final bool disabled;
  final Color? disabledColor;

  ShadowButton(
      {Key? key,
      @required this.onPressed,
      this.onLongPress,
      this.focusNode,
      this.autofocus = false,
      this.shape,
      this.elevation,
      this.disabled = false,
      this.backgroundColor,
      this.overlayColor,
      this.disabledColor,
      this.clipBehavior = Clip.none,
      this.padding,
      required this.child})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return HiemalPressScale(
      child: HiemalHover(
        enabled: !disabled && onPressed != null,
        child: ElevatedButton(
          onPressed: disabled
              ? () {}
              : onPressed == null
                  ? null
                  : () {
                      HiemalHaptics.tap();
                      onPressed!();
                    },
          onLongPress: onLongPress,
          clipBehavior: clipBehavior ?? Clip.none,
          autofocus: autofocus,
          focusNode: focusNode,
          style: ButtonStyle(
            elevation: const WidgetStatePropertyAll(0),
            padding: MaterialStateProperty.all(padding),
            backgroundColor: MaterialStateProperty.all(
              disabled ? disabledColor : backgroundColor,
            ),
            overlayColor: MaterialStateProperty.all(overlayColor),
            shape: MaterialStateProperty.all(shape),
          ),
          child: child,
        ),
      ),
    );
  }
}

class GradientButton extends StatelessWidget {
  final Gradient? gradient;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final FocusNode? focusNode;
  final bool autofocus;
  final Clip? clipBehavior;
  final Widget child;
  final OutlinedBorder? shape;
  final Color? backgroundColor;
  final Color? overlayColor;
  final EdgeInsets? padding;
  final double? elevation;
  final BorderRadius? borderRadius;

  GradientButton(
      {Key? key,
      @required this.gradient,
      @required this.onPressed,
      this.onLongPress,
      this.focusNode,
      this.autofocus = false,
      this.shape,
      this.elevation,
      this.backgroundColor,
      this.overlayColor,
      this.clipBehavior = Clip.none,
      this.padding,
      this.borderRadius,
      required this.child})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
          color: HiemalPalette.of(context).snowbank,
          border: Border.all(color: HiemalPalette.of(context).rime),
          borderRadius: borderRadius ?? HiemalShape.tile),
      child: ShadowButton(
        onPressed: onPressed,
        backgroundColor: Colors.transparent,
        padding: padding,
        child: child,
        autofocus: autofocus,
        clipBehavior: clipBehavior,
        elevation: elevation,
        focusNode: focusNode,
        onLongPress: onLongPress,
        overlayColor: overlayColor,
        shape: RoundedRectangleBorder(
            borderRadius: borderRadius ?? HiemalShape.tile),
      ),
    );
  }
}

class ToolTipButton extends StatelessWidget {
  final Widget child;
  final String message;
  final EdgeInsets? padding;
  final VoidCallback? onTap;
  final bool useInkWell;
  final bool usePadding;
  final GlobalKey toolTipKey =
      GlobalKey(debugLabel: MalAuth().getRandomString(26));
  ToolTipButton({
    Key? key,
    required this.child,
    required this.message,
    this.padding,
    this.onTap,
    this.useInkWell = true,
    this.usePadding = false,
  }) : super(key: key);

  showToolTip() {
    final dynamic tooltip = toolTipKey.currentState;
    tooltip.ensureTooltipVisible();
  }

  @override
  Widget build(BuildContext context) {
    final buttonChild = usePadding
        ? Padding(
            padding:
                padding ?? EdgeInsets.symmetric(horizontal: 15, vertical: 5),
            child: child)
        : child;
    final onLongPress = () {
      if (onTap != null) {
        showToolTip();
      }
    };
    final onButtonTap = () {
      if (onTap != null) {
        onTap!();
      } else {
        showToolTip();
      }
    };
    return Tooltip(
      message: message,
      key: toolTipKey,
      child: useInkWell
          ? InkWell(
              onLongPress: onLongPress,
              onTap: onButtonTap,
              borderRadius: HiemalShape.tile,
              child: buttonChild,
            )
          : GestureDetector(
              onLongPress: onLongPress,
              onTap: onButtonTap,
              child: buttonChild,
            ),
    );
  }
}
