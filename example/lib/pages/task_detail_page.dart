import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

import '../controllers/task_board_controller.dart';
import '../controllers/task_detail_controller.dart';
import '../models/work_task.dart';
import '../widgets/isolated_check_card.dart';
import '../widgets/pane_back_button.dart';

/// 任务详情页（Branch 1 子路由，模式 A：`WireView<TaskDetailController>` + `isolated => true`）。
///
/// Task detail page (Branch 1 child route, Mode A: `WireView` with
/// `isolated => true`). Switching to a related task replaces the right-pane
/// detail in place via `pushReplacementNamed` while keeping `TaskBoardPage` in
/// the left pane; two side-by-side `IsolatedCheckCard` widgets demonstrate
/// concurrent `isolated: true` `WireView` instances without `tag` collisions.
class TaskDetailPage extends WireView<TaskDetailController> {
  /// 创建任务详情页。
  ///
  /// Creates a [TaskDetailPage] for [taskId].
  ///
  /// - [taskId]：当前展示的任务编号。 / Task identifier shown in this pane.
  const TaskDetailPage({super.key, required this.taskId});

  /// 当前展示的任务编号。
  ///
  /// Task identifier passed from route path parameters.
  final String taskId;

  @override
  bool get isolated => true;

  @override
  TaskDetailController wire() => TaskDetailController(taskId: taskId);

  @override
  Widget build(BuildContext context) {
    final TaskDetailController ctrl = controllerOf(context);
    final TaskBoardController? board = Wire.tryFind<TaskBoardController>();
    final WorkTask? task = board?.findTaskById(taskId);
    final List<String> relatedIds =
        task?.relatedTaskIds ?? const <String>['T-101', 'T-102'];
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const PaneBackButton(),
        title: Text('Task $taskId (Isolated #${ctrl.instanceId})'),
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
                    task?.title ?? 'Task $taskId',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      Chip(
                        key: Key('detail_instance_badge_$taskId'),
                        label: Text(
                          'isolated: true · Instance #${ctrl.instanceId}',
                        ),
                        backgroundColor: colors.primaryContainer,
                      ),
                      if (task != null)
                        Chip(
                          label: Text('${task.category} · ${task.priority}'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SignalBuilder(
                    builder: (BuildContext context) {
                      return Text(
                        'Isolated Check Steps ($taskId): ${ctrl.checkSteps.value}',
                        key: Key('detail_steps_$taskId'),
                        style: textTheme.titleSmall,
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  SignalBuilder(
                    builder: (BuildContext context) {
                      return Text(
                        'Note: ${ctrl.reviewNote.value}',
                        key: Key('detail_note_$taskId'),
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: Key('btn_detail_step_$taskId'),
                    onPressed: () {
                      final TaskDetailController nonListening = controllerOf(
                        context,
                        listen: false,
                      );
                      nonListening.incrementSteps();
                      nonListening.updateNote(
                        'Updated $taskId at step ${nonListening.checkSteps.peek()}',
                      );
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Increment Isolated Step'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Side-by-Side Isolated WireView Cards (No Tag)',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Two identical isolated: true WireView widgets mounted '
                    'simultaneously with independent controllers and automatic '
                    'disposal on pane switch.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: IsolatedCheckCard(
                          cardId: 'qa',
                          title: 'QA Sign-off',
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: IsolatedCheckCard(
                          cardId: 'security',
                          title: 'Security Sign-off',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Switch to Related Task (Sibling Replacement)',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Replaces the right-pane detail via pushReplacementNamed '
                    'so the left pane stays on TaskBoardPage while disposing '
                    'the previous detail controller cleanly.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: relatedIds
                        .where((String id) => id != taskId)
                        .map((String relatedId) {
                          return FilledButton.tonalIcon(
                            key: Key(
                              'btn_open_related_${taskId}_to_$relatedId',
                            ),
                            onPressed: () {
                              final AdaptiveRouter router = AdaptiveRouter.of(
                                context,
                              );
                              final String target = router.namedLocation(
                                'taskDetail',
                                pathParameters: <String, String>{
                                  'taskId': relatedId,
                                },
                              );
                              if (router.location.value == target) {
                                return;
                              }
                              router.pushReplacementNamed(target);
                            },
                            icon: const Icon(Icons.swap_horiz),
                            label: Text('Open $relatedId'),
                          );
                        })
                        .toList(growable: false),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
