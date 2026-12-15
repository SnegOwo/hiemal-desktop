import 'package:hiemal/theme/design_system.dart';
import 'package:flutter/material.dart';

import 'package:hiemal/generated/l10n.dart';

class NextPreviousRow extends StatelessWidget {
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  const NextPreviousRow({Key? key, this.onNext, this.onPrevious})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final style = OutlinedButton.styleFrom(
      padding: EdgeInsets.zero, shape: const StadiumBorder(),
      side: BorderSide(color: p.rimeStrong), foregroundColor: p.glacier,
      minimumSize: const Size(90, 48),
    );
    return Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (onPrevious != null)
                    Container(
                      width: 90,
                      child: OutlinedButton(
                        style: style,
                        onPressed: onPrevious,
                        child: Text(S.current.Previous),
                      ),
                    ),
                  const SizedBox(
                    width: 10,
                  ),
                  if (onNext != null)
                    Container(
                      width: 90,
                      child: OutlinedButton(
                        style: style,
                        onPressed: onNext,
                        child: Text(S.current.Next),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ));
  }
}
