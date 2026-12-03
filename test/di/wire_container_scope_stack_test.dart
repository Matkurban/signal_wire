import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';

import '../helpers/async_disposable_service.dart';
import '../helpers/plain_dependency.dart';
import '../helpers/test_disposable.dart';
import '../helpers/test_service.dart';

/// 多容器隔离（`WireContainer`）与栈式作用域（`pushScope` / `popScope` /
/// `dropScope` / `popScopesTill`）单元测试。
///
/// Unit tests for multi-container isolation ([WireContainer]) and stacked
/// scope management (`pushScope`, `popScope`, `dropScope`, `popScopesTill`).
void main() {
  tearDown(() {
    Wire.reset(clearPermanent: true);
    Wire.configure(environment: null);
  });

  group('多容器与栈式作用域 / Multi-container & Scope Stack', () {
    test('独立 WireContainer 与全局 Wire.instance 完全隔离', () {
      Wire.put<PlainDependency>(const PlainDependency('global'));
      final WireContainer isolated = Wire.createContainer();
      isolated.put<PlainDependency>(const PlainDependency('isolated'));

      expect(Wire.find<PlainDependency>().id, 'global');
      expect(isolated.find<PlainDependency>().id, 'isolated');

      isolated.reset(clearPermanent: true);
      expect(isolated.isRegistered<PlainDependency>(), isFalse);
      expect(Wire.isRegistered<PlainDependency>(), isTrue);
    });

    test('pushScope 遮蔽下层同名依赖，popScope 后恢复下层依赖并按 LIFO 销毁上层（含常驻服务）', () {
      final List<String> closedOrder = <String>[];
      final WireContainer container = Wire.createContainer();

      container.put<PlainDependency>(const PlainDependency('base_val'));
      expect(container.currentScopeName, WireContainer.baseScopeName);
      expect(container.scopeNames, <String>['base']);

      container.pushScope(
        name: 'auth',
        init: (WireContainer wire) {
          wire.put<PlainDependency>(
            const PlainDependency('auth_val'),
            dispose: (_) => closedOrder.add('plain_first'),
          );
          wire.put<TestService>(
            TestService(serviceName: 'scoped_perm'),
            dispose: (_) => closedOrder.add('service_second'),
          );
        },
      );

      expect(container.currentScopeName, 'auth');
      expect(container.hasScope('auth'), isTrue);
      expect(container.scopeNames, <String>['base', 'auth']);
      expect(container.find<PlainDependency>().id, 'auth_val');

      final TestService scopedService = container.find<TestService>();
      expect(scopedService.isClosed, isFalse);

      expect(container.popScope(), isTrue);
      expect(container.currentScopeName, 'base');
      expect(container.hasScope('auth'), isFalse);
      expect(container.find<PlainDependency>().id, 'base_val');
      expect(container.isRegistered<TestService>(), isFalse);
      expect(scopedService.isClosed, isTrue);
      expect(closedOrder, <String>['service_second', 'plain_first']);
    });

    test('根作用域 base 不可被 popScope 或 dropScope 弹出', () {
      final WireContainer container = Wire.createContainer();
      container.put<PlainDependency>(const PlainDependency('root'));

      expect(container.popScope(), isFalse);
      expect(container.dropScope(WireContainer.baseScopeName), isFalse);
      expect(container.currentScopeName, WireContainer.baseScopeName);
      expect(container.find<PlainDependency>().id, 'root');
    });

    test('重复作用域名称抛出 ArgumentError，init 失败自动回滚并销毁该层已注册依赖', () {
      final WireContainer container = Wire.createContainer();
      container.pushScope(name: 'session');

      expect(
        () => container.pushScope(name: 'session'),
        throwsA(isA<ArgumentError>()),
      );

      late TestDisposable partial;
      expect(
        () => container.pushScope(
          name: 'broken',
          init: (WireContainer wire) {
            partial = wire.put<TestDisposable>(TestDisposable());
            throw StateError('scope init boom');
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(container.hasScope('broken'), isFalse);
      expect(container.currentScopeName, 'session');
      expect(partial.isClosed, isTrue);
      expect(container.isRegistered<TestDisposable>(), isFalse);
    });

    test('dropScope 支持按名称安全移除非栈顶作用域，popScopesTill 支持 inclusive 开关', () {
      final WireContainer container = Wire.createContainer();
      container.pushScope(
        name: 's1',
        init: (WireContainer w) => w.put<String>('v1', tag: 'k1'),
      );
      container.pushScope(
        name: 's2',
        init: (WireContainer w) => w.put<String>('v2', tag: 'k2'),
      );
      container.pushScope(
        name: 's3',
        init: (WireContainer w) => w.put<String>('v3', tag: 'k3'),
      );

      // 非栈顶移除 s2，不影响 s1 与 s3。
      expect(container.dropScope('s2'), isTrue);
      expect(container.scopeNames, <String>['base', 's1', 's3']);
      expect(container.tryFind<String>(tag: 'k2'), isNull);
      expect(container.find<String>(tag: 'k3'), 'v3');

      // popScopesTill('s1', inclusive: false) 仅弹出 s3，保留 s1。
      expect(container.popScopesTill('s1', inclusive: false), isTrue);
      expect(container.scopeNames, <String>['base', 's1']);
      expect(container.tryFind<String>(tag: 'k3'), isNull);
      expect(container.find<String>(tag: 'k1'), 'v1');

      // popScopesTill('s1', inclusive: true) 连同 s1 一并弹出。
      expect(container.popScopesTill('s1'), isTrue);
      expect(container.scopeNames, <String>['base']);
      expect(container.tryFind<String>(tag: 'k1'), isNull);
    });

    test(
      'pushScopeAsync / popScopeAsync / dropScopeAsync 完整等待异步清理与回滚',
      () async {
        final List<String> events = <String>[];
        final WireContainer container = Wire.createContainer();

        await container.pushScopeAsync(
          name: 'async_a',
          init: (WireContainer w) async {
            await Future<void>.delayed(const Duration(milliseconds: 5));
            w.put<AsyncDisposableService>(
              AsyncDisposableService(events: events, name: 'svc_a'),
            );
          },
        );

        await container.pushScopeAsync(
          name: 'async_b',
          init: (WireContainer w) async {
            w.put<AsyncDisposableService>(
              AsyncDisposableService(events: events, name: 'svc_b'),
              tag: 'b',
            );
          },
        );

        // 测试 pushScopeAsync 失败回滚。
        late AsyncDisposableService rollbackSvc;
        await expectLater(
          () => container.pushScopeAsync(
            name: 'async_fail',
            init: (WireContainer w) async {
              rollbackSvc = w.put<AsyncDisposableService>(
                AsyncDisposableService(events: events, name: 'rollback'),
                tag: 'rb',
              );
              throw StateError('async scope init fail');
            },
          ),
          throwsA(isA<StateError>()),
        );
        expect(container.hasScope('async_fail'), isFalse);
        expect(rollbackSvc.isClosed, isTrue);
        expect(events, contains('rollback:async_2'));

        events.clear();
        expect(await container.dropScopeAsync('async_a'), isTrue);
        expect(events, <String>[
          'svc_a:onClose',
          'svc_a:sync_3',
          'svc_a:async_2',
          'svc_a:sync_1',
        ]);

        events.clear();
        expect(await container.popScopeAsync(), isTrue);
        expect(events, <String>[
          'svc_b:onClose',
          'svc_b:sync_3',
          'svc_b:async_2',
          'svc_b:sync_1',
        ]);
        expect(container.scopeNames, <String>['base']);
      },
    );
  });
}
