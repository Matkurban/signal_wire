/// WireDesk 任务看板中的任务数据模型。
///
/// Immutable task entity displayed in the WireDesk task board and detail panes.
class WorkTask {
  /// 创建一个任务实体。
  ///
  /// Creates an immutable [WorkTask].
  ///
  /// - [id]：任务唯一编号（如 `T-101`）。 / Unique task identifier.
  /// - [title]：任务标题。 / Short task title.
  /// - [category]：所属分类（`Core` / `UI` / `QA`）。 / Task category.
  /// - [priority]：优先级标签（`P0` / `P1` / `P2`）。 / Priority label.
  /// - [completed]：是否已完成。 / Whether the task is completed.
  /// - [relatedTaskIds]：关联子任务编号列表，用于演示递归多实例详情页。 /
  ///   Related task IDs for demonstrating recursive isolated detail panes.
  const WorkTask({
    required this.id,
    required this.title,
    required this.category,
    this.priority = 'P1',
    this.completed = false,
    this.relatedTaskIds = const <String>[],
  });

  /// 任务唯一编号。
  ///
  /// Unique identifier of this task.
  final String id;

  /// 任务标题。
  ///
  /// Human-readable title of the task.
  final String title;

  /// 所属分类标签。
  ///
  /// Category label (e.g. `Core`, `UI`, `QA`).
  final String category;

  /// 优先级标识。
  ///
  /// Priority badge (e.g. `P0`, `P1`, `P2`).
  final String priority;

  /// 任务完成状态。
  ///
  /// Completion flag.
  final bool completed;

  /// 关联子任务编号列表。
  ///
  /// Linked follow-up task identifiers.
  final List<String> relatedTaskIds;

  /// 返回修改部分字段后的任务副本。
  ///
  /// Returns a copy of this task with the specified fields updated.
  WorkTask copyWith({
    String? title,
    String? category,
    String? priority,
    bool? completed,
    List<String>? relatedTaskIds,
  }) {
    return WorkTask(
      id: id,
      title: title ?? this.title,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      completed: completed ?? this.completed,
      relatedTaskIds: relatedTaskIds ?? this.relatedTaskIds,
    );
  }
}
