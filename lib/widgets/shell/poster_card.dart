import 'package:flutter/material.dart';
import 'package:hiemal/screens/generalsearchscreen.dart' show DisplaySubType;
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/listsortfilter.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';

/// Room under a desktop poster for its title and score lines.
const double kPosterCaption = 48;

const double _posterRatio = 1.42;

/// Columns and row height for a poster grid [width] wide.
///
/// Inside the shell the stock layout fits the window: posters stay near
/// their natural size and more of them come in as it grows. A row height the
/// user set by hand, or a choice of fewer columns, is left as it is.
({int columns, double rowHeight}) posterGrid(
    BuildContext context, double width, DisplayOption option) {
  final untouched = option.gridHeight == 280 && option.gridCrossAxisCount >= 4;
  if (!ShellScope.of(context) ||
      option.displaySubType != DisplaySubType.compact ||
      !untouched) {
    return (columns: option.gridCrossAxisCount, rowHeight: option.gridHeight);
  }
  final columns = (width / 172).floor().clamp(3, 14);
  return (
    columns: columns,
    rowHeight: (width / columns - 12) * _posterRatio + kPosterCaption + 16,
  );
}

/// Art first: nothing sits on the poster at rest except progress. The title
/// and scores live under it, and the edit button shows up under the pointer.
class PosterCard extends StatefulWidget {
  const PosterCard({
    super.key,
    required this.art,
    required this.title,
    this.meta = '',
    this.ownScore,
    this.progress,
    this.veil,
    this.overlays = const [],
    this.onEdit,
    this.editLabel = 'Edit',
    this.actionIcon = Icons.edit_outlined,
  });

  final Widget art;
  final String title;
  final String meta;
  final int? ownScore;
  final double? progress;

  /// Lies over the art and clears under the pointer.
  final Widget? veil;

  /// Already positioned children for the poster's own Stack.
  final List<Widget> overlays;
  final VoidCallback? onEdit;
  final String editLabel;
  final IconData actionIcon;

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final progress = widget.progress;
    final showEdit = _hovered || _focused;
    final meta = TextStyle(
      fontFamily: 'Geist',
      fontSize: 11.5,
      height: 1.3,
      color: palette.flurry,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Material(
              color: palette.drift,
              borderRadius: HiemalShape.poster,
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  widget.art,
                  if (widget.veil case final veil?)
                    IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: showEdit ? 0 : 1,
                        duration: HiemalMotion.reduceMotion(context)
                            ? Duration.zero
                            : HiemalMotion.slow,
                        curve: HiemalMotion.emphasized,
                        child: RepaintBoundary(child: veil),
                      ),
                    ),
                  IgnorePointer(
                    child: AnimatedContainer(
                      duration: HiemalMotion.fast,
                      decoration: BoxDecoration(
                        borderRadius: HiemalShape.poster,
                        border: Border.all(
                          color: palette.ice
                              .withValues(alpha: _hovered ? .34 : .09),
                        ),
                      ),
                    ),
                  ),
                  if (progress != null && progress > 0 && progress < 1)
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: IgnorePointer(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            color: Colors.white,
                            backgroundColor: const Color(0x80000000),
                          ),
                        ),
                      ),
                    ),
                  ...widget.overlays,
                  if (widget.onEdit != null)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      // Touch has no hover: an unseen button must not take
                      // the tap meant for the poster.
                      child: IgnorePointer(
                          ignoring: !showEdit,
                          child: AnimatedOpacity(
                            opacity: showEdit ? 1 : 0,
                            duration: HiemalMotion.fast,
                            child: Material(
                              color: const Color(0xD9000000),
                              shape: const CircleBorder(
                                  side: BorderSide(color: Color(0x40FFFFFF))),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: widget.onEdit,
                                onFocusChange: (value) =>
                                    setState(() => _focused = value),
                                child: Semantics(
                                  button: true,
                                  label: '${widget.editLabel} ${widget.title}',
                                  child: SizedBox.square(
                                    dimension: 32,
                                    child: Icon(widget.actionIcon,
                                        size: 15, color: Colors.white),
                                  ),
                                ),
                              ),
                            ),
                          )),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: kPosterCaption,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: palette.glacier,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Row(children: [
                    Expanded(
                      child: Text(widget.meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: meta),
                    ),
                    if (widget.ownScore != null) ...[
                      Icon(Icons.star_rounded,
                          size: 13, color: palette.glacier),
                      const SizedBox(width: 2),
                      Text('${widget.ownScore}',
                          semanticsLabel: 'Your score ${widget.ownScore}',
                          style: meta.copyWith(
                              color: palette.glacier,
                              fontWeight: FontWeight.w600)),
                    ],
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
