import 'package:meta/meta.dart';

import 'wire_key.dart';

/// 容器内部正在进行的异步注册任务令牌，支持并发去重与竞态取消校验。
///
/// Internal token representing an in-flight async registration task, enabling
/// concurrent deduplication and race-safe cancellation checks.
@internal
final class WirePendingTask {
  /// 创建一个异步注册任务令牌。
  ///
  /// Creates an in-flight async registration task token.
  ///
  /// - [key]：关联的依赖复合键。 / Associated dependency key.
  /// - [permanent]：任务是否属于常驻依赖（用于 `reset(clearPermanent: false)` 判定）。
  ///   Whether this task is permanent (used by `reset(clearPermanent: false)`).
  /// - [scopeName]：任务所属的作用域名称。 / Owning scope layer name.
  WirePendingTask({
    required this.key,
    required this.permanent,
    required this.scopeName,
  });

  /// 关联的依赖复合键。
  ///
  /// Composite key of the dependency being constructed.
  final WireKey key;

  /// 是否属于常驻任务。
  ///
  /// Whether this task belongs to a permanent dependency.
  final bool permanent;

  /// 任务所属的作用域层名称。
  ///
  /// Name of the scope layer owning this pending task.
  final String scopeName;

  /// 标记该任务是否已被 `reset`、`delete`、`popScope` 或 `force: true` 取消。
  ///
  /// Whether this task has been cancelled by `reset`, `delete`, `popScope`,
  /// or a `force: true` replacement.
  bool cancelled = false;

  /// 任务对应的异步 Future。
  ///
  /// Future representing completion of this async registration task.
  late final Future<Object?> future;
}
