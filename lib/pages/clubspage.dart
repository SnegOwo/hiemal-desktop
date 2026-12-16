import 'package:hiemal/widgets/common/app_refresh_indicator.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/malclubs.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/club/clublistwidget.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/homeappbar.dart';
import 'package:hiemal/widgets/loading/shimmerwidget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

import '../constant.dart';

class ClubsPage extends StatefulWidget {
  final bool hideAppBar;
  const ClubsPage({Key? key, this.hideAppBar = false}) : super(key: key);

  @override
  _ClubsPageState createState() => _ClubsPageState();
}

class _ClubsPageState extends State<ClubsPage> {
  // Bottom strip height (63 content + fade tail); the pinned bar is static
  // (no floating/expanded shrink), so toolbar + this is its exact height
  // at every scroll offset — the below-bar fade starts flush there.
  static const double _bottomHeight =
      63 + HiemalFadeStrip.defaultTail;
  bool hasOpened = false;
  ClubListHtml? clubListHtml;

  @override
  void initState() {
    super.initState();
    startOpeningAnimation();
    getClubsInfo();
  }

  getClubsInfo([bool fromCache = false]) async {
    clubListHtml = await getClubs(fromCache: fromCache);
    if (mounted) setState(() {});
  }

  Future<ClubListHtml?> getClubs({bool fromCache = true}) async {
    var _clubs = await MalClub.getClubs(fromCache: fromCache);
    if (shouldUpdateContent(
        result: _clubs, timeinHours: user.pref.cacheUpdateFrequency[1])) {
      return await getClubs(fromCache: false);
    } else {
      return _clubs;
    }
  }

  startOpeningAnimation() {
    Future.delayed(Duration(milliseconds: 10)).then((value) {
      if (mounted) {
        setState(() {
          hasOpened = true;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hideAppBar) {
      return _buildClubPage();
    }
    final isTablet = ResponsiveHelper.isTabletOrLarger(context);
    final fabRightPosition = isTablet ? 50.0 : 30.0;
    final fabBottomPosition = isTablet ? 20.0 : 10.0;

    return Stack(
      children: [
        AnimatedOpacity(
          opacity: hasOpened ? 1 : 0,
          duration: Duration(milliseconds: 300),
          child: _buildClubPage(),
        ),
        Positioned(
          bottom: fabBottomPosition,
          right: fabRightPosition,
          // Press-scale pill (same treatment as the forum FAB): Listener
          // scale only, the FAB keeps its own tap.
          child: HiemalPressScale(
            child: FloatingActionButton(
              elevation: 0, highlightElevation: 0, disabledElevation: 0,
              hoverElevation: 0, focusElevation: 0,
              shape: StadiumBorder(
                  side: BorderSide(
                      color: HiemalPalette.of(context).rimeStrong)),
              backgroundColor: HiemalPalette.of(context).drift,
              foregroundColor: HiemalPalette.of(context).glacier,
              onPressed: () => launchURLWithConfirmation(
                  '${CredMal.htmlEnd}clubs.php?action=create',
                  context: context),
              child: Icon(Icons.add),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildClubPage() {
    final isTablet = ResponsiveHelper.isTabletOrLarger(context);

    if (widget.hideAppBar || isTablet) {
      return AppRefreshIndicator(
        onRefresh: () async {
          getClubsInfo();
        },
        child: _buildClubContent(isTablet),
      );
    }

    return Stack(
      children: [
        NestedScrollView(
          headerSliverBuilder: (_, __) => [_buildAppBar()],
          body: AppRefreshIndicator(
            onRefresh: () async {
              getClubsInfo();
            },
            child: _buildClubContent(isTablet),
          ),
        ),
        // Flush with the static pinned bar's bottom edge (see _bottomHeight).
        HiemalBelowBarFade(
          top: MediaQuery.paddingOf(context).top +
              kToolbarHeight +
              _bottomHeight,
        ),
      ],
    );
  }

  SliverLayoutBuilder _buildAppBar() {
    final barHeight = MediaQuery.paddingOf(context).top +
        kToolbarHeight +
        _bottomHeight;
    return SliverLayoutBuilder(
      builder: (p0, c) => SliverAppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        automaticallyImplyLeading: false,
        pinned: true,
        // Frost edge-to-edge behind title and strip, full static bar
        // height: the bottom edge matches the fade's first pixel.
        flexibleSpace: FlexibleSpaceBar(
          background: Stack(children: [
            HiemalTitleRowBackdrop(height: barHeight),
          ]),
        ),
        title: Padding(
          padding: const EdgeInsets.only(bottom: 5.0),
          child: AppBarHome(
            onUiChange: () {
              if (mounted) setState(() {});
            },
          ),
        ),
        titleSpacing: 0.0,
        bottom: _buildHeaderWidget(),
        toolbarHeight: kToolbarHeight,
        actions: [SB.z],
      ),
    );
  }

  PreferredSize _buildHeaderWidget() {
    final isTablet = ResponsiveHelper.isTabletOrLarger(context);
    final horizontalPadding = ResponsiveHelper.getHorizontalPadding(context);

    return PreferredSize(
      preferredSize: Size(double.infinity, _bottomHeight),
      child: HiemalFadeStrip.pinnedBar(
        child: Padding(
        padding: EdgeInsets.only(
          bottom: 6,
          top: 7.0,
          left: isTablet ? horizontalPadding : 0,
          right: isTablet ? horizontalPadding : 0,
        ),
        child: Container(
          height: 50,
          child: Center(
            child: Text(
              S.current.Clubs,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildClubContent(bool isTablet) {
    final contentPadding = ResponsiveHelper.getContentPadding(context);

    if (clubListHtml?.clubs == null) {
      return ShimmerWidget();
    }

    if (clubListHtml!.clubs!.isEmpty) {
      return showNoContent();
    }

    return SingleChildScrollView(
      child: Padding(
        padding: isTablet ? contentPadding : EdgeInsets.zero,
        child: ClubListWidget(
          clubListHtml: clubListHtml!,
        ),
      ),
    );
  }
}
