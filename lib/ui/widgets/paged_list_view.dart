import 'package:flutter/material.dart';

/// Lazy list that asks for the next page before the user reaches the end.
class PagedListView extends StatelessWidget {
  final int itemCount;
  final bool hasMore;
  final Future<void> Function() onLoadMore;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsetsGeometry padding;

  const PagedListView({
    super.key,
    required this.itemCount,
    required this.hasMore,
    required this.onLoadMore,
    required this.itemBuilder,
    this.padding = EdgeInsets.zero,
  });

  /// Distance to the end, in pixels, at which the next page is requested.
  static const double _threshold = 600;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (hasMore && notification.metrics.extentAfter < _threshold) {
          onLoadMore();
        }
        return false;
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        itemCount: itemCount + (hasMore ? 1 : 0),
        itemBuilder: (context, index) => index < itemCount
            ? itemBuilder(context, index)
            : const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              ),
      ),
    );
  }
}
