import 'package:meta/meta.dart';

import 'wire_entry.dart';
import 'wire_key.dart';
import 'wire_pending_task.dart';

/// 依赖注入容器栈式作用域中的单个作用域层。
///
/// A single scope layer inside a `WireContainer`'s scope stack.
@internal
final class WireScopeLayer {
  /// 创建一个命名作用域层。
  ///
  /// Creates a named scope layer.
  ///
  /// - [name]：作用域唯一名称。 / Unique name of this scope layer.
  WireScopeLayer({required this.name});

  /// 作用域层名称。
  ///
  /// Name of this scope layer.
  final String name;

  /// 当前作用域层内所有已注册依赖条目。
  ///
  /// Registry map of all entries belonging to this scope layer.
  final Map<WireKey, WireEntry<Object?>> entries =
      <WireKey, WireEntry<Object?>>{};

  /// 当前作用域层内正在进行中的异步注册任务表。
  ///
  /// In-flight async registration tasks belonging to this scope layer.
  final Map<WireKey, WirePendingTask> pendingAsync =
      <WireKey, WirePendingTask>{};
}
