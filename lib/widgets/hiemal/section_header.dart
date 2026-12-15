import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';

/// Section title with an optional chevron. The whole row is the target.
class HiemalSectionHeader extends StatelessWidget {
  const HiemalSectionHeader({
    super.key,
    required this.title,
    this.onTap,
    this.trailing,
  });

  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final row = Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 21,
              height: 28 / 21,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.7,
              color: palette.glacier,
            ),
          ),
        ),
        if (trailing != null) trailing!,
        if (onTap != null && trailing == null)
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.snowbank,
            ),
            child: Icon(Icons.chevron_right, size: 18, color: palette.flurry),
          ),
      ],
    );
    final header = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(
          HiemalShape.padScreen, 4, HiemalShape.padScreen, 12),
      child: row,
    );
    if (onTap == null) return header;
    return HiemalPressable(
      borderRadius: HiemalShape.tile,
      depth: const [],
      onTap: onTap,
      child: header,
    );
  }
}
