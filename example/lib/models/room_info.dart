/// 协作房间列表中的房间元数据模型。
///
/// Metadata describing a collaborative project room.
class RoomInfo {
  /// 创建一个协作房间元数据对象。
  ///
  /// Creates a [RoomInfo].
  ///
  /// - [id]：房间唯一标签（如 `alpha`、`beta`、`release`）。 / Room tag ID.
  /// - [name]：房间展示名称。 / Human-readable room name.
  /// - [topic]：房间协作主题说明。 / Short topic summary.
  const RoomInfo({required this.id, required this.name, required this.topic});

  /// 房间唯一标识（同时用作 `WireScope.tag`）。
  ///
  /// Unique room identifier used as `WireScope.tag`.
  final String id;

  /// 房间展示名称。
  ///
  /// Human-readable room title.
  final String name;

  /// 房间主题说明。
  ///
  /// Brief description of the room's focus.
  final String topic;
}
