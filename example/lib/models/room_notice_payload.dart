/// 由单参 Record 工厂 `Wire.factoryParam1` 生成的协作房间通知载荷。
///
/// Room notification payload constructed by `Wire.factoryParam1` accepting a
/// Dart 3 Record `({String roomId, String author, String text})`.
class RoomNoticePayload {
  /// 创建一个房间通知载荷。
  ///
  /// Creates a [RoomNoticePayload].
  ///
  /// - [roomId]：目标房间标识。 / Target room ID.
  /// - [author]：发送人名称。 / Author name.
  /// - [text]：通知正文。 / Notification message body.
  /// - [createdAt]：创建时间戳。 / Creation timestamp.
  const RoomNoticePayload({
    required this.roomId,
    required this.author,
    required this.text,
    required this.createdAt,
  });

  /// 目标房间标识。
  ///
  /// Target room identifier.
  final String roomId;

  /// 发送人名称。
  ///
  /// Sender display name.
  final String author;

  /// 通知正文。
  ///
  /// Notification text body.
  final String text;

  /// 创建时间。
  ///
  /// Creation timestamp.
  final DateTime createdAt;

  /// 格式化为单行事件日志摘要。
  ///
  /// Formats this notice into a concise single-line event summary.
  String toEventLine() => '[$roomId] $author: $text';
}
