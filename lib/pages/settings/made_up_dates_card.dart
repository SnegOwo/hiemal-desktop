import 'package:flutter/material.dart';
import 'package:hiemal/api/made_up_dates.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:intl/intl.dart';

/// Finds the finish dates an old sync made up, and removes them: one to see
/// that it is right, then the rest.
class MadeUpDatesCard extends StatefulWidget {
  const MadeUpDatesCard({super.key});

  @override
  State<MadeUpDatesCard> createState() => _MadeUpDatesCardState();
}

class _MadeUpDatesCardState extends State<MadeUpDatesCard> {
  List<MadeUpDate>? _left;
  String _says = 'an old sync could write the wrong day on what you finished.';
  bool _busy = false;
  bool _stopped = false;

  @override
  void dispose() {
    _stopped = true;
    super.dispose();
  }

  void _say(String words) {
    if (mounted) setState(() => _says = words);
  }

  Future<void> _find() async {
    setState(() => _busy = true);
    _say('looking...');
    try {
      final found = await MadeUpDates.find();
      _left = found;
      _say(found.isEmpty
          ? 'nothing to fix. your dates are yours.'
          : '${found.length} say you finished them on '
              '${DateFormat('d MMMM yyyy', 'en').format(found.first.date)}. '
              'you did not.');
    } catch (e) {
      logHiemal(e);
      _say("couldn't read both lists. try again in a bit.");
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(int count) async {
    final left = _left!;
    setState(() => _busy = true);
    var done = 0;
    String? last;
    for (final it in left.take(count).toList()) {
      if (_stopped) return;
      var ok = false;
      try {
        ok = await MadeUpDates.remove(it);
      } catch (e) {
        logHiemal(e);
      }
      if (!ok) {
        _say('stopped at ${it.title}: its date would not go. '
            '$done removed, ${left.length} left.');
        break;
      }
      left.remove(it);
      done++;
      last = it.title;
      _say(left.isEmpty
          ? 'done. $done dates removed.'
          : '$last has no finish date now. ${left.length} left.');
      // AniList allows about ninety a minute.
      if (done < count) {
        await Future<void>.delayed(const Duration(milliseconds: 1000));
      }
    }
    if (done > 0) user.notifyProfileChanged();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final left = _left ?? const <MadeUpDate>[];
    return Container(
      padding: const EdgeInsets.all(HiemalShape.padCard),
      decoration: BoxDecoration(
        color: p.drift,
        borderRadius: HiemalShape.card,
        border: Border.all(color: p.rime),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Wrong finish dates',
            style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.glacier)),
        const SizedBox(height: 2),
        Text(_says,
            style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: p.flurry)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (left.isEmpty)
            _button(p, 'Look for them', _find)
          else ...[
            _button(p, 'Try one', () => _remove(1)),
            _button(p, 'Remove ${left.length}', () => _remove(left.length)),
          ],
        ]),
      ]),
    );
  }

  Widget _button(HiemalPalette p, String label, VoidCallback onTap) =>
      HiemalPressable(
        borderRadius: HiemalShape.pill,
        onTap: _busy ? null : onTap,
        child: Opacity(
          opacity: _busy ? .4 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: p.snowbank,
              borderRadius: HiemalShape.pill,
              border: Border.all(color: p.rime),
            ),
            child: Text(label,
                style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.glacier)),
          ),
        ),
      );
}
