/// 轻量扩展：不引入 package:collection 依赖
extension IterableFirstOrNull<T> on Iterable<T> {
  T? get firstOrNullX => isEmpty ? null : first;
}
