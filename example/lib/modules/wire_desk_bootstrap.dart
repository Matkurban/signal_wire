import 'package:signal_wire/signal_wire.dart';

import '../services/auth_service.dart';
import '../services/workspace_log_service.dart';
import 'core_async_module.dart';
import 'core_sync_module.dart';

/// WireDesk 应用启动编排器，统一完成环境配置、结构化日志接入与模块化依赖安装。
///
/// Application bootstrapper configuring the runtime environment, structured
/// logging, and modular sync/async DI installation for WireDesk.
abstract final class WireDeskBootstrap {
  /// 执行完整启动编排：环境配置 -> 日志服务 -> 同步模块 -> 异步模块 -> 就绪等待。
  ///
  /// Executes the full startup sequence: environment configuration, structured
  /// logging, sync modules, async modules, and readiness gates.
  ///
  /// - [environment]：目标运行环境标识，默认 [WireEnv.dev]。 / Target runtime
  ///   environment identifier (defaults to [WireEnv.dev]).
  static Future<void> initialize({String environment = WireEnv.dev}) async {
    Wire.configure(environment: environment);

    final WorkspaceLogService logService =
        Wire.putIfAbsent<WorkspaceLogService>(WorkspaceLogService.new);
    WireLogger.configure(
      enabled: true,
      minLevel: WireLogLevel.debug,
      handler: logService.append,
    );

    Wire.installAll(<WireModule>[CoreSyncModule()]);
    await Wire.installAllAsync(<WireModule>[const CoreAsyncModule()]);

    await Wire.allReady(timeout: const Duration(seconds: 5));
    await Wire.isReady<AuthService>(timeout: const Duration(seconds: 5));
  }
}
