import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

class RailProfileIcon extends StatelessWidget {
  final Future<UserProf?> future;
  final VoidCallback onTap;
  final bool isSelected;

  const RailProfileIcon({
    super.key,
    required this.future,
    required this.onTap,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    return CFutureBuilder<UserProf?>(
      loadingChild: const SizedBox.shrink(),
      future: future,
      onError: (_) {},
      done: (userProf) {
        final prof = userProf.data;
        final picture = prof?.picture;
        return Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
            child: Container(
              height: 45,
              width: 45,
              decoration: BoxDecoration(
                border: isSelected
                    ? Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2.0)
                    : null,
                borderRadius: BorderRadius.circular(22.5),
              ),
              child: AvatarWidget(
                // Username enables AvatarWidget's initials fallback when
                // there is no picture; empty picture reads as no picture.
                url: (picture == null || picture.isEmpty) ? null : picture,
                username: prof?.name,
                onTap: onTap,
              ),
            ),
          ),
        );
      },
    );
  }
}
