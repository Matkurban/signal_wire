import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:signal_wire_example/app.dart';
import 'package:signal_wire_example/controllers/draft_editor_controller.dart';
import 'package:signal_wire_example/controllers/draft_filter_controller.dart';
import 'package:signal_wire_example/controllers/project_scope_controller.dart';
import 'package:signal_wire_example/controllers/sandbox_counter_controller.dart';
import 'package:signal_wire_example/modules/wire_desk_bootstrap.dart';
import 'package:signal_wire_example/services/analytics_summary_service.dart';
import 'package:signal_wire_example/services/auth_service.dart';
import 'package:signal_wire_example/services/config_service.dart';
import 'package:signal_wire_example/services/metrics_feed_service.dart';
import 'package:signal_wire_example/services/session_inbox_service.dart';

/// WireDesk 示例应用端到端组件测试，覆盖窄屏与宽屏双栏自适应布局下的全部
/// `signal_wire` v1.1.0 特性与 `xue_hua_adaptive_sliding_layout` 路由协同。
///
/// End-to-end widget tests for WireDesk covering both compact (`420x900`) and
/// expanded 2-column (`1280x800`) layouts across all `signal_wire` v1.1.0
/// features and `xue_hua_adaptive_sliding_layout` navigation flows.
void main() {
  setUp(() async {
    AnalyticsSummaryService.resetCounter();
    MetricsFeedService.resetCounter();
    SessionInboxService.lastFlushedCount = 0;
    await WireDeskBootstrap.initialize();
  });

  tearDown(() async {
    WireLogger.reset();
    await Wire.resetAsync(clearPermanent: true);
  });

  Future<void> setViewportSize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  testWidgets('启动编排与窄屏 (420x900)：Branch 1 任务看板、模板工厂与递归 isolated 详情页', (
    WidgetTester tester,
  ) async {
    await setViewportSize(tester, const Size(420, 900));

    // 验证模块化启动与异步依赖编排就绪。
    expect(Wire.environment, WireEnv.dev);
    expect(Wire.isInstantiated<ConfigService>(), isTrue);
    expect(Wire.isInstantiated<AuthService>(), isTrue);
    expect(
      Wire.find<AuthService>().restoredSummary.value,
      contains('Async session bootstrap complete'),
    );
    expect(Wire.isPrepared<AnalyticsSummaryService>(), isTrue);
    expect(Wire.isPrepared<MetricsFeedService>(), isTrue);

    await tester.pumpWidget(const SignalWireExampleApp());
    await tester.pumpAndSettle();

    // 窄屏渲染底部 NavigationBar。
    expect(find.byKey(const Key('wire_desk_bottom_nav')), findsOneWidget);
    expect(find.text('onReady(): First Frame Ready'), findsOneWidget);

    // 开启并手动提前停止临时告警 Effect。
    await tester.tap(find.byKey(const Key('btn_toggle_alert_effect')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alert watcher: ON'), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_toggle_alert_effect')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alert watcher: OFF'), findsOneWidget);

    // 点击模板新建工单（验证 Wire.factory + Wire.findParam）。
    await tester.tap(find.byKey(const Key('btn_create_template_ticket')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task_last_factory_ticket')), findsOneWidget);

    // 分类筛选 SetSignal。
    await tester.tap(find.byKey(const Key('chip_task_filter_Core')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task_item_T-101')), findsOneWidget);
    expect(find.byKey(const Key('task_item_T-102')), findsNothing);

    // 取消筛选并打开 T-101 详情页（isolated: true）。
    await tester.tap(find.byKey(const Key('chip_task_filter_Core')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('task_item_T-101')));
    await tester.tap(find.byKey(const Key('task_item_T-101')));
    await tester.pumpAndSettle();

    expect(find.text('Isolated Check Steps (T-101): 0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_detail_step_T-101')));
    await tester.pumpAndSettle();
    expect(find.text('Isolated Check Steps (T-101): 1'), findsOneWidget);

    // 递归压入第二个同类型 TaskDetailPage (T-102)，验证互不串台。
    await tester.ensureVisible(
      find.byKey(const Key('btn_open_related_T-101_to_T-102')),
    );
    await tester.tap(find.byKey(const Key('btn_open_related_T-101_to_T-102')));
    await tester.pumpAndSettle();

    expect(find.text('Isolated Check Steps (T-102): 0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_detail_step_T-102')));
    await tester.tap(find.byKey(const Key('btn_detail_step_T-102')));
    await tester.pumpAndSettle();
    expect(find.text('Isolated Check Steps (T-102): 2'), findsOneWidget);

    // 返回 T-101：验证 T-101 状态完好保留为 1。
    await tester.tap(find.byKey(const Key('btn_pane_back')).last);
    await tester.pumpAndSettle();
    expect(find.text('Isolated Check Steps (T-101): 1'), findsOneWidget);

    // 返回任务看板。
    await tester.tap(find.byKey(const Key('btn_pane_back')).last);
    await tester.pumpAndSettle();
    expect(find.text('WireDesk · Tasks'), findsOneWidget);
  });

  testWidgets(
    '宽屏双栏 (1280x800)：Branch 2 MultiWireScope、动态 tag 切换、Undo/Redo 与 onExit 守卫',
    (WidgetTester tester) async {
      await setViewportSize(tester, const Size(1280, 800));

      await tester.pumpWidget(const SignalWireExampleApp());
      await tester.pumpAndSettle();

      // 宽屏渲染左侧 NavigationRail。
      expect(find.byKey(const Key('wire_desk_nav_rail')), findsOneWidget);

      // 切换到 Drafts 分支。
      await tester.tap(find.text('Drafts'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft_summary_chip')), findsOneWidget);

      // 点击 doc-arch 滑入第二栏编辑器。
      await tester.tap(find.byKey(const Key('draft_item_doc-arch')));
      await tester.pumpAndSettle();
      expect(find.textContaining('(doc-arch)'), findsOneWidget);

      // 验证 SignalsMixin 局部步长与 TrackedSignal 评分。
      await tester.tap(find.byKey(const Key('btn_toggle_local_step')));
      await tester.pumpAndSettle();
      expect(find.text('Local Step: 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_rating_inc')));
      await tester.pumpAndSettle();
      expect(find.text('Rating: 6 (prev: 4, init: 4)'), findsOneWidget);

      // 验证 ChangeStackSignal Append + Undo + Redo 与 Connect 协同事件。
      await tester.ensureVisible(find.byKey(const Key('btn_draft_append')));
      await tester.tap(find.byKey(const Key('btn_draft_append')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revision note #'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_draft_undo')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revision note #'), findsNothing);

      await tester.tap(find.byKey(const Key('btn_draft_redo')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revision note #'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_draft_peer_event')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Peer #1 reviewed doc-arch'), findsWidgets);

      // 同页动态切换 tag (doc-arch -> doc-api)：旧控制器销毁，局部步长保留为 2。
      await tester.tap(find.byKey(const Key('chip_switch_draft_doc-api')));
      await tester.pumpAndSettle();
      expect(find.textContaining('(doc-api)'), findsOneWidget);
      expect(
        Wire.isRegistered<DraftEditorController>(tag: 'doc-arch'),
        isFalse,
      );
      expect(Wire.isRegistered<DraftEditorController>(tag: 'doc-api'), isTrue);
      expect(find.text('Local Step: 2'), findsOneWidget);

      // 制造未保存变更后尝试返回，验证 AdaptiveRoute.onExit 弹窗拦截与放行。
      await tester.ensureVisible(find.byKey(const Key('btn_draft_append')));
      await tester.tap(find.byKey(const Key('btn_draft_append')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_pane_back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dialog_unsaved_draft')), findsOneWidget);

      // 点击 Stay 留在编辑器。
      await tester.tap(find.byKey(const Key('btn_stay_draft')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft_editor_heading')), findsOneWidget);

      // 再次点击返回并选择 Discard & Leave 成功退出，并验证 activeEditorDraftId 已清零。
      await tester.tap(find.byKey(const Key('btn_pane_back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_discard_draft')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft_editor_heading')), findsNothing);
      expect(
        Wire.find<DraftFilterController>().activeEditorDraftId.value,
        isNull,
      );
    },
  );

  testWidgets(
    '宽屏双栏 (1280x800)：Branch 3 WireScope 动态房间切换与零 Hack force: true 自动刷新',
    (WidgetTester tester) async {
      await setViewportSize(tester, const Size(1280, 800));

      await tester.pumpWidget(const SignalWireExampleApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Rooms'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('room_item_alpha')));
      await tester.pumpAndSettle();

      final ProjectScopeController firstAlpha =
          Wire.find<ProjectScopeController>(tag: 'alpha');
      final int firstInstanceId = firstAlpha.instanceId;
      expect(find.textContaining('Instance #$firstInstanceId'), findsOneWidget);

      // 验证 findParam1、trackSignal 与 LazySignal。
      await tester.tap(find.byKey(const Key('btn_room_broadcast')));
      await tester.tap(find.byKey(const Key('btn_room_pulse')));
      await tester.tap(find.byKey(const Key('btn_room_announce')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Milestone freeze confirmed for alpha'),
        findsOneWidget,
      );

      // 点击 Force Reset (force: true)，验证零手工版本号自动刷新 UI。
      await tester.tap(find.byKey(const Key('btn_room_force_reset')));
      await tester.pumpAndSettle();

      final ProjectScopeController replacedAlpha =
          Wire.find<ProjectScopeController>(tag: 'alpha');
      expect(replacedAlpha.instanceId, greaterThan(firstInstanceId));
      expect(
        find.textContaining('Instance #${replacedAlpha.instanceId}'),
        findsOneWidget,
      );

      // 动态切换到 beta 再切换到 release：
      // 外部 force: true 接管的 alpha 不被 WireScope 误删，而 WireScope 托管的 beta 切走时自动销毁。
      await tester.tap(find.byKey(const Key('chip_switch_room_beta')));
      await tester.pumpAndSettle();
      expect(Wire.isRegistered<ProjectScopeController>(tag: 'beta'), isTrue);

      await tester.tap(find.byKey(const Key('chip_switch_room_release')));
      await tester.pumpAndSettle();
      expect(Wire.isRegistered<ProjectScopeController>(tag: 'beta'), isFalse);
      expect(Wire.isRegistered<ProjectScopeController>(tag: 'release'), isTrue);
    },
  );

  testWidgets(
    '宽屏双栏 (1280x800)：Branch 4 栈式作用域遮蔽、fenix 重建、环路捕获、诊断面板与 WireContainerScope 沙箱',
    (WidgetTester tester) async {
      await setViewportSize(tester, const Size(1280, 800));

      await tester.pumpWidget(const SignalWireExampleApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ops'));
      await tester.pumpAndSettle();

      // 1. 栈式作用域遮蔽与弹栈。
      expect(find.textContaining('Guest Base'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_ops_toggle_session')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Authenticated Pro'), findsOneWidget);
      expect(Wire.hasScope('session'), isTrue);

      await tester.tap(find.byKey(const Key('btn_ops_toggle_sprint')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sprint Boost Overlay'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_ops_toggle_sprint')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Authenticated Pro'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_ops_toggle_session')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Guest Base'), findsOneWidget);
      expect(SessionInboxService.lastFlushedCount, 3);

      // 2. 同步与异步 fenix 懒加载重建。
      await tester.ensureVisible(find.byKey(const Key('btn_analytics_find')));
      await tester.tap(find.byKey(const Key('btn_analytics_find')));
      await tester.pumpAndSettle();
      expect(find.textContaining('gen #1'), findsWidgets);

      await tester.tap(find.byKey(const Key('btn_analytics_delete')));
      await tester.pumpAndSettle();
      expect(Wire.isPrepared<AnalyticsSummaryService>(), isTrue);

      await tester.tap(find.byKey(const Key('btn_analytics_find')));
      await tester.pumpAndSettle();
      expect(find.textContaining('gen #2'), findsWidgets);

      await tester.ensureVisible(
        find.byKey(const Key('btn_metrics_find_async')),
      );
      await tester.tap(find.byKey(const Key('btn_metrics_find_async')));
      await tester.pumpAndSettle();
      expect(Wire.isInstantiated<MetricsFeedService>(), isTrue);

      await tester.tap(find.byKey(const Key('btn_metrics_delete_async')));
      await tester.pumpAndSettle();
      expect(Wire.isPrepared<MetricsFeedService>(), isTrue);
      expect(MetricsFeedService.lastAsyncDisposedGeneration, 1);

      // 3. 循环依赖安全捕获。
      await tester.ensureVisible(
        find.byKey(const Key('btn_trigger_cycle_demo')),
      );
      await tester.tap(find.byKey(const Key('btn_trigger_cycle_demo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ops_cycle_caught_text')), findsOneWidget);

      // 4. 容器快照刷新按钮与 debugDump()。
      await tester.ensureVisible(find.byKey(const Key('btn_refresh_entries')));
      await tester.tap(find.byKey(const Key('btn_refresh_entries')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('btn_toggle_debug_dump')),
      );
      await tester.tap(find.byKey(const Key('btn_toggle_debug_dump')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ops_debug_dump_text')), findsOneWidget);

      // 5. 进入 /ops/sandbox 验证 WireContainerScope 动态切换独立容器。
      await tester.tap(find.byKey(const Key('btn_open_sandbox')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Sandbox A'), findsOneWidget);
      expect(find.text('Isolated Count: 10'), findsOneWidget);
      expect(
        find.text(
          'Global Wire.isRegistered<SandboxCounterController>(): false',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('btn_sandbox_increment')));
      await tester.pumpAndSettle();
      expect(find.text('Isolated Count: 11'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_switch_sandbox_container')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sandbox B'), findsOneWidget);
      expect(find.text('Isolated Count: 100'), findsOneWidget);
      expect(Wire.isRegistered<SandboxCounterController>(), isFalse);
    },
  );
}
