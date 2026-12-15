import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/homepagesettings.dart';
import 'package:hiemal/pages/settings/userprefsetting.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:flutter/material.dart';

bool get hasNewFeatures {
  return [
    user.pref.firstTimePref.homePageSize,
    user.pref.firstTimePref.prefferedTitle,
    user.pref.firstTimePref.startUpPage,
  ].reduce((value, element) => value || element);
}

enum _FlagType {
  homePageSize,
  prefferedTitle,
  startUpPage,
}

class _FeatureSC {
  final String title;
  final bool shown;

  _FeatureSC(this.title, this.shown);
}

class FeatureShowCase extends StatefulWidget {
  const FeatureShowCase({Key? key}) : super(key: key);

  @override
  State<FeatureShowCase> createState() => _FeatureShowCaseState();
}

class _FeatureShowCaseState extends State<FeatureShowCase> {
  var featureFlags = <_FlagType, _FeatureSC>{};

  @override
  void initState() {
    super.initState();
    featureFlags = {
      if (user.pref.firstTimePref.homePageSize)
        _FlagType.homePageSize: _FeatureSC(
          S.current.Tile_Size_Title,
          user.pref.firstTimePref.homePageSize,
        ),
      if (user.pref.firstTimePref.prefferedTitle)
        _FlagType.prefferedTitle: _FeatureSC(
          S.current.PreferredTitle,
          user.pref.firstTimePref.prefferedTitle,
        ),
      if (user.pref.firstTimePref.startUpPage)
        _FlagType.startUpPage: _FeatureSC(
          S.current.StartUp_page,
          user.pref.firstTimePref.startUpPage,
        )
    };
  }

  Widget _featuredField(_FlagType type) {
    return switch (type) {
      _FlagType.homePageSize => homePageTileSizeOption((_) => setState(() {})),
      _FlagType.prefferedTitle =>
        preferredTitleOptionTile((_) => setState(() {})),
      _FlagType.startUpPage =>
        startUpPageFeature((_) => setState(() {}), isTablet: false),
    };
  }

  void _close(BuildContext context) {
    Navigator.pop(context);
    _setFirstTimePrefsOff();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return WillPopWidget(
      onWillPop: () async {
        await _setFirstTimePrefsOff();
        return true;
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Material(
            color: Colors.transparent,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: scheme.outline),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 10, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.auto_awesome_rounded,
                              size: 17, color: scheme.onSurface),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            S.current.New_features,
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => _close(context),
                          icon: Icon(Icons.close_rounded,
                              size: 19, color: scheme.onSurface),
                          style: IconButton.styleFrom(
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: featureFlags.entries
                          .map((e) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                // Each option tile already shows its own label
                                // and its control; nesting it in a second card
                                // squeezed the label to one character per line
                                // at 320dp, so the sheet could not fit.
                                child: _featuredField(e.key),
                              ))
                          .toList(),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: GestureDetector(
                      onTap: () => _close(context),
                      child: Container(
                        height: 46,
                        width: double.infinity,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'got it',
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _setFirstTimePrefsOff() async {
    user.pref.firstTimePref.homePageSize = false;
    user.pref.firstTimePref.prefferedTitle = false;
    user.pref.firstTimePref.startUpPage = false;
    await user.setIntance();
  }
}
