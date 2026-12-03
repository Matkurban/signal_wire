/// 循环依赖测试节点 B。
///
/// Test dependency node B used for circular dependency detection tests.
class CycleNodeB {
  /// 创建节点 B。
  ///
  /// Creates a [CycleNodeB].
  const CycleNodeB(this.a);

  /// 持有的节点 A 引用。
  ///
  /// Reference to node A.
  final Object? a;
}
