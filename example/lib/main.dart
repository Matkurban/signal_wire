import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'modules/wire_desk_bootstrap.dart';

/// WireDesk 示例应用入口，通过 [WireDeskBootstrap] 完成分层模块化 DI 初始化后启动应用。
///
/// Entry point for the WireDesk example app bootstrapping layered sync/async
/// `WireModule` dependencies via [WireDeskBootstrap] before launching the UI.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WireDeskBootstrap.initialize();
  runApp(const SignalWireExampleApp());
}
