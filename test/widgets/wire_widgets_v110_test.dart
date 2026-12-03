import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';

import '../helpers/dynamic_tag_state_mixin_page.dart';
import '../helpers/isolated_wire_view.dart';
import '../helpers/owned_wire_view.dart';
import '../helpers/second_controller.dart';
import '../helpers/test_controller.dart';

/// 1.1.0 视图层升级测试：`WireContainerScope` 多容器隔离、`WireStateMixin` 动态 `tag`、
/// 卸载不触发 `lazyPut`、路由转场引用计数防误删、`isolated: true`、`force: true` 原生刷新、
/// `WireScope.of<T>` 与 `MultiWireScope`。
///
/// Widget tests covering all v1.1.0 view-layer upgrades.
void main() {
  tearDown(() {
    Wire.reset(clearPermanent: true);
  });

  group('1.1.0 视图层升级 / View Layer v1.1.0 Upgrades', () {
    testWidgets(
      'WireContainerScope 将 WireView 与 WireScope 完全隔离于全局 Wire.instance',
      (WidgetTester tester) async {
        final WireContainer localContainer = Wire.createContainer();

        await tester.pumpWidget(
          WireContainerScope(
            container: localContainer,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                children: <Widget>[
                  const OwnedWireView(viewTag: 'scoped_view'),
                  WireScope<SecondController>(
                    create: () => SecondController(title: 'local_scope'),
                    builder: (BuildContext context, SecondController ctrl) {
                      return Text(ctrl.titleSignal.value);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          localContainer.isRegistered<TestController>(tag: 'scoped_view'),
          isTrue,
        );
        expect(localContainer.isRegistered<SecondController>(), isTrue);
        expect(Wire.isRegistered<TestController>(tag: 'scoped_view'), isFalse);
        expect(Wire.isRegistered<SecondController>(), isFalse);
        expect(find.text('local_scope'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(
          localContainer.isRegistered<TestController>(tag: 'scoped_view'),
          isFalse,
        );
        expect(localContainer.isRegistered<SecondController>(), isFalse);
      },
    );

    testWidgets('WireStateMixin 动态切换 tag 时自动销毁旧控制器并绑定新 tag 控制器', (
      WidgetTester tester,
    ) async {
      final List<TestController> created = <TestController>[];

      await tester.pumpWidget(
        DynamicTagStateMixinPage(
          controllerTag: 'tag_a',
          onCreated: created.add,
        ),
      );
      expect(find.text('state:dynamic:tag_a:0'), findsOneWidget);
      expect(Wire.isRegistered<TestController>(tag: 'tag_a'), isTrue);

      await tester.pumpWidget(
        DynamicTagStateMixinPage(
          controllerTag: 'tag_b',
          onCreated: created.add,
        ),
      );
      expect(find.text('state:dynamic:tag_b:0'), findsOneWidget);
      expect(created, hasLength(2));
      expect(created[0].isClosed, isTrue);
      expect(Wire.isRegistered<TestController>(tag: 'tag_a'), isFalse);
      expect(created[1].isClosed, isFalse);
      expect(Wire.isRegistered<TestController>(tag: 'tag_b'), isTrue);
    });

    testWidgets('视图卸载前若同键已被替换为未实例化 lazyPut，卸载绝不误触发懒构造', (
      WidgetTester tester,
    ) async {
      int lazyConstructs = 0;

      await tester.pumpWidget(const OwnedWireView(viewTag: 'lazy_guard'));
      await tester.pump();

      Wire.lazyPut<TestController>(
        () {
          lazyConstructs++;
          return TestController(label: 'should_not_build');
        },
        tag: 'lazy_guard',
        force: true,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      expect(lazyConstructs, 0);
      expect(Wire.isPrepared<TestController>(tag: 'lazy_guard'), isTrue);
    });

    testWidgets('路由转场重叠期（双创建型视图同键挂载）通过 widgetRefCount 防止旧视图卸载误删', (
      WidgetTester tester,
    ) async {
      final List<TestController> constructed = <TestController>[];

      // 模拟 pushReplacement 转场重叠期：旧页与新页同时挂载同一 (T, tag)。
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: <Widget>[
              OwnedWireView(
                key: const Key('old_page'),
                viewTag: 'shared_route',
                onCreate: constructed.add,
              ),
              OwnedWireView(
                key: const Key('new_page'),
                viewTag: 'shared_route',
                onCreate: constructed.add,
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      final TestController active = Wire.find<TestController>(
        tag: 'shared_route',
      );
      // 第二个创建型视图产生的未注册候选实例未被初始化且已安全清理内部资源。
      expect(constructed, hasLength(2));
      expect(constructed[1].isInitialized, isFalse);
      expect(constructed[1].isClosed, isTrue);
      expect(active.isClosed, isFalse);

      // 卸载旧页，新页仍存活：控制器不得被销毁。
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: <Widget>[
              OwnedWireView(
                key: const Key('new_page'),
                viewTag: 'shared_route',
                onCreate: constructed.add,
              ),
            ],
          ),
        ),
      );
      expect(active.isClosed, isFalse);
      expect(Wire.isRegistered<TestController>(tag: 'shared_route'), isTrue);

      // 新页也卸载后，引用计数归零，控制器安全销毁。
      await tester.pumpWidget(const SizedBox.shrink());
      expect(active.isClosed, isTrue);
      expect(Wire.isRegistered<TestController>(tag: 'shared_route'), isFalse);
    });

    testWidgets(
      'isolated: true 支持同类型多视图完全独立隔离，WireView 外部读裸 controller 抛 StateError',
      (WidgetTester tester) async {
        final List<TestController> views = <TestController>[];
        const IsolatedWireView standalone = IsolatedWireView(label: 'outside');
        expect(() => standalone.controller, throwsStateError);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: <Widget>[
                IsolatedWireView(
                  key: const Key('page_1'),
                  label: 'p1',
                  initialCount: 1,
                  onCreated: views.add,
                ),
                IsolatedWireView(
                  key: const Key('page_2'),
                  label: 'p2',
                  initialCount: 10,
                  onCreated: views.add,
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        expect(views, hasLength(2));
        expect(identical(views[0], views[1]), isFalse);
        expect(find.text('isolated:p1:1'), findsOneWidget);
        expect(find.text('isolated:p2:10'), findsOneWidget);

        views[0].increment(4);
        await tester.pump();
        expect(find.text('isolated:p1:5'), findsOneWidget);
        expect(find.text('isolated:p2:10'), findsOneWidget);

        // 仅卸载 page_1，page_2 保持完全存活。
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: <Widget>[
                IsolatedWireView(
                  key: const Key('page_2'),
                  label: 'p2',
                  initialCount: 10,
                  onCreated: views.add,
                ),
              ],
            ),
          ),
        );
        expect(views[0].isClosed, isTrue);
        expect(views[1].isClosed, isFalse);
        expect(find.text('isolated:p2:10'), findsOneWidget);
      },
    );

    testWidgets(
      'Wire.put(force: true) 无需手动版本信号即可自动刷新 WireView / WireStateMixin / WireScope',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: <Widget>[
                const OwnedWireView(viewTag: 'swap_a'),
                const DynamicTagStateMixinPage(controllerTag: 'swap_b'),
                WireScope<TestController>(
                  tag: 'swap_c',
                  create: () => TestController(label: 'orig_c'),
                  builder: (BuildContext context, TestController ctrl) {
                    return Text('scope_c:${ctrl.label}');
                  },
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        expect(find.text('count:0'), findsOneWidget);
        expect(find.text('state:dynamic:swap_b:0'), findsOneWidget);
        expect(find.text('scope_c:orig_c'), findsOneWidget);

        Wire.put<TestController>(
          TestController(label: 'new_a', initialCount: 11),
          tag: 'swap_a',
          force: true,
        );
        Wire.put<TestController>(
          TestController(label: 'new_b', initialCount: 22),
          tag: 'swap_b',
          force: true,
        );
        Wire.put<TestController>(
          TestController(label: 'new_c', initialCount: 33),
          tag: 'swap_c',
          force: true,
        );
        await tester.pump();

        expect(find.text('count:11'), findsOneWidget);
        expect(find.text('state:new_b:22'), findsOneWidget);
        expect(find.text('scope_c:new_c'), findsOneWidget);
      },
    );

    testWidgets(
      'WireScope.of<T> / maybeOf<T> 与 MultiWireScope 支持扁平多控制器组合与自动回收',
      (WidgetTester tester) async {
        late TestController firstRef;
        late SecondController secondRef;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MultiWireScope(
              scopes: <WireScopeEntry<WireController>>[
                WireScopeEntry<TestController>(
                  isolated: true,
                  create: () {
                    firstRef = TestController(
                      label: 'multi_1',
                      initialCount: 5,
                    );
                    return firstRef;
                  },
                ),
                WireScopeEntry<SecondController>(
                  isolated: true,
                  create: () {
                    secondRef = SecondController(title: 'multi_2');
                    return secondRef;
                  },
                ),
              ],
              builder: (BuildContext context) {
                final TestController c1 = WireScope.of<TestController>(context);
                final SecondController? c2 =
                    WireScope.maybeOf<SecondController>(context);
                return Text('${c1.label}:${c1.count.value}|${c2?.title}');
              },
            ),
          ),
        );
        await tester.pump();

        expect(find.text('multi_1:5|multi_2'), findsOneWidget);
        expect(firstRef.isClosed, isFalse);
        expect(secondRef.isClosed, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(firstRef.isClosed, isTrue);
        expect(secondRef.isClosed, isTrue);
      },
    );
  });
}
