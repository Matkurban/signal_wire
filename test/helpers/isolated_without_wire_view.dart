import 'package:flutter/widgets.dart';
import 'package:signal_wire/signal_wire.dart';

import 'test_controller.dart';

/// 开启 `isolated: true` 但忘记重写 `wire()` 的测试视图，用于验证报错提示。
///
/// Test [WireView] with `isolated => true` and no `wire()` override, used to
/// verify the explicit [StateError] diagnostic.
class IsolatedWithoutWireView extends WireView<TestController> {
  /// 创建一个未重写 `wire()` 的隔离测试视图。
  ///
  /// Creates an [IsolatedWithoutWireView].
  const IsolatedWithoutWireView({super.key});

  @override
  bool get isolated => true;

  @override
  Widget build(BuildContext context) {
    return Text(controller.label);
  }
}
