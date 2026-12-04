import 'package:material_ui/material_ui.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

/// WireDesk 自适应导航壳层组件。
///
/// Adaptive navigation shell for WireDesk:
/// - Compact 宽度（< 600）：底部 `NavigationBar`；
/// - Medium / Expanded 宽度（>= 600）：左侧 `NavigationRail` + 右侧 1/2 栏自适应滑动视口。
///
/// Renders a bottom `NavigationBar` on compact widths and a side
/// `NavigationRail` alongside the 1/2-column sliding viewport on medium and
/// expanded widths.
class WireDeskShell extends StatelessWidget {
  /// 创建 WireDesk 自适应导航壳层。
  ///
  /// Creates a [WireDeskShell].
  ///
  /// - [shell]：来自 `AdaptiveShellRoute.builder` 的壳层状态。 / Shell state
  ///   provided by `AdaptiveShellRoute.builder`.
  /// - [child]：当前分支的 1/2 栏视口组件。 / Active branch viewport widget.
  const WireDeskShell({super.key, required this.shell, required this.child});

  /// 当前自适应壳层状态（分支下标、断点宽度与切分支回调）。
  ///
  /// Current adaptive shell state.
  final AdaptiveShellState shell;

  /// 由路由器构建的分支内容视口。
  ///
  /// Branch viewport child supplied by `AdaptiveShellRoute`.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (shell.isCompact) {
      return Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          key: const Key('wire_desk_bottom_nav'),
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (int index) => shell.goBranch(index),
          destinations: const <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.task_alt_outlined),
              selectedIcon: Icon(Icons.task_alt),
              label: 'Tasks',
            ),
            NavigationDestination(
              icon: Icon(Icons.edit_note_outlined),
              selectedIcon: Icon(Icons.edit_note),
              label: 'Drafts',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups),
              label: 'Rooms',
            ),
            NavigationDestination(
              icon: Icon(Icons.monitor_heart_outlined),
              selectedIcon: Icon(Icons.monitor_heart),
              label: 'Ops',
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: Row(
        children: <Widget>[
          NavigationRail(
            key: const Key('wire_desk_nav_rail'),
            selectedIndex: shell.currentIndex,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (int index) => shell.goBranch(index),
            destinations: const <NavigationRailDestination>[
              NavigationRailDestination(
                icon: Icon(Icons.task_alt_outlined),
                selectedIcon: Icon(Icons.task_alt),
                label: Text('Tasks'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.edit_note_outlined),
                selectedIcon: Icon(Icons.edit_note),
                label: Text('Drafts'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups),
                label: Text('Rooms'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.monitor_heart_outlined),
                selectedIcon: Icon(Icons.monitor_heart),
                label: Text('Ops'),
              ),
            ],
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}
