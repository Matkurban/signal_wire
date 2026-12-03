import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import '../core/wire_controller.dart';
import '../di/wire.dart';
import '../log/wire_log_category.dart';
import '../log/wire_logger.dart';
import 'wire_view.dart';
import 'wire_widget_binding.dart';

/// 内部 [InheritedWidget]，将 [WireViewElement] 当前绑定的控制器暴露给子树以支持 O(1) 读取。
///
/// Private [InheritedWidget] exposing the active controller bound by a
/// [WireViewElement] so descendant widgets and callbacks can read it in O(1).
final class _WireViewInherited<T extends WireController>
    extends InheritedWidget {
  const _WireViewInherited({required this.controller, required super.child});

  final T controller;

  @override
  bool updateShouldNotify(covariant _WireViewInherited<T> oldWidget) {
    return !identical(oldWidget.controller, controller);
  }
}

/// [WireView] 对应的自定义 [ComponentElement]，负责挂载绑定、强替换刷新、
/// 独立实例隔离以及卸载回收。
///
/// Custom [ComponentElement] backing [WireView], managing controller binding,
/// `force: true` auto-refresh, `isolated` instance scoping, and safe disposal.
@internal
final class WireViewElement<T extends WireController> extends ComponentElement {
  /// 为指定 [WireView] 创建对应的自定义元素节点。
  ///
  /// Creates a [WireViewElement] for the given [WireView] widget.
  ///
  /// - [widget]：关联的 [WireView] 实例。 / The associated [WireView].
  WireViewElement(WireView<T> super.widget);

  /// 构建期活跃的 [WireViewElement] 栈，使 `WireView.controller` 在 `build()` 内
  /// 可精准命中当前元素（兼容 `WireContainerScope` 与 `isolated: true`）。
  ///
  /// Stack of actively building [WireViewElement]s so `WireView.controller`
  /// resolves the exact bound instance inside `build()`.
  static final List<WireViewElement<WireController>> _buildStack =
      <WireViewElement<WireController>>[];

  /// 绑定到自定义 `WireContainerScope` 的非隔离活跃元素表，兼容子 `SignalBuilder` 直接读取裸 `controller`。
  ///
  /// Mounted non-isolated elements bound to custom `WireContainerScope`s so
  /// child `SignalBuilder`s reading bare `controller` resolve cleanly.
  static final List<WireViewElement<WireController>> _scopedElements =
      <WireViewElement<WireController>>[];

  /// 统一视图控制器绑定引擎。
  ///
  /// Unified widget controller binding helper.
  final WireWidgetBinding<T> _binding = WireWidgetBinding<T>(
    ownerLabel: 'WireView',
  );

  /// 查找当前正在执行 `build()` 且匹配 [targetWidget] 的活跃元素。
  ///
  /// Finds the currently building [WireViewElement] matching [targetWidget],
  /// or returns `null` if accessed outside `build()`.
  static WireViewElement<T>? activeElementFor<T extends WireController>(
    WireView<T> targetWidget,
  ) {
    for (int i = _buildStack.length - 1; i >= 0; i--) {
      final WireViewElement<WireController> element = _buildStack[i];
      if (identical(element.widget, targetWidget) &&
          element is WireViewElement<T>) {
        return element;
      }
    }
    return null;
  }

  /// 查找绑定到自定义 `WireContainerScope` 的非隔离活跃元素。
  ///
  /// Finds a mounted non-isolated element bound to a custom container for
  /// [targetWidget].
  static WireViewElement<T>? scopedElementFor<T extends WireController>(
    WireView<T> targetWidget,
  ) {
    for (int i = _scopedElements.length - 1; i >= 0; i--) {
      final WireViewElement<WireController> element = _scopedElements[i];
      if (element is WireViewElement<T> &&
          element._binding.rawTag == targetWidget.tag) {
        return element;
      }
    }
    return null;
  }

  /// 从构建上下文按 O(1) 读取最近的 [WireView] 绑定控制器。
  ///
  /// Reads the nearest bound controller for type [T] from [context] in O(1).
  static T? controllerOfContext<T extends WireController>(
    BuildContext context,
  ) {
    if (context is WireViewElement<T>) {
      return context.activeController;
    }
    final _WireViewInherited<T>? inherited = context
        .dependOnInheritedWidgetOfExactType<_WireViewInherited<T>>();
    return inherited?.controller;
  }

  /// 当前元素绑定的活跃控制器实例。
  ///
  /// Active controller instance bound to this element.
  T get activeController => _binding.resolveActive();

  @override
  WireView<T> get widget => super.widget as WireView<T>;

  @override
  void mount(Element? parent, Object? newSlot) {
    // 使用已挂载的 parent 上下文以在 super.mount 前准确读取祖先 WireContainerScope。
    _bind(widget, context: parent ?? this);
    super.mount(parent, newSlot);
  }

  @override
  void update(covariant WireView<T> newWidget) {
    final String? previousTag = _binding.rawTag;
    final bool previousIsolated = _binding.isolated;
    super.update(newWidget);

    if (previousTag != newWidget.tag ||
        previousIsolated != newWidget.isolated) {
      WireLogger.debug(
        WireLogCategory.widget,
        'WireView configuration changed (tag: "$previousTag" -> "${newWidget.tag}", '
        'isolated: $previousIsolated -> ${newWidget.isolated}); rebinding controller.',
        type: T,
        tag: newWidget.tag,
      );
      _scopedElements.remove(this);
      _binding.unbind();
      _bind(newWidget, context: this);
    }

    rebuild(force: true);
  }

  @override
  void unmount() {
    _scopedElements.remove(this);
    _binding.unbind();
    super.unmount();
  }

  @override
  Widget build() {
    _buildStack.add(this);
    try {
      final T ctrl = activeController;
      return _WireViewInherited<T>(controller: ctrl, child: widget.build(this));
    } finally {
      _buildStack.removeLast();
    }
  }

  /// 执行控制器绑定并注册强替换自动重建监听。
  ///
  /// Binds the controller and subscribes to `force: true` rebuild triggers.
  void _bind(WireView<T> targetWidget, {required BuildContext context}) {
    _binding.bind(
      context: context,
      tag: targetWidget.tag,
      isolated: targetWidget.isolated,
      createCandidate: targetWidget.wire,
      alwaysCreates: false,
      onNeedsRebuild: markNeedsBuild,
      isMounted: () => mounted,
    );
    if (!targetWidget.isolated &&
        !identical(_binding.container, Wire.instance)) {
      _scopedElements.add(this);
    }
  }
}
