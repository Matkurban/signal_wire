import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';

import '../controllers/sandbox_counter_controller.dart';

/// 挂载在 `WireContainerScope` 内的沙箱子业务组件，演示 `WireView` 自动绑定局部
/// [WireContainer] 并在容器动态切换时无缝重绑。
///
/// Sandbox child widget mounted inside `WireContainerScope`, demonstrating
/// `WireView` binding to a local [WireContainer] and automatically rebinding
/// whenever the ancestor container switches.
class SandboxScopedCard extends WireView<SandboxCounterController> {
  /// 创建一个沙箱子业务卡片。
  ///
  /// Creates a [SandboxScopedCard].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  const SandboxScopedCard({super.key});

  @override
  Widget build(BuildContext context) {
    final SandboxCounterController ctrl = controllerOf(context);
    final WireContainer activeContainer = WireContainerScope.of(context);
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Active Container: ${ctrl.sandboxName} '
              '(env=${activeContainer.environment ?? "none"})',
              key: const Key('sandbox_active_title'),
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SignalBuilder(
              builder: (BuildContext context) {
                return Text(
                  'Isolated Count: ${ctrl.count.value}',
                  key: const Key('sandbox_count_text'),
                  style: textTheme.headlineSmall,
                );
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  key: const Key('btn_sandbox_increment'),
                  onPressed: () =>
                      controllerOf(context, listen: false).increment(),
                  icon: const Icon(Icons.add),
                  label: const Text('Increment Local'),
                ),
                OutlinedButton(
                  key: const Key('btn_sandbox_reset'),
                  onPressed: () =>
                      controllerOf(context, listen: false).resetCount(),
                  child: const Text('Reset Local'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
