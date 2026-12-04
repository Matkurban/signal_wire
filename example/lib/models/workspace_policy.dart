/// 工作台作用域策略配置，用于演示栈式作用域遮蔽（`base` -> `session` -> `sprint_overlay`）。
///
/// Workspace quota and permission policy used to demonstrate stacked scope
/// shadowing (`base` -> `session` -> `sprint_overlay`).
class WorkspacePolicy {
  /// 创建一个工作台策略对象。
  ///
  /// Creates a [WorkspacePolicy].
  ///
  /// - [tier]：策略等级名称（如 `Guest Base`、`Authenticated Pro`、`Sprint Boost`）。 /
  ///   Policy tier label.
  /// - [scopeSource]：注册该策略的作用域名称。 / Name of the scope owning this policy.
  /// - [maxConcurrentRooms]：允许同时打开的最大协作房间数。 / Maximum concurrent rooms.
  /// - [canExportAudit]：是否允许导出审计日志。 / Whether audit export is allowed.
  const WorkspacePolicy({
    required this.tier,
    required this.scopeSource,
    required this.maxConcurrentRooms,
    required this.canExportAudit,
  });

  /// 策略等级名称。
  ///
  /// Display tier label.
  final String tier;

  /// 来源作用域名称。
  ///
  /// Originating scope name.
  final String scopeSource;

  /// 最大并发协作房间配额。
  ///
  /// Maximum concurrent rooms permitted.
  final int maxConcurrentRooms;

  /// 是否允许导出审计日志。
  ///
  /// Whether audit log export is permitted.
  final bool canExportAudit;
}
