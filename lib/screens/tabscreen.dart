import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/shimmecolor.dart';
import 'package:flutter/material.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

class TabScreen<T> extends StatefulWidget {
  final String title;
  final Widget Function(T?) header;
  final Map<String, Widget> Function(T?) tabs;
  final String primaryCategory;
  final Future<T> future;
  final List<Widget>? Function(T?)? actions;
  final Widget? Function(T?)? floatingActionButton;
  const TabScreen({
    Key? key,
    required this.header,
    required this.tabs,
    this.primaryCategory = "anime",
    required this.future,
    required this.title,
    this.actions,
    this.floatingActionButton,
  }) : super(key: key);

  @override
  _TabScreenState<T> createState() => _TabScreenState<T>();
}

class _TabScreenState<T> extends State<TabScreen<T>> {
  late Future<T> future;

  @override
  void initState() {
    super.initState();

    future = widget.future;
  }

  @override
  Widget build(BuildContext context) {
    return CFutureBuilder<T>(
      future: future,
      done: (snapshot) => Scaffold(
        body: nestedScrollView(snapshot.data),
        floatingActionButton: widget.floatingActionButton == null
            ? null
            : widget.floatingActionButton!(snapshot.data),
      ),
      loadingChild: Scaffold(
        body: ShimmerColor(nestedScrollView()),
        appBar: simpleAppBar(widget.title, context),
      ),
    );
  }

  PreferredSizeWidget tabsWidget(List<String> tabs) {
    return TabBar(
      dividerColor: Colors.transparent,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      tabs: tabs.map((e) => Tab(text: e.standardize() ?? '')).toList(),
    );
  }

  Widget nestedScrollView([T? featured]) {
    var tabs = widget.tabs(featured);
    final bottomTabs = tabsWidget(tabs.keys.toList());
    return DefaultTabController(
      initialIndex: 0,
      length: tabs.length,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            automaticallyImplyLeading: !ShellScope.of(context),
            pinned: true,
            floating: true,
            expandedHeight: 340,
            // Frost band fills in as the header collapses, so the title
            // (shown once scrolled) never sits on the header artwork.
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(fit: StackFit.expand, children: [
                ShimmerConditionally(
                    showShimmer: featured == null,
                    child: widget.header(featured)),
                HiemalTitleRowBackdrop(
                  height:
                      MediaQuery.viewPaddingOf(context).top + kToolbarHeight,
                  collapseDriven: true,
                ),
              ]),
            ),
            title: innerBoxIsScrolled ? Text(widget.title) : null,
            // Transparent: flexible header backs the toolbar, tab gradient
            // fades content scrolling under the tabs.
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            bottom: PreferredSize(
              preferredSize: Size(double.infinity,
                  bottomTabs.preferredSize.height +
                      HiemalFadeStrip.defaultTail),
              child: HiemalFadeStrip.pinnedBar(
                child: SizedBox(
                    height: bottomTabs.preferredSize.height,
                    child: bottomTabs),
              ),
            ),
            actions: [
              ...(widget.actions != null
                  ? (widget.actions!(featured) ?? [])
                  : []),
              searchIconButton(context),
            ],
          ),
        ],
        body: TabBarView(children: tabs.values.toList()),
      ),
    );
  }
}
