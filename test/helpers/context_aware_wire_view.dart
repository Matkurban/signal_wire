import 'package:flutter/widgets.dart';
import 'package:signal_wire/signal_wire.dart';

import 'test_controller.dart';

/// 在子 `SignalBuilder` 中使用 `controllerOf(context)` 的测试视图，
/// 用于验证同一个 `const WireView` 实例安全挂载于多个不同容器。
///
/// Test [WireView] using `controllerOf(context)` inside a descendant
/// `SignalBuilder` so the same `const` widget can safely mount in multiple
/// different `WireContainerScope`s.
class ContextAwareWireView extends WireView<TestController> {
  /// 创建一个基于 `controllerOf` 的测试视图。
  ///
  /// Creates a [ContextAwareWireView].
  const ContextAwareWireView({super.key, this.viewTag});

  /// 可选控制器标签。
  ///
  /// Optional controller tag.
  final String? viewTag;

  @override
  String? get tag => viewTag;

  @override
  Widget build(BuildContext context) {
    final TestController topCtrl = controller;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SignalBuilder(
        builder: (BuildContext childContext) {
          final TestController resolved = controllerOf(childContext);
          return Text('ctx:${topCtrl.label}:${resolved.count.value}');
        },
      ),
    );
  }
}
