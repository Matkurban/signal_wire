import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';

import '../controllers/project_scope_controller.dart';
import '../models/room_info.dart';
import '../widgets/pane_back_button.dart';
import 'room_list_page.dart';

/// 协作房间详情页（Branch 3 子路由，模式 C：`WireScope<ProjectScopeController>`）。
///
/// Collaborative room detail page (Branch 3 child route, Mode C:
/// `WireScope<ProjectScopeController>`). Demonstrates dynamic `tag` switching,
/// calling `WireScope.of<ProjectScopeController>(context)` directly inside
/// `builder`, full coverage of remaining signal primitives, and native UI
/// refresh on `Wire.put(..., force: true)` with zero manual version counters.
class RoomDetailPage extends StatefulWidget {
  /// 创建协作房间详情页。
  ///
  /// Creates a [RoomDetailPage] for [initialRoomId].
  ///
  /// - [initialRoomId]：路由路径参数传入的房间标签。 / Room tag from route path.
  const RoomDetailPage({super.key, required this.initialRoomId});

  /// 初始房间标签。
  ///
  /// Initial room identifier.
  final String initialRoomId;

  @override
  State<RoomDetailPage> createState() => _RoomDetailPageState();
}

class _RoomDetailPageState extends State<RoomDetailPage> {
  late String _activeRoomId;

  @override
  void initState() {
    super.initState();
    _activeRoomId = widget.initialRoomId;
  }

  @override
  void didUpdateWidget(covariant RoomDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialRoomId != widget.initialRoomId) {
      _activeRoomId = widget.initialRoomId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final RoomInfo info = RoomListPage.infoFor(_activeRoomId);
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: const PaneBackButton(),
        title: Text('Room · ${info.name}'),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: RoomListPage.rooms
                    .map((RoomInfo room) {
                      return ChoiceChip(
                        key: Key('chip_switch_room_${room.id}'),
                        label: Text('tag: ${room.id}'),
                        selected: room.id == _activeRoomId,
                        onSelected: (_) {
                          setState(() {
                            _activeRoomId = room.id;
                          });
                        },
                      );
                    })
                    .toList(growable: false),
              ),
            ),
          ),
          Expanded(
            child: WireScope<ProjectScopeController>(
              tag: _activeRoomId,
              create: () =>
                  ProjectScopeController(roomId: info.id, roomName: info.name),
              builder: (BuildContext scopeContext, ProjectScopeController active) {
                // 演示 v1.1.0 修复：在 WireScope.builder 内部直接调用 WireScope.of。
                final ProjectScopeController viaOf =
                    WireScope.of<ProjectScopeController>(scopeContext);
                assert(identical(viaOf, active));

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: <Widget>[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SignalBuilder(
                              builder: (BuildContext context) {
                                return Text(
                                  viaOf.roomMeta.value,
                                  key: const Key('room_meta_text'),
                                  style: textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            SignalBuilder(
                              builder: (BuildContext context) {
                                final String banner = viaOf.syncBanner.value
                                    .map(
                                      data: (String s) => s,
                                      error: (Object e) => 'Error: $e',
                                      loading: () => 'Refreshing sync...',
                                    );
                                return Text(
                                  banner,
                                  key: const Key('room_sync_banner'),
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
                                  key: const Key('btn_room_force_reset'),
                                  onPressed: () {
                                    // 零 Hack：直接调用 Wire.put(..., force: true)，WireScope 自动刷新！
                                    Wire.put<ProjectScopeController>(
                                      ProjectScopeController(
                                        roomId: info.id,
                                        roomName: info.name,
                                      ),
                                      tag: _activeRoomId,
                                      force: true,
                                    );
                                  },
                                  icon: const Icon(Icons.refresh),
                                  label: const Text(
                                    'Force Reset (force: true)',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('btn_room_broadcast'),
                                  onPressed: viaOf.broadcastNotice,
                                  icon: const Icon(Icons.campaign_outlined),
                                  label: const Text('Broadcast (findParam1)'),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('btn_room_pulse'),
                                  onPressed: () {
                                    viaOf.sendPulse();
                                    viaOf.refreshSyncBanner();
                                  },
                                  icon: const Icon(Icons.favorite_outline),
                                  label: const Text('Pulse (trackSignal)'),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('btn_room_announce'),
                                  onPressed: () => viaOf.publishAnnouncement(
                                    'Milestone freeze confirmed for ${info.id}',
                                  ),
                                  icon: const Icon(Icons.announcement_outlined),
                                  label: const Text('Publish (LazySignal)'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Async & Lazy Signals',
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SignalBuilder(
                              builder: (BuildContext context) {
                                final String health = viaOf.healthReport.value
                                    .map(
                                      data: (String v) => 'ComputedAsync: $v',
                                      error: (Object e) => 'Error: $e',
                                      loading: () =>
                                          'ComputedAsync: calculating...',
                                    );
                                return Text(
                                  health,
                                  key: const Key('room_health_report'),
                                );
                              },
                            ),
                            const SizedBox(height: 4),
                            SignalBuilder(
                              builder: (BuildContext context) {
                                final String telemetry = viaOf
                                    .telemetrySummary
                                    .value
                                    .map(
                                      data: (String v) => 'ComputedFrom: $v',
                                      error: (Object e) => 'Error: $e',
                                      loading: () =>
                                          'ComputedFrom: computing...',
                                    );
                                return Text(
                                  telemetry,
                                  key: const Key('room_telemetry_summary'),
                                );
                              },
                            ),
                            const SizedBox(height: 4),
                            SignalBuilder(
                              builder: (BuildContext context) {
                                final bool hasAnn = viaOf.hasAnnouncement.value;
                                final String text = hasAnn
                                    ? 'LazySignal: ${viaOf.announcement.value}'
                                    : 'LazySignal: (not yet assigned)';
                                return Text(
                                  text,
                                  key: const Key('room_announcement_text'),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'MapSignal Presence & IterableSignal Roster',
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SignalBuilder(
                              builder: (BuildContext context) {
                                return Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: viaOf.memberPresence.entries
                                      .map((MapEntry<String, String> e) {
                                        return ActionChip(
                                          key: Key('chip_member_${e.key}'),
                                          label: Text('${e.key}: ${e.value}'),
                                          onPressed: () =>
                                              viaOf.cycleMemberStatus(e.key),
                                        );
                                      })
                                      .toList(growable: false),
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            SignalBuilder(
                              builder: (BuildContext context) {
                                return Text(
                                  'Roster: ${viaOf.activeRoster.value.join(" · ")}',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'QueueSignal Recent Events',
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SignalBuilder(
                              builder: (BuildContext context) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: viaOf.recentEvents
                                      .map(
                                        (String line) => Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 4,
                                          ),
                                          child: Text(
                                            '• $line',
                                            style: textTheme.bodySmall,
                                          ),
                                        ),
                                      )
                                      .toList(growable: false),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
