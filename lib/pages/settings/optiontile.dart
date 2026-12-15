import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/home/accordion.dart';
import 'package:flutter/material.dart';

import '../../theme/design_system.dart';
import '../../main.dart';
import '../../util/responsive_helper.dart';

/// Fixed geometry every settings row shares: 16dp side padding, a 40dp
/// leading slot the icon is centered in (never squeezed by the title),
/// and a 12dp gap before the title text.
const double _sidePadding = 16;
const double _leadingSlot = 40;
const double _titleGap = 12;

ButtonStyle destructiveStyle(BuildContext context) {
  final p = HiemalPalette.of(context);
  return OutlinedButton.styleFrom(
    backgroundColor: Colors.transparent,
    foregroundColor: p.glacier,
    iconColor: p.flurry,
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    side: BorderSide(color: p.rimeStrong),
    shape: const StadiumBorder(),
  );
}

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child, this.selected = false,
      this.focused = false});
  final Widget child;
  final bool selected;

  /// Keyboard focus: lighter [HiemalPalette.rimeStrong] border only.
  /// When also selected, the selected ice border wins alone (one frame).
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final side = selected
        ? BorderSide(color: p.ice, width: 1.5)
        : focused
            ? BorderSide(color: p.rimeStrong, width: 1.5)
            : BorderSide(color: p.rime);
    return Material(
      color: focused ? p.snowbank : p.drift.withValues(alpha: .72),
      shape: RoundedRectangleBorder(
        borderRadius: HiemalShape.tile,
        side: side,
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class OptionTile extends StatefulWidget {
  final String? text;
  final String? desc;
  final IconData? iconData;
  final VoidCallback? onPressed;
  final Widget? trailing;
  final bool authOnly;
  final bool multiLine;
  final double opacity;
  final EdgeInsetsGeometry? contentPadding;
  final Widget? subtitle;
  final bool smallTiles;
  final Color? color;
  final bool selected;

  /// Overrides the iconData leading (e.g. a reorder drag handle that
  /// needs its own gesture listener around the icon).
  final Widget? leadingWidget;

  /// Icon sits in a snowbank disc instead of bare — the richer leading
  /// used for the list-heavy full-width rows on the settings home.
  final bool discLeading;

  /// Space below the card. Reorder lists pass a taller gap so rows
  /// read as separate, draggable items.
  final double bottomPadding;

  /// External node for keyboard-driven surfaces (the expanded sidebar);
  /// an internal node is owned otherwise so the focus ring can paint.
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;

  /// Row of a [SettingsGroup]: flush (no own card) at expanded widths,
  /// a normal card below that, so phone rendering is unchanged.
  final bool grouped;
  const OptionTile({
    Key? key,
    this.text,
    this.iconData,
    this.onPressed,
    this.trailing,
    this.desc,
    this.opacity = 1,
    this.contentPadding,
    this.selected = false,
    this.multiLine = false,
    this.authOnly = false,
    this.smallTiles = false,
    this.subtitle,
    this.color,
    this.leadingWidget,
    this.discLeading = false,
    this.bottomPadding = 10,
    this.focusNode,
    this.autofocus = false,
    this.onFocusChange,
    this.grouped = false,
  }) : super(key: key);

  @override
  State<OptionTile> createState() => _OptionTileState();
}

class _OptionTileState extends State<OptionTile> {
  late FocusNode _focusNode;
  late bool _ownsFocusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _ownsFocusNode = widget.focusNode == null;
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_handleFocusChange);
    _focused = _focusNode.hasFocus;
  }

  void _handleFocusChange() {
    final value = _focusNode.hasFocus;
    if (value == _focused) return;
    _focused = value;
    widget.onFocusChange?.call(value);
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(OptionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _focusNode.removeListener(_handleFocusChange);
      if (_ownsFocusNode) _focusNode.dispose();
      _ownsFocusNode = widget.focusNode == null;
      _focusNode = widget.focusNode ?? FocusNode();
      _focusNode.addListener(_handleFocusChange);
      _focused = _focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    if (_ownsFocusNode) _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.authOnly && user.status != AuthStatus.AUTHENTICATED) {
      return const SizedBox();
    }
    final p = HiemalPalette.of(context);
    // Focus ring and grouped flush rows are expanded-only; phone keeps
    // the plain card rendering above/below this branch entirely.
    final expanded = ResponsiveHelper.isExpandedOrLarger(context);
    final showFocus = expanded && _focused;
    final flush = expanded && widget.grouped;
    final control = widget.trailing ?? (widget.onPressed == null ? null : Icon(Icons.chevron_right, size: 20, color: p.flurry));
    final hasLeading = widget.leadingWidget != null || widget.iconData != null;
    final tile = ListTile(
          onTap: widget.onPressed,
          focusNode: _focusNode,
          autofocus: expanded && widget.autofocus,
          focusColor: expanded ? p.snowbank : null,
          tileColor: flush && showFocus ? p.snowbank : null,
          selected: widget.selected,
          selectedTileColor: Colors.transparent,
          selectedColor: p.flurry,
          iconColor: p.flurry,
          minTileHeight: flush
              ? (widget.desc != null || widget.subtitle != null ? 64 : 52)
              : widget.desc != null || widget.subtitle != null ? 80 : widget.trailing != null ? 66 : 56,
          minVerticalPadding: 8,
          minLeadingWidth: hasLeading ? _leadingSlot : 0,
          horizontalTitleGap: _titleGap,
          contentPadding: widget.contentPadding ?? const EdgeInsets.symmetric(horizontal: _sidePadding),
          leading: widget.leadingWidget ??
              (widget.iconData == null
                  ? null
                  : widget.discLeading
                  ? Container(
                      width: _leadingSlot,
                      height: _leadingSlot,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.snowbank,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.rime),
                      ),
                      child: Icon(widget.iconData, size: 20, color: p.flurry),
                    )
                  // Bare icons get the same fixed 40dp slot as disc
                  // leading, centered, so title/trailing pressure can
                  // never squeeze the glyph against the card edge.
                  : SizedBox(
                      width: _leadingSlot,
                      height: _leadingSlot,
                      child: Center(
                          child: Icon(widget.iconData, size: 22, color: p.flurry)),
                    )),
          trailing: control,
          title: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.text ?? '', style: TextStyle(fontFamily: 'Geist', fontSize: 16,
                  fontWeight: FontWeight.w500, color: widget.color ?? p.glacier)),
              if (widget.subtitle != null || widget.desc != null) ...[
                const SizedBox(height: 4),
                widget.subtitle ?? Text(widget.desc!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'Geist', fontSize: 13,
                        fontWeight: FontWeight.w500, color: p.flurry)),
              ],
            ],
          ),
        );
    final card = flush
        ? Material(type: MaterialType.transparency, child: tile)
        : SettingsCard(selected: widget.selected, focused: showFocus, child: tile);
    // Press spring (0.97) on tappable tiles; Listener-based, so the
    // ListTile's own tap/ink is untouched. Untappable tiles stay bare.
    // Flush rows skip the hover scale, which would clip at card edges.
    return Padding(
      padding: EdgeInsets.only(bottom: flush ? 0 : widget.bottomPadding),
      child: widget.onPressed == null
          ? card
          : flush
          ? HiemalPressScale(child: card)
          : HiemalHover(child: HiemalPressScale(child: card)),
    );
  }
}

/// One radiusCard container holding a section's [OptionTile] rows
/// (each `grouped: true`) with hairline dividers at expanded widths.
/// Below expanded it is a plain column of the rows' own cards, so
/// phone rendering is unchanged.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!ResponsiveHelper.isExpandedOrLarger(context)) {
      return Column(children: children);
    }
    final p = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: p.drift.withValues(alpha: .72),
        shape: RoundedRectangleBorder(
          borderRadius: HiemalShape.card,
          side: BorderSide(color: p.rime),
        ),
        clipBehavior: Clip.antiAlias,
        // Explicit radiusCard clip inside the Material: flush rows ride
        // a transparency Material, so their ink/focus backgrounds must
        // be clipped here or first/last rows square off the corners.
        child: ClipRRect(
          borderRadius: HiemalShape.card,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  color: p.rime,
                  indent: _dividerIndent(context, children[i - 1], children[i]),
                ),
              children[i],
            ],
          ]),
        ),
      ),
    );
  }

  /// Hairline start: the later of the two neighbouring rows' text
  /// starts, so the divider never runs full-bleed under an icon slot.
  static double _dividerIndent(BuildContext context, Widget above, Widget below) {
    final a = _textStart(context, above);
    final b = _textStart(context, below);
    return a > b ? a : b;
  }

  /// X where a row's title text starts: its side padding, plus the
  /// fixed leading slot and title gap when it carries an icon.
  static double _textStart(BuildContext context, Widget row) {
    if (row is! OptionTile) return _sidePadding;
    final pad = row.contentPadding?.resolve(Directionality.of(context)).left ??
        _sidePadding;
    final hasLeading = row.leadingWidget != null || row.iconData != null;
    return pad + (hasLeading ? _leadingSlot + _titleGap : 0);
  }
}

class AccordionOptionTile extends StatefulWidget {
  final bool isOpen;
  final void Function(bool)? onChanged;
  final Widget child;
  final String text;
  final String? desc;
  final IconData? leading;

  final bool multiLine;
  const AccordionOptionTile(
      {Key? key,
      this.isOpen = false,
      this.onChanged,
      required this.child,
      required this.text,
      this.desc,
      this.leading,
      this.multiLine = false})
      : super(key: key);

  @override
  _AccordionOptionTileState createState() => _AccordionOptionTileState();
}

class _AccordionOptionTileState extends State<AccordionOptionTile> {
  bool isOpen = false;
  @override
  void initState() {
    super.initState();
    isOpen = widget.isOpen;
  }

  @override
  Widget build(BuildContext context) {
    return Accordion(
        isOpen: isOpen,
        onChanged: (value) {
          if (widget.onChanged != null) {
            widget.onChanged!(value);
          }
          if (mounted)
            setState(() {
              isOpen = value;
            });
        },
        child: widget.child,
        title: OptionTile(
            selected: isOpen,
            text: widget.text,
            desc: widget.desc,
            multiLine: widget.multiLine,
            iconData: widget.leading,
            trailing: Icon(
              isOpen ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              size: 20,
            ),
        ));
  }
}
