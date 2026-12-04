import 'package:signal_wire/signal_wire.dart';

import '../models/workspace_policy.dart';
import '../services/session_inbox_service.dart';

/// 登录会话作用域模块，在 `'session'` 作用域中遮蔽基础策略并注册异步清理收件箱服务。
///
/// User session scope module installed into the `'session'` scope on sign-in,
/// shadowing base [WorkspacePolicy] and registering [SessionInboxService].
class SessionModule extends WireModule {
  /// 创建登录会话作用域模块。
  ///
  /// Creates a [SessionModule].
  const SessionModule();

  /// 会话作用域名称常量。
  ///
  /// Scope name constant for authenticated sessions.
  static const String scopeName = 'session';

  @override
  String get name => 'SessionModule';

  @override
  Future<void> register(WireContainer wire) async {
    // 遮蔽 base 层的 Guest Base 策略，升级为已登录配额策略。
    wire.put<WorkspacePolicy>(
      const WorkspacePolicy(
        tier: 'Authenticated Pro',
        scopeSource: scopeName,
        maxConcurrentRooms: 12,
        canExportAudit: true,
      ),
    );

    // 注册带 autoDisposeAsync 离线队列冲刷能力的会话收件箱服务。
    await wire.putAsync<SessionInboxService>(() async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return SessionInboxService();
    });
  }
}
