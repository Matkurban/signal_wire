import 'dart:async';

import 'wire_container.dart';
import 'wire_entry_snapshot.dart';
import 'wire_module.dart';

/// 全局默认静态依赖注入（Service Locator）门面，全部操作 1-to-1 代理至 [Wire.instance]。
///
/// Global static Dependency Injection (Service Locator) facade delegating all
/// operations 1-to-1 to the default [WireContainer] ([Wire.instance]).
///
/// 如需多容器隔离（例如并发单元测试或局部组件树隔离），可通过 [createContainer]
/// 创建独立 [WireContainer]，或配合 `WireContainerScope` 注入局部组件子树。
///
/// For isolated containers (such as parallel tests or scoped widget subtrees),
/// call [createContainer] to obtain a standalone [WireContainer] and
/// optionally provide it via `WireContainerScope`.
abstract final class Wire {
  /// 全局默认依赖注入容器实例。
  ///
  /// Default global [WireContainer] instance backing all static `Wire.*` calls.
  static final WireContainer instance = WireContainer();

  /// 创建一个与全局 [instance] 完全隔离的独立 [WireContainer]。
  ///
  /// Creates a standalone [WireContainer] completely isolated from [instance].
  ///
  /// - [environment]：可选初始运行环境标识（如 `WireEnv.dev`、`WireEnv.prod`）。
  ///   Optional initial runtime environment identifier.
  static WireContainer createContainer({String? environment}) {
    return WireContainer(environment: environment);
  }

  // ---------------------------------------------------------------------------
  // 环境配置 / Environment Configuration
  // ---------------------------------------------------------------------------

  /// 当前默认容器激活的环境名称。
  ///
  /// Currently configured runtime environment on [instance].
  static String? get environment => instance.environment;

  /// 配置默认容器的运行环境。
  ///
  /// Configures the runtime environment on [instance].
  ///
  /// - [environment]：目标环境名称（传 `null` 清除环境限制）。 / Target
  ///   environment name (`null` clears environment filtering).
  static void configure({String? environment}) {
    instance.setEnvironment(environment);
  }

  /// 仅当当前环境匹配 [env] 时执行 [action]。
  ///
  /// Executes [action] on [instance] only when [environment] matches [env].
  ///
  /// - [env]：允许执行的目标环境集合。 / Set of allowed environments.
  /// - [action]：环境匹配时执行的注册回调。 / Callback invoked when matched.
  static FutureOr<void> whenEnv(
    Set<String> env,
    FutureOr<void> Function(WireContainer wire) action,
  ) {
    return instance.whenEnv(env, action);
  }

  // ---------------------------------------------------------------------------
  // 作用域栈管理 / Scope Stack Management
  // ---------------------------------------------------------------------------

  /// 当前栈顶作用域名称。
  ///
  /// Name of the active top-most scope layer.
  static String get currentScopeName => instance.currentScopeName;

  /// 按自底向上顺序返回当前所有活跃作用域名称。
  ///
  /// Unmodifiable list of active scope names from bottom (`base`) to top.
  static List<String> get scopeNames => instance.scopeNames;

  /// 检查栈中是否存在名为 [name] 的作用域。
  ///
  /// Returns `true` if a scope named [name] exists in the stack.
  ///
  /// - [name]：作用域名称。 / Scope name to check.
  static bool hasScope(String name) => instance.hasScope(name);

  /// 同步压入一个新的作用域层。
  ///
  /// Pushes a new scope layer onto [instance].
  ///
  /// - [name]：可选唯一作用域名称。 / Optional unique scope name.
  /// - [init]：可选同步初始化回调。 / Optional synchronous init callback.
  static void pushScope({
    String? name,
    void Function(WireContainer wire)? init,
  }) {
    instance.pushScope(name: name, init: init);
  }

  /// 异步压入一个新的作用域层。
  ///
  /// Asynchronously pushes a new scope layer onto [instance].
  ///
  /// - [name]：可选唯一作用域名称。 / Optional unique scope name.
  /// - [init]：可选异步初始化回调。 / Optional async init callback.
  static Future<void> pushScopeAsync({
    String? name,
    Future<void> Function(WireContainer wire)? init,
  }) {
    return instance.pushScopeAsync(name: name, init: init);
  }

  /// 同步弹出栈顶非 `base` 作用域并按 LIFO 逆序销毁其全部条目。
  ///
  /// Synchronously pops the top-most non-`base` scope and disposes its entries
  /// in LIFO order.
  static bool popScope() => instance.popScope();

  /// 异步弹出栈顶非 `base` 作用域并等待全部异步清理完成。
  ///
  /// Asynchronously pops the top-most non-`base` scope and awaits all async
  /// disposers in LIFO order.
  static Future<bool> popScopeAsync() => instance.popScopeAsync();

  /// 按名称同步移除栈中任意非 `base` 作用域。
  ///
  /// Synchronously drops any non-`base` scope named [name].
  ///
  /// - [name]：待移除的作用域名称。 / Scope name to drop.
  static bool dropScope(String name) => instance.dropScope(name);

  /// 按名称异步移除栈中任意非 `base` 作用域。
  ///
  /// Asynchronously drops any non-`base` scope named [name].
  ///
  /// - [name]：待移除的作用域名称。 / Scope name to drop.
  static Future<bool> dropScopeAsync(String name) =>
      instance.dropScopeAsync(name);

  /// 同步从栈顶持续弹出作用域直到名为 [name] 的作用域为止（绝不弹出 `base`）。
  ///
  /// Synchronously pops scopes until reaching [name] (never popping `base`).
  ///
  /// - [name]：目标作用域名称。 / Target scope name.
  /// - [inclusive]：是否连同 [name] 自身一起弹出（默认 `true`）。 / Whether to
  ///   include [name] itself (default `true`).
  static bool popScopesTill(String name, {bool inclusive = true}) {
    return instance.popScopesTill(name, inclusive: inclusive);
  }

  /// 异步从栈顶持续弹出作用域直到名为 [name] 的作用域为止（绝不弹出 `base`）。
  ///
  /// Asynchronously pops scopes until reaching [name] (never popping `base`).
  ///
  /// - [name]：目标作用域名称。 / Target scope name.
  /// - [inclusive]：是否连同 [name] 自身一起弹出（默认 `true`）。 / Whether to
  ///   include [name] itself (default `true`).
  static Future<bool> popScopesTillAsync(String name, {bool inclusive = true}) {
    return instance.popScopesTillAsync(name, inclusive: inclusive);
  }

  // ---------------------------------------------------------------------------
  // 模块化安装 / Modular Installation
  // ---------------------------------------------------------------------------

  /// 同步安装单个 [WireModule]。
  ///
  /// Synchronously installs a [WireModule] into [instance].
  ///
  /// - [module]：待安装的模块。 / Module to install.
  static void install(WireModule module) => instance.install(module);

  /// 按顺序同步安装多个 [WireModule]。
  ///
  /// Synchronously installs multiple [WireModule]s in order.
  ///
  /// - [modules]：待安装的模块集合。 / Modules to install.
  static void installAll(Iterable<WireModule> modules) =>
      instance.installAll(modules);

  /// 异步安装单个 [WireModule]。
  ///
  /// Asynchronously installs a [WireModule] into [instance].
  ///
  /// - [module]：待安装的模块。 / Module to install.
  static Future<void> installAsync(WireModule module) =>
      instance.installAsync(module);

  /// 按顺序异步安装多个 [WireModule]。
  ///
  /// Asynchronously installs multiple [WireModule]s sequentially.
  ///
  /// - [modules]：待安装的模块集合。 / Modules to install.
  static Future<void> installAllAsync(Iterable<WireModule> modules) =>
      instance.installAllAsync(modules);

  // ---------------------------------------------------------------------------
  // 同步注册与查找 / Synchronous Registration & Lookup
  // ---------------------------------------------------------------------------

  /// 立即注册一个类型为 [T] 的实例并返回最终生效的实例。
  ///
  /// Registers an instance of type [T] immediately and returns the active
  /// instance.
  ///
  /// - [instance]：待注册的实例对象。 / Instance to register.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [permanent]：是否常驻保护。 / Optional permanent flag.
  /// - [force]：是否强制替换已有实例。 / Whether to forcibly replace an
  ///   existing instance.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  static T put<T>(
    T instance, {
    String? tag,
    bool? permanent,
    bool force = false,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    return Wire.instance.put<T>(
      instance,
      tag: tag,
      permanent: permanent,
      force: force,
      dispose: dispose,
    );
  }

  /// 若已存在类型为 [T] 的活跃实例则直接复用且不调用 [builder]，否则构造并注册。
  ///
  /// Reuses an existing active instance without invoking [builder], or builds
  /// and registers a new one if absent.
  ///
  /// - [builder]：仅在缺失活跃实例时调用的构造函数。 / Lazy creation callback.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [permanent]：是否常驻保护。 / Optional permanent flag.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  static T putIfAbsent<T>(
    T Function() builder, {
    String? tag,
    bool? permanent,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    return instance.putIfAbsent<T>(
      builder,
      tag: tag,
      permanent: permanent,
      dispose: dispose,
    );
  }

  /// 注册一个同步懒加载依赖工厂，仅在首次 [find] 时实例化。
  ///
  /// Registers a synchronous lazy factory instantiated on first [find].
  ///
  /// - [builder]：同步工厂函数。 / Synchronous builder callback.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [fenix]：销毁后是否保留工厂以便下次重建。 / Whether to recreate on
  ///   subsequent lookups after non-forced deletion.
  /// - [permanent]：显式常驻标记。 / Explicit permanent flag.
  /// - [force]：是否强制替换已有条目。 / Whether to forcibly replace existing.
  /// - [env]：可选环境过滤集合。 / Optional allowed environments.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  static void lazyPut<T>(
    T Function() builder, {
    String? tag,
    bool fenix = false,
    bool? permanent,
    bool force = false,
    Set<String>? env,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    instance.lazyPut<T>(
      builder,
      tag: tag,
      fenix: fenix,
      permanent: permanent,
      force: force,
      env: env,
      dispose: dispose,
    );
  }

  /// 注册一个无参瞬态工厂，每次 [find] / [tryFind] 均构造新实例。
  ///
  /// Registers a parameterless transient factory producing a new instance on
  /// every [find] / [tryFind].
  ///
  /// - [builder]：实例构造函数。 / Factory builder.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [env]：可选环境过滤集合。 / Optional allowed environments.
  /// - [force]：是否强制替换已有条目。 / Whether to forcibly replace existing.
  static void factory<T>(
    T Function() builder, {
    String? tag,
    Set<String>? env,
    bool force = false,
  }) {
    instance.factory<T>(builder, tag: tag, env: env, force: force);
  }

  /// 注册一个编译期强类型双参瞬态工厂。
  ///
  /// Registers a strongly-typed 2-parameter transient factory.
  ///
  /// - [builder]：双参构造函数。 / Two-argument builder.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [env]：可选环境过滤集合。 / Optional allowed environments.
  /// - [force]：是否强制替换已有条目。 / Whether to forcibly replace existing.
  static void factoryParam<T, P1, P2>(
    T Function(P1 param1, P2 param2) builder, {
    String? tag,
    Set<String>? env,
    bool force = false,
  }) {
    instance.factoryParam<T, P1, P2>(builder, tag: tag, env: env, force: force);
  }

  /// 注册一个编译期强类型单参瞬态工厂（可搭配 Dart 3 Record 传多参）。
  ///
  /// Registers a strongly-typed 1-parameter transient factory.
  ///
  /// - [builder]：单参构造函数。 / Single-argument builder.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [env]：可选环境过滤集合。 / Optional allowed environments.
  /// - [force]：是否强制替换已有条目。 / Whether to forcibly replace existing.
  static void factoryParam1<T, P>(
    T Function(P param) builder, {
    String? tag,
    Set<String>? env,
    bool force = false,
  }) {
    instance.factoryParam1<T, P>(builder, tag: tag, env: env, force: force);
  }

  /// 查找并返回已注册的类型为 [T] 的实例。
  ///
  /// Finds and returns the registered instance of type [T].
  ///
  /// - [tag]：可选标签。 / Optional tag.
  static T find<T>({String? tag}) => instance.find<T>(tag: tag);

  /// 安全查找类型为 [T] 的实例；未注册时返回 `null`，不抛异常且不输出 `ERROR` 日志。
  ///
  /// Safely finds type [T], returning `null` if unregistered without throwing
  /// or logging an error.
  ///
  /// - [tag]：可选标签。 / Optional tag.
  static T? tryFind<T>({String? tag}) => instance.tryFind<T>(tag: tag);

  /// 调用双参瞬态工厂并构造新实例。
  ///
  /// Invokes a 2-parameter transient factory registered via [factoryParam].
  ///
  /// - [param1]：第一个参数。 / First argument.
  /// - [param2]：第二个参数。 / Second argument.
  /// - [tag]：可选标签。 / Optional tag.
  static T findParam<T, P1, P2>(P1 param1, P2 param2, {String? tag}) {
    return instance.findParam<T, P1, P2>(param1, param2, tag: tag);
  }

  /// 安全调用双参瞬态工厂；未注册时返回 `null`。
  ///
  /// Safely invokes a 2-parameter transient factory, returning `null` if absent.
  ///
  /// - [param1]：第一个参数。 / First argument.
  /// - [param2]：第二个参数。 / Second argument.
  /// - [tag]：可选标签。 / Optional tag.
  static T? tryFindParam<T, P1, P2>(P1 param1, P2 param2, {String? tag}) {
    return instance.tryFindParam<T, P1, P2>(param1, param2, tag: tag);
  }

  /// 调用单参瞬态工厂并构造新实例。
  ///
  /// Invokes a 1-parameter transient factory registered via [factoryParam1].
  ///
  /// - [param]：工厂参数。 / Factory argument.
  /// - [tag]：可选标签。 / Optional tag.
  static T findParam1<T, P>(P param, {String? tag}) {
    return instance.findParam1<T, P>(param, tag: tag);
  }

  /// 安全调用单参瞬态工厂；未注册时返回 `null`。
  ///
  /// Safely invokes a 1-parameter transient factory, returning `null` if absent.
  ///
  /// - [param]：工厂参数。 / Factory argument.
  /// - [tag]：可选标签。 / Optional tag.
  static T? tryFindParam1<T, P>(P param, {String? tag}) {
    return instance.tryFindParam1<T, P>(param, tag: tag);
  }

  // ---------------------------------------------------------------------------
  // 异步注册与编排 / Async Registration & Orchestration
  // ---------------------------------------------------------------------------

  /// 异步构造并注册一个类型为 [T] 的实例。
  ///
  /// Asynchronously constructs and registers an instance of type [T].
  ///
  /// - [builder]：异步构造函数。 / Async builder callback.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [permanent]：是否常驻保护。 / Optional permanent flag.
  /// - [force]：是否强制替换已有实例或取消旧任务。 / Whether to forcibly
  ///   replace existing entry or cancel in-flight task.
  /// - [dependsOn]：前置依赖类型列表。 / Prerequisite dependency types.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  static Future<T> putAsync<T>(
    Future<T> Function() builder, {
    String? tag,
    bool? permanent,
    bool force = false,
    List<Type>? dependsOn,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    return instance.putAsync<T>(
      builder,
      tag: tag,
      permanent: permanent,
      force: force,
      dependsOn: dependsOn,
      dispose: dispose,
    );
  }

  /// 注册一个异步懒加载依赖工厂，仅在首次 [findAsync] / [isReady] 时构造。
  ///
  /// Registers an async lazy factory instantiated on first [findAsync] or
  /// [isReady].
  ///
  /// - [builder]：异步构造函数。 / Async builder callback.
  /// - [tag]：可选标签。 / Optional tag.
  /// - [fenix]：销毁后是否保留工厂以便重建。 / Whether to retain builder after
  ///   non-forced deletion.
  /// - [permanent]：显式常驻标记。 / Explicit permanent flag.
  /// - [force]：是否强制替换已有条目。 / Whether to forcibly replace existing.
  /// - [env]：可选环境过滤集合。 / Optional allowed environments.
  /// - [dependsOn]：前置依赖类型列表。 / Prerequisite dependency types.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  static void lazyPutAsync<T>(
    Future<T> Function() builder, {
    String? tag,
    bool fenix = false,
    bool? permanent,
    bool force = false,
    Set<String>? env,
    List<Type>? dependsOn,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    instance.lazyPutAsync<T>(
      builder,
      tag: tag,
      fenix: fenix,
      permanent: permanent,
      force: force,
      env: env,
      dependsOn: dependsOn,
      dispose: dispose,
    );
  }

  /// 异步解析类型为 [T] 的依赖实例。
  ///
  /// Asynchronously resolves type [T] across sync/async/lazy registrations.
  ///
  /// - [tag]：可选标签。 / Optional tag.
  static Future<T> findAsync<T>({String? tag}) =>
      instance.findAsync<T>(tag: tag);

  /// 等待指定类型为 [T] 的依赖就绪。
  ///
  /// Waits until dependency [T] is ready, throwing `TimeoutException` if
  /// [timeout] elapses.
  ///
  /// - [tag]：可选标签。 / Optional tag.
  /// - [timeout]：可选超时时间。 / Optional timeout duration.
  static Future<void> isReady<T>({String? tag, Duration? timeout}) {
    return instance.isReady<T>(tag: tag, timeout: timeout);
  }

  /// 并发等待所有进行中的异步注册任务全部就绪。
  ///
  /// Waits for all in-flight asynchronous registrations to finish.
  ///
  /// - [timeout]：可选超时时间。 / Optional timeout duration.
  static Future<void> allReady({Duration? timeout}) {
    return instance.allReady(timeout: timeout);
  }

  // ---------------------------------------------------------------------------
  // 销毁、重置与查询 / Deletion, Reset & Queries
  // ---------------------------------------------------------------------------

  /// 同步销毁并移除已注册的类型为 [T] 的依赖。
  ///
  /// Synchronously deletes and disposes the dependency of type [T].
  ///
  /// - [tag]：可选标签。 / Optional tag.
  /// - [force]：是否强制删除常驻实例或移除 `fenix` 工厂。 / Whether to bypass
  ///   `permanent` protection and remove `fenix` factories.
  static bool delete<T>({String? tag, bool force = false}) {
    return instance.delete<T>(tag: tag, force: force);
  }

  /// 异步销毁并移除已注册的类型为 [T] 的依赖，完整等待异步清理回调。
  ///
  /// Asynchronously deletes and disposes the dependency of type [T], awaiting
  /// async disposers.
  ///
  /// - [tag]：可选标签。 / Optional tag.
  /// - [force]：是否强制删除常驻实例或移除 `fenix` 工厂。 / Whether to bypass
  ///   `permanent` protection and remove `fenix` factories.
  static Future<bool> deleteAsync<T>({String? tag, bool force = false}) {
    return instance.deleteAsync<T>(tag: tag, force: force);
  }

  /// 检查类型为 [T] 的依赖是否已注册。
  ///
  /// Returns `true` if type [T] (and optional [tag]) is registered.
  ///
  /// - [tag]：可选标签。 / Optional tag.
  static bool isRegistered<T>({String? tag}) =>
      instance.isRegistered<T>(tag: tag);

  /// 检查类型为 [T] 的依赖是否已通过懒工厂预备但尚未实例化。
  ///
  /// Returns `true` if type [T] is lazily prepared and not yet instantiated.
  ///
  /// - [tag]：可选标签。 / Optional tag.
  static bool isPrepared<T>({String? tag}) => instance.isPrepared<T>(tag: tag);

  /// 检查类型为 [T] 的依赖是否已存在活跃实例。
  ///
  /// Returns `true` only if an active instance of type [T] is currently held.
  ///
  /// - [tag]：可选标签。 / Optional tag.
  static bool isInstantiated<T>({String? tag}) =>
      instance.isInstantiated<T>(tag: tag);

  /// 同步清空容器中的依赖（LIFO 逆序 + 异常隔离）。
  ///
  /// Synchronously resets [instance] in LIFO order with exception isolation.
  ///
  /// - [clearPermanent]：是否连同常驻服务与作用域栈一并清空。 / Whether to
  ///   clear permanent entries and pushed scopes.
  static void reset({bool clearPermanent = false}) {
    instance.reset(clearPermanent: clearPermanent);
  }

  /// 异步清空容器中的依赖（LIFO 逆序 + 异常隔离 + 等待异步清理）。
  ///
  /// Asynchronously resets [instance] in LIFO order, awaiting all async
  /// disposers with exception isolation.
  ///
  /// - [clearPermanent]：是否连同常驻服务与作用域栈一并清空。 / Whether to
  ///   clear permanent entries and pushed scopes.
  static Future<void> resetAsync({bool clearPermanent = false}) {
    return instance.resetAsync(clearPermanent: clearPermanent);
  }

  // ---------------------------------------------------------------------------
  // 调试自检 / Diagnostics
  // ---------------------------------------------------------------------------

  /// 返回默认容器全部已注册条目的只读快照列表（不触发懒加载）。
  ///
  /// Unmodifiable list of [WireEntrySnapshot]s across all scopes.
  static List<WireEntrySnapshot> get registeredEntries =>
      instance.registeredEntries;

  /// 输出结构化容器作用域栈与全部依赖状态文本。
  ///
  /// Returns a formatted diagnostic dump of [instance].
  static String debugDump() => instance.debugDump();
}
