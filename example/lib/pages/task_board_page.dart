import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

import '../controllers/task_board_controller.dart';
import '../models/work_task.dart';
import '../services/auth_service.dart';

/// 任务看板列表页（Branch 1，模式 A：`WireView<TaskBoardController>` + `WireReadyMixin`）。
///
/// Task board list page (Branch 1, Mode A: `WireView<TaskBoardController>` +
/// `WireReadyMixin`) demonstrating `onReady()`, `ListSignal`, `SetSignal`,
/// `FutureSignal`, `Computed`, manually stoppable `Effect`, and
/// `Wire.factory` / `Wire.findParam`.
class TaskBoardPage extends WireView<TaskBoardController> {
  /// 创建任务看板列表页。
  ///
  /// Creates a [TaskBoardPage].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  const TaskBoardPage({super.key});

  @override
  TaskBoardController wire() => TaskBoardController();

  @override
  Widget build(BuildContext context) {
    final TaskBoardController ctrl = controllerOf(context);
    final AuthService auth = Wire.find<AuthService>();
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('WireDesk · Tasks'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SignalBuilder(
              builder: (BuildContext context) {
                final String userLabel = auth.isSignedIn.value
                    ? auth.username.value!
                    : 'Guest';
                return Chip(
                  key: const Key('tasks_auth_chip'),
                  avatar: Icon(
                    auth.isSignedIn.value
                        ? Icons.verified_user
                        : Icons.person_outline,
                    size: 16,
                  ),
                  label: Text(userLabel),
                );
              },
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Mode A · WireView + WireReadyMixin',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      SignalBuilder(
                        builder: (BuildContext context) {
                          final bool ready = ctrl.firstFrameReady.value;
                          return Chip(
                            key: const Key('task_board_ready_chip'),
                            label: Text(
                              ready
                                  ? 'onReady(): First Frame Ready'
                                  : 'onReady(): Pending',
                            ),
                            backgroundColor: ready
                                ? colors.secondaryContainer
                                : colors.surfaceContainerHighest,
                          );
                        },
                      ),
                      SignalBuilder(
                        builder: (BuildContext context) {
                          final String syncText = ctrl.syncStatus.value.map(
                            data: (String v) => v,
                            error: (Object e) => 'Sync error: $e',
                            loading: () => 'Syncing...',
                          );
                          return Chip(label: Text(syncText));
                        },
                      ),
                      SignalBuilder(
                        builder: (BuildContext context) {
                          return Chip(
                            key: const Key('task_progress_chip'),
                            label: Text(ctrl.progressLabel.value),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SignalBuilder(
                    builder: (BuildContext context) {
                      return Text(
                        'Mutations observed: ${ctrl.mutationCount.value} · '
                        'Alert watcher: ${ctrl.alertWatcherActive.value ? "ON" : "OFF"} '
                        '(fires: ${ctrl.alertTriggerCount.value})',
                        key: const Key('task_effect_summary'),
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton.icon(
                        key: const Key('btn_create_template_ticket'),
                        onPressed: () {
                          controllerOf(
                            context,
                            listen: false,
                          ).createTaskFromTemplate(
                            category: 'Core',
                            priority: 'P0',
                          );
                        },
                        icon: const Icon(Icons.add_task),
                        label: const Text('New Template Ticket'),
                      ),
                      SignalBuilder(
                        builder: (BuildContext context) {
                          final bool active = ctrl.alertWatcherActive.value;
                          return OutlinedButton.icon(
                            key: const Key('btn_toggle_alert_effect'),
                            onPressed: () => controllerOf(
                              context,
                              listen: false,
                            ).toggleAlertWatcher(),
                            icon: Icon(
                              active
                                  ? Icons.notifications_off_outlined
                                  : Icons.notifications_active_outlined,
                            ),
                            label: Text(
                              active
                                  ? 'Stop Alert Effect'
                                  : 'Start Alert Effect',
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  SignalBuilder(
                    builder: (BuildContext context) {
                      final String? last = ctrl.lastCreatedTicketInfo.value;
                      if (last == null) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Last factory ticket: $last',
                          key: const Key('task_last_factory_ticket'),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SignalBuilder(
            builder: (BuildContext context) {
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <String>['Core', 'UI', 'QA']
                    .map((String category) {
                      final bool selected = ctrl.selectedCategories.contains(
                        category,
                      );
                      return FilterChip(
                        key: Key('chip_task_filter_$category'),
                        label: Text(category),
                        selected: selected,
                        onSelected: (_) => controllerOf(
                          context,
                          listen: false,
                        ).toggleCategory(category),
                      );
                    })
                    .toList(growable: false),
              );
            },
          ),
          const SizedBox(height: 12),
          SignalBuilder(
            builder: (BuildContext context) {
              final AdaptiveRouter router = AdaptiveRouter.of(context);
              final String currentLocation = router.location.value;
              final List<WorkTask> visible = ctrl.filteredTasks.value;
              return Column(
                children: visible
                    .map((WorkTask task) {
                      final String target = router.namedLocation(
                        'taskDetail',
                        pathParameters: <String, String>{'taskId': task.id},
                      );
                      final bool isSelected = currentLocation == target;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            key: Key('task_item_${task.id}'),
                            selected: isSelected,
                            leading: Checkbox(
                              key: Key('task_check_${task.id}'),
                              value: task.completed,
                              onChanged: (_) => controllerOf(
                                context,
                                listen: false,
                              ).toggleTaskCompleted(task.id),
                            ),
                            title: Text(
                              '${task.id} · ${task.title}',
                              style: TextStyle(
                                decoration: task.completed
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            subtitle: Text(
                              '${task.category} · ${task.priority} · '
                              'Related: ${task.relatedTaskIds.join(", ")}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              if (router.location.value == target) {
                                return;
                              }
                              router.pushNamedAndRemoveUntil(
                                target,
                                (AdaptiveRouteMatch match) =>
                                    match.matchedLocation == '/tasks',
                              );
                            },
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }
}
