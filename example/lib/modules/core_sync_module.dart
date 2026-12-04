import 'package:signal_wire/signal_wire.dart';

import '../models/quick_ticket_draft.dart';
import '../models/room_notice_payload.dart';
import '../models/task_template.dart';
import '../models/workspace_policy.dart';
import '../services/analytics_summary_service.dart';
import '../services/audit_stream_client.dart';

/// 核心同步依赖模块，注册基础策略、外部资源自定义回收、三类瞬态工厂及 `fenix` 懒加载服务。
///
/// Core synchronous DI module registering base policies, non-[WireDisposable]
/// resources with custom async disposers, transient & parameterized factories,
/// and a `fenix` lazy service.
class CoreSyncModule extends WireModule {
  /// 创建核心同步依赖模块。
  ///
  /// Creates a [CoreSyncModule].
  CoreSyncModule();

  /// 用于生成递增瞬态工单号的内部计数器。
  ///
  /// Internal sequence counter for transient ticket drafts.
  int _ticketSequence = 200;

  @override
  String get name => 'CoreSyncModule';

  @override
  void register(WireContainer wire) {
    // 1. 根作用域默认策略（登录后会被 'session' 作用域中的 WorkspacePolicy 遮蔽）。
    wire.put<WorkspacePolicy>(
      const WorkspacePolicy(
        tier: 'Guest Base',
        scopeSource: WireContainer.baseScopeName,
        maxConcurrentRooms: 2,
        canExportAudit: false,
      ),
      permanent: true,
    );

    // 2. 非 WireDisposable 第三方资源，使用 putIfAbsent + 自定义异步 dispose 托管关闭。
    final AuditStreamClient auditClient = wire.putIfAbsent<AuditStreamClient>(
      () => AuditStreamClient(endpoint: 'wss://audit.wiredesk.internal/v1'),
      permanent: true,
      dispose: (AuditStreamClient client) => client.closeAsync(),
    );

    // 3. 条件化环境注册/钩子（whenEnv 演示）。
    wire.whenEnv(<String>{WireEnv.dev}, (WireContainer _) {
      auditClient.track('dev_env_initialized');
    });

    // 4. 无参瞬态工厂：每次 Wire.find<QuickTicketDraft>() 返回全新草稿实例。
    wire.factory<QuickTicketDraft>(
      () => QuickTicketDraft(
        ticketId: 'T-${++_ticketSequence}',
        createdAt: DateTime.now(),
        defaultCategory: 'Core',
      ),
    );

    // 5. 编译期强类型双参工厂：按 (category, priority) 生成任务模板。
    wire.factoryParam<TaskTemplate, String, String>(
      (String category, String priority) => TaskTemplate(
        titlePrefix: '[$priority][$category]',
        category: category,
        priority: priority,
        checklistHint: 'Verify $category contract under $priority SLA',
      ),
    );

    // 6. 编译期强类型单参 Record 工厂：生成协作房间通知载荷。
    wire.factoryParam1<
      RoomNoticePayload,
      ({String roomId, String author, String text})
    >(
      (({String roomId, String author, String text}) args) => RoomNoticePayload(
        roomId: args.roomId,
        author: args.author,
        text: args.text,
        createdAt: DateTime.now(),
      ),
    );

    // 7. 同步懒加载 + fenix 涅槃重建（显式 permanent: false 允许普通 delete 并重建）。
    wire.lazyPut<AnalyticsSummaryService>(
      AnalyticsSummaryService.new,
      fenix: true,
      permanent: false,
      env: <String>{WireEnv.dev, WireEnv.prod},
    );
  }
}
