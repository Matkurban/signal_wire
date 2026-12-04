import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

import '../controllers/draft_editor_controller.dart';
import '../controllers/draft_filter_controller.dart';
import '../pages/draft_editor_page.dart';
import '../pages/draft_list_page.dart';
import '../pages/ops_diagnostics_page.dart';
import '../pages/room_detail_page.dart';
import '../pages/room_list_page.dart';
import '../pages/sandbox_preview_page.dart';
import '../pages/task_board_page.dart';
import '../pages/task_detail_page.dart';
import '../widgets/pane_placeholder.dart';
import 'wire_desk_shell.dart';

/// WireDesk 声明式自适应路由器工厂，基于 `xue_hua_adaptive_sliding_layout`
/// 编排 4 个主业务分支与嵌套 2 栏详情子路由，并联动 `AdaptiveRoute.onExit` 守卫。
///
/// Declarative adaptive router factory for WireDesk built on
/// `xue_hua_adaptive_sliding_layout`, configuring 4 business branches, nested
/// detail routes, and `AdaptiveRoute.onExit` unsaved-draft guards.
abstract final class WireDeskRouter {
  /// 创建一个全新的 [AdaptiveRouter] 实例。
  ///
  /// Creates a fresh [AdaptiveRouter] configured for WireDesk.
  ///
  /// - [initialLocation]：可选初始路由路径，默认 `'/tasks'`。 / Optional initial
  ///   location (defaults to `'/tasks'`).
  static AdaptiveRouter create({String initialLocation = '/tasks'}) {
    return AdaptiveRouter(
      initialLocation: initialLocation,
      routes: <AdaptiveRouteBase>[
        AdaptiveShellRoute(
          breakpoints: const LayoutBreakpoints(
            compactMaxWidth: 600,
            expandedMinWidth: 840,
          ),
          showBreadcrumbs: true,
          resizable: true,
          initialLeftPaneFraction: 0.4,
          builder: (
            BuildContext context,
            AdaptiveShellState shell,
            Widget child,
          ) => WireDeskShell(shell: shell, child: child),
          branches: <AdaptiveBranch>[
            // Branch 1: 任务看板与同级详情页切换（含页内并排 isolated 卡片）
            AdaptiveBranch(
              placeholder: (BuildContext context) => const PanePlaceholder(
                icon: Icons.task_alt_outlined,
                title: 'Select a Task',
                subtitle:
                    'Open a task to inspect sibling right-pane switching and '
                    'side-by-side isolated: true WireView checklist cards.',
              ),
              routes: <AdaptiveRoute>[
                AdaptiveRoute(
                  path: '/tasks',
                  name: 'tasks',
                  title: (_) => 'Tasks',
                  builder: (BuildContext context, AdaptiveRouteState state) =>
                      const TaskBoardPage(),
                  routes: <AdaptiveRoute>[
                    AdaptiveRoute(
                      path: ':taskId',
                      name: 'taskDetail',
                      title: (AdaptiveRouteState state) =>
                          'Task ${state.pathParameters['taskId'] ?? ''}',
                      builder:
                          (BuildContext context, AdaptiveRouteState state) =>
                              TaskDetailPage(
                                taskId:
                                    state.pathParameters['taskId'] ?? 'T-101',
                              ),
                    ),
                  ],
                ),
              ],
            ),

            // Branch 2: 文档草稿列表与编辑器（含 onExit 未保存变更守卫）
            AdaptiveBranch(
              placeholder: (BuildContext context) => const PanePlaceholder(
                icon: Icons.edit_note_outlined,
                title: 'Select a Draft',
                subtitle:
                    'Open a collaborative draft to test WireStateMixin + '
                    'SignalsMixin, Undo/Redo, dynamic tags, and onExit guards.',
              ),
              routes: <AdaptiveRoute>[
                AdaptiveRoute(
                  path: '/drafts',
                  name: 'drafts',
                  title: (_) => 'Drafts',
                  builder: (BuildContext context, AdaptiveRouteState state) =>
                      const DraftListPage(),
                  routes: <AdaptiveRoute>[
                    AdaptiveRoute(
                      path: ':draftId',
                      name: 'draftEditor',
                      title: (AdaptiveRouteState state) =>
                          'Draft ${state.pathParameters['draftId'] ?? ''}',
                      onExit: _confirmLeaveUnsavedDraft,
                      builder:
                          (BuildContext context, AdaptiveRouteState state) =>
                              DraftEditorPage(
                                initialDraftId:
                                    state.pathParameters['draftId'] ??
                                    'doc-arch',
                              ),
                    ),
                  ],
                ),
              ],
            ),

            // Branch 3: 协作房间与 WireScope 强替换
            AdaptiveBranch(
              placeholder: (BuildContext context) => const PanePlaceholder(
                icon: Icons.groups_outlined,
                title: 'Select a Room',
                subtitle:
                    'Open a project room to explore WireScope, remaining signal '
                    'primitives, and zero-hack force: true refresh.',
              ),
              routes: <AdaptiveRoute>[
                AdaptiveRoute(
                  path: '/rooms',
                  name: 'rooms',
                  title: (_) => 'Rooms',
                  builder: (BuildContext context, AdaptiveRouteState state) =>
                      const RoomListPage(),
                  routes: <AdaptiveRoute>[
                    AdaptiveRoute(
                      path: ':roomId',
                      name: 'roomDetail',
                      title: (AdaptiveRouteState state) =>
                          'Room ${state.pathParameters['roomId'] ?? ''}',
                      builder:
                          (BuildContext context, AdaptiveRouteState state) =>
                              RoomDetailPage(
                                initialRoomId:
                                    state.pathParameters['roomId'] ?? 'alpha',
                              ),
                    ),
                  ],
                ),
              ],
            ),

            // Branch 4: 运维诊断与独立多容器沙箱
            AdaptiveBranch(
              placeholder: (BuildContext context) => const PanePlaceholder(
                icon: Icons.science_outlined,
                title: 'Container Sandbox Ready',
                subtitle:
                    'Tap "Container Sandbox" to compare two isolated '
                    'WireContainer instances via WireContainerScope.',
              ),
              routes: <AdaptiveRoute>[
                AdaptiveRoute(
                  path: '/ops',
                  name: 'ops',
                  title: (_) => 'Ops & DI',
                  builder: (BuildContext context, AdaptiveRouteState state) =>
                      const OpsDiagnosticsPage(),
                  routes: <AdaptiveRoute>[
                    AdaptiveRoute(
                      path: 'sandbox',
                      name: 'opsSandbox',
                      title: (_) => 'Container Sandbox',
                      builder: (
                        BuildContext context,
                        AdaptiveRouteState state,
                      ) => const SandboxPreviewPage(),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// `AdaptiveRoute.onExit` 回调：若当前草稿存在未保存变更，弹窗确认是否放弃离开。
  ///
  /// `AdaptiveRoute.onExit` guard prompting the user before leaving a draft
  /// editor with unsaved changes.
  static Future<bool> _confirmLeaveUnsavedDraft(
    BuildContext context,
    AdaptiveRouteState state,
  ) async {
    final DraftFilterController? filter = Wire.tryFind<DraftFilterController>();
    final String? activeId =
        filter?.activeEditorDraftId.value ?? state.pathParameters['draftId'];
    if (activeId == null) {
      return true;
    }

    final DraftEditorController? editor = Wire.tryFind<DraftEditorController>(
      tag: activeId,
    );
    if (editor == null || !editor.hasUnsavedChanges.value) {
      return true;
    }

    final bool? shouldLeave = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: const Key('dialog_unsaved_draft'),
          title: const Text('Unsaved Draft Changes'),
          content: Text(
            'Draft "$activeId" has unsaved changes. Leave and discard them?',
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('btn_stay_draft'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Stay'),
            ),
            FilledButton(
              key: const Key('btn_discard_draft'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Discard & Leave'),
            ),
          ],
        );
      },
    );
    return shouldLeave ?? false;
  }
}
