import 'package:flutter/widgets.dart';

import '../core/wire_controller.dart';
import 'wire_scope_entry.dart';

/// 扁平化多控制器作用域组合组件，替代多层嵌套 `WireScope`。
///
/// Flat multi-controller scope composition widget replacing deeply nested
/// `WireScope` trees.
///
/// 所有在 [scopes] 中声明的控制器均按声明顺序从外到内挂载，并在组件卸载时自动逆序回收；
/// 子组件可通过 `WireScope.of<T>(context)` 或 `Wire.find<T>()` 访问任意控制器。
///
/// All controllers listed in [scopes] are mounted in order and automatically
/// disposed on unmount. Descendants can access any controller via
/// `WireScope.of<T>(context)` or `Wire.find<T>()`.
class MultiWireScope extends StatelessWidget {
  /// 创建一个扁平化多控制器作用域组件。
  ///
  /// Creates a [MultiWireScope] wrapping [child] or [builder] with all
  /// [scopes].
  ///
  /// [builder] 与 [child] 至少提供一个；若两者同时提供，优先使用 [builder]。
  /// At least one of [builder] or [child] must be provided.
  ///
  /// - [key]：可选的 Flutter [Key]。 / Optional widget key.
  /// - [scopes]：控制器作用域条目列表。 / List of [WireScopeEntry] descriptors.
  /// - [builder]：在全部作用域下方执行的构建回调，可直接调用 `WireScope.of<T>(context)`。
  ///   Optional builder invoked beneath all scopes so `WireScope.of<T>(context)`
  ///   can read every controller immediately.
  /// - [child]：静态子组件。 / Optional static child widget.
  const MultiWireScope({
    super.key,
    required this.scopes,
    this.builder,
    this.child,
  }) : assert(
         builder != null || child != null,
         'MultiWireScope requires either a `builder` or a `child`.',
       );

  /// 控制器作用域条目列表。
  ///
  /// Ordered list of controller scope entries to mount.
  final List<WireScopeEntry<WireController>> scopes;

  /// 在全部作用域内部执行的构建回调。
  ///
  /// Optional builder executed inside all mounted scopes.
  final WidgetBuilder? builder;

  /// 静态子组件。
  ///
  /// Optional static child widget rendered when [builder] is omitted.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    Widget current = builder != null ? Builder(builder: builder!) : child!;
    for (int i = scopes.length - 1; i >= 0; i--) {
      current = scopes[i].wrap(current);
    }
    return current;
  }
}
