import 'package:flutter/widgets.dart';
import 'package:signal_wire/signal_wire.dart';

import 'test_controller.dart';

/// 开启 `isolated: true` 的 `WireView` 测试组件，用于验证多实例隔离与 `controllerOf`。
///
/// Test [WireView] with `isolated => true` verifying independent per-mount
/// controller instances and `controllerOf(context)` lookup.
class IsolatedWireView extends WireView<TestController> {
  /// 创建一个独立实例测试视图。
  ///
  /// Creates an [IsolatedWireView].
  const IsolatedWireView({
    super.key,
    required this.label,
    this.initialCount = 0,
    this.onCreated,
  });

  /// 控制器标识文本。
  ///
  /// Controller label.
  final String label;

  /// 初始计数值。
  ///
  /// Initial counter value.
  final int initialCount;

  /// 创建回调。
  ///
  /// Optional creation callback.
  final void Function(TestController controller)? onCreated;

  @override
  bool get isolated => true;

  @override
  TestController wire() {
    final TestController ctrl = TestController(
      label: label,
      initialCount: initialCount,
    );
    onCreated?.call(ctrl);
    return ctrl;
  }

  @override
  Widget build(BuildContext context) {
    final TestController topCtrl = controller;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SignalBuilder(
        builder: (BuildContext childContext) {
          final TestController resolved = controllerOf(childContext);
          return Text(
            'isolated:${topCtrl.label}:${resolved.count.value}',
            key: Key('isolated_text_$label'),
          );
        },
      ),
    );
  }
}
