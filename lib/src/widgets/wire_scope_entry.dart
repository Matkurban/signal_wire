import 'package:flutter/widgets.dart';

import '../core/wire_controller.dart';
import 'wire_scope.dart';

/// 用于 `MultiWireScope` 扁平化组合的单个控制器作用域条目描述。
///
/// Descriptor representing a single [WireScope] entry inside a `MultiWireScope`.
///
/// 每项可独立配置工厂函数 [create]、可选实例标签 [tag] 以及独立隔离模式 [isolated]。
/// Each entry independently configures its [create] factory, optional [tag],
/// and [isolated] mode.
final class WireScopeEntry<T extends WireController> {
  /// 创建一个作用域条目描述。
  ///
  /// Creates a [WireScopeEntry] for controller type [T].
  ///
  /// - [create]：创建控制器实例的工厂函数。 / Factory creating the controller.
  /// - [tag]：可选控制器标签。 / Optional tag distinguishing same-type instances.
  /// - [isolated]：是否启用独立隔离实例模式（默认 `false`）。 / Whether to
  ///   isolate this controller instance per widget mount (default `false`).
  const WireScopeEntry({required this.create, this.tag, this.isolated = false});

  /// 创建控制器实例的工厂函数。
  ///
  /// Factory callback creating the controller instance.
  final T Function() create;

  /// 可选的控制器实例标签。
  ///
  /// Optional tag for this controller entry.
  final String? tag;

  /// 是否启用独立实例模式。
  ///
  /// Whether this entry uses an isolated instance key.
  final bool isolated;

  /// 将给定 [child] 包裹在对应类型的 [WireScope] 中。
  ///
  /// Wraps [child] in a typed [WireScope] configured with this entry.
  ///
  /// - [child]：待包裹的子组件。 / Child widget to wrap.
  Widget wrap(Widget child) {
    return WireScope<T>(
      create: create,
      tag: tag,
      isolated: isolated,
      child: child,
    );
  }
}
