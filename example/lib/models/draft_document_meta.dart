/// 文档草稿工作台中的文档元数据项。
///
/// Metadata entry describing a collaborative draft document.
class DraftDocumentMeta {
  /// 创建一个文档草稿元数据对象。
  ///
  /// Creates a [DraftDocumentMeta].
  ///
  /// - [id]：文档唯一标识（同时用作 `WireStateMixin.tag`）。 / Unique draft ID.
  /// - [title]：文档标题。 / Document title.
  /// - [category]：文档分类（`RFC` / `Spec` / `Runbook`）。 / Category label.
  /// - [initialContent]：初始正文内容。 / Initial draft body text.
  /// - [initialRating]：初始评审分值。 / Initial review rating.
  const DraftDocumentMeta({
    required this.id,
    required this.title,
    required this.category,
    required this.initialContent,
    required this.initialRating,
  });

  /// 文档唯一标识。
  ///
  /// Unique draft document identifier.
  final String id;

  /// 文档标题。
  ///
  /// Document title.
  final String title;

  /// 文档分类。
  ///
  /// Document category (`RFC`, `Spec`, `Runbook`).
  final String category;

  /// 初始正文内容。
  ///
  /// Initial body text loaded into the editor.
  final String initialContent;

  /// 初始评审分值。
  ///
  /// Initial review rating.
  final int initialRating;
}
