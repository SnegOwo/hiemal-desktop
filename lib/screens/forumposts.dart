import 'package:auto_size_text/auto_size_text.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/malforum.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/widgets/forum/nextprev.dart';
import 'package:hiemal/widgets/headerwidget.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/forum/postwidget.dart';
import 'package:hiemal/widgets/home/accordion.dart';
import 'package:hiemal/widgets/home/bookmarks_widget.dart';
import 'package:hiemal/widgets/selectbottom.dart';
import 'package:hiemal/widgets/shimmecolor.dart';
import 'package:hiemal/widgets/web/c_webview.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shimmer/shimmer.dart';

import 'generalsearchscreen.dart';

class ForumPostsScreen extends StatefulWidget {
  final ForumTopicsData? topic;
  final bool isEmptyTopic;
  final VoidCallback? onUiChange;
  final bool showOnlyPosts;
  final bool showAppbar;
  const ForumPostsScreen(
      {Key? key,
      this.topic,
      this.isEmptyTopic = false,
      this.showOnlyPosts = false,
      this.showAppbar = true,
      this.onUiChange})
      : super(key: key);
  @override
  _ForumPostsScreenState createState() => _ForumPostsScreenState();
}

class _ForumPostsScreenState extends State<ForumPostsScreen> {
  final DateFormat dateFormat = new DateFormat('EEE, MMM d, yyyy');
  final postLimit = 14;
  int pageIndex = 0;
  AutoScrollController? _autoScrollController;
  ForumTopicsData? topic;
  SearchStage loadcontent = SearchStage.started;
  ForumTopicsData sampleTopic = ForumTopicsData(
      title: "What anime do yo like the most?",
      createdAt: DateTime.now(),
      createdBy: ForumUser(name: "OV3RKILL"),
      numberOfPosts: 0);
  String sortType = S.current.Oldest;
  List<String> sortTypeValues = [S.current.Oldest, S.current.Newest];
  bool enableShare = false;
  Set<ForumTopicPost> selectedPosts = {};
  Future<ForumTopicData?>? _topicFuture;

  @override
  void initState() {
    super.initState();
    topic = widget.topic;
    _autoScrollController = AutoScrollController(
      viewportBoundaryGetter: () =>
          Rect.fromLTRB(0, 100, 0, MediaQuery.of(context).padding.bottom),
    );
    _fetchTopicData();
  }

  void _fetchTopicData() {
    int offset = (pageIndex -
                (sortType == S.current.Newest
                    ? (((topic?.numberOfPosts ?? 0) - postLimit) / postLimit)
                        .ceil()
                    : 0))
            .abs() *
        postLimit;

    bool fromCache = sortType == S.current.Newest
        ? (pageIndex != 0)
        : (widget.topic?.numberOfPosts != null
            ? (pageIndex !=
                ((widget.topic!.numberOfPosts! / postLimit).ceil() - 1))
            : true);

    _topicFuture = getForumTopic(offset: offset, fromCache: fromCache);
  }

  Future<ForumTopicData?> getForumTopic(
      {int offset = 0, bool fromCache = true}) async {
    // await Future.delayed(const Duration(milliseconds: 500));
    ForumTopicData? _topicDetailed;
    try {
      _topicDetailed = await MalForum.getForumTopicDetail(topic!.id!,
          offset: offset, fromCache: fromCache, limit: postLimit);

      if (shouldUpdateContent(result: _topicDetailed, timeinHoursD: 0.5)) {
        _topicDetailed = await MalForum.getForumTopicDetail(topic!.id!,
            offset: offset, fromCache: false, limit: postLimit);
      }
    } catch (e) {
      logHiemal(e);
      showToast(S.current.Couldnt_connect_network);
    }
    return _topicDetailed;
  }

  void changePage(int index) {
    if (enableShare) return;
    _autoScrollController
        ?.animateTo(0,
            curve: Curves.ease, duration: Duration(milliseconds: 600))
        .then((value) {
      setState(() {
        pageIndex = index;
        _fetchTopicData();
      });
    });
  }

  void changeSortType(String value) {
    if (enableShare) return;
    if (mounted)
      setState(() {
        sortType = value;
        _fetchTopicData();
      });
  }

  @override
  void dispose() {
    super.dispose();
    _autoScrollController?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: Align(
        alignment: Alignment.bottomRight,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ..._bookmarkFloating(),
            _buildFloatingAction(),
          ],
        ),
      ),
      body: WillPopWidget(
        child: futurePostCustomScrollViewBuilder(),
        onWillPop: () async {
          if (enableShare) {
            selectedPosts = {};
            enableShare = false;
            setState(() {});
            return false;
          }
          if (widget.onUiChange != null) {
            widget.onUiChange!();
          }
          return true;
        },
      ),
    );
  }

  List<Widget> _bookmarkFloating() {
    if (topic?.id != null)
      return [
        BookMarkFloatingButton(
            type: BookmarkType.forumTopics, id: topic!.id!, data: topic),
        SB.h10,
      ];
    return [];
  }

  Widget _buildFloatingAction() {
    final p = HiemalPalette.of(context);
    return FloatingActionButton(
      elevation: 0, highlightElevation: 0, disabledElevation: 0,
      hoverElevation: 0, focusElevation: 0,
      shape: StadiumBorder(side: BorderSide(color: p.rimeStrong)),
      backgroundColor: p.drift, foregroundColor: p.glacier,
      onPressed: topic?.id == null
          ? null
          : () => launchWebView(
              "${CredMal.htmlEnd}forum/?action=message&topic_id=${widget.topic!.id}"),
      child: Icon(Icons.post_add),
    );
  }

  Widget get sliverHeader {
    if (widget.showOnlyPosts) return SB.lz;
    return (topic == null || widget.isEmptyTopic)
        ? SB.lz
        : headerWidget(forumTopic: topic);
  }

  Widget _customScrollView(List<Widget> slivers) {
    return Scrollbar(
      child: CustomScrollView(
        controller: _autoScrollController,
        slivers: slivers,
      ),
    );
  }

  Widget futurePostCustomScrollViewBuilder() {
    logHiemal(((topic?.numberOfPosts ?? 0) / postLimit).ceil());
    int offset = (pageIndex -
                (sortType.equals(S.current.Newest)
                    ? (((topic?.numberOfPosts ?? 0) - postLimit) / postLimit)
                        .ceil()
                    : 0))
            .abs() *
        postLimit;
    return Padding(
      padding: EdgeInsets.only(top: 0),
      child: FutureBuilder<ForumTopicData?>(
        future: _topicFuture,
        builder: (context, snapshot) {
          logHiemal(snapshot.connectionState);
          if (snapshot.hasData &&
              (snapshot.connectionState == ConnectionState.done ||
                  enableShare)) {
            return snapshot.data?.posts == null || snapshot.data!.posts!.isEmpty
                ? _customScrollView([
                    sliverHeader,
                    _sliverWidgets([showNoContent()]),
                    SB.lh120,
                  ])
                : _customScrollView([
                    sliverHeader,
                    _sliverWidgets([pollWidget(snapshot.data?.poll)]),
                    SB.lh10,
                    PostWidgetBuilder(
                      offset: offset,
                      postLimit: postLimit,
                      postList: snapshot.data!.posts,
                      controller: _autoScrollController!,
                      reverse: sortType.equals(S.current.Newest),
                      showOnlyPosts: widget.showOnlyPosts,
                      onPostsSelected: (_selectedPosts) {
                        selectedPosts = _selectedPosts;
                        if (_selectedPosts.isNotEmpty) {
                          setState(() {
                            enableShare = true;
                          });
                        } else {
                          setState(() {
                            enableShare = false;
                          });
                        }
                      },
                    ),
                    _sliverWidgets([
                      (snapshot.data?.posts != null)
                          ? nextpreviousbtn()
                          : const SizedBox(),
                      SB.h120,
                    ]),
                  ]);
          } else {
            return _customScrollView([
              sliverHeader,
              _sliverWidgets([
                SB.h30,
                loadingCenter(),
                SB.h120,
              ])
            ]);
          }
        },
      ),
    );
  }

  Widget _sliverWidgets(List<Widget> children) {
    return SliverList(delegate: SliverChildListDelegate(children));
  }

  Widget shimmerColor({required Widget child}) {
    var colors = ShimmerColors.fromContext(context);
    return Shimmer.fromColors(
      child: child,
      baseColor: colors.baseColor,
      highlightColor: colors.highlightColor,
    );
  }

  Widget pollWidget(ForumTopicPoll? poll) {
    double totalVotes = 1;
    if (poll?.options != null && poll!.options!.isNotEmpty) {
      totalVotes +=
          poll.options!.map((e) => e.votes!).reduce((v1, v2) => v1 + v2);
    }
    return poll?.question == null
        ? const SizedBox()
        : Padding(
            padding: EdgeInsets.symmetric(vertical: 7, horizontal: 14),
            child: Material(
              shape: RoundedRectangleBorder(
                borderRadius: HiemalShape.card,
                side: BorderSide(color: HiemalPalette.of(context).rime),
              ),
              child: Container(
                padding: EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      height: 5,
                    ),
                    Accordion(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        itemBuilder: (context, index) => Padding(
                          padding:
                              EdgeInsets.symmetric(horizontal: 17, vertical: 7),
                          child: Container(
                            width: double.infinity,
                            constraints: BoxConstraints(minHeight: 30),
                            child: optionWidget(
                                options: poll!.options!.elementAt(index),
                                totalVotes: totalVotes),
                          ),
                        ),
                        itemCount: poll!.options!.length,
                      ),
                      title: "${S.current.Poll_Question}: ${poll.question}",
                    )
                  ],
                ),
              ),
            ),
          );
  }

  Widget optionWidget(
      {required ForumTopicOptions options, double totalVotes = 1.0}) {
    final palette = HiemalPalette.of(context);
    double votes = (options.votes ?? 0.0) + 0.0;
    final fraction =
        totalVotes <= 0 ? 0.0 : (votes / totalVotes).clamp(0.0, 1.0);
    logHiemal((votes / totalVotes) * 100);
    // GenreTile bar pattern: rime track, glacier fill, pill corners.
    Widget bar(double widthFactor) => FractionallySizedBox(
          heightFactor: 1,
          widthFactor: widthFactor,
          child: ClipRRect(
            borderRadius: HiemalShape.pill,
            child: ColoredBox(color: palette.glacier),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: title(options.text! +
                  " (${((votes / totalVotes) * 100).toStringAsFixed(2)} %)"),
            ),
            SB.w10,
            title("${votes.toInt()}"),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 3,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: palette.rime,
            borderRadius: HiemalShape.pill,
          ),
          child: HiemalMotion.reduceMotion(context)
              ? bar(fraction)
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: fraction),
                  duration: HiemalMotion.large,
                  curve: HiemalMotion.enter,
                  builder: (context, value, _) => bar(value),
                ),
        ),
      ],
    );
  }

  PreferredSizeWidget showPageWidget({required int noOfPosts}) {
    return PreferredSize(
      preferredSize: Size.fromHeight(50),
      child: _pageWidgetContent(noOfPosts),
    );
  }

  Widget _pageWidgetContent(int noOfPosts) {
    return Padding(
      padding: EdgeInsets.only(top: 10, bottom: 10),
      child: HeaderWidget(
        selectedIndex: pageIndex,
        driftOffset: 80.0,
        shouldAnimate: false,
        defaultBgColor: Colors.transparent,
        header: List.generate(
                (noOfPosts / postLimit).ceil(), (i) => (i + 1).toString())
            .toList(),
        onPressed: (value) {
          changePage(value);
        },
        fontSize: 16,
      ),
    );
  }

  Widget nextpreviousbtn() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30.0),
      child: NextPreviousRow(
        onPrevious: pageIndex == 0
            ? null
            : () {
                if (pageIndex > 0) changePage(pageIndex - 1);
              },
        onNext: (topic?.numberOfPosts != null &&
                (pageIndex >= (topic!.numberOfPosts! / postLimit).ceil() - 1))
            ? null
            : () {
                changePage(pageIndex + 1);
              },
      ),
    );
  }

  bool get showBottom =>
      !(topic?.numberOfPosts != null && topic!.numberOfPosts! <= postLimit);

  Widget headerWidget({ForumTopicsData? forumTopic}) {
    if (!widget.showAppbar) {
      return SliverToBoxAdapter(child: _buildTabletHeader(forumTopic));
    }
    return SliverLayoutBuilder(builder: (context, c) {
      return SliverAppBar(
        elevation: 0, scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        titleTextStyle: forumTitleStyle(context),
        pinned: true,
        floating: false,
        snap: false,
        automaticallyImplyLeading:
            widget.showAppbar &&
                selectedPosts.length <= 0 &&
                !ShellScope.of(context),
        title: selectedPosts.length > 0
            ? _sharePrefix
            : (c.scrollOffset > 120 ? Text(forumTopic?.title ?? '') : null),
        actions: (selectedPosts.length > 0)
            ? _shareWidget()
            : [
                if (topic?.numberOfPosts != null)
                  SelectButton(
                    popupText: S.current.Order_by,
                    child: Icon(Icons.sort),
                    options: sortTypeValues,
                    selectedOption: sortType,
                    onChanged: (value) => changeSortType(value),
                  ),
                if (widget.showAppbar) searchIconButton(context),
                SB.w20,
              ],
        expandedHeight: showBottom ? 270 : 230,
        // Fade tail inside the bottom slot (forumpage pattern): content
        // dissolves under the bar instead of slicing at its bottom edge.
        // At rest the tail sits at the expanded bar's bottom, so the
        // first post starts exactly where the tail ends.
        bottom: showBottom
            ? PreferredSize(
                preferredSize: Size.fromHeight(
                    50 + HiemalFadeStrip.defaultTail),
                child: HiemalFadeStrip.pinnedBar(
                  child: SizedBox(
                    height: 50,
                    child: _pageWidgetContent(topic?.numberOfPosts ?? 0),
                  ),
                ),
              )
            : HiemalFadeStrip.bottomFade(),
        flexibleSpace: FlexibleSpaceBar(
          background: Stack(children: [
            headerBackground(forumTopic),
            // Collapsing bar: frost behind the title row fades in as the
            // bar collapses (title appears past 120dp of scroll).
            HiemalTitleRowBackdrop(
              height: MediaQuery.paddingOf(context).top + kToolbarHeight,
              collapseDriven: true,
            ),
          ]),
        ),
      );
    });
  }

  Widget _buildTabletHeader(ForumTopicsData? forumTopic) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: 30),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ForumPostHeader(
                  dateFormat: dateFormat,
                  forumTopic: forumTopic,
                ),
              ),
              if (topic?.numberOfPosts != null)
                SelectButton(
                  popupText: S.current.Order_by,
                  child: Icon(Icons.sort),
                  options: sortTypeValues,
                  selectedOption: sortType,
                  onChanged: (value) => changeSortType(value),
                ),
            ],
          ),
        ),
        if (showBottom)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: showPageWidget(noOfPosts: topic?.numberOfPosts ?? 0),
          ),
        Divider(thickness: 1),
      ],
    );
  }

  Widget headerBackground(ForumTopicsData? forumTopic) {
    return FlexibleSpaceBar(
      background: Padding(
        padding: const EdgeInsets.only(
            top: 100.0, left: 15, right: 15, bottom: 20.0),
        child: ForumPostHeader(
          dateFormat: dateFormat,
          forumTopic: forumTopic,
        ),
      ),
    );
  }

  Widget get _sharePrefix {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        IconButton(
          onPressed: () {
            setState(() {
              selectedPosts = {};
              enableShare = false;
            });
          },
          icon: Icon(Icons.cancel_rounded),
        ),
        SB.w20,
        Text("${selectedPosts.length} selected")
      ],
    );
  }

  List<Widget> _shareWidget() {
    return [
      IconButton(
        onPressed: () {
          Clipboard.setData(ClipboardData(text: getShareableContent()));
          showToast(S.current.Copied_to_Clipboard);
          setState(() {
            selectedPosts = {};
            enableShare = false;
          });
        },
        icon: Icon(selectedPosts.length > 1 ? Icons.copy_all : Icons.copy),
      ),
      IconButton(
        onPressed: () async {
          await Share.share(getShareableContent(),
              subject: "MyAnimeList Forums - Hiemal");
          setState(() {
            selectedPosts = {};
            enableShare = false;
          });
        },
        icon: Icon(Icons.share),
      ),
      SB.w20,
    ];
  }

  String getShareableContent() {
    return selectedPosts.length == 1
        ? selectedPosts.first.toString()
        : "${S.current.No_of_Posts}: ${selectedPosts.length} \n" +
            selectedPosts.map((e) => e.toString()).reduce((p1, p2) => p1 + p2);
  }
}

TextStyle forumTitleStyle(BuildContext context) => TextStyle(
    fontFamily: 'Geist', fontSize: 17, fontWeight: FontWeight.w700,
    color: HiemalPalette.of(context).glacier);

TextStyle forumMetaStyle(BuildContext context) => TextStyle(
    fontFamily: 'Geist', fontSize: 12, fontWeight: FontWeight.w500,
    color: HiemalPalette.of(context).flurry);

class ForumPostHeader extends StatelessWidget {
  const ForumPostHeader({
    super.key,
    required this.dateFormat,
    this.forumTopic,
    this.titleStyle,
    this.sizedbox,
  });
  final ForumTopicsData? forumTopic;
  final DateFormat dateFormat;
  final TextStyle? titleStyle;
  final SizedBox? sizedbox;

  @override
  Widget build(BuildContext context) {
    final meta = forumMetaStyle(context);
    String? formattedDate;
    if (forumTopic?.lastPostCreatedAt != null) {
      formattedDate = dateFormat.format(forumTopic!.lastPostCreatedAt!);
    } else {
      if (forumTopic is ForumHtml) {
        var _topic = forumTopic as ForumHtml;
        if (_topic.lastPostTime != null) formattedDate = _topic.lastPostTime!;
      }
    }
    final lastPostTime =
        '${formattedDate != null ? ' · ${formattedDate}' : ''}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 75.0),
          child: AutoSizeText(
            forumTopic?.title ?? '',
            style: titleStyle ?? forumTitleStyle(context),
          ),
        ),
        sizedbox ?? const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(
              '${forumTopic?.createdBy?.name ?? ""}$lastPostTime',
              style: meta, maxLines: 1, overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.start,
            )),
            const SizedBox(width: 8),
            Text(
              (forumTopic?.numberOfPosts?.toString() ?? "0") + " Posts",
              style: meta,
              textAlign: TextAlign.end,
            )
          ],
        ),
      ],
    );
  }
}
