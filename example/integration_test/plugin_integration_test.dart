import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:signal_wire_example/app.dart';
import 'package:signal_wire_example/modules/wire_desk_bootstrap.dart';
import 'package:signal_wire_example/services/auth_service.dart';

/// WireDesk 示例应用端到端集成测试。
///
/// End-to-end integration test for the WireDesk adaptive example app.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    WireLogger.reset();
    await Wire.resetAsync(clearPermanent: true);
  });

  testWidgets('示例应用集成测试：WireDeskBootstrap 启动编排与会话作用域切换正常', (
    WidgetTester tester,
  ) async {
    await WireDeskBootstrap.initialize();
    await tester.pumpWidget(const SignalWireExampleApp());
    await tester.pumpAndSettle();

    expect(find.text('WireDesk · Tasks'), findsOneWidget);
    final AuthService auth = Wire.find<AuthService>();
    await auth.signIn(name: 'IntegrationUser');
    await tester.pumpAndSettle();

    expect(find.text('IntegrationUser'), findsOneWidget);
    expect(Wire.hasScope('session'), isTrue);

    await auth.signOut();
    await tester.pumpAndSettle();
    expect(Wire.hasScope('session'), isFalse);
    expect(find.byKey(const Key('tasks_auth_chip')), findsOneWidget);
  });
}
