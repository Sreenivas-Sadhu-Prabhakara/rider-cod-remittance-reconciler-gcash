import 'package:flutter/widgets.dart';

import '../data/book_store.dart';

/// Hands the book down the tree and rebuilds what reads it. One piece of
/// shared state, so no state-management package.
class BookScope extends InheritedNotifier<BookStore> {
  const BookScope({
    required BookStore super.notifier,
    required super.child,
    super.key,
  });

  static BookStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BookScope>()!.notifier!;

  /// For callbacks that act without rebuilding.
  static BookStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BookScope>()!.notifier!;
}
