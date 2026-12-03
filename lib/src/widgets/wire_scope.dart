import 'package:flutter/widgets.dart';

import '../core/wire_controller.dart';
import '../di/wire_container.dart';
import '../di/wire_not_found_exception.dart';
import '../log/wire_log_category.dart';
import '../log/wire_logger.dart';
import 'wire_container_scope.dart';
import 'wire_widget_binding.dart';

/// 内部 [InheritedWidget]，将 [WireScope] 当前绑定的控制器暴露给子树以支持
/// `WireScope.of<T>(context)` 与 `WireScope.maybeOf<T>(context)`。
///
/// Private [InheritedWidget] exposing the active [WireScope] controller to
/// descendants via `WireScope.of<T>(context)` and `WireScope.maybeOf<T>(context)`.
final class _WireScopeInherited<T extends WireController>
    extends InheritedWidget {
  const _WireScopeInherited({required this.controller, required super.child});

  final T controller;

  @override
  bool updateShouldNotify(covariant _WireScopeInherited<T> oldWidget) {
    return !identical(oldWidget.controller, controller);
  }
}

/// 模式 C：作用域包裹组件，将 [WireController] 的注册与销毁严格绑定到当前子树生命周期。
///
/// Mode C: Scope wrapper widget that strictly binds a [WireController]'s
/// registration and disposal to its subtree lifecycle.
///
/// 允许包裹任意 Flutter 组件（包括 `StatelessWidget`、`StatefulWidget`、
/// `SignalStatefulWidget` 或第三方组件）。泛型 [T] 严格约束为 [WireController]。
///
/// 自动支持 `WireContainerScope`（含动态切换容器自动重绑）、[isolated] 独立实例隔离、
/// `force: true` 强替换自动刷新、路由转场重叠期引用计数防误删，并通过 [WireScope.of] /
/// [WireScope.maybeOf] 向子树（包括 [builder] 回调内部）提供 O(1) 控制器查找。
///
/// Supports `WireContainerScope` (including dynamic container switching),
/// [isolated] per-mount isolation, automatic rebuild on `force: true` swaps,
/// reference-counted transitions, and O(1) descendant lookup via
/// [WireScope.of] / [WireScope.maybeOf] (including inside [builder]).
class WireScope<T extends WireController> extends StatefulWidget {
  /// 创建一个控制器作用域包裹组件。
  ///
  /// Creates a [WireScope] widget.
  ///
  /// [builder] 与 [child] 必须至少提供一个。若两者同时提供，优先调用 [builder]。
  /// At least one of [builder] or [child] must be provided. If both are
  /// provided, [builder] takes precedence.
  ///
  /// - [key]：可选的 Flutter [Key]。 / Optional Flutter widget key.
  /// - [create]：创建控制器实例的工厂函数。 / Factory creating the controller.
  /// - [tag]：可选的实例标签，用于区分同类型多实例。 / Optional tag for
  ///   distinguishing multiple instances of type [T].
  /// - [isolated]：是否启用独立隔离实例模式（默认 `false`）。 / Whether to
  ///   allocate a unique isolated instance per mount (default `false`).
  /// - [builder]：直接接收 `BuildContext` 与控制器实例的构建回调。 / Builder
  ///   callback receiving both `BuildContext` and the active controller.
  /// - [child]：静态子组件（内部可通过 `WireScope.of<T>(context)` 或 `Wire.find<T>()` 访问）。
  ///   Static child widget (can look up via `WireScope.of<T>(context)` or `Wire.find`).
  const WireScope({
    super.key,
    required this.create,
    this.tag,
    this.isolated = false,
    this.builder,
    this.child,
  }) : assert(
         builder != null || child != null,
         'WireScope requires either a `builder` or a `child`.',
       );

  /// 控制器工厂函数，在 [WireScope] 初始化（或 [tag] / [isolated] 变更）时调用。
  ///
  /// Factory callback creating the controller when [WireScope] initializes
  /// or when [tag] / [isolated] changes.
  final T Function() create;

  /// 可选的控制器实例标签。
  ///
  /// Optional tag distinguishing multiple instances of [T].
  final String? tag;

  /// 是否启用独立隔离实例模式（默认 `false`）。
  ///
  /// Whether to allocate a unique isolated controller instance for this mount.
  final bool isolated;

  /// 接收当前控制器实例的子树构建器。
  ///
  /// Optional builder callback receiving the current [BuildContext] and
  /// active controller [T].
  final Widget Function(BuildContext context, T controller)? builder;

  /// 可选的静态子组件。
  ///
  /// Optional static child widget rendered when [builder] is omitted.
  final Widget? child;

  /// 向上查找最近的同类型 [WireScope] 所绑定的控制器实例（支持 `isolated: true`）。
  ///
  /// Looks up the nearest ancestor [WireScope] controller of type [T] in O(1)
  /// (works seamlessly with `isolated: true`). Throws [WireNotFoundException]
  /// if no matching ancestor [WireScope] exists.
  ///
  /// - [context]：当前构建上下文。 / Descendant build context.
  /// - [listen]：为 `true`（默认）时订阅控制器变更；为 `false` 时仅一次性读取，
  ///   适合在 `initState` 或事件回调中安全调用。 / Whether to register an
  ///   inherited dependency (defaults to `true`); pass `false` in `initState`
  ///   or event callbacks.
  static T of<T extends WireController>(
    BuildContext context, {
    bool listen = true,
  }) {
    final T? found = maybeOf<T>(context, listen: listen);
    if (found == null) {
      throw WireNotFoundException(type: T);
    }
    return found;
  }

  /// 向上安全查找最近的同类型 [WireScope] 控制器实例；未找到时返回 `null`。
  ///
  /// Looks up the nearest ancestor [WireScope] controller of type [T],
  /// returning `null` if none is found.
  ///
  /// - [context]：当前构建上下文。 / Descendant build context.
  /// - [listen]：是否订阅控制器变更（默认 `true`）。 / Whether to subscribe to
  ///   controller updates (defaults to `true`).
  static T? maybeOf<T extends WireController>(
    BuildContext context, {
    bool listen = true,
  }) {
    final _WireScopeInherited<T>? inherited = listen
        ? context.dependOnInheritedWidgetOfExactType<_WireScopeInherited<T>>()
        : context.getInheritedWidgetOfExactType<_WireScopeInherited<T>>();
    return inherited?.controller;
  }

  @override
  State<WireScope<T>> createState() => _WireScopeState<T>();
}

/// [WireScope] 对应的私有状态类，按 Flutter 标准与组件定义在同一文件中。
///
/// Private [State] class backing [WireScope], managing controller registration,
/// dynamic tag switching, container switching, `force: true` auto-refresh, and
/// automatic disposal.
final class _WireScopeState<T extends WireController>
    extends State<WireScope<T>> {
  /// 统一视图控制器绑定引擎。
  ///
  /// Unified widget controller binding helper.
  final WireWidgetBinding<T> _binding = WireWidgetBinding<T>(
    ownerLabel: 'WireScope',
  );

  @override
  void initState() {
    super.initState();
    _bindController(widget);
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
        'WireScope detected WireContainerScope change; rebinding controller.',
        type: T,
        tag: widget.tag,
      );
      _binding.unbind();
      _bindController(widget);
    }
  }

  @override
  void didUpdateWidget(covariant WireScope<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tag != widget.tag || oldWidget.isolated != widget.isolated) {
      WireLogger.debug(
        WireLogCategory.widget,
        'WireScope configuration changed (tag: "${oldWidget.tag}" -> "${widget.tag}", '
        'isolated: ${oldWidget.isolated} -> ${widget.isolated}); rebinding controller.',
        type: T,
        tag: widget.tag,
      );
      _binding.unbind();
      _bindController(widget);
    }
  }

  @override
  void dispose() {
    _binding.unbind();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final T active = _binding.resolveActive();
    final Widget Function(BuildContext context, T controller)? builder =
        widget.builder;
    return _WireScopeInherited<T>(
      controller: active,
      child: builder != null
          ? Builder(
              builder: (BuildContext innerContext) =>
                  builder(innerContext, active),
            )
          : widget.child!,
    );
  }

  /// 创建并绑定控制器到目标容器，并订阅强替换自动重建通知。
  ///
  /// Binds the controller into the resolved container and subscribes to
  /// `force: true` replacement notifications.
  void _bindController(WireScope<T> targetWidget) {
    _binding.bind(
      context: context,
      tag: targetWidget.tag,
      isolated: targetWidget.isolated,
      createCandidate: targetWidget.create,
      alwaysCreates: true,
      onNeedsRebuild: () {
        if (mounted) {
          setState(() {});
        }
      },
      isMounted: () => mounted,
    );
  }
}
