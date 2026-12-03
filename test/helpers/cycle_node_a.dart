/// 循环依赖测试节点 A。
///
/// Test dependency node A used for circular dependency detection tests.
class CycleNodeA {
  /// 创建节点 A。
  ///
  /// Creates a [CycleNodeA].
  const CycleNodeA(this.b);

  /// 持有的节点 B 引用。
  ///
  /// Reference to node B.
  final Object? b;
}
