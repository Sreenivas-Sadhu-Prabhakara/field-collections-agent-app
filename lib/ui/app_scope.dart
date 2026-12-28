import 'package:flutter/widgets.dart';

import '../data/book_store.dart';
import '../data/device.dart';

/// Hands the store and the device seams down the tree; rebuilds on change.
class StoreScope extends InheritedNotifier<BookStore> {
  const StoreScope({required BookStore super.notifier, required this.device, required super.child, super.key});

  final Device device;

  static BookStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static BookStore read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static Device deviceOf(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.device;
}
