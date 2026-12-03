import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';

import '../helpers/cycle_node_a.dart';
import '../helpers/cycle_node_b.dart';
import '../helpers/param_item.dart';
import '../helpers/plain_dependency.dart';
import '../helpers/test_disposable.dart';
import '../helpers/test_service.dart';

/// v1.1.0 审查边界缺陷回归测试（工厂子类型/可空参数、`putIfAbsent` 环检测与重入清理、
/// 跨任务异步互等死锁检测、`lazyPut`/`lazyPutAsync` 的 `WireService` 常驻保护、`allReady` 抗替换）。
///
/// Regression unit tests for v1.1.0 review edge cases.
void main() {
  tearDown(() async {
    WireLogger.reset();
    await Wire.resetAsync(clearPermanent: true);
  });

  group('工厂参数子类型与可空兼容 / Factory Param Subtype & Nullability', () {
    test(
      'factoryParam1 与 factoryParam 支持可空、子类型（int -> num）并拒绝非法类型与参数个数不匹配',
      () {
        Wire.factoryParam1<ParamItem, String?>(
          (String? label) => ParamItem(id: 1, label: label ?? 'empty'),
          tag: 'nullable_str',
        );
        Wire.factoryParam<ParamItem, num, Object>(
          (num n, Object extra) => ParamItem(id: n.toInt(), label: '$extra'),
          tag: 'subtype_two',
        );

        // String 传给 String?，null 传给 String?。
        expect(
          Wire.findParam1<ParamItem, String>(
            'hello',
            tag: 'nullable_str',
          ).label,
          'hello',
        );
        expect(
          Wire.findParam1<ParamItem, String?>(null, tag: 'nullable_str').label,
          'empty',
        );

        // int 传给 num，String 传给 Object。
        final ParamItem item = Wire.findParam<ParamItem, int, String>(
          7,
          'ok',
          tag: 'subtype_two',
        );
        expect(item.id, 7);
        expect(item.label, 'ok');

        // 非法类型抛 ArgumentError。
        expect(
          () => Wire.findParam1<ParamItem, int>(123, tag: 'nullable_str'),
          throwsArgumentError,
        );

        // tryFindParam / tryFindParam1 参数个数不匹配返回 null。
        expect(
          Wire.tryFindParam<ParamItem, String, String>(
            'a',
            'b',
            tag: 'nullable_str',
          ),
          isNull,
        );
        expect(
          Wire.tryFindParam1<ParamItem, num>(1, tag: 'subtype_two'),
          isNull,
        );
      },
    );
  });

  group('putIfAbsent 循环与重入清理 / putIfAbsent Cycle & Re-entrancy', () {
    test('putIfAbsent 互相调用成环抛出 WireCircularDependencyException', () {
      expect(
        () => Wire.putIfAbsent<CycleNodeA>(
          () => CycleNodeA(
            Wire.putIfAbsent<CycleNodeB>(
              () => CycleNodeB(
                Wire.putIfAbsent<CycleNodeA>(() => const CycleNodeA(null)),
              ),
            ),
          ),
        ),
        throwsA(
          isA<WireCircularDependencyException>().having(
            (WireCircularDependencyException e) => e.formattedChain,
            'formattedChain',
            'CycleNodeA -> CycleNodeB -> CycleNodeA',
          ),
        ),
      );
    });

    test('putIfAbsent builder 期间重入注册同键时自动清理未使用的候选对象', () {
      bool unusedDisposed = false;
      late TestDisposable unusedCandidate;

      final TestDisposable active = Wire.putIfAbsent<TestDisposable>(
        () {
          // 在 builder 执行期间通过外部 put 注册了同键实例。
          Wire.put<TestDisposable>(TestDisposable());
          unusedCandidate = TestDisposable();
          return unusedCandidate;
        },
        dispose: (TestDisposable inst) {
          if (identical(inst, unusedCandidate)) {
            unusedDisposed = true;
          }
        },
      );

      expect(identical(active, unusedCandidate), isFalse);
      expect(active.isClosed, isFalse);
      expect(unusedCandidate.isClosed, isTrue);
      expect(unusedDisposed, isTrue);
    });
  });

  group('跨任务异步死锁与 allReady 抗替换 / Cross-task Deadlock & allReady', () {
    test(
      '独立发起的 putAsync<A> 与 putAsync<B> 互相 findAsync 立即抛出循环依赖异常而不死锁',
      () async {
        final Completer<void> bothStarted = Completer<void>();
        int startedCount = 0;

        Future<void> markStarted() {
          startedCount++;
          if (startedCount == 2) {
            bothStarted.complete();
          }
          return bothStarted.future;
        }

        final Future<CycleNodeA> taskA = Wire.putAsync<CycleNodeA>(() async {
          await markStarted();
          final CycleNodeB b = await Wire.findAsync<CycleNodeB>();
          return CycleNodeA(b);
        });

        final Future<CycleNodeB> taskB = Wire.putAsync<CycleNodeB>(() async {
          await markStarted();
          final CycleNodeA a = await Wire.findAsync<CycleNodeA>();
          return CycleNodeB(a);
        });

        // 其中一个任务检测到等待图环路后立即抛出 WireCircularDependencyException，另一个随其传播。
        await expectLater(
          Future.wait<Object?>(<Future<Object?>>[taskA, taskB]),
          throwsA(isA<WireCircularDependencyException>()),
        );
      },
    );

    test('独立发起的 putAsync<A> 与 putAsync<B> 经由未启动的 lazyPutAsync<C> 形成混合环路时立即抛出循环依赖异常而不死锁', () async {
      final Completer<void> bothStarted = Completer<void>();
      int startedCount = 0;

      Future<void> markStarted() {
        startedCount++;
        if (startedCount == 2) {
          bothStarted.complete();
        }
        return bothStarted.future;
      }

      // C 为尚未启动的 lazyPutAsync，将在被 B 触发后反向等待 A。
      Wire.lazyPutAsync<PlainDependency>(() async {
        await Wire.findAsync<CycleNodeA>();
        return const PlainDependency('c');
      });

      final Future<CycleNodeA> taskA = Wire.putAsync<CycleNodeA>(() async {
        await markStarted();
        final CycleNodeB b = await Wire.findAsync<CycleNodeB>();
        return CycleNodeA(b);
      });

      final Future<CycleNodeB> taskB = Wire.putAsync<CycleNodeB>(() async {
        await markStarted();
        await Wire.findAsync<PlainDependency>();
        return const CycleNodeB(null);
      });

      await expectLater(
        Future.wait<Object?>(<Future<Object?>>[taskA, taskB]),
        throwsA(isA<WireCircularDependencyException>()),
      );
    });

    test('allReady() 在进行中任务被 force: true 替换取消时忽略取消错误并继续等待新任务完成', () async {
      final Completer<PlainDependency> firstCompleter =
          Completer<PlainDependency>();
      final Completer<PlainDependency> secondCompleter =
          Completer<PlainDependency>();

      final Future<PlainDependency> firstTask = Wire.putAsync<PlainDependency>(
        () => firstCompleter.future,
      );
      unawaited(firstTask.then<void>((_) {}, onError: (_) {}));

      final Future<void> allReadyFuture = Wire.allReady();

      // 触发 force: true 替换取消旧任务并启动新任务。
      final Future<PlainDependency> secondTask = Wire.putAsync<PlainDependency>(
        () => secondCompleter.future,
        force: true,
      );

      firstCompleter.complete(const PlainDependency('stale'));
      secondCompleter.complete(const PlainDependency('fresh'));

      await allReadyFuture;
      expect((await secondTask).id, 'fresh');
      expect(Wire.find<PlainDependency>().id, 'fresh');
    });
  });

  group('lazyPut / lazyPutAsync 的 WireService 常驻保护 / Lazy Service Permanent', () {
    test(
      'lazyPut 与 lazyPutAsync 注册 WireService 在实例化前即受 permanent 保护，显式 false 除外',
      () {
        Wire.lazyPut<TestService>(() => TestService(serviceName: 'lazy_perm'));
        expect(Wire.delete<TestService>(), isFalse);
        expect(Wire.isPrepared<TestService>(), isTrue);
        expect(Wire.delete<TestService>(force: true), isTrue);

        Wire.lazyPutAsync<TestService>(
          () async => TestService(serviceName: 'lazy_async_perm'),
        );
        expect(Wire.delete<TestService>(), isFalse);
        expect(Wire.isPrepared<TestService>(), isTrue);
        expect(Wire.delete<TestService>(force: true), isTrue);

        // 显式 permanent: false 依然允许普通删除。
        Wire.lazyPut<TestService>(
          () => TestService(serviceName: 'lazy_non_perm'),
          permanent: false,
        );
        expect(Wire.delete<TestService>(), isTrue);
        expect(Wire.isRegistered<TestService>(), isFalse);
      },
    );
  });
}
