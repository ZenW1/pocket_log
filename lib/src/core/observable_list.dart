import 'package:flutter/widgets.dart';

/// A list that notifies its listeners whenever it changes.
///
/// The debug tool stores its logs in these, so every page that shows them
/// rebuilds as entries arrive. Read the current contents through [items].
class ObservableList<T> extends ChangeNotifier {
  /// Creates a list holding a copy of [initial].
  ObservableList([Iterable<T> initial = const []]) : _items = [...initial];

  final List<T> _items;

  /// An unmodifiable view of the current contents.
  List<T> get items => List.unmodifiable(_items);

  /// How many items the list holds.
  int get length => _items.length;

  /// Whether the list has no items.
  bool get isEmpty => _items.isEmpty;

  /// Whether the list has at least one item.
  bool get isNotEmpty => _items.isNotEmpty;

  /// The item at [index].
  T operator [](int index) => _items[index];

  /// Whether [item] is in the list.
  bool contains(Object? item) => _items.contains(item);

  /// Adds [item] at the end and notifies listeners.
  void add(T item) {
    _items.add(item);
    notifyListeners();
  }

  /// Inserts [item] at [index] and notifies listeners.
  void insert(int index, T item) {
    _items.insert(index, item);
    notifyListeners();
  }

  /// Inserts every item of [items] at [index], notifying once.
  void insertAll(int index, Iterable<T> items) {
    final before = _items.length;
    _items.insertAll(index, items);
    if (_items.length != before) notifyListeners();
  }

  /// Adds every item of [items] at the end, notifying once.
  void addAll(Iterable<T> items) => insertAll(_items.length, items);

  /// Removes the first occurrence of [item] and returns whether it was there;
  /// notifies only when something was removed.
  bool remove(T item) {
    final removed = _items.remove(item);
    if (removed) notifyListeners();
    return removed;
  }

  /// Removes and returns the item at [index], and notifies listeners.
  T removeAt(int index) {
    final item = _items.removeAt(index);
    notifyListeners();
    return item;
  }

  /// Removes every item; notifies only when the list was not already empty.
  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }

  /// Drops entries from the oldest end until at most [max] remain.
  ///
  /// [newestFirst] says which end is the oldest: with `true` the tail is
  /// trimmed, otherwise the head.
  void trimTo(int max, {required bool newestFirst}) {
    if (max <= 0 || _items.length <= max) return;
    final excess = _items.length - max;
    if (newestFirst) {
      _items.removeRange(max, _items.length);
    } else {
      _items.removeRange(0, excess);
    }
    notifyListeners();
  }

  /// Notifies listeners without changing the list, for when an item mutated
  /// in place.
  void notify() => notifyListeners();
}

/// Rebuilds [builder] whenever [list] changes.
class ObservableListBuilder<T> extends StatelessWidget {
  /// Rebuilds [builder] with [list]'s items whenever [list] changes; [child]
  /// is handed to [builder] unchanged.
  const ObservableListBuilder({
    super.key,
    required this.list,
    required this.builder,
    this.child,
  });

  /// The list to watch.
  final ObservableList<T> list;

  /// Builds the widget from the current items and [child].
  final Widget Function(BuildContext context, List<T> items, Widget? child)
      builder;

  /// A widget that does not depend on the items, built once and passed to
  /// [builder] on every rebuild.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: list,
      builder: (context, child) => builder(context, list.items, child),
      child: child,
    );
  }
}
