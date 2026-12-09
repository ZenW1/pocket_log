import 'package:flutter/widgets.dart';

/// A list that notifies its listeners whenever it changes.
///
/// The debug tool stores its logs in these, so every page that shows them
/// rebuilds as entries arrive. Read the current contents through [items].
class ObservableList<T> extends ChangeNotifier {
  ObservableList([Iterable<T> initial = const []]) : _items = [...initial];

  final List<T> _items;

  /// An unmodifiable view of the current contents.
  List<T> get items => List.unmodifiable(_items);

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  T operator [](int index) => _items[index];

  bool contains(Object? item) => _items.contains(item);

  void add(T item) {
    _items.add(item);
    notifyListeners();
  }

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

  bool remove(T item) {
    final removed = _items.remove(item);
    if (removed) notifyListeners();
    return removed;
  }

  T removeAt(int index) {
    final item = _items.removeAt(index);
    notifyListeners();
    return item;
  }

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
  const ObservableListBuilder({
    super.key,
    required this.list,
    required this.builder,
    this.child,
  });

  final ObservableList<T> list;
  final Widget Function(BuildContext context, List<T> items, Widget? child)
      builder;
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
