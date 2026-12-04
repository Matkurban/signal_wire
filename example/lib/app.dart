import 'package:material_ui/material_ui.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

import 'router/wire_desk_router.dart';

/// WireDesk 示例应用根组件，使用 `MaterialApp.router` 挂载 `AdaptiveRouter`。
///
/// Root widget of the WireDesk example application wiring
/// `MaterialApp.router` with `AdaptiveRouter` from
/// `xue_hua_adaptive_sliding_layout`.
class SignalWireExampleApp extends StatefulWidget {
  /// 创建 WireDesk 示例应用根组件。
  ///
  /// Creates a [SignalWireExampleApp].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  /// - [router]：可选外部注入的 [AdaptiveRouter]（便于测试或深链启动）。 /
  ///   Optional externally owned [AdaptiveRouter] for testing or deep links.
  const SignalWireExampleApp({super.key, this.router});

  /// 可选外部注入路由器；为空时由本组件内部创建并托管释放。
  ///
  /// Optional external router instance; created and disposed internally if null.
  final AdaptiveRouter? router;

  @override
  State<SignalWireExampleApp> createState() => _SignalWireExampleAppState();
}

class _SignalWireExampleAppState extends State<SignalWireExampleApp> {
  late AdaptiveRouter _router;
  late bool _ownsRouter;

  @override
  void initState() {
    super.initState();
    _ownsRouter = widget.router == null;
    _router = widget.router ?? WireDeskRouter.create();
  }

  @override
  void didUpdateWidget(covariant SignalWireExampleApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.router, widget.router)) {
      if (_ownsRouter) {
        _router.dispose();
      }
      _ownsRouter = widget.router == null;
      _router = widget.router ?? WireDeskRouter.create();
    }
  }

  @override
  void dispose() {
    if (_ownsRouter) {
      _router.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'WireDesk · signal_wire',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1F6FEB),
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}
