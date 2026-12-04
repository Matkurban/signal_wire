import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';

import '../controllers/sandbox_counter_controller.dart';
import '../widgets/pane_back_button.dart';
import '../widgets/sandbox_scoped_card.dart';

/// 独立多容器沙箱预览页（Branch 4 子路由 `/ops/sandbox`），通过 `Wire.createContainer`
/// 创建 `Sandbox A` 与 `Sandbox B` 两套独立容器，使用 `WireContainerScope` 动态切换
/// 并与全局 `Wire.instance` 做隔离对照。
///
/// Multi-container sandbox preview page (Branch 4 child route `/ops/sandbox`)
/// creating two isolated [WireContainer]s (`Sandbox A` and `Sandbox B`) via
/// `Wire.createContainer(environment: WireEnv.test)` and dynamically switching
/// `WireContainerScope` without affecting global `Wire.instance`.
class SandboxPreviewPage extends StatefulWidget {
  /// 创建独立多容器沙箱预览页。
  ///
  /// Creates a [SandboxPreviewPage].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  const SandboxPreviewPage({super.key});

  @override
  State<SandboxPreviewPage> createState() => _SandboxPreviewPageState();
}

class _SandboxPreviewPageState extends State<SandboxPreviewPage> {
  late final WireContainer _sandboxA;
  late final WireContainer _sandboxB;
  bool _useSandboxA = true;

  @override
  void initState() {
    super.initState();
    _sandboxA = Wire.createContainer(environment: WireEnv.test);
    _sandboxB = Wire.createContainer(environment: WireEnv.test);

    _sandboxA.put<SandboxCounterController>(
      SandboxCounterController(sandboxName: 'Sandbox A', initialCount: 10),
    );
    _sandboxB.put<SandboxCounterController>(
      SandboxCounterController(sandboxName: 'Sandbox B', initialCount: 100),
    );
  }

  @override
  void dispose() {
    _sandboxA.reset(clearPermanent: true);
    _sandboxB.reset(clearPermanent: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final WireContainer active = _useSandboxA ? _sandboxA : _sandboxB;
    final bool globalPolluted = Wire.isRegistered<SandboxCounterController>();
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const PaneBackButton(),
        title: const Text('Multi-Container Sandbox'),
      ),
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
                    'WireContainerScope · Dynamic Container Switching',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Global Wire.isRegistered<SandboxCounterController>(): '
                    '$globalPolluted',
                    key: const Key('sandbox_global_isolation_text'),
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('btn_switch_sandbox_container'),
                    onPressed: () {
                      setState(() {
                        _useSandboxA = !_useSandboxA;
                      });
                    },
                    icon: const Icon(Icons.swap_horiz),
                    label: Text(
                      _useSandboxA
                          ? 'Switch to Sandbox B'
                          : 'Switch to Sandbox A',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          WireContainerScope(
            container: active,
            child: const SandboxScopedCard(),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Active Sandbox debugDump()',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    active.debugDump(),
                    key: const Key('sandbox_dump_text'),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
