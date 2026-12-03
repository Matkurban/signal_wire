import 'package:flutter/widgets.dart';
import 'package:signal_wire/signal_wire.dart';

import 'dynamic_tag_state_mixin_page.dart';
import 'test_controller.dart';

/// [DynamicTagStateMixinPage] 对应的状态类，测试 `WireStateMixin` 动态 `tag` 与强替换刷新。
///
/// State class for [DynamicTagStateMixinPage] exercising `WireStateMixin`
/// dynamic tag switching, `isolated` mode, and `force: true` auto-refresh.
class DynamicTagStateMixinPageState extends State<DynamicTagStateMixinPage>
    with WireStateMixin<DynamicTagStateMixinPage, TestController> {
  @override
  String? get tag => widget.controllerTag;

  @override
  bool get isolated => widget.isolatedMode;

  @override
  TestController wire() {
    final TestController ctrl = TestController(
      label: '${widget.label}:${widget.controllerTag ?? 'default'}',
    );
    widget.onCreated?.call(ctrl);
    return ctrl;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SignalBuilder(
        builder: (BuildContext context) {
          return Text('state:${controller.label}:${controller.count.value}');
        },
      ),
    );
  }
}
