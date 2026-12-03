import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';

import '../helpers/async_disposable_service.dart';
import '../helpers/async_init_service.dart';
import '../helpers/cycle_node_a.dart';
import '../helpers/cycle_node_b.dart';
import '../helpers/plain_dependency.dart';
import '../helpers/test_disposable.dart';

/// 异步依赖编排（`putAsync` 竞态取消、`lazyPutAsync`、`findAsync`、`isReady`、
/// `allReady`、`dependsOn`、`WireAsyncInitMixin` 与 `deleteAsync`/`resetAsync`）测试。
///
/// Unit tests for async DI orchestration, race cancellation, `WireAsyncInitMixin`,
/// and async LIFO exception-isolated disposal.
void main() {
  tearDown(() async {
    WireLogger.reset();
    await Wire.resetAsync(clearPermanent: true);
  });

  group('putAsync 竞态取消与孤儿释放 / putAsync Race Cancellation', () {
    test('reset(clearPermanent: false) 取消非常驻进行中任务并安全释放孤儿实例', () async {
      final Completer<TestDisposable> completer = Completer<TestDisposable>();
      final TestDisposable orphan = TestDisposable();
      bool customDisposed = false;

      final Future<TestDisposable> pending = Wire.putAsync<TestDisposable>(
        () => completer.future,
        dispose: (_) => customDisposed = true,
      );

      // 任务尚未完成时触发普通 reset。
      Wire.reset(clearPermanent: false);

      // 旧 builder 此时返回，不得回写进容器，应释放孤儿并向等待方抛 StateError。
      completer.complete(orphan);
      await expectLater(pending, throwsStateError);

      expect(Wire.isRegistered<TestDisposable>(), isFalse);
      expect(orphan.isClosed, isTrue);
      expect(customDisposed, isTrue);
    });

    test('put(force: true) 取消进行中 putAsync 任务并防止僵尸回写', () async {
      final Completer<PlainDependency> completer = Completer<PlainDependency>();
      bool orphanDisposed = false;

      final Future<PlainDependency> slowTask = Wire.putAsync<PlainDependency>(
        () => completer.future,
        dispose: (_) => orphanDisposed = true,
      );

      final PlainDependency winner = Wire.put<PlainDependency>(
        const PlainDependency('winner'),
        force: true,
      );

      completer.complete(const PlainDependency('stale_orphan'));
      await expectLater(slowTask, throwsStateError);

      expect(identical(Wire.find<PlainDependency>(), winner), isTrue);
      expect(orphanDisposed, isTrue);
    });

    test('popScope 取消该作用域内进行中的 putAsync 任务', () async {
      final Completer<PlainDependency> completer = Completer<PlainDependency>();
      bool disposed = false;

      Wire.pushScope(name: 'transient');
      final Future<PlainDependency> task = Wire.putAsync<PlainDependency>(
        () => completer.future,
        dispose: (_) => disposed = true,
      );

      Wire.popScope();
      completer.complete(const PlainDependency('orphan'));
      await expectLater(task, throwsStateError);
      expect(disposed, isTrue);
      expect(Wire.isRegistered<PlainDependency>(), isFalse);
    });
  });

  group('lazyPutAsync、findAsync、isReady、allReady 与 dependsOn', () {
    test('lazyPutAsync 支持并发去重、findAsync 解析与 fenix 重建', () async {
      int buildCount = 0;
      Wire.lazyPutAsync<PlainDependency>(() async {
        buildCount++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return PlainDependency('lazy_async_$buildCount');
      }, fenix: true);

      expect(Wire.isPrepared<PlainDependency>(), isTrue);
      expect(Wire.isInstantiated<PlainDependency>(), isFalse);

      final List<PlainDependency> results = await Future.wait<PlainDependency>(
        <Future<PlainDependency>>[
          Wire.findAsync<PlainDependency>(),
          Wire.findAsync<PlainDependency>(),
        ],
      );
      expect(buildCount, 1);
      expect(identical(results[0], results[1]), isTrue);
      expect(Wire.isInstantiated<PlainDependency>(), isTrue);

      Wire.delete<PlainDependency>();
      expect(Wire.isPrepared<PlainDependency>(), isTrue);

      final PlainDependency rebuilt = await Wire.findAsync<PlainDependency>();
      expect(buildCount, 2);
      expect(rebuilt.id, 'lazy_async_2');
    });

    test(
      'dependsOn 自动按依赖顺序等待前置依赖就绪，成环抛出 WireCircularDependencyException',
      () async {
        final List<String> order = <String>[];

        Wire.lazyPutAsync<PlainDependency>(() async {
          await Future<void>.delayed(const Duration(milliseconds: 15));
          order.add('dep_ready');
          return const PlainDependency('core');
        });

        final Future<String> consumer = Wire.putAsync<String>(() async {
          order.add('consumer_start:${Wire.find<PlainDependency>().id}');
          return 'ok';
        }, dependsOn: <Type>[PlainDependency]);

        await Wire.allReady();
        expect(await consumer, 'ok');
        expect(order, <String>['dep_ready', 'consumer_start:core']);

        // 异步 dependsOn 循环检测。
        Wire.lazyPutAsync<CycleNodeA>(
          () async => CycleNodeA(await Wire.findAsync<CycleNodeB>()),
          dependsOn: <Type>[CycleNodeB],
        );
        Wire.lazyPutAsync<CycleNodeB>(
          () async => CycleNodeB(await Wire.findAsync<CycleNodeA>()),
          dependsOn: <Type>[CycleNodeA],
        );

        await expectLater(
          () => Wire.findAsync<CycleNodeA>(),
          throwsA(isA<WireCircularDependencyException>()),
        );
      },
    );

    test('isReady 与 allReady 支持超时抛出 TimeoutException', () async {
      final Completer<PlainDependency> neverDone = Completer<PlainDependency>();
      final Future<PlainDependency> task = Wire.putAsync<PlainDependency>(
        () => neverDone.future,
      );
      // 忽略后续 tearDown 取消带来的 StateError。
      unawaited(task.then<void>((_) {}, onError: (_) {}));

      await expectLater(
        () => Wire.isReady<PlainDependency>(
          timeout: const Duration(milliseconds: 15),
        ),
        throwsA(isA<TimeoutException>()),
      );

      await expectLater(
        () => Wire.allReady(timeout: const Duration(milliseconds: 15)),
        throwsA(isA<TimeoutException>()),
      );
    });
  });

  group('WireAsyncInitMixin 与异步销毁链路 / WireAsyncInitMixin & Async Disposal', () {
    test('putAsync 严格按 onInit -> await onInitAsync -> 发布顺序执行，失败时回滚', () async {
      final List<String> events = <String>[];
      final AsyncInitService svc = await Wire.putAsync<AsyncInitService>(
        () async => AsyncInitService(events: events, label: 'auth'),
      );

      expect(svc.isInitialized, isTrue);
      expect(svc.isAsyncInitialized, isTrue);
      expect(svc.status.value, 'ready');
      expect(events, <String>[
        'auth:onInit',
        'auth:onInitAsync:start',
        'auth:onInitAsync:done',
      ]);

      // 失败回滚测试。
      final List<String> failEvents = <String>[];
      await expectLater(
        () => Wire.putAsync<AsyncInitService>(
          () async => AsyncInitService(
            events: failEvents,
            label: 'bad',
            throwInAsyncInit: true,
          ),
          tag: 'bad',
        ),
        throwsStateError,
      );
      expect(Wire.isRegistered<AsyncInitService>(tag: 'bad'), isFalse);
      expect(failEvents, contains('bad:onClose'));
    });

    test('同步 put() 混入 WireAsyncInitMixin 的实例会输出 warning 提示', () {
      final List<WireLogRecord> logs = <WireLogRecord>[];
      WireLogger.configure(
        enabled: true,
        minLevel: WireLogLevel.warning,
        handler: logs.add,
      );

      Wire.put<AsyncInitService>(AsyncInitService(events: <String>[]));
      expect(
        logs.any(
          (WireLogRecord r) =>
              r.level == WireLogLevel.warning &&
              r.message.contains('WireAsyncInitMixin'),
        ),
        isTrue,
      );
    });

    test(
      'deleteAsync 与 resetAsync 严格按 LIFO 等待 autoDisposeAsync 并做异常隔离',
      () async {
        final List<String> events = <String>[];

        Wire.put<AsyncDisposableService>(
          AsyncDisposableService(events: events, name: 'first'),
          tag: '1',
        );
        Wire.put<AsyncDisposableService>(
          AsyncDisposableService(
            events: events,
            name: 'second',
            throwInAsyncCleanup: true,
          ),
          tag: '2',
        );

        await expectLater(() => Wire.resetAsync(), throwsStateError);
        // 即使 second 的异步清理抛异常，first 仍完整按 LIFO 执行了全部同步/异步清理。
        expect(events, <String>[
          'second:onClose',
          'second:sync_3',
          'second:sync_1',
          'first:onClose',
          'first:sync_3',
          'first:async_2',
          'first:sync_1',
        ]);
      },
    );
  });
}
