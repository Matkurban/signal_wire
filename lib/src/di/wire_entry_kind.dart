/// 容器中依赖条目的注册类型枚举。
///
/// Registration kind of an entry stored in a `WireContainer`.
enum WireEntryKind {
  /// 通过 `put` / `putIfAbsent` 注册的同步单例。
  ///
  /// Synchronous singleton registered via `put` or `putIfAbsent`.
  singleton,

  /// 通过 `lazyPut` 注册的同步懒加载单例（含 `fenix` 模式）。
  ///
  /// Synchronous lazy singleton registered via `lazyPut` (including `fenix`).
  lazySingleton,

  /// 通过 `putAsync` 注册的异步单例。
  ///
  /// Asynchronous singleton registered via `putAsync`.
  asyncSingleton,

  /// 通过 `lazyPutAsync` 注册的异步懒加载单例（含 `fenix` 模式）。
  ///
  /// Asynchronous lazy singleton registered via `lazyPutAsync`.
  lazyAsyncSingleton,

  /// 通过 `factory` 注册的无参瞬态工厂。
  ///
  /// Parameterless transient factory registered via `factory`.
  factory,

  /// 通过 `factoryParam` / `factoryParam1` 注册的强类型带参瞬态工厂。
  ///
  /// Strongly-typed parameterized transient factory registered via
  /// `factoryParam` or `factoryParam1`.
  factoryParam,
}
