import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';

import '../helpers/cycle_node_a.dart';
import '../helpers/cycle_node_b.dart';
import '../helpers/plain_dependency.dart';
import '../helpers/test_disposable.dart';
import '../helpers/test_service.dart';
import '../helpers/throwing_close_disposable.dart';
import '../helpers/throwing_init_disposable.dart';

/// v1.0.0 缺陷修复与安全加固测试（循环依赖、`onInit` 异常回滚、`T == dynamic` 校验、
/// `lazyPut` 语义修正、LIFO 与异常隔离 `reset`、自定义 `dispose`、`createEffect` 清理）。
///
/// Unit tests verifying all v1.0.0 bug fixes and container safety guarantees.
void main() {
  tearDown(() {
    WireLogger.reset();
    Wire.reset(clearPermanent: true);
  });

  group('循环依赖与异常回滚 / Circular Dependency & Rollback', () {
    test('同步 lazyPut 成环抛出包含完整环路路径的 WireCircularDependencyException', () {
      Wire.lazyPut<CycleNodeA>(() => CycleNodeA(Wire.find<CycleNodeB>()));
      Wire.lazyPut<CycleNodeB>(() => CycleNodeB(Wire.find<CycleNodeA>()));

      expect(
        () => Wire.find<CycleNodeA>(),
        throwsA(
          isA<WireCircularDependencyException>().having(
            (WireCircularDependencyException e) => e.formattedChain,
            'formattedChain',
            'CycleNodeA -> CycleNodeB -> CycleNodeA',
          ),
        ),
      );
    });

    test('同步 factory 成环同样抛出 WireCircularDependencyException', () {
      Wire.factory<CycleNodeA>(() => CycleNodeA(Wire.find<CycleNodeB>()));
      Wire.factory<CycleNodeB>(() => CycleNodeB(Wire.find<CycleNodeA>()));

      expect(
        () => Wire.find<CycleNodeA>(),
        throwsA(isA<WireCircularDependencyException>()),
      );
    });

    test('put() 在 onInit() 抛异常时回滚容器并清理半初始化对象，force 替换失败保留旧实例', () {
      final ThrowingInitDisposable broken = ThrowingInitDisposable();
      expect(
        () => Wire.put<WireDisposable>(broken),
        throwsA(isA<StateError>()),
      );

      expect(Wire.isRegistered<WireDisposable>(), isFalse);
      expect(broken.createdSignal?.disposed, isTrue);
      expect(broken.onCloseCalled, isFalse);

      // force: true 替换失败时恢复旧条目且不销毁旧实例。
      final TestDisposable healthy =
          Wire.put<WireDisposable>(TestDisposable()) as TestDisposable;
      final ThrowingInitDisposable badReplacement = ThrowingInitDisposable();

      expect(
        () => Wire.put<WireDisposable>(badReplacement, force: true),
        throwsA(isA<StateError>()),
      );
      expect(identical(Wire.find<WireDisposable>(), healthy), isTrue);
      expect(healthy.isClosed, isFalse);
      expect(badReplacement.createdSignal?.disposed, isTrue);
    });

    test('lazyPut() 首次实例化 onInit() 抛异常时回滚至未实例化状态', () {
      Wire.lazyPut<ThrowingInitDisposable>(() => ThrowingInitDisposable());

      expect(
        () => Wire.find<ThrowingInitDisposable>(),
        throwsA(isA<StateError>()),
      );
      expect(Wire.isPrepared<ThrowingInitDisposable>(), isTrue);
      expect(Wire.isInstantiated<ThrowingInitDisposable>(), isFalse);
    });

    test('未显式指定泛型（T == dynamic）时抛出清晰的 ArgumentError', () {
      const dynamic dynamicDep = PlainDependency('x');
      expect(() => Wire.put(dynamicDep), throwsArgumentError);
      expect(() => Wire.find(), throwsArgumentError);
      expect(() => Wire.tryFind(), throwsArgumentError);
      expect(
        () => Wire.lazyPut<dynamic>(() => dynamicDep),
        throwsArgumentError,
      );
      expect(
        () => Wire.factory<dynamic>(() => dynamicDep),
        throwsArgumentError,
      );
      expect(
        () => Wire.putIfAbsent<dynamic>(() => dynamicDep),
        throwsArgumentError,
      );
      expect(() => Wire.delete(), throwsArgumentError);
    });
  });

  group('API 语义修正与新增便捷方法 / Semantic Fixes & Helpers', () {
    test('tryFind 未注册返回 null 且不输出 ERROR 日志', () {
      final List<WireLogRecord> logs = <WireLogRecord>[];
      WireLogger.configure(
        enabled: true,
        minLevel: WireLogLevel.verbose,
        handler: logs.add,
      );

      expect(Wire.tryFind<PlainDependency>(), isNull);
      expect(
        logs.where((WireLogRecord r) => r.level == WireLogLevel.error),
        isEmpty,
      );
    });

    test('putIfAbsent 存在活跃实例时不调用 builder，缺失时才构造', () {
      int buildCount = 0;
      final PlainDependency first = Wire.putIfAbsent<PlainDependency>(() {
        buildCount++;
        return const PlainDependency('first');
      });
      final PlainDependency second = Wire.putIfAbsent<PlainDependency>(() {
        buildCount++;
        return const PlainDependency('second');
      });

      expect(buildCount, 1);
      expect(identical(first, second), isTrue);
      expect(second.id, 'first');
    });

    test('isInstantiated 准确区分已实例化、未实例化懒工厂及可空 null 值', () {
      Wire.lazyPut<PlainDependency>(() => const PlainDependency('lazy'));
      expect(Wire.isRegistered<PlainDependency>(), isTrue);
      expect(Wire.isPrepared<PlainDependency>(), isTrue);
      expect(Wire.isInstantiated<PlainDependency>(), isFalse);

      Wire.find<PlainDependency>();
      expect(Wire.isPrepared<PlainDependency>(), isFalse);
      expect(Wire.isInstantiated<PlainDependency>(), isTrue);

      // 可空类型注册 null 值也应识别为已实例化。
      Wire.put<String?>(null, tag: 'nullable');
      expect(Wire.isInstantiated<String?>(tag: 'nullable'), isTrue);
      expect(Wire.find<String?>(tag: 'nullable'), isNull);
    });

    test(
      'lazyPut 支持 force: true 替换活跃实例，且显式 permanent: false 不被 WireService 覆盖',
      () {
        final TestDisposable first = Wire.put<TestDisposable>(TestDisposable());
        Wire.lazyPut<TestDisposable>(() => TestDisposable(), force: true);

        expect(first.isClosed, isTrue);
        expect(Wire.isPrepared<TestDisposable>(), isTrue);

        final TestDisposable second = Wire.find<TestDisposable>();
        expect(identical(first, second), isFalse);

        // 显式 permanent: false 注册 WireService，普通 delete 应允许销毁。
        Wire.lazyPut<TestService>(
          () => TestService(serviceName: 'non_perm_svc'),
          permanent: false,
        );
        final TestService svc = Wire.find<TestService>();
        expect(Wire.delete<TestService>(), isTrue);
        expect(svc.isClosed, isTrue);
        expect(Wire.isRegistered<TestService>(), isFalse);
      },
    );

    test('未实例化 fenix 条目调用普通 delete 返回 false，delete(force: true) 彻底移除', () {
      Wire.lazyPut<PlainDependency>(
        () => const PlainDependency('fenix'),
        fenix: true,
      );

      expect(Wire.delete<PlainDependency>(), isFalse);
      expect(Wire.isPrepared<PlainDependency>(), isTrue);

      expect(Wire.delete<PlainDependency>(force: true), isTrue);
      expect(Wire.isRegistered<PlainDependency>(), isFalse);
    });

    test('自定义 dispose 回调支持非 WireDisposable 对象且在 WireDisposable 后执行', () {
      final List<String> events = <String>[];

      Wire.put<PlainDependency>(
        const PlainDependency('third_party'),
        dispose: (PlainDependency dep) => events.add('plain:${dep.id}'),
      );
      Wire.delete<PlainDependency>();
      expect(events, <String>['plain:third_party']);

      events.clear();
      Wire.put<TestDisposable>(
        TestDisposable(),
        dispose: (TestDisposable inst) {
          events.add('custom_dispose:closed=${inst.isClosed}');
        },
      );
      Wire.delete<TestDisposable>();
      expect(events, <String>['custom_dispose:closed=true']);
    });

    test('Wire.reset() 按 LIFO 逆序销毁并对单个 onClose 异常做隔离', () {
      final List<String> order = <String>[];
      Wire.put<PlainDependency>(
        const PlainDependency('first'),
        tag: '1',
        dispose: (_) => order.add('1'),
      );
      Wire.put<ThrowingCloseDisposable>(ThrowingCloseDisposable());
      Wire.put<PlainDependency>(
        const PlainDependency('third'),
        tag: '3',
        dispose: (_) => order.add('3'),
      );

      expect(() => Wire.reset(), throwsA(isA<StateError>()));
      // 3 先于 1 销毁，且中间 ThrowingCloseDisposable 抛异常不阻断 1 的清理。
      expect(order, <String>['3', '1']);
      expect(Wire.isRegistered<PlainDependency>(tag: '1'), isFalse);
      expect(Wire.isRegistered<PlainDependency>(tag: '3'), isFalse);
    });

    test('createEffect 提前手动清理后立即从内部 _disposers 移除，不累积残留闭包', () {
      final TestDisposable disposable = Wire.put<TestDisposable>(
        TestDisposable(),
      );
      final int baseline = disposable.disposerCount;

      final List<EffectCleanup> cleanups = <EffectCleanup>[];
      for (int i = 0; i < 10; i++) {
        cleanups.add(disposable.registerTempEffect());
      }
      expect(disposable.disposerCount, baseline + 10);

      for (final EffectCleanup cleanup in cleanups) {
        cleanup();
      }
      expect(disposable.disposerCount, baseline);
    });
  });
}
