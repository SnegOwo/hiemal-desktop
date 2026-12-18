import 'package:hiemal/widgets/common/app_refresh_indicator.dart';
import 'dart:convert';

import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/animedetailed/reviewpage.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/listsortfilter.dart';
import 'package:hiemal/widgets/loading/expandedwidget.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:hiemal/widgets/user/customizedlist.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:line_icons/line_icons.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/loading/skeleton.dart';

class CustomSearchInput {
  final int offset;
  final bool fromCache;
  final SortFilterDisplay sortFilterDisplay;
  final SortFilterDisplay? prevSortFilterDisplay;

  CustomSearchInput({
    required this.offset,
    required this.sortFilterDisplay,
    required this.fromCache,
    this.prevSortFilterDisplay,
  });
}

class UserContentBuilder extends StatefulWidget {
  static const String serviceName = 'UserContentBuilder';
  final String category;
  final String username;
  final String? refreshKey;
  final String? optionsCacheKey;
  final ValueChanged<int>? countChange;
  final EdgeInsets? listPadding;
  final ScrollController? controller;
  final SortOption? sortOption;
  final Future<List<BaseNode>> Function(CustomSearchInput) customFuture;
  final int pageSize;

  const UserContentBuilder({
    this.category = "anime",
    required this.username,
    Key? key,
    this.refreshKey,
    this.countChange,
    this.listPadding,
    this.controller,
    required this.customFuture,
    this.pageSize = 300,
    this.optionsCacheKey,
    this.sortOption,
  }) : super(key: key);

  @override
  _UserContentBuilderState createState() => _UserContentBuilderState();
}

class _UserContentBuilderState extends State<UserContentBuilder>
    with AutomaticKeepAliveClientMixin {
  late String key;
  List<BaseNode>? contentList;
  SearchStage research = SearchStage.notstarted;
  late String refKey;
  SortFilterDisplay? _sortFilterDisplay;
  SortFilterDisplay? _prevSortFilterDisplay;
  bool _enableSearch = false;
  TextEditingController _searchController = TextEditingController();
  final _searchNode = FocusNode();
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    refKey = MalAuth.codeChallenge(10);
    key = '${widget.category}-${widget.username}';
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sortFilterDisplay == null) {
      _setSortFilterDisplayFuture();
    }
  }

  void _setSortFilterDisplayFuture() async {
    _sortFilterDisplay =
        await SortFilterDisplay.fromCache(_cacheKey, key, _defaultObject());
    _sortFilterDisplay =
        _sortFilterDisplay!.copyWith(category: widget.category);
    logHiemal('SortFilterDisplay: $_cacheKey ${jsonEncode(_sortFilterDisplay)}');
    if (widget.sortOption != null) {
      _sortFilterDisplay = _sortFilterDisplay!.copyWith(
        sort: widget.sortOption!,
      );
    }
    if (mounted) setState(() {});
  }

  String get _cacheKey =>
      UserContentBuilder.serviceName + (widget.optionsCacheKey ?? '');

  SortFilterDisplay _defaultObject() {
    final isTablet = ResponsiveHelper.isTabletOrLarger(context);
    return SortFilterDisplay(
      sort: SortOption(name: 'Updated At', value: 'list_updated_at'),
      displayOption: DisplayOption(
        displayType: isTablet ? DisplayType.grid : user.pref.defaultDisplayType,
        displaySubType:
            isTablet ? DisplaySubType.compact : DisplaySubType.comfortable,
        gridCrossAxisCount: ResponsiveHelper.getCrossAxisCount(context),
      ),
      filterOutputs: {},
    );
  }

  Future<List<BaseNode>> getContentList({
    int offset = 0,
    bool fromCache = false,
  }) async {
    try {
      final sortFilterDisplay = _sortFilterDisplay!.copyWith(
        display: (_sortFilterDisplay?.displayOption.displaySubType ==
                    DisplaySubType.custom &&
                widget.category.notEquals('anime'))
            ? _sortFilterDisplay?.displayOption.copyWith(
                displayType: DisplayType.list_vert,
                displaySubType: DisplaySubType.comfortable,
              )
            : _sortFilterDisplay?.displayOption,
      );
      _sortFilterDisplay = sortFilterDisplay.clone();
      return _getFuture(fromCache, sortFilterDisplay, offset);
    } catch (e) {
      logHiemal(e);
      showToast(S.current.Couldnt_connect_network);
      return [];
    }
  }

  Future<List<BaseNode>> _getFuture(
    bool fromCache,
    SortFilterDisplay sortFilterDisplay,
    int offset,
  ) {
    return widget.customFuture(
      CustomSearchInput(
        offset: offset,
        sortFilterDisplay: sortFilterDisplay,
        fromCache: fromCache,
        prevSortFilterDisplay: _prevSortFilterDisplay,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant UserContentBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (shouldRefresh(oldWidget)) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (_isRefreshing) return;
    logHiemal('Refreshing');
    _isRefreshing = true;
    refKey = MalAuth.codeChallenge(10);
    if (mounted) setState(() {});

    await Future.delayed(const Duration(milliseconds: 500));
    _isRefreshing = false;
  }

  bool shouldRefresh(UserContentBuilder oldWidget) {
    return widget.category != oldWidget.category ||
        widget.refreshKey != oldWidget.refreshKey;
  }

  Widget _frostMessage(Widget child) => SizedBox.expand(
        child: ColoredBox(
          color: HiemalPalette.of(context).frost,
          child: Center(child: child),
        ),
      );

  /// First-page placeholder shaped like the list it replaces: rounded
  /// poster cards in the configured column count for grids, or poster +
  /// text rows for a vertical list. No viewport: this also sits in a
  /// SliverFillRemaining slot, where a ListView breaks intrinsic queries,
  /// so the rows are positioned and clipped instead.
  Widget _loadingSkeleton() {
    final option = _sortFilterDisplay?.displayOption;
    final palette = HiemalPalette.of(context);
    final isGrid = option == null || option.displayType == DisplayType.grid;
    final crossAxisCount = option?.gridCrossAxisCount ??
        ResponsiveHelper.getCrossAxisCount(context);
    final rowHeight = isGrid
        ? (option?.gridHeight ?? 280).clamp(120.0, 420.0).toDouble()
        : 112.0;
    final rowCount = isGrid ? 4 : 6;
    return SizedBox.expand(
      child: ColoredBox(
        color: palette.frost,
        // One shimmer ticker for the whole placeholder grid, not one per
        // shape (and none at all under reduced motion).
        child: SkeletonShimmer(
          ClipRect(
            child: Stack(
              children: [
                for (var row = 0; row < rowCount; row++)
                  Positioned(
                    top: row * rowHeight,
                    left: 0,
                    right: 0,
                    height: rowHeight,
                    child: isGrid
                        ? _skeletonGridRow(crossAxisCount, palette)
                        : _skeletonListRow(palette),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _skeletonGridRow(int crossAxisCount, HiemalPalette palette) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          for (var i = 0; i < crossAxisCount; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.drift,
                          borderRadius: HiemalShape.poster,
                        ),
                      ),
                    ),
                    // Score chip, metadata chip, and title line hints in
                    // the same spots the real compact card puts them.
                    Positioned(
                      top: 10,
                      left: 10,
                      child: _skeletonPill(palette, 58, 16),
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: _skeletonPill(palette, 34, 16),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 34,
                      child: _skeletonPill(palette, null, 11),
                    ),
                    Positioned(
                      left: 12,
                      bottom: 14,
                      child: _skeletonPill(palette, 64, 10),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _skeletonListRow(HiemalPalette palette) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: palette.drift,
              borderRadius: HiemalShape.tile,
            ),
            child: const SizedBox(width: 58, height: 82),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _skeletonPill(palette, 170, 13),
                const SizedBox(height: 9),
                _skeletonPill(palette, 96, 10),
                const SizedBox(height: 7),
                _skeletonPill(palette, 130, 10),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _skeletonPill(HiemalPalette palette, double? width, double height) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: palette.snowbank,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
  }

  /// Search/sort row band over the top of the list.
  static const double _subHeaderHeight = 35;

  /// One standard row gap: below the band and between rows.
  static const double _rowGap = 12;

  @override
  Widget build(BuildContext context) {
    if (_sortFilterDisplay == null) return _loadingSkeleton();
    return AppRefreshIndicator(
      onRefresh: _refresh,
      // Frost surface: an empty/error/loading list must never fall through
      // to a default (grey/white) Material surface behind the viewport.
      child: ColoredBox(
        color: HiemalPalette.of(context).frost,
        child: Stack(
        children: [
          Padding(
            padding: widget.listPadding ??
                const EdgeInsets.only(top: _subHeaderHeight + _rowGap),
            child: InfinitePagination(
              scrollController: widget.controller,
              refKey: _sortFilterDisplay?.refKey(refKey),
              future: (offset) => getContentList(offset: offset),
              firstPageProgressIndicatorBuilder: (_) => _loadingSkeleton(),
              firstPageErrorIndicatorBuilder: (_) => _frostMessage(
                  showNoContent(text: S.current.Error_Loading_Content)),
              noItemsFoundIndicatorBuilder: (_) =>
                  _frostMessage(showNoContent()),
              pageSize: widget.pageSize,
              displayType: _sortFilterDisplay!.displayOption.displayType,
              countChange: widget.countChange,
              customFilterKey: '${_sortFilterDisplay!.filterOutputs.isEmpty}',
              enableCustomFilter:
                  _enableSearch && _searchController.text.isNotBlank,
              customFilterBuilder: (items) {
                var list = items.expand((e) => e).toList();
                if (_enableSearch && _searchController.text.isNotBlank) {
                  list = searchBaseNodes(list, _searchController.text);
                }
                return list;
              },
              gridChildCount:
                  _sortFilterDisplay!.displayOption.gridCrossAxisCount,
              itemBuilder: (_, item, index) {
                return buildBaseNodePageItem(
                  widget.category,
                  item,
                  index,
                  _sortFilterDisplay!.displayOption.displayType,
                  showEdit: widget.username.equals("@me"),
                  displaySubType:
                      _sortFilterDisplay!.displayOption.displaySubType,
                  gridAxisCount:
                      _sortFilterDisplay!.displayOption.gridCrossAxisCount,
                  gridHeight: _sortFilterDisplay!.displayOption.gridHeight,
                  id: _sortFilterDisplay!.displayOption.id,
                );
              },
            ),
          ),
          SizedBox(
            width: MediaQuery.of(context).size.width,
            child: Material(
              color: HiemalPalette.of(context).frost,
              child: _listSubHeaderWidget(),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _listSubHeaderWidget() {
    // No vertical padding: the band starts flush under the pinned bar, so the
    // list's own top padding (band + one row gap) sets the rhythm.
    return Container(
      key: const ValueKey('user-list-subheader'),
      width: double.infinity,
      height: _subHeaderHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15.0),
        child: SizedBox(
          height: 29.0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _searchButton(),
              _sortDisplayRefresh(),
            ],
          ),
        ),
      ),
    );
  }

  ShadowButton _searchButton() {
    return ShadowButton(
      onPressed: _onStartSearch,
      padding: EdgeInsets.zero,
      shape: _enableSearch
          ? RoundedRectangleBorder(
              side: BorderSide(
                color: Theme.of(context).dividerColor,
                width: 1.0,
              ),
              borderRadius: BorderRadius.circular(32))
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconButton(
            onPressed: _onStartSearch,
            icon: Icon(
              Icons.search,
              size: 16.0,
            ),
          ),
          ExpandedSection(
            axis: Axis.horizontal,
            expand: _enableSearch,
            child: SizedBox(
              width: 80.0,
              height: 27.0,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 8.0, horizontal: 0.0),
                child: TextFormField(
                  controller: _searchController,
                  focusNode: _searchNode,
                  style: Theme.of(context).textTheme.bodySmall,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
          ),
          ExpandedSection(
            axis: Axis.horizontal,
            expand: _enableSearch,
            child: IconButton(
              onPressed: () {
                _searchNode.unfocus();
                if (mounted)
                  setState(() {
                    _enableSearch = false;
                  });
              },
              icon: Icon(Icons.clear, size: 16.0),
            ),
          )
        ],
      ),
    );
  }

  void _onStartSearch() {
    if (!_enableSearch) {
      _searchNode.requestFocus();
      if (mounted)
        setState(() {
          _enableSearch = true;
        });
    }
  }

  Widget _sortDisplayRefresh() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ShadowButton(
          onPressed: () {},
          padding: EdgeInsets.symmetric(horizontal: 5.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _refreshButton(),
              VerticalDivider(thickness: 1),
              _sortBySelect(),
            ],
          ),
        ),
      ],
    );
  }

  InkWell _refreshButton() {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _refresh,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 5),
        child: Icon(Icons.refresh, size: 18.0),
      ),
    );
  }

  Widget _sortBySelect() {
    final filterOutputs = _sortFilterDisplay!.filterOutputs;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        showSortFilterDisplayModal(
          context: context,
          sortFilterDisplay: _sortFilterDisplay!.clone(),
          onSortFilterChange: _changeDropDownValue,
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 5),
        child: Icon(
            filterOutputs.isEmpty
                ? LineIcons.filter
                : filterLengthIcon(filterOutputs.length),
            size: 18.0),
      ),
    );
  }

  void _changeDropDownValue(SortFilterDisplay value) {
    _prevSortFilterDisplay = _sortFilterDisplay!.clone();
    _sortFilterDisplay = value.clone();
    value.toCache(_cacheKey, key);
    if (mounted) setState(() {});
  }

  @override
  bool get wantKeepAlive => true;
}
