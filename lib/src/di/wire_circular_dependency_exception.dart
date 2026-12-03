/// 解析依赖时检测到循环依赖环路所抛出的异常。
///
/// Exception thrown when a circular dependency cycle is detected during
/// synchronous or asynchronous dependency resolution.
///
/// 异常信息会输出完整的依赖环路径（例如 `ServiceA -> ServiceB -> ServiceA`），
/// 帮助开发者快速定位成环的 `lazyPut`、`factory`、`findAsync` 或 `dependsOn` 配置。
///
/// Includes the full dependency cycle path (for example
/// `ServiceA -> ServiceB -> ServiceA`) to pinpoint cyclic `lazyPut`,
/// `factory`, `findAsync`, or `dependsOn` declarations.
final class WireCircularDependencyException implements Exception {
  /// 创建一个循环依赖异常。
  ///
  /// Creates a [WireCircularDependencyException] describing the detected
  /// [dependencyChain].
  ///
  /// - [dependencyChain]：构成环路的依赖键名序列（首尾相同）。 / Sequence of
  ///   dependency keys forming the cycle (starting and ending with the same
  ///   dependency).
  WireCircularDependencyException({required List<String> dependencyChain})
    : dependencyChain = List<String>.unmodifiable(dependencyChain);

  /// 构成循环的完整依赖链（如 `['A', 'B', 'A']`）。
  ///
  /// Complete dependency chain forming the cycle (e.g. `['A', 'B', 'A']`).
  final List<String> dependencyChain;

  /// 使用箭头拼接后的可读依赖环路径（如 `A -> B -> A`）。
  ///
  /// Human-readable formatted cycle path (e.g. `A -> B -> A`).
  String get formattedChain => dependencyChain.join(' -> ');

  @override
  String toString() {
    return 'WireCircularDependencyException: Circular dependency detected: '
        '$formattedChain.';
  }
}
