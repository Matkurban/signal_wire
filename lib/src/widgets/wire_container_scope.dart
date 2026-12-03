import 'package:flutter/widgets.dart';

import '../di/wire.dart';
import '../di/wire_container.dart';

/// 将指定 [WireContainer] 注入局部组件树的 [InheritedWidget]。
///
/// An [InheritedWidget] that provides a custom [WireContainer] to its
/// descendant widget subtree.
///
/// 适合在 Widget 测试或独立业务子树中隔离依赖容器：`WireView`、`WireStateMixin`
/// 与 `WireScope` 会自动向上查找最近的 [WireContainerScope]，未包裹时无缝回退至
/// 全局默认容器 [Wire.instance]。
///
/// Ideal for isolating containers in widget tests or modular subtrees.
/// `WireView`, `WireStateMixin`, and `WireScope` automatically resolve the
/// nearest [WireContainerScope] and fall back to [Wire.instance] when absent.
class WireContainerScope extends InheritedWidget {
  /// 创建一个局部容器作用域组件。
  ///
  /// Creates a [WireContainerScope] providing [container] to [child].
  ///
  /// - [key]：可选的 Flutter [Key]。 / Optional widget key.
  /// - [container]：提供给子树的独立依赖注入容器。 / The [WireContainer] to
  ///   expose to descendants.
  /// - [child]：子组件树。 / Descendant widget tree.
  const WireContainerScope({
    super.key,
    required this.container,
    required super.child,
  });

  /// 注入给当前子树的依赖注入容器实例。
  ///
  /// The [WireContainer] provided to descendants of this scope.
  final WireContainer container;

  /// 向上查找最近的 [WireContainer]；若未包裹 [WireContainerScope] 则回退至
  /// 全局默认容器 [Wire.instance]。
  ///
  /// Returns the nearest ancestor [WireContainer], falling back to
  /// [Wire.instance] if no [WireContainerScope] is present.
  ///
  /// - [context]：当前构建上下文。 / Build context used for lookup.
  /// - [listen]：为 `true`（默认）时建立 `InheritedWidget` 依赖订阅；为 `false` 时
  ///   仅一次性读取，适合在 `initState` 或事件回调中安全调用。 / When `true`
  ///   (default), registers an inherited dependency; when `false`, performs a
  ///   one-shot lookup safe in `initState` and callbacks.
  static WireContainer of(BuildContext context, {bool listen = true}) {
    return maybeOf(context, listen: listen) ?? Wire.instance;
  }

  /// 向上查找最近的 [WireContainer]；若未包裹 [WireContainerScope] 则返回 `null`。
  ///
  /// Returns the nearest ancestor [WireContainer], or `null` if none exists.
  ///
  /// - [context]：当前构建上下文。 / Build context used for lookup.
  /// - [listen]：是否订阅容器变更（默认 `true`）。 / Whether to subscribe to
  ///   container updates (defaults to `true`).
  static WireContainer? maybeOf(BuildContext context, {bool listen = true}) {
    if (listen) {
      return context
          .dependOnInheritedWidgetOfExactType<WireContainerScope>()
          ?.container;
    }
    return context
        .getInheritedWidgetOfExactType<WireContainerScope>()
        ?.container;
  }

  @override
  bool updateShouldNotify(covariant WireContainerScope oldWidget) {
    return !identical(oldWidget.container, container);
  }
}
