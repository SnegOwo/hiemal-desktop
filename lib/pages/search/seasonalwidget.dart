import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/screens/seasonal_screen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/headerwidget.dart';
import 'package:hiemal/widgets/user/weeklyanime.dart';
import 'package:flutter/material.dart';

// Season names are not in the arb files; only French needs a mapping today.
String seasonLabel(SeasonType type, Locale locale) {
  if (locale.languageCode != 'fr') return seasonMapCaps[type]!;
  const fr = {
    SeasonType.WINTER: 'Hiver',
    SeasonType.SPRING: 'Printemps',
    SeasonType.SUMMER: 'Été',
    SeasonType.FALL: 'Automne',
  };
  return fr[type]!;
}

// Pending-state copy follows seasonLabel above (not in the arb files).
String _searchWord(Locale locale) =>
    locale.languageCode == 'fr' ? 'Rechercher' : 'Search';

String _seasonHint(Locale locale) => locale.languageCode == 'fr'
    ? 'choisis une année et une saison, puis touche rechercher'
    : 'pick a year and season, then tap search';

class SeasonalWidget extends StatefulWidget {
  static const horizPadding = 20.0;
  final bool useSlivers;
  const SeasonalWidget({
    Key? key,
    this.useSlivers = false,
  }) : super(key: key);

  @override
  State<SeasonalWidget> createState() => _SeasonalWidgetState();
}

class _SeasonalWidgetState extends State<SeasonalWidget>
    with SingleTickerProviderStateMixin {
  final yearList = List.generate(SeasonalConstants.totalYears,
      (index) => (SeasonalConstants.maxYear - index).toString());
  int currentYearIndex =
      (SeasonalConstants.maxYear - MalApi.getCurrentSeasonYear()).abs();
  int currentSeasonIndex = MalApi.getSeasonType().index;

  // Last searched selection; the rows edit a pending selection until the
  // Search button applies it (on return from the seasonal screen the
  // widget already reads as applied).
  late int appliedYearIndex;
  late int appliedSeasonIndex;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _pulseScale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.05), weight: 0.5),
    TweenSequenceItem(tween: Tween(begin: 1.05, end: 1.0), weight: 0.5),
  ]).animate(_pulse);

  bool get _isPending =>
      currentYearIndex != appliedYearIndex ||
      currentSeasonIndex != appliedSeasonIndex;

  @override
  void initState() {
    super.initState();
    appliedYearIndex = currentYearIndex;
    appliedSeasonIndex = currentSeasonIndex;
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _pulseIfNowPending(bool wasPending) {
    if (!mounted ||
        wasPending ||
        !_isPending ||
        HiemalMotion.reduceMotion(context)) {
      return;
    }
    _pulse.forward(from: 0);
  }

  void _selectYear(int index) {
    if (!mounted) return;
    final wasPending = _isPending;
    setState(() => currentYearIndex = index);
    _pulseIfNowPending(wasPending);
  }

  void _selectSeason(int index) {
    if (!mounted) return;
    final wasPending = _isPending;
    setState(() => currentSeasonIndex = index);
    _pulseIfNowPending(wasPending);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.useSlivers) {
      return SliverList(delegate: SliverChildListDelegate(_buildWidgets));
    } else {
      return Column(
        children: _buildWidgets,
      );
    }
  }

  List<Widget> get _buildWidgets {
    final palette = HiemalPalette.of(context);
    final locale = Localizations.localeOf(context);
    final pending = _isPending;
    final seasonType = SeasonType.values[currentSeasonIndex];
    final year = yearList[currentYearIndex];
    final buttonStyle = TextStyle(
      fontFamily: 'Geist',
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: pending ? palette.frost : palette.glacier,
    );
    return [
      // Years, seasons and the confirm button read as one control unit.
      Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: SeasonalWidget.horizPadding),
        child: Container(
          decoration: BoxDecoration(
            color: palette.drift,
            border: Border.all(color: palette.rime),
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Column(
            children: [
              HeaderWidget(
                listPadding: const EdgeInsets.symmetric(horizontal: 8),
                header: yearList,
                selectedIndex: currentYearIndex,
                shouldAnimate: false,
                fontSize: 19,
                selectedBgColor: palette.glacier,
                selectedColor: palette.frost,
                unselectedColor: palette.flurry,
                unSelectedOpacity: 1,
                onPressed: _selectYear,
              ),
              SB.h15,
              HeaderWidget(
                listPadding: const EdgeInsets.symmetric(horizontal: 8),
                header: SeasonType.values
                    .map((type) => seasonLabel(type, locale))
                    .toList(),
                selectedIndex: currentSeasonIndex,
                fontSize: 13,
                shouldAnimate: false,
                itemPadding: const EdgeInsets.symmetric(horizontal: 20),
                selectedBgColor: palette.glacier,
                selectedColor: palette.frost,
                unselectedColor: palette.flurry,
                unSelectedOpacity: 1,
                onPressed: _selectSeason,
              ),
              if (pending) ...[
                SB.h10,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    _seasonHint(locale),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 12,
                      color: palette.flurry,
                    ),
                  ),
                ),
              ],
              SB.h15,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: AnimatedBuilder(
                    animation: _pulseScale,
                    child: ShadowButton(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      backgroundColor:
                          pending ? palette.ice : palette.snowbank,
                      onPressed: () {
                        setState(() {
                          appliedYearIndex = currentYearIndex;
                          appliedSeasonIndex = currentSeasonIndex;
                        });
                        gotoPage(
                            context: context,
                            newPage: SeasonalScreen(
                              seasonType: seasonType,
                              year: int.parse(year),
                            ));
                      },
                      child: Text(
                        pending
                            ? '${_searchWord(locale)} ${seasonLabel(seasonType, locale)} $year'
                            : S.current.Search_By_Season,
                        textAlign: TextAlign.center,
                        style: buttonStyle,
                      ),
                    ),
                    builder: (context, child) => Transform.scale(
                      scale: _pulseScale.value,
                      // Transform loosens the tight width from the
                      // SizedBox above; restore it so Search fills
                      // the card instead of shrink-wrapping.
                      child: SizedBox(width: double.infinity, child: child),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      SB.h10,
      Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: SeasonalWidget.horizPadding),
        child: Align(
          alignment: Alignment.centerRight,
          child: ShadowButton(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            backgroundColor: palette.snowbank,
            onPressed: () => gotoPage(
              context: context,
              newPage: WeeklySchedulePage(
                seasonType: seasonType,
                year: int.tryParse(year) ?? DateTime.now().year,
              ),
            ),
            child: Text(
              S.current.WeeklyAnime,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.glacier,
              ),
            ),
          ),
        ),
      ),
    ];
  }
}
