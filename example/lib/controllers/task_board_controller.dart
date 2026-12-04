import 'package:signal_wire/signal_wire.dart';

import '../models/quick_ticket_draft.dart';
import '../models/task_template.dart';
import '../models/work_task.dart';
import '../services/audit_stream_client.dart';

/// 任务看板控制器（模式 A：`WireView` + `WireReadyMixin`），完整演示 `onReady()`、
/// `createListSignal`、`createSetSignal`、`createFutureSignal`、`createComputed`、
/// 可提前手动停止的 `createEffect` 以及 `Wire.factory` / `Wire.findParam`。
///
/// Task board controller (Mode A: `WireView` + [WireReadyMixin]) showcasing
/// `onReady()`, `createListSignal`, `createSetSignal`, `createFutureSignal`,
/// `createComputed`, manually stoppable `createEffect`, and `Wire.factory` /
/// `Wire.findParam`.
class TaskBoardController extends WireController with WireReadyMixin {
  /// 任务列表信号。
  ///
  /// Reactive list of workspace tasks.
  late final ListSignal<WorkTask> tasks;

  /// 当前激活的分类筛选集合（空集合表示展示全部）。
  ///
  /// Active category filters; empty means all categories are visible.
  late final SetSignal<String> selectedCategories;

  /// 模拟远端同步状态的异步信号。
  ///
  /// Future signal representing the latest remote board synchronization.
  late final FutureSignal<String> syncStatus;

  /// 按选中分类过滤后的任务列表计算信号。
  ///
  /// Filtered tasks matching [selectedCategories].
  late final Computed<List<WorkTask>> filteredTasks;

  /// 完成进度文本摘要。
  ///
  /// Human-readable completion progress summary.
  late final Computed<String> progressLabel;

  /// 首帧 `onReady()` 是否已触发。
  ///
  /// Whether `onReady()` has fired after the first rendered frame.
  late final Signal<bool> firstFrameReady;

  /// 临时告警监听 `Effect` 当前是否处于开启状态。
  ///
  /// Whether the toggleable temporary alert `Effect` is currently active.
  late final Signal<bool> alertWatcherActive;

  /// 临时告警监听累计触发次数。
  ///
  /// Number of times the temporary alert `Effect` has fired.
  late final Signal<int> alertTriggerCount;

  /// 常驻副作用统计的任务变更次数。
  ///
  /// Total mutations observed by the permanent board `Effect`.
  late final Signal<int> mutationCount;

  /// 最近一次通过模板生成的工单提示信息。
  ///
  /// Summary of the most recently created template ticket.
  late final Signal<String?> lastCreatedTicketInfo;

  /// 可手动提前停止的临时告警 `Effect` 清理函数。
  ///
  /// Manual stop callback for the temporary alert `Effect`.
  EffectCleanup? _alertWatcherCleanup;

  @override
  void onInit() {
    super.onInit();
    tasks = createListSignal<WorkTask>(<WorkTask>[
      const WorkTask(
        id: 'T-101',
        title: 'Audit stacked DI scopes & shadowing',
        category: 'Core',
        priority: 'P0',
        relatedTaskIds: <String>['T-102', 'T-104'],
      ),
      const WorkTask(
        id: 'T-102',
        title: 'Build 2-column adaptive sliding shell',
        category: 'UI',
        priority: 'P1',
        completed: true,
        relatedTaskIds: <String>['T-103', 'T-101'],
      ),
      const WorkTask(
        id: 'T-103',
        title: 'Verify isolated recursive detail panes',
        category: 'QA',
        priority: 'P1',
        relatedTaskIds: <String>['T-104', 'T-101'],
      ),
      const WorkTask(
        id: 'T-104',
        title: 'Validate fenix lazy recreation on delete',
        category: 'Core',
        priority: 'P2',
        relatedTaskIds: <String>['T-102'],
      ),
    ]);

    selectedCategories = createSetSignal<String>(<String>{});
    firstFrameReady = createSignal<bool>(false);
    alertWatcherActive = createSignal<bool>(false);
    alertTriggerCount = createSignal<int>(0);
    mutationCount = createSignal<int>(0);
    lastCreatedTicketInfo = createSignal<String?>(null);

    syncStatus = createFutureSignal<String>(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return 'Synced ${tasks.length} tasks';
    });

    filteredTasks = createComputed<List<WorkTask>>(() {
      final Set<String> filters = selectedCategories.value;
      if (filters.isEmpty) {
        return List<WorkTask>.unmodifiable(tasks.value);
      }
      return tasks
          .where((WorkTask task) => filters.contains(task.category))
          .toList(growable: false);
    });

    progressLabel = createComputed<String>(() {
      final int done = tasks.where((WorkTask t) => t.completed).length;
      return '$done / ${tasks.length} completed';
    });

    createEffect(() {
      final int currentLength = tasks.length;
      final int done = tasks.where((WorkTask t) => t.completed).length;
      if (currentLength >= 0 && done >= 0) {
        mutationCount.value = mutationCount.peek() + 1;
      }
    });
  }

  @override
  void onReady() {
    super.onReady();
    firstFrameReady.value = true;
  }

  /// 切换指定分类筛选状态。
  ///
  /// Toggles filtering for [category].
  ///
  /// - [category]：目标分类标签。 / Category label to toggle.
  void toggleCategory(String category) {
    if (selectedCategories.contains(category)) {
      selectedCategories.remove(category);
    } else {
      selectedCategories.add(category);
    }
  }

  /// 切换指定任务的完成状态。
  ///
  /// Toggles completion state for the task matching [taskId].
  ///
  /// - [taskId]：目标任务编号。 / Identifier of the task to toggle.
  void toggleTaskCompleted(String taskId) {
    final int index = tasks.indexWhere((WorkTask t) => t.id == taskId);
    if (index == -1) {
      return;
    }
    tasks[index] = tasks[index].copyWith(completed: !tasks[index].completed);
  }

  /// 开启或手动提前暂停临时告警 `Effect` 监听（演示提前停止不残留闭包）。
  ///
  /// Starts or manually stops the temporary alert `Effect`, demonstrating
  /// early manual cleanup without leaking closures.
  void toggleAlertWatcher() {
    if (_alertWatcherCleanup != null) {
      _alertWatcherCleanup!.call();
      _alertWatcherCleanup = null;
      alertWatcherActive.value = false;
      return;
    }

    alertWatcherActive.value = true;
    _alertWatcherCleanup = createEffect(() {
      // 监听任务数与未完成 P0 任务数。
      final int total = tasks.length;
      final int openP0 = tasks
          .where((WorkTask t) => !t.completed && t.priority == 'P0')
          .length;
      if (total >= 0 && openP0 >= 0) {
        alertTriggerCount.value = alertTriggerCount.peek() + 1;
      }
    });
  }

  /// 通过 `Wire.find<QuickTicketDraft>()`（无参工厂）与
  /// `Wire.findParam<TaskTemplate, String, String>`（双参强类型工厂）创建新工单。
  ///
  /// Creates a new task using the parameterless factory [QuickTicketDraft] and
  /// the 2-parameter typed factory [TaskTemplate].
  ///
  /// - [category]：目标分类。 / Target category.
  /// - [priority]：目标优先级。 / Target priority.
  WorkTask createTaskFromTemplate({
    String category = 'Core',
    String priority = 'P1',
  }) {
    final QuickTicketDraft draft = Wire.find<QuickTicketDraft>();
    final TaskTemplate template = Wire.findParam<TaskTemplate, String, String>(
      category,
      priority,
    );

    final WorkTask created = WorkTask(
      id: draft.ticketId,
      title: '${template.titlePrefix} ${template.checklistHint}',
      category: template.category,
      priority: template.priority,
      relatedTaskIds: const <String>['T-101', 'T-102'],
    );
    tasks.add(created);
    lastCreatedTicketInfo.value = '${created.id} (${template.titlePrefix})';

    final AuditStreamClient? audit = Wire.tryFind<AuditStreamClient>();
    audit?.track('ticket_created:${created.id}');
    return created;
  }

  /// 根据 [taskId] 查找任务对象；未找到时返回 `null`。
  ///
  /// Finds a task by [taskId], or returns `null` if absent.
  WorkTask? findTaskById(String taskId) {
    for (final WorkTask task in tasks.value) {
      if (task.id == taskId) {
        return task;
      }
    }
    return null;
  }
}
