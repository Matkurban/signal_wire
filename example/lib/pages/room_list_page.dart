import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

import '../models/room_info.dart';

/// 协作房间列表页（Branch 3 根页），提供进入各房间 `WireScope` 详情页的导航入口。
///
/// Collaborative room directory page (Branch 3 root) navigating to each room's
/// `WireScope` detail pane.
class RoomListPage extends StatelessWidget {
  /// 创建协作房间列表页。
  ///
  /// Creates a [RoomListPage].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  const RoomListPage({super.key});

  /// 预置协作房间目录。
  ///
  /// Built-in collaborative project rooms.
  static const List<RoomInfo> rooms = <RoomInfo>[
    RoomInfo(
      id: 'alpha',
      name: 'Alpha Core Architecture',
      topic: 'DI scopes, async init & lifecycle benchmarks',
    ),
    RoomInfo(
      id: 'beta',
      name: 'Beta Adaptive UX',
      topic: '2-column sliding layout, breadcrumbs & transitions',
    ),
    RoomInfo(
      id: 'release',
      name: 'Release v1.1.0 War Room',
      topic: 'Verification, telemetry & production rollout checks',
    ),
  ];

  /// 按 [roomId] 查找房间元数据，未找到时回退首条记录。
  ///
  /// Looks up [RoomInfo] by [roomId], defaulting to the first room.
  static RoomInfo infoFor(String roomId) {
    for (final RoomInfo room in rooms) {
      if (room.id == roomId) {
        return room;
      }
    }
    return rooms.first;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('WireDesk · Rooms')),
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
                    'Mode C · WireScope & Zero-Hack Force Reset',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Select a room to inspect Map/Queue/Iterable/Lazy/Readonly/'
                    'Async/ComputedAsync/ComputedFrom/trackSignal and native '
                    'Wire.put(..., force: true) refresh.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SignalBuilder(
            builder: (BuildContext context) {
              final AdaptiveRouter router = AdaptiveRouter.of(context);
              final String currentLocation = router.location.value;
              return Column(
                children: rooms
                    .map((RoomInfo room) {
                      final String target = router.namedLocation(
                        'roomDetail',
                        pathParameters: <String, String>{'roomId': room.id},
                      );
                      final bool isSelected = currentLocation == target;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            key: Key('room_item_${room.id}'),
                            selected: isSelected,
                            leading: CircleAvatar(
                              backgroundColor: colors.primaryContainer,
                              child: Text(
                                room.id.substring(0, 1).toUpperCase(),
                              ),
                            ),
                            title: Text(room.name),
                            subtitle: Text('${room.topic} · tag="${room.id}"'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              if (router.location.value == target) {
                                return;
                              }
                              router.pushNamedAndRemoveUntil(
                                target,
                                (AdaptiveRouteMatch match) =>
                                    match.matchedLocation == '/rooms',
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
