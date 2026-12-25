import 'dart:collection';

/// A list that keeps at most [capacity] items: adding one more drops the
/// oldest. The debug panel keeps what it collects in these, so a long
/// session never grows memory without bound.
class DebugRingBuffer<T> {
  DebugRingBuffer(this.capacity)
    : assert(capacity > 0, 'A ring buffer holds at least one item');

  final int capacity;

  final ListQueue<T> _items = ListQueue<T>();

  int get length => _items.length;

  bool get isEmpty => _items.isEmpty;

  /// Oldest first.
  List<T> get items => List.unmodifiable(_items);

  /// Newest first.
  List<T> get newestFirst => List.unmodifiable(_items.toList().reversed);

  void add(T item) {
    if (_items.length == capacity) _items.removeFirst();
    _items.addLast(item);
  }

  void clear() => _items.clear();
}
