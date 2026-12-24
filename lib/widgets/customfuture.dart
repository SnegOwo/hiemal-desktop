import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/extensions.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:flutter/material.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class CFutureBuilder<T> extends StatelessWidget {
  final Function(AsyncSnapshot<T>) done;
  final Widget loadingChild;
  final Future<T>? future;
  final ValueChanged<Object?>? onError;
  final VoidCallback? onRetry;
  const CFutureBuilder({
    Key? key,
    required this.future,
    required this.done,
    required this.loadingChild,
    this.onError,
    this.onRetry,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
        future: future,
        builder: (_, snapshot) {
          if (snapshot.hasError) {
            if (onError != null) {
              onError!(snapshot.error);
              return done(AsyncSnapshot.nothing());
            }
            return FutureError(onRetry: onRetry);
          }
          if (snapshot.hasData &&
              snapshot.connectionState == ConnectionState.done) {
            return done(snapshot);
          } else {
            return loadingChild;
          }
        });
  }
}

class FutureError extends StatefulWidget {
  final VoidCallback? onRetry;
  const FutureError({this.onRetry});

  @override
  State<FutureError> createState() => _FutureErrorState();
}

class _FutureErrorState extends State<FutureError>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: HiemalMotion.standard,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = HiemalMotion.reduceMotion(context);
    final curve = CurvedAnimation(parent: _controller, curve: HiemalMotion.air);
    final p = HiemalPalette.of(context);
    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FadeTransition(
          opacity: reduce ? const AlwaysStoppedAnimation(1) : curve,
          child: SlideTransition(
            position: reduce
                ? const AlwaysStoppedAnimation(Offset.zero)
                : Tween(begin: const Offset(0, 1), end: Offset.zero)
                    .animate(curve),
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
              decoration: BoxDecoration(
                color: p.snowbank,
                borderRadius: HiemalShape.tile,
                border: Border.all(color: p.rime),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      S.current.Error_Loading_Content,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 13,
                        height: 1.3,
                        color: p.glacier,
                      ),
                    ),
                  ),
                  if (widget.onRetry != null)
                    TextButton(
                      onPressed: widget.onRetry,
                      child: Text(S.current.refresh),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StateFullFutureWidget<T> extends StatefulWidget {
  final Widget Function(AsyncSnapshot<T>) done;
  final Widget loadingChild;
  final ValueChanged<Object?>? onError;
  final Future<T> Function() future;
  final String? refKey;
  const StateFullFutureWidget({
    Key? key,
    required this.done,
    required this.loadingChild,
    required this.future,
    this.refKey,
    this.onError,
  }) : super(key: key);

  @override
  State<StateFullFutureWidget<T>> createState() =>
      _StateFullFutureWidgetState<T>();
}

class _StateFullFutureWidgetState<T> extends State<StateFullFutureWidget<T>>
    with AutomaticKeepAliveClientMixin {
  late Future<T> future;

  @override
  void initState() {
    super.initState();
    future = widget.future();
  }

  @override
  void didUpdateWidget(covariant StateFullFutureWidget<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (mounted &&
        oldWidget.refKey != null &&
        widget.refKey != null &&
        !oldWidget.refKey!.equals(widget.refKey)) {
      setState(() {
        future = widget.future();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return CFutureBuilder(
      future: future,
      done: widget.done,
      loadingChild: widget.loadingChild,
      onError: widget.onError,
      onRetry: () {
        if (mounted) {
          setState(() {
            future = widget.future();
          });
        }
      },
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class PageItem<T> {
  final List<T> rowItems;
  PageItem(this.rowItems);
}

class InfinitePagination<T> extends StatefulWidget {
  final Future<List<T>> Function(int pageIndex) future;
  final Widget Function(BuildContext _, PageItem<T> item, int index)
      itemBuilder;
  final String? refKey;
  final int pageSize;
  final int initialIndex;
  final DisplayType displayType;
  final int gridChildCount;
  final ScrollController? scrollController;
  final bool enableCustomFilter;
  final List<T> Function(List<List<T>> items)? customFilterBuilder;
  final String? customFilterKey;
  final ValueChanged<int>? countChange;
  final WidgetBuilder? firstPageProgressIndicatorBuilder;
  final WidgetBuilder? firstPageErrorIndicatorBuilder;
  final WidgetBuilder? noItemsFoundIndicatorBuilder;

  const InfinitePagination({
    Key? key,
    required this.future,
    required this.pageSize,
    this.refKey,
    this.initialIndex = 0,
    required this.itemBuilder,
    this.gridChildCount = 2,
    this.scrollController,
    this.displayType = DisplayType.list_vert,
    this.enableCustomFilter = false,
    this.customFilterBuilder,
    this.countChange,
    this.customFilterKey,
    this.firstPageProgressIndicatorBuilder,
    this.firstPageErrorIndicatorBuilder,
    this.noItemsFoundIndicatorBuilder,
  }) : super(key: key);

  @override
  State<InfinitePagination<T>> createState() => _InfinitePaginationState<T>();
}

class _InfinitePaginationState<T> extends State<InfinitePagination<T>> {
  int _pageSize = 20;
  ScrollController? _scrollController;
  late PagingController<int, List<T>> _pagingController;
  int? _nextPageKey;
  bool fetchingPage = false;

  List<List<T>> get _itemList =>
      _pagingController.value.pages?.expand((page) => page).toList() ?? [];

  @override
  void initState() {
    super.initState();
    _pageSize = widget.pageSize;
    _scrollController = widget.scrollController;
    _pagingController = PagingController<int, List<T>>(
      getNextPageKey: (state) => state.keys == null ? 0 : _nextPageKey,
      fetchPage: _fetchPage,
    );
  }

  @override
  void dispose() {
    _pagingController.dispose();
    super.dispose();
  }

  Future<List<List<T>>> _fetchPage(int pageKey) async {
    fetchingPage = true;
    // Pages already applied by the controller; the page being fetched is
    // appended only after this returns, so _sendCount in finally used to
    // report the stale total (0 on the first page) and tab counts stayed
    // at their statistics fallback — zeros when that was unavailable.
    final baseCount = _itemList.expand((e) => e).length;
    var fetchedCount = 0;
    try {
      final newItems = (await widget.future(pageKey)) ?? [];
      fetchedCount = newItems.length;
      if (!mounted) return [];
      _nextPageKey =
          newItems.length < _pageSize ? null : pageKey + newItems.length;
      return transformItems(newItems);
    } finally {
      fetchingPage = false;
      if (mounted) {
        setState(() {});
        if (!widget.enableCustomFilter && widget.countChange != null) {
          widget.countChange!(baseCount + fetchedCount);
        }
      }
    }
  }

  List<List<T>> transformItems(List<T> items) {
    if (widget.displayType == DisplayType.list_vert) {
      return items.map((e) => [e]).toList();
    } else {
      return items.chunked(widget.gridChildCount).toList();
    }
  }

  @override
  void didUpdateWidget(covariant InfinitePagination<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (mounted) {
      if (oldWidget.displayType != widget.displayType ||
          oldWidget.gridChildCount != widget.gridChildCount) {
        final transformed =
            transformItems(_itemList.expand((e) => e).toList());
        _pagingController.value =
            _pagingController.value.copyWith(pages: [transformed]);
      }
      if (_hasKeyChanged(oldWidget.refKey, widget.refKey)) {
        _pagingController.refresh();
      }
    }
  }

  bool _hasKeyChanged(String? oldKey, String? newKey) {
    return oldKey != null && newKey != null && !oldKey.equals(newKey);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.customFilterBuilder != null && widget.enableCustomFilter) {
      final filtered =
          transformItems(widget.customFilterBuilder!(_itemList));
      if (filtered.expand((e) => e).isEmpty)
        return Center(child: SnowEmpty(S.current.No_Content));
      return ListView.builder(
        itemCount: filtered.length,
        controller: _scrollController,
        itemBuilder: (_, index) =>
            widget.itemBuilder(_, PageItem(filtered[index]), index),
      );
    }
    return ValueListenableBuilder<PagingState<int, List<T>>>(
      valueListenable: _pagingController,
      builder: (context, state, _) => PagedListView<int, List<T>>(
        state: state,
        fetchNextPage: _pagingController.fetchNextPage,
        scrollController: _scrollController,
        builderDelegate: PagedChildBuilderDelegate<List<T>>(
          firstPageProgressIndicatorBuilder:
              widget.firstPageProgressIndicatorBuilder,
          firstPageErrorIndicatorBuilder:
              widget.firstPageErrorIndicatorBuilder ?? (_) => showErrorImage(),
          noItemsFoundIndicatorBuilder:
              widget.noItemsFoundIndicatorBuilder ??
                  (_) => SnowEmpty(S.current.No_Content),
          noMoreItemsIndicatorBuilder: (_) =>
              showNoContent(text: S.current.NoMoreItemsFound),
          itemBuilder: (_, item, index) =>
              widget.itemBuilder(_, PageItem(item), index),
        ),
      ),
    );
  }
}
