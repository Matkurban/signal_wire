import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import '../core/wire_controller.dart';
import '../di/wire_container.dart';
import '../log/wire_log_category.dart';
import '../log/wire_logger.dart';
import 'wire_container_scope.dart';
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
/// 容器动态切换重绑、独立实例隔离以及卸载回收。
///
/// Custom [ComponentElement] backing [WireView], managing controller binding,
/// `force: true` auto-refresh, dynamic `WireContainerScope` rebinding,
/// `isolated` instance scoping, and safe disposal.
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

  /// 所有已挂载的非隔离活跃 [WireViewElement] 列表，按精确 Widget 实例匹配以避免跨容器串台。
  ///
  /// All mounted non-isolated [WireViewElement]s matched by exact widget
  /// identity to prevent cross-container crosstalk.
  static final List<WireViewElement<WireController>> _mountedElements =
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

  /// 在 `build()` 之外按 `identical(element.widget, targetWidget)` 精准解析挂载元素。
  ///
  /// Resolves a mounted non-isolated element outside `build()` by exact widget
  /// identity. Throws [StateError] if the same `const` widget instance is
  /// simultaneously mounted under multiple different [WireContainer]s.
  static WireViewElement<T>? mountedElementFor<T extends WireController>(
    WireView<T> targetWidget,
  ) {
    final List<WireViewElement<T>> matches = <WireViewElement<T>>[];
    for (final WireViewElement<WireController> element in _mountedElements) {
      if (identical(element.widget, targetWidget) &&
          element is WireViewElement<T>) {
        matches.add(element);
      }
    }

    if (matches.isEmpty) {
      return null;
    }
    if (matches.length == 1) {
      return matches.first;
    }

    final WireContainer firstContainer = matches.first._binding.container;
    final bool spansMultipleContainers = matches.any(
      (WireViewElement<T> element) =>
          !identical(element._binding.container, firstContainer),
    );
    if (spansMultipleContainers) {
      throw StateError(
        'Cannot resolve `controller` outside build() because the same `const` '
        '${targetWidget.runtimeType} instance is mounted in multiple different '
        'WireContainers. Capture `final ctrl = controller;` at the top of '
        'build() or call `controllerOf(context)` instead.',
      );
    }
    return matches.last;
  }

  /// 从构建上下文按 O(1) 读取最近的 [WireView] 绑定控制器。
  ///
  /// Reads the nearest bound controller for type [T] from [context] in O(1).
  ///
  /// - [context]：当前或其子树中的构建上下文。 / Build context of this view or
  ///   any descendant.
  /// - [listen]：是否订阅控制器替换更新（默认 `true`）。 / Whether to register an
  ///   inherited dependency (defaults to `true`).
  static T? controllerOfContext<T extends WireController>(
    BuildContext context, {
    bool listen = true,
  }) {
    if (context is WireViewElement<T>) {
      return context.activeController;
    }
    final _WireViewInherited<T>? inherited = listen
        ? context.dependOnInheritedWidgetOfExactType<_WireViewInherited<T>>()
        : context.getInheritedWidgetOfExactType<_WireViewInherited<T>>();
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    final WireContainer nextContainer = WireWidgetBinding.resolveContainer(
      this,
    );
    if (!identical(nextContainer, _binding.container)) {
      WireLogger.debug(
        WireLogCategory.widget,
        'WireView detected WireContainerScope change; rebinding controller.',
        type: T,
        tag: widget.tag,
      );
      _mountedElements.remove(this);
      _binding.unbind();
      _bind(widget, context: this);
    }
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
      _mountedElements.remove(this);
      _binding.unbind();
      _bind(newWidget, context: this);
    }

    rebuild(force: true);
  }

  @override
  void unmount() {
    _mountedElements.remove(this);
    _binding.unbind();
    super.unmount();
  }

  @override
  Widget build() {
    // 订阅祖先 WireContainerScope，以便容器动态切换时触发 didChangeDependencies。
    dependOnInheritedWidgetOfExactType<WireContainerScope>();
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
    if (!targetWidget.isolated) {
      _mountedElements.add(this);
    }
  }
}
