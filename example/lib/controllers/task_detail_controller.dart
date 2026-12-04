import 'package:signal_wire/signal_wire.dart';

/// 隔离模式任务详情页控制器，配合 `WireView` 的 `isolated => true` 使用。
///
/// Isolated task detail controller bound to a `WireView` with `isolated => true`,
/// ensuring recursively pushed detail pages never collide and dispose cleanly
/// one by one on pop.
class TaskDetailController extends WireController {
  /// 创建指定任务编号的隔离详情控制器。
  ///
  /// Creates an isolated [TaskDetailController] for [taskId].
  ///
  /// - [taskId]：当前详情页对应的任务编号。 / Identifier of the task shown.
  TaskDetailController({required this.taskId});

  /// 递增实例序号，用于在 UI 上直观区分同类型递归栈中的不同隔离实例。
  ///
  /// Monotonic instance counter distinguishing concurrent isolated instances.
  static int _instanceCounter = 0;

  /// 当前详情页绑定的任务编号。
  ///
  /// Task ID displayed by this detail page.
  final String taskId;

  /// 当前隔离控制器的唯一实例编号。
  ///
  /// Unique instance number assigned on initialization.
  late final int instanceId;

  /// 本页独立的审阅备注信号。
  ///
  /// Isolated review note specific to this detail pane.
  late final Signal<String> reviewNote;

  /// 本页独立的检查步数计数信号。
  ///
  /// Isolated checklist step counter specific to this detail pane.
  late final Signal<int> checkSteps;

  @override
  void onInit() {
    super.onInit();
    instanceId = ++_instanceCounter;
    reviewNote = createSignal<String>('Initial note for $taskId');
    checkSteps = createSignal<int>(0);
  }

  /// 递增本页独立检查步数。
  ///
  /// Increments this pane's isolated step counter.
  void incrementSteps() {
    checkSteps.value += 1;
  }

  /// 更新本页独立审阅备注。
  ///
  /// Updates this pane's isolated review note.
  ///
  /// - [note]：新的备注内容。 / Updated note text.
  void updateNote(String note) {
    reviewNote.value = note;
  }
}
