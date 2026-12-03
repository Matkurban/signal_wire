import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';

import '../helpers/context_aware_wire_view.dart';
import '../helpers/dynamic_tag_state_mixin_page.dart';
import '../helpers/isolated_without_wire_view.dart';
import '../helpers/owned_wire_view.dart';
import '../helpers/test_controller.dart';

/// v1.1.0 视图层审查边界缺陷回归测试：
/// - 全局 + 局部 `WireContainerScope` 同键不串台
/// - 同一个 `const WireView` 同时挂载多容器时裸读 `controller` 抛出明确 `StateError`
/// - `WireScope.of<T>` 在 `builder` 内直接可用及 `listen: false` 场景
/// - `WireContainerScope` 动态切换容器自动重绑
/// - `isolated: true` 未重写 `wire()` 抛出清晰 `StateError`
/// - 强替换为未实例化 `lazyPutAsync` 不崩溃且清除所有权
///
/// Widget regression tests for all v1.1.0 review edge cases.
void main() {
  tearDown(() {
    WireLogger.reset();
    Wire.reset(clearPermanent: true);
  });

  group('视图层边界回归测试 / View Layer Edge Regression', () {
    testWidgets('全局与局部 WireContainerScope 同键挂载各自独立的 WireView 实例互不串台', (
      WidgetTester tester,
    ) async {
      final WireContainer localContainer = Wire.createContainer();
      final TestController globalCtrl = Wire.put<TestController>(
        TestController(label: 'global', initialCount: 100),
        tag: 'same_key',
      );
      final TestController localCtrl = localContainer.put<TestController>(
        TestController(label: 'local', initialCount: 200),
        tag: 'same_key',
      );

      // 两个不同的 OwnedWireView 实例（非同一个 const 引用）分别挂载在全局与局部容器下。
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: <Widget>[
              OwnedWireView(
                key: const Key('global_view'),
                viewTag: 'same_key',
                headerText: 'global_header',
              ),
              WireContainerScope(
                container: localContainer,
                child: OwnedWireView(
                  key: const Key('local_view'),
                  viewTag: 'same_key',
                  headerText: 'local_header',
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(find.text('count:100'), findsOneWidget);
      expect(find.text('count:200'), findsOneWidget);

      globalCtrl.increment(1);
      localCtrl.increment(2);
      await tester.pump();
      expect(find.text('count:101'), findsOneWidget);
      expect(find.text('count:202'), findsOneWidget);
    });

    testWidgets(
      '同一个 const WireView 实例同时挂载在不同容器中时，在 build 外读裸 controller 抛 StateError',
      (WidgetTester tester) async {
        final WireContainer localContainer = Wire.createContainer();
        Wire.put<TestController>(
          TestController(label: 'g_const', initialCount: 1),
          tag: 'const_clash',
        );
        localContainer.put<TestController>(
          TestController(label: 'l_const', initialCount: 2),
          tag: 'const_clash',
        );
        const ContextAwareWireView sharedConstWidget = ContextAwareWireView(
          viewTag: 'const_clash',
        );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: <Widget>[
                sharedConstWidget,
                WireContainerScope(
                  container: localContainer,
                  child: sharedConstWidget,
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        expect(find.text('ctx:g_const:1'), findsOneWidget);
        expect(find.text('ctx:l_const:2'), findsOneWidget);

        expect(
          () => sharedConstWidget.controller,
          throwsA(
            isA<StateError>().having(
              (StateError e) => e.message,
              'message',
              contains('mounted in multiple different WireContainers'),
            ),
          ),
        );
      },
    );

    testWidgets('WireScope.of<T> 在 builder 内可直接命中，且 listen: false 在回调中安全可用', (
      WidgetTester tester,
    ) async {
      String? readFromCallback;
      WireContainer? containerFromCallback;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: WireScope<TestController>(
            isolated: true,
            create: () =>
                TestController(label: 'inside_builder', initialCount: 9),
            builder: (BuildContext context, TestController ctrl) {
              final TestController viaOf = WireScope.of<TestController>(
                context,
              );
              expect(identical(viaOf, ctrl), isTrue);
              return GestureDetector(
                key: const Key('tap_target'),
                onTap: () {
                  final TestController nonListening =
                      WireScope.of<TestController>(context, listen: false);
                  readFromCallback = nonListening.label;
                  containerFromCallback = WireContainerScope.of(
                    context,
                    listen: false,
                  );
                },
                child: Text('builder:${viaOf.label}:${viaOf.count.value}'),
              );
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.text('builder:inside_builder:9'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tap_target')));
      await tester.pump();
      expect(readFromCallback, 'inside_builder');
      expect(identical(containerFromCallback, Wire.instance), isTrue);
    });

    testWidgets(
      'WireContainerScope 动态切换容器时，WireView / WireStateMixin / WireScope 自动解绑并重绑',
      (WidgetTester tester) async {
        final WireContainer containerA = Wire.createContainer();
        final WireContainer containerB = Wire.createContainer();

        Widget buildTree(WireContainer active) {
          return WireContainerScope(
            container: active,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                children: <Widget>[
                  const OwnedWireView(viewTag: 'mv_view'),
                  const DynamicTagStateMixinPage(controllerTag: 'mv_state'),
                  WireScope<TestController>(
                    tag: 'mv_scope',
                    create: () => TestController(label: 'scoped'),
                    builder: (BuildContext context, TestController ctrl) {
                      return Text('mv_scope:${ctrl.label}');
                    },
                  ),
                ],
              ),
            ),
          );
        }

        await tester.pumpWidget(buildTree(containerA));
        await tester.pump();

        expect(containerA.isRegistered<TestController>(tag: 'mv_view'), isTrue);
        expect(
          containerA.isRegistered<TestController>(tag: 'mv_state'),
          isTrue,
        );
        expect(
          containerA.isRegistered<TestController>(tag: 'mv_scope'),
          isTrue,
        );
        expect(
          containerB.isRegistered<TestController>(tag: 'mv_view'),
          isFalse,
        );

        // 动态切换为 containerB。
        await tester.pumpWidget(buildTree(containerB));
        await tester.pump();

        expect(
          containerA.isRegistered<TestController>(tag: 'mv_view'),
          isFalse,
        );
        expect(
          containerA.isRegistered<TestController>(tag: 'mv_state'),
          isFalse,
        );
        expect(
          containerA.isRegistered<TestController>(tag: 'mv_scope'),
          isFalse,
        );
        expect(containerB.isRegistered<TestController>(tag: 'mv_view'), isTrue);
        expect(
          containerB.isRegistered<TestController>(tag: 'mv_state'),
          isTrue,
        );
        expect(
          containerB.isRegistered<TestController>(tag: 'mv_scope'),
          isTrue,
        );
      },
    );

    testWidgets('isolated: true 但忘记重写 wire() 时抛出清晰的 StateError', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: IsolatedWithoutWireView(),
        ),
      );

      final Object? error = tester.takeException();
      expect(error, isA<StateError>());
      expect(error.toString(), contains('isolated: true'));
      expect(error.toString(), isNot(contains('__wire_isolated_')));
    });

    testWidgets('强替换为未实例化 lazyPutAsync 时记录警告且不触发同步 find 崩溃', (
      WidgetTester tester,
    ) async {
      final List<WireLogRecord> logs = <WireLogRecord>[];
      WireLogger.configure(
        enabled: true,
        minLevel: WireLogLevel.warning,
        handler: logs.add,
      );

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: WireScope<TestController>(
            tag: 'async_swap',
            create: () => TestController(label: 'initial'),
            builder: (BuildContext context, TestController ctrl) {
              return Text('val:${ctrl.label}');
            },
          ),
        ),
      );
      await tester.pump();

      Wire.lazyPutAsync<TestController>(
        () async => TestController(label: 'future_ctrl'),
        tag: 'async_swap',
        force: true,
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(
        logs.any(
          (WireLogRecord r) =>
              r.level == WireLogLevel.warning &&
              r.message.contains('lazyAsyncSingleton'),
        ),
        isTrue,
      );
    });
  });
}
