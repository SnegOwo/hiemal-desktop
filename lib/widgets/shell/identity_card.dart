import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/hiemal/profile_switch_transition.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

/// Whose Hiemal this is, and where it keeps the list. Opens the accounts.
class IdentityCard extends StatelessWidget {
  const IdentityCard({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: user,
      builder: (context, _) => FutureBuilder<UserProf?>(
        future: user.hasAnyAccount ? UserProfService.i.userProf : null,
        builder: (context, snap) => _card(context, snap.data),
      ),
    );
  }

  Widget _card(BuildContext context, UserProf? profile) {
    final palette = HiemalPalette.of(context);
    final local =
        (LocalProfileService.i.profile?['name'] as String?)?.trim() ?? '';
    final name = profile?.name ?? (local.isEmpty ? 'You' : local);
    final picture = user.hasAnyAccount ? profile?.picture : null;
    return IceTilt(
      radius: 16,
      child: IceSurface(
        radius: 16,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    ClipOval(
                      child: SizedBox.square(
                        dimension: 40,
                        child: picture == null || picture.isEmpty
                            ? ColoredBox(
                                color: palette.snowbank,
                                child: Icon(Icons.person_outline,
                                    color: palette.lantern))
                            : CachedNetworkImage(
                                imageUrl: picture,
                                memCacheWidth: 120,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) =>
                                    ColoredBox(color: palette.snowbank)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.4,
                              color: palette.glacier)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  for (final provider in AccountProvider.values)
                    _account(palette, provider),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _account(HiemalPalette palette, AccountProvider provider) {
    final on = user.isConnected(provider);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        AnimatedContainer(
          duration: HiemalMotion.standard,
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? palette.ice : null,
            border: Border.all(color: on ? palette.ice : palette.rimeStrong),
            boxShadow: [
              if (on)
                BoxShadow(
                    color: palette.ice.withValues(alpha: .5), blurRadius: 8),
            ],
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(accountName(provider),
              style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 12.5,
                  color: on ? palette.glacier : palette.flurry)),
        ),
        if (!on)
          Text('Connect',
              style: TextStyle(
                  fontFamily: 'Geist', fontSize: 12, color: palette.lantern)),
      ]),
    );
  }
}
