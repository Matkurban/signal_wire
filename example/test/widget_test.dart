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
/// `signal_wire` v1.1.0 特性与 `xue_hua_adaptive_sliding_layout` 主从双栏同级切换。
///
/// End-to-end widget tests for WireDesk covering both compact (`420x900`) and
/// expanded 2-column (`1280x800`) layouts across all `signal_wire` v1.1.0
/// features and sibling right-pane switching.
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

  testWidgets('启动编排与窄屏 (420x900)：底部 NavigationBar、任务看板工厂与详情返回', (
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

    // 取消筛选并打开 T-101 详情页，随后通过返回按钮回到列表。
    await tester.tap(find.byKey(const Key('chip_task_filter_Core')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('task_item_T-101')));
    await tester.tap(find.byKey(const Key('task_item_T-101')));
    await tester.pumpAndSettle();
    expect(find.text('Isolated Check Steps (T-101): 0'), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_pane_back')));
    await tester.pumpAndSettle();
    expect(find.text('WireDesk · Tasks'), findsOneWidget);
  });

  testWidgets('宽屏双栏 (1280x800)：Branch 1 主从同级详情切换绝不叠两个详情页且双隔离卡片独立计数', (
    WidgetTester tester,
  ) async {
    await setViewportSize(tester, const Size(1280, 800));

    await tester.pumpWidget(const SignalWireExampleApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wire_desk_nav_rail')), findsOneWidget);

    // 打开 T-101：左栏仍是 WireDesk · Tasks，右栏是 T-101。
    await tester.ensureVisible(find.byKey(const Key('task_item_T-101')));
    await tester.tap(find.byKey(const Key('task_item_T-101')));
    await tester.pumpAndSettle();

    expect(find.text('WireDesk · Tasks'), findsOneWidget);
    expect(find.byKey(const Key('detail_steps_T-101')), findsOneWidget);

    // 验证页内两张无 tag 的 isolated: true 核验卡片独立递增互不干扰。
    await tester.ensureVisible(
      find.byKey(const Key('btn_isolated_card_inc_qa')),
    );
    await tester.tap(find.byKey(const Key('btn_isolated_card_inc_qa')));
    await tester.tap(find.byKey(const Key('btn_isolated_card_inc_qa')));
    await tester.tap(find.byKey(const Key('btn_isolated_card_inc_security')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('isolated_card_count_qa'))).data,
      'Approvals: 2',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('isolated_card_count_security')))
          .data,
      'Approvals: 1',
    );

    // 从左栏点击 T-102：左栏仍是 WireDesk · Tasks，右栏同级切换为 T-102（T-101 已卸载）。
    await tester.ensureVisible(find.byKey(const Key('task_item_T-102')));
    await tester.tap(find.byKey(const Key('task_item_T-102')));
    await tester.pumpAndSettle();

    expect(find.text('WireDesk · Tasks'), findsOneWidget);
    expect(find.byKey(const Key('detail_steps_T-102')), findsOneWidget);
    expect(find.byKey(const Key('detail_steps_T-101')), findsNothing);

    // 在 T-102 详情页点击关联任务 T-103：pushReplacementNamed 仅替换右栏，左栏仍为 Tasks。
    await tester.ensureVisible(
      find.byKey(const Key('btn_open_related_T-102_to_T-103')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_open_related_T-102_to_T-103')));
    await tester.pumpAndSettle();

    expect(find.text('WireDesk · Tasks'), findsOneWidget);
    expect(find.byKey(const Key('detail_steps_T-103')), findsOneWidget);
    expect(find.byKey(const Key('detail_steps_T-102')), findsNothing);
  });

  testWidgets(
    '宽屏双栏 (1280x800)：Branch 2 MultiWireScope、左栏切草稿触发 onExit、动态 tag 切换与 Undo/Redo',
    (WidgetTester tester) async {
      await setViewportSize(tester, const Size(1280, 800));

      await tester.pumpWidget(const SignalWireExampleApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Drafts'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft_summary_chip')), findsOneWidget);

      // 打开 doc-arch 滑入第二栏编辑器。
      await tester.tap(find.byKey(const Key('draft_item_doc-arch')));
      await tester.pumpAndSettle();
      expect(find.text('WireDesk · Drafts'), findsOneWidget);
      expect(find.textContaining('(doc-arch)'), findsOneWidget);

      // 验证 SignalsMixin 局部步长、TrackedSignal、Undo/Redo 与 Connect。
      await tester.tap(find.byKey(const Key('btn_toggle_local_step')));
      await tester.pumpAndSettle();
      expect(find.text('Local Step: 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_rating_inc')));
      await tester.pumpAndSettle();
      expect(find.text('Rating: 6 (prev: 4, init: 4)'), findsOneWidget);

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

      // doc-arch 处于未保存状态时，从左栏点击 doc-api 必须触发 Unsaved Draft Changes 弹窗。
      await tester.tap(find.byKey(const Key('draft_item_doc-api')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dialog_unsaved_draft')), findsOneWidget);

      // 点击 Stay 保持在 doc-arch。
      await tester.tap(find.byKey(const Key('btn_stay_draft')));
      await tester.pumpAndSettle();
      expect(find.textContaining('(doc-arch)'), findsOneWidget);

      // 再次点击左栏 doc-api 并点 Discard & Leave：左栏保留 Drafts，右栏切换为 doc-api。
      await tester.tap(find.byKey(const Key('draft_item_doc-api')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_discard_draft')));
      await tester.pumpAndSettle();

      expect(find.text('WireDesk · Drafts'), findsOneWidget);
      expect(find.textContaining('(doc-api)'), findsOneWidget);
      expect(
        Wire.isRegistered<DraftEditorController>(tag: 'doc-arch'),
        isFalse,
      );
      expect(Wire.isRegistered<DraftEditorController>(tag: 'doc-api'), isTrue);

      // 同页动态切换 tag (doc-api -> doc-ops)：验证 WireStateMixin.didUpdateWidget 重绑。
      await tester.tap(find.byKey(const Key('chip_switch_draft_doc-ops')));
      await tester.pumpAndSettle();
      expect(find.textContaining('(doc-ops)'), findsOneWidget);
      expect(Wire.isRegistered<DraftEditorController>(tag: 'doc-api'), isFalse);
      expect(Wire.isRegistered<DraftEditorController>(tag: 'doc-ops'), isTrue);

      // 返回列表并验证 activeEditorDraftId 已清零。
      await tester.tap(find.byKey(const Key('btn_pane_back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft_editor_heading')), findsNothing);
      expect(
        Wire.find<DraftFilterController>().activeEditorDraftId.value,
        isNull,
      );
    },
  );

  testWidgets(
    '宽屏双栏 (1280x800)：Branch 3 左栏同级切换房间、WireScope 动态切换与零 Hack force: true 自动刷新',
    (WidgetTester tester) async {
      await setViewportSize(tester, const Size(1280, 800));

      await tester.pumpWidget(const SignalWireExampleApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Rooms'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('room_item_alpha')));
      await tester.pumpAndSettle();

      expect(find.text('WireDesk · Rooms'), findsOneWidget);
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

      // 从左栏点击 beta 房间：左栏仍是 WireDesk · Rooms，右栏切换为 beta。
      await tester.tap(find.byKey(const Key('room_item_beta')));
      await tester.pumpAndSettle();
      expect(find.text('WireDesk · Rooms'), findsOneWidget);
      expect(Wire.isRegistered<ProjectScopeController>(tag: 'beta'), isTrue);

      // 页内切换为 release：验证 WireScope 托管的 beta 切走时自动销毁。
      await tester.tap(find.byKey(const Key('chip_switch_room_release')));
      await tester.pumpAndSettle();
      expect(Wire.isRegistered<ProjectScopeController>(tag: 'beta'), isFalse);
      expect(Wire.isRegistered<ProjectScopeController>(tag: 'release'), isTrue);
    },
  );

  testWidgets(
    '宽屏双栏 (1280x800)：Branch 4 栈式作用域遮蔽、fenix 重建、环路捕获、诊断面板与不叠加的 WireContainerScope 沙箱',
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

      // 5. 连续点击 Container Sandbox 两次：验证左栏仍为 Ops 且绝不叠加两个沙箱页。
      await tester.tap(find.byKey(const Key('btn_open_sandbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_open_sandbox')));
      await tester.pumpAndSettle();

      expect(find.text('WireDesk · Ops & DI'), findsOneWidget);
      expect(find.text('Multi-Container Sandbox'), findsOneWidget);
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
