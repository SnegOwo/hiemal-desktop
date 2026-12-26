import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/dig_up.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';

/// What each score means, in MyAnimeList's words.
const List<String> kScoreWords = [
  'Appalling',
  'Horrible',
  'Very bad',
  'Bad',
  'Average',
  'Fine',
  'Good',
  'Very good',
  'Great',
  'Masterpiece',
];

/// What the snowman thinks of [score].
String scoreRemark(int score) => switch (score) {
      10 => 'correct.',
      9 => 'who hurt the last point?',
      8 => 'yeah. solid.',
      7 => 'everyone says 7.',
      6 => 'you watched all of it for a 6.',
      5 => 'the coward\'s score.',
      _ => 'and yet. every episode.',
    };

/// "25 episodes, about 10 hours together." Assumes the usual 24 minutes;
/// a single long episode is a film and only gets counted.
String timeTogether(int episodes) {
  if (episodes <= 1) return 'All of it.';
  final hours = episodes * 24 / 60;
  if (hours < 1.5) return '$episodes episodes, about an hour together.';
  if (hours < 48) {
    return '$episodes episodes, about ${hours.round()} hours together.';
  }
  return '$episodes episodes. ${(hours / 24).toStringAsFixed(1)} days of your '
      'life. No regrets.';
}

/// The goodbye to a finished show.
Future<void> showFinishCard(BuildContext context, WatchEntry entry,
        {required VoidCallback onUndo}) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: const Color(0xB8000000),
      transitionDuration: HiemalMotion.reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 520),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeIn);
        return FadeTransition(
          opacity:
              CurvedAnimation(parent: animation, curve: const Interval(0, .5)),
          child: ScaleTransition(
              scale: Tween<double>(begin: .9, end: 1).animate(curved),
              child: child),
        );
      },
      pageBuilder: (context, _, __) =>
          Center(child: FinishCard(entry: entry, onUndo: onUndo)),
    );

class FinishCard extends StatefulWidget {
  const FinishCard({super.key, required this.entry, required this.onUndo});
  final WatchEntry entry;
  final VoidCallback onUndo;

  @override
  State<FinishCard> createState() => _FinishCardState();
}

class _FinishCardState extends State<FinishCard> {
  int? _hover;
  late int? _score = widget.entry.score;

  /// Scored here just now: undoing the episode is no longer on offer.
  bool _rated = false;
  bool _saving = false;
  bool _failed = false;

  Future<void> _rate(int score) async {
    if (_saving) return;
    setState(() {
      _score = score;
      _saving = true;
      _failed = false;
    });
    SnowFriend.i.say(scoreRemark(score));
    final ok = await WatchingNow.i.rate(widget.entry, score);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failed = !ok;
      _rated = _rated || ok;
      if (!ok) _score = widget.entry.score;
    });
  }

  void _undo() {
    Navigator.pop(context);
    widget.onUndo();
  }

  void _next() {
    // The dialog's own context is gone after the pop.
    final navigator = Navigator.of(context);
    navigator.pop();
    gotoPage(context: navigator.context, newPage: const DigUpPage());
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final entry = widget.entry;
    final shown = _hover ?? _score;
    final quiet = TextStyle(
        fontFamily: 'Geist', fontSize: 14, height: 1.45, color: p.lantern);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: IceSurface(
          radius: 26,
          opacity: 1,
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 30, 28, 18),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (entry.picture != null) ...[
                  IceTilt(
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        borderRadius: HiemalShape.poster,
                        boxShadow: [
                          BoxShadow(
                              color: Color(0x59000000),
                              blurRadius: 28,
                              offset: Offset(0, 12)),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: HiemalShape.poster,
                        child: CachedNetworkImage(
                            imageUrl: entry.picture!,
                            width: 150,
                            height: 213,
                            memCacheWidth: 450,
                            fit: BoxFit.cover),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                ],
                Text('You finished ${entry.title}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 22,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.7,
                        color: p.glacier)),
                const SizedBox(height: 6),
                Text(timeTogether(entry.episodes),
                    textAlign: TextAlign.center, style: quiet),
                const SizedBox(height: 22),
                _scores(p, shown),
                const SizedBox(height: 10),
                SizedBox(
                  height: 22,
                  child: Text(
                    _failed
                        ? "That score didn't save. Try again?"
                        : shown == null
                            ? 'How was it?'
                            : _score == shown && !_saving && _hover == null
                                ? '$shown. ${kScoreWords[shown - 1]}.${_rated ? ' Saved.' : ''}'
                                : kScoreWords[shown - 1],
                    style: quiet.copyWith(
                        fontWeight: FontWeight.w600, color: p.glacier),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                        onPressed: _next,
                        icon: const Icon(Icons.ac_unit, size: 17),
                        label: const Text('Dig up the next one')),
                    OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(_rated ? 'Done' : 'Not now')),
                  ],
                ),
                if (!_rated)
                  TextButton(
                    onPressed: _undo,
                    style: TextButton.styleFrom(foregroundColor: p.flurry),
                    child: const Text("I didn't, that was a misclick"),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _scores(HiemalPalette p, int? shown) => FittedBox(
        fit: BoxFit.scaleDown,
        child: MouseRegion(
          onExit: (_) => setState(() => _hover = null),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var score = 1; score <= 10; score++)
              Semantics(
                button: true,
                selected: score == _score,
                label: '$score, ${kScoreWords[score - 1]}',
                excludeSemantics: true,
                child: MouseRegion(
                  onEnter: (_) => setState(() => _hover = score),
                  child: InkWell(
                    onTap: () => _rate(score),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2.5),
                      child: AnimatedContainer(
                        duration: HiemalMotion.fast,
                        curve: HiemalMotion.emphasized,
                        width: 36,
                        height: 42,
                        alignment: Alignment.center,
                        // Fills up like snow to where the pointer is.
                        decoration: BoxDecoration(
                          color: shown != null && score <= shown
                              ? p.ice
                                  .withValues(alpha: score == shown ? 1 : .16)
                              : p.drift,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: p.rime),
                        ),
                        child: Text('$score',
                            style: TextStyle(
                                fontFamily: 'Geist',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: score == shown ? p.frost : p.glacier)),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}
