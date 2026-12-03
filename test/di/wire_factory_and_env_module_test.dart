import 'package:flutter_test/flutter_test.dart';
import 'package:signal_wire/signal_wire.dart';

import '../helpers/param_item.dart';
import '../helpers/plain_dependency.dart';
import '../helpers/sample_wire_module.dart';
import '../helpers/test_disposable.dart';

/// 瞬态工厂（`factory` / `factoryParam` / `factoryParam1`）、环境隔离（`WireEnv` /
/// `whenEnv`）、模块化注册（`WireModule`）与调试快照（`registeredEntries` /
/// `debugDump`）单元测试。
///
/// Unit tests for transient/parameterized factories, environment filtering,
/// `WireModule` installation, and container diagnostic snapshots.
void main() {
  tearDown(() {
    Wire.reset(clearPermanent: true);
    Wire.configure(environment: null);
  });

  group('瞬态与强类型带参工厂 / Transient & Parameterized Factories', () {
    test('factory 每次 find/tryFind 返回全新实例并触发 WireDisposable.onInit，不缓存', () {
      Wire.factory<TestDisposable>(() => TestDisposable());

      final TestDisposable a = Wire.find<TestDisposable>();
      final TestDisposable b = Wire.tryFind<TestDisposable>()!;

      expect(identical(a, b), isFalse);
      expect(a.isInitialized, isTrue);
      expect(b.isInitialized, isTrue);
      expect(Wire.isInstantiated<TestDisposable>(), isFalse);
      expect(Wire.isRegistered<TestDisposable>(), isTrue);
    });

    test('factoryParam 与 findParam/tryFindParam 支持编译期双参类型校验', () {
      Wire.factoryParam<ParamItem, int, String>(
        (int id, String label) => ParamItem(id: id, label: label),
      );

      final ParamItem item1 = Wire.findParam<ParamItem, int, String>(1, 'one');
      final ParamItem item2 = Wire.tryFindParam<ParamItem, int, String>(
        2,
        'two',
      )!;

      expect(item1.id, 1);
      expect(item1.label, 'one');
      expect(item2.id, 2);
      expect(item2.label, 'two');
      expect(identical(item1, item2), isFalse);

      // 参数类型不匹配时抛出 ArgumentError。
      expect(
        () => Wire.findParam<ParamItem, String, int>('bad', 1),
        throwsArgumentError,
      );

      // 未注册时 tryFindParam 返回 null。
      expect(
        Wire.tryFindParam<PlainDependency, int, String>(1, 'missing'),
        isNull,
      );
    });

    test('factoryParam1 支持单参及 Dart 3 Record 多参模式', () {
      Wire.factoryParam1<ParamItem, ({int id, String label})>(
        (({int id, String label}) args) =>
            ParamItem(id: args.id, label: args.label),
      );

      final ParamItem created =
          Wire.findParam1<ParamItem, ({int id, String label})>((
            id: 99,
            label: 'record',
          ));

      expect(created.id, 99);
      expect(created.label, 'record');
      expect(
        Wire.tryFindParam1<ParamItem, ({int id, String label})>((
          id: 100,
          label: 'try',
        ))?.id,
        100,
      );
    });
  });

  group('环境隔离与模块化注册 / Environment Filtering & WireModule', () {
    test('WireEnv 过滤 lazyPut / factory / lazyPutAsync 与 whenEnv 条件执行', () {
      Wire.configure(environment: WireEnv.dev);
      expect(Wire.environment, WireEnv.dev);

      Wire.lazyPut<PlainDependency>(
        () => const PlainDependency('dev_impl'),
        env: const <String>{WireEnv.dev},
      );
      Wire.lazyPut<PlainDependency>(
        () => const PlainDependency('prod_impl'),
        env: const <String>{WireEnv.prod},
      );
      expect(Wire.find<PlainDependency>().id, 'dev_impl');

      bool prodRan = false;
      bool devRan = false;
      Wire.whenEnv(const <String>{WireEnv.prod}, (_) => prodRan = true);
      Wire.whenEnv(const <String>{WireEnv.dev}, (_) => devRan = true);
      expect(prodRan, isFalse);
      expect(devRan, isTrue);
    });

    test('WireModule 支持同步/异步安装与环境过滤，同步 install 遇到异步模块抛出 StateError', () async {
      final WireContainer container = Wire.createContainer(
        environment: WireEnv.prod,
      );

      final SampleWireModule prodModule = SampleWireModule(
        moduleName: 'prod_core',
        environments: const <String>{WireEnv.prod},
        onRegister: (WireContainer wire) {
          wire.put<PlainDependency>(const PlainDependency('prod_ready'));
        },
      );
      final SampleWireModule devOnlyModule = SampleWireModule(
        moduleName: 'dev_only',
        environments: const <String>{WireEnv.dev},
        onRegister: (WireContainer wire) {
          wire.put<String>('should_skip');
        },
      );
      final SampleWireModule asyncModule = SampleWireModule(
        moduleName: 'async_mod',
        onRegister: (WireContainer wire) async {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          wire.put<int>(2026);
        },
      );

      container.installAll(<WireModule>[prodModule, devOnlyModule]);
      expect(container.find<PlainDependency>().id, 'prod_ready');
      expect(container.tryFind<String>(), isNull);

      expect(() => container.install(asyncModule), throwsStateError);

      await container.installAllAsync(<WireModule>[asyncModule]);
      expect(container.find<int>(), 2026);
    });
  });

  group('调试自检快照 / Diagnostics & debugDump', () {
    test('registeredEntries 不触发懒加载，debugDump 输出作用域与条目摘要', () {
      int lazyBuilds = 0;
      final WireContainer container = Wire.createContainer(
        environment: WireEnv.test,
      );
      container.put<PlainDependency>(const PlainDependency('eager'));
      container.lazyPut<String>(() {
        lazyBuilds++;
        return 'lazy_value';
      }, tag: 'cfg');
      container.pushScope(
        name: 'feature',
        init: (WireContainer w) => w.put<int>(7),
      );

      final List<WireEntrySnapshot> snapshots = container.registeredEntries;
      expect(lazyBuilds, 0);
      expect(snapshots, hasLength(3));
      expect(
        snapshots.any(
          (WireEntrySnapshot s) =>
              s.scopeName == 'base' &&
              s.type == String &&
              s.tag == 'cfg' &&
              s.kind == WireEntryKind.lazySingleton &&
              !s.isInstantiated,
        ),
        isTrue,
      );

      final String dump = container.debugDump();
      expect(dump, contains('env: test'));
      expect(dump, contains('Scope "feature" (top)'));
      expect(dump, contains('Scope "base"'));
      expect(dump, contains('String(tag: "cfg")'));
      expect(lazyBuilds, 0);
    });
  });
}
