import 'package:flutter/widgets.dart';

import '../core/wire_controller.dart';
import '../di/wire_container.dart';
import '../log/wire_log_category.dart';
import '../log/wire_logger.dart';
import 'wire_container_scope.dart';
import 'wire_widget_binding.dart';

/// 模式 B：面向 [StatefulWidget] 的控制器生命周期混入。
///
/// Mode B: State mixin binding a [WireController] lifecycle to a [State].
///
/// 专为需要使用 [StatefulWidget] 的页面设计（例如需要同时混入 `SignalsMixin`、
/// `TickerProviderStateMixin`、`AutomaticKeepAliveClientMixin` 或配合
/// `SignalStatefulWidget` 使用）。泛型 [T] 严格约束为 [WireController]。
///
/// 自动支持 `WireContainerScope`（含动态切换容器自动重绑）、动态 [tag] 切换、
/// [isolated] 多实例隔离、路由转场重叠期引用计数防误删以及 `force: true` 强替换自动刷新。
///
/// Designed for [StatefulWidget] pages that also mix in `SignalsMixin`,
/// `TickerProviderStateMixin`, `AutomaticKeepAliveClientMixin`, or extend
/// `SignalStatefulWidget`. Supports `WireContainerScope` (including dynamic
/// container switching), dynamic [tag] switching, [isolated] mode,
/// reference-counted transitions, and automatic rebuild on `force: true`.
mixin WireStateMixin<W extends StatefulWidget, T extends WireController>
    on State<W> {
  /// 统一视图控制器绑定引擎。
  ///
  /// Unified widget controller binding helper.
  final WireWidgetBinding<T> _binding = WireWidgetBinding<T>(
    ownerLabel: 'WireStateMixin',
  );

  /// 可选的控制器实例标签，用于区分同类型多实例。
  ///
  /// Optional tag distinguishing multiple instances of the same controller
  /// type [T].
  String? get tag => null;

  /// 是否启用独立隔离实例模式（默认 `false`）。
  ///
  /// Whether to allocate an isolated controller instance unique to this
  /// [State] (defaults to `false`).
  bool get isolated => false;

  /// 可选的控制器创建方法。
  ///
  /// Optional factory method to create a controller owned by this [State].
  T? wire() => null;

  /// 获取当前 [State] 绑定的控制器实例。
  ///
  /// Returns the controller instance bound to this [State].
  ///
  /// 若外部曾通过 `Wire.put(..., force: true)` 强制替换了同键控制器，此属性会
  /// 自动同步为容器中的最新活跃实例并触发界面重建。
  T get controller => _binding.resolveActive();

  @override
  void initState() {
    super.initState();
    _bindController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final WireContainer nextContainer = WireContainerScope.of(
      context,
      listen: true,
    );
    if (!identical(nextContainer, _binding.container)) {
      WireLogger.debug(
        WireLogCategory.widget,
        'WireStateMixin detected WireContainerScope change; rebinding controller.',
        type: T,
        tag: tag,
      );
      _binding.unbind();
      _bindController();
    }
  }

  @override
  void didUpdateWidget(covariant W oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String? nextTag = tag;
    final bool nextIsolated = isolated;
    if (nextTag != _binding.rawTag || nextIsolated != _binding.isolated) {
      WireLogger.debug(
        WireLogCategory.widget,
        'WireStateMixin configuration changed (tag: "${_binding.rawTag}" -> "$nextTag", '
        'isolated: ${_binding.isolated} -> $nextIsolated); rebinding controller.',
        type: T,
        tag: nextTag,
      );
      _binding.unbind();
      _bindController();
    }
  }

  @override
  void dispose() {
    _binding.unbind();
    super.dispose();
  }

  /// 执行控制器绑定并注册强替换自动重建监听。
  ///
  /// Binds the controller and subscribes to `force: true` rebuild triggers.
  void _bindController() {
    _binding.bind(
      context: context,
      tag: tag,
      isolated: isolated,
      createCandidate: wire,
      alwaysCreates: false,
      onNeedsRebuild: () {
        if (mounted) {
          setState(() {});
        }
      },
      isMounted: () => mounted,
    );
  }
}
