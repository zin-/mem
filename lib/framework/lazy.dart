// 未計算であることと、計算して結果が null だったことは、同じ null では区別できない
sealed class Lazy<T> {
  const Lazy._();

  const factory Lazy.uncomputed() = Uncomputed<T>._;

  const factory Lazy.of(T value) = Computed<T>._;

  bool get isComputed => this is Computed<T>;
}

final class Uncomputed<T> extends Lazy<T> {
  const Uncomputed._() : super._();

  @override
  bool operator ==(Object other) => other is Uncomputed<T>;

  @override
  int get hashCode => runtimeType.hashCode;
}

final class Computed<T> extends Lazy<T> {
  final T value;

  const Computed._(this.value) : super._();

  @override
  bool operator ==(Object other) =>
      other is Computed<T> && other.value == value;

  @override
  int get hashCode => Object.hash(runtimeType, value);
}
