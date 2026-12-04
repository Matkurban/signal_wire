/// 由无参瞬态工厂 `Wire.factory<QuickTicketDraft>` 每次按需生成的独立工单草稿。
///
/// Transient ticket draft produced fresh on every `Wire.find<QuickTicketDraft>()`
/// call via `Wire.factory`.
class QuickTicketDraft {
  /// 创建一个新的瞬态工单草稿。
  ///
  /// Creates a fresh [QuickTicketDraft].
  ///
  /// - [ticketId]：唯一工单号。 / Unique generated ticket ID.
  /// - [createdAt]：草稿创建时间戳。 / Creation timestamp.
  /// - [defaultCategory]：默认归属分类。 / Default category.
  const QuickTicketDraft({
    required this.ticketId,
    required this.createdAt,
    required this.defaultCategory,
  });

  /// 自动生成的唯一工单编号。
  ///
  /// Unique generated ticket identifier.
  final String ticketId;

  /// 创建时间。
  ///
  /// Timestamp when this transient draft was generated.
  final DateTime createdAt;

  /// 默认分类。
  ///
  /// Default category assigned to this draft.
  final String defaultCategory;
}
