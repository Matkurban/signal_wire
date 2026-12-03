import 'package:flutter/widgets.dart';

import 'dynamic_tag_state_mixin_page_state.dart';
import 'test_controller.dart';

/// 用于测试 `WireStateMixin` 动态 `tag` 切换、独立实例模式与 `force: true` 强替换刷新的页面。
///
/// Test [StatefulWidget] verifying `WireStateMixin` dynamic tag switching,
/// `isolated` mode, and automatic rebuild on `force: true` replacement.
class DynamicTagStateMixinPage extends StatefulWidget {
  /// 创建一个动态 `tag` 测试页面。
  ///
  /// Creates a [DynamicTagStateMixinPage].
  const DynamicTagStateMixinPage({
    super.key,
    this.controllerTag,
    this.isolatedMode = false,
    this.label = 'dynamic',
    this.onCreated,
  });

  /// 当前目标 `tag`。
  ///
  /// Target controller tag.
  final String? controllerTag;

  /// 是否启用 `isolated` 模式。
  ///
  /// Whether `isolated` mode is enabled.
  final bool isolatedMode;

  /// 控制器标识。
  ///
  /// Label passed to newly created controllers.
  final String label;

  /// 创建回调。
  ///
  /// Optional creation callback.
  final void Function(TestController controller)? onCreated;

  @override
  State<DynamicTagStateMixinPage> createState() =>
      DynamicTagStateMixinPageState();
}
