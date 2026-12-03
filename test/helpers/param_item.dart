/// 用于测试 `factory`、`factoryParam` 与 `factoryParam1` 的参数化测试对象。
///
/// Test model used to verify `factory`, `factoryParam`, and `factoryParam1`.
class ParamItem {
  /// 创建一个带参测试对象。
  ///
  /// Creates a [ParamItem].
  const ParamItem({required this.id, required this.label});

  /// 编号。
  ///
  /// Item identifier.
  final int id;

  /// 标签文本。
  ///
  /// Item label.
  final String label;
}
