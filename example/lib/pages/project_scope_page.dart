import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';

import '../controllers/project_scope_controller.dart';
import 'project_room_panel.dart';

/// 模式 C（[WireScope]）演示页：动态切换多房间 `tag` 与 `Wire.put(force: true)` 原生自动刷新演示。
///
/// Mode C ([WireScope]) demo page showcasing dynamic room `tag` switching and
/// native automatic UI refresh on `Wire.put(..., force: true)` replacement.
class ProjectScopePage extends StatefulWidget {
  /// 创建模式 C 协作房间演示页。
  ///
  /// Creates a [ProjectScopePage].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  const ProjectScopePage({super.key});

  @override
  State<ProjectScopePage> createState() => _ProjectScopePageState();
}

/// [ProjectScopePage] 对应的状态类，展示无需手动维护版本号信号即可自动响应 `force: true` 强替换。
///
/// State for [ProjectScopePage] demonstrating native [WireScope] refresh on
/// `Wire.put(..., force: true)` without any manual revision signal.
class _ProjectScopePageState extends State<ProjectScopePage>
    with
        // ignore: deprecated_member_use
        SignalsMixin {
  /// 当前选中的项目房间标签信号。
  ///
  /// Active room tag signal (`project_alpha` or `project_beta`).
  late final FlutterSignal<String> activeRoom = createSignal<String>(
    'project_alpha',
  );

  /// 仅用于生成重置后的展示房间编号，不参与 UI 刷新驱动。
  ///
  /// Display counter used only to label recreated rooms; not a reactive signal.
  int _resetSequence = 0;

  /// 使用 `Wire.put(..., force: true)` 强制销毁并重建当前房间的控制器。
  ///
  /// Replaces the current room's controller via `Wire.put(..., force: true)`;
  /// [WireScope] listens to container swaps and refreshes automatically.
  void forceResetCurrentRoom() {
    final String room = activeRoom.value;
    final int nextSeq = ++_resetSequence;
    Wire.put<ProjectScopeController>(
      ProjectScopeController(roomName: '$room#reset$nextSeq'),
      tag: room,
      force: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mode C · WireScope Rooms')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SignalBuilder(
              builder: (BuildContext context) {
                final String current = activeRoom.value;
                return Wrap(
                  spacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      key: const Key('room_alpha'),
                      label: const Text('project_alpha'),
                      selected: current == 'project_alpha',
                      onSelected: (_) => activeRoom.value = 'project_alpha',
                    ),
                    ChoiceChip(
                      key: const Key('room_beta'),
                      label: const Text('project_beta'),
                      selected: current == 'project_beta',
                      onSelected: (_) => activeRoom.value = 'project_beta',
                    ),
                    OutlinedButton(
                      key: const Key('btn_force_swap'),
                      onPressed: forceResetCurrentRoom,
                      child: const Text('Force Reset (force: true)'),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SignalBuilder(
                builder: (BuildContext context) {
                  final String room = activeRoom.value;
                  return WireScope<ProjectScopeController>(
                    tag: room,
                    create: () => ProjectScopeController(roomName: room),
                    builder:
                        (
                          BuildContext context,
                          ProjectScopeController controller,
                        ) {
                          return ProjectRoomPanel(
                            key: ValueKey<String>(controller.roomName),
                            controller: controller,
                          );
                        },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
