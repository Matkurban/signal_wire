import 'dart:async';

import 'wire_container.dart';

/// 模块化依赖注册抽象基类，用于按业务域或运行环境成组组织 DI 注册逻辑。
///
/// Abstract base class for modular dependency registration, organizing DI
/// setup by feature domain or runtime environment.
///
/// 未来代码生成扩展包可直接生成 [WireModule] 子类无缝接入，而 `signal_wire`
/// 本体保持 100% 纯运行时零代码生成依赖。
///
/// Future code-generation companion packages can emit [WireModule] subclasses
/// seamlessly while `signal_wire` itself remains 100% pure-runtime with zero
/// codegen dependencies.
abstract class WireModule {
  /// 创建一个依赖注册模块。
  ///
  /// Creates a [WireModule].
  const WireModule();

  /// 可选模块名称，用于结构化日志与调试输出。
  ///
  /// Optional module name used in structured logs and diagnostics.
  String? get name => null;

  /// 可选允许安装该模块的运行环境集合；为 `null` 时表示在任意环境下均安装。
  ///
  /// Optional set of allowed runtime environments; when `null`, the module is
  /// installed in all environments.
  Set<String>? get env => null;

  /// 将本模块的依赖注册到目标 [wire] 容器中。
  ///
  /// Registers this module's dependencies into the target [wire] container.
  ///
  /// 可同步返回 `void`（配合 `install` / `installAll`）或异步返回 `Future<void>`
  /// （配合 `installAsync` / `installAllAsync`）。
  ///
  /// May complete synchronously (`install` / `installAll`) or asynchronously
  /// (`installAsync` / `installAllAsync`).
  ///
  /// - [wire]：目标依赖注入容器。 / Target [WireContainer].
  FutureOr<void> register(WireContainer wire);
}
