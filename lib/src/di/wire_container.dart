import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:meta/meta.dart';

import '../core/wire_async_init_mixin.dart';
import '../core/wire_controller.dart';
import '../core/wire_disposable.dart';
import '../core/wire_ready_mixin.dart';
import '../core/wire_service.dart';
import '../log/wire_log_category.dart';
import '../log/wire_logger.dart';
import 'wire_circular_dependency_exception.dart';
import 'wire_entry.dart';
import 'wire_entry_kind.dart';
import 'wire_entry_snapshot.dart';
import 'wire_key.dart';
import 'wire_module.dart';
import 'wire_not_found_exception.dart';
import 'wire_pending_task.dart';
import 'wire_scope_layer.dart';

/// 独立的依赖注入（Service Locator）与作用域容器。
///
/// Standalone Dependency Injection (Service Locator) and scoped lifecycle
/// container.
///
/// 支持多容器实例隔离、栈式作用域遮蔽（`pushScope` / `popScope` / `dropScope` /
/// `popScopesTill`）、同步与异步单例、懒加载与 `fenix` 重建、瞬态与强类型带参工厂、
/// `dependsOn` 依赖编排、环境过滤与模块化注册、循环依赖检测、异常回滚以及调试快照。
///
/// Supports isolated multi-container instances, stacked scopes with shadowing,
/// sync and async singletons, lazy & `fenix` recreation, transient and
/// strongly-typed parameterized factories, `dependsOn` orchestration,
/// environment filtering, modular registration, circular dependency detection,
/// exception rollback, and diagnostic snapshots.
final class WireContainer {
  /// 创建一个独立的依赖注入容器实例。
  ///
  /// Creates a standalone [WireContainer] instance.
  ///
  /// - [environment]：可选初始运行环境标识（如 `WireEnv.dev`、`WireEnv.prod`）。
  ///   Optional initial runtime environment identifier (e.g. `WireEnv.dev`).
  WireContainer({this._environment}) {
    _scopes.add(WireScopeLayer(name: baseScopeName));
  }

  /// 底层不可弹出的根作用域名称常量。
  ///
  /// Name of the permanent root scope layer that cannot be popped or dropped.
  static const String baseScopeName = 'base';

  /// 异步解析链在 Dart [Zone] 中的存储键，用于跨 `await` 检测循环依赖。
  ///
  /// Zone key storing the active async resolution chain for cycle detection.
  static final Object _asyncResolvingZoneKey = Object();

  /// 栈式作用域列表，索引 `0` 始终为不可弹出的 [baseScopeName] 根作用域。
  ///
  /// Stack of scope layers; index `0` is always the root [baseScopeName] layer.
  final List<WireScopeLayer> _scopes = <WireScopeLayer>[];

  /// 同步解析调用栈，用于检测同步 `lazyPut` / `factory` / `onInit` 循环依赖。
  ///
  /// Active synchronous resolution stack for circular dependency detection.
  final List<WireKey> _syncResolvingStack = <WireKey>[];

  /// 强替换监听表（仅在 `force: true` 替换时触发，常态零开销）。
  ///
  /// Listeners notified only when an entry is forcibly replaced (`force: true`).
  final Map<WireKey, Set<VoidCallback>> _replacementListeners =
      <WireKey, Set<VoidCallback>>{};

  /// 跨异步任务等待有向图（`waiter -> {targets}`），用于检测独立发起的异步任务互等死锁。
  ///
  /// Directed wait-for graph (`waiter -> {targets}`) detecting cross-task
  /// async deadlocks between independently started registrations.
  final Map<WireKey, Set<WireKey>> _asyncWaitingOn = <WireKey, Set<WireKey>>{};

  /// 当前容器激活的运行环境名称。
  ///
  /// Currently configured runtime environment name, or `null` if unset.
  String? _environment;

  /// 单调递增的注册序号计数器，确保 LIFO 逆序销毁顺序确定。
  ///
  /// Monotonically increasing registration order counter for LIFO disposal.
  int _orderCounter = 0;

  /// 自动生成匿名作用域名称使用的计数器。
  ///
  /// Counter used to generate unique names for unnamed scopes.
  int _anonymousScopeCounter = 0;

  // ---------------------------------------------------------------------------
  // 环境配置 / Environment Configuration
  // ---------------------------------------------------------------------------

  /// 当前容器配置的环境名称；未配置时为 `null`。
  ///
  /// Current runtime environment name configured on this container, or `null`.
  String? get environment => _environment;

  /// 设置或切换当前容器的运行环境名称。
  ///
  /// Sets or updates the active runtime environment for this container.
  ///
  /// - [environment]：目标环境名称（传 `null` 表示清除环境限制）。 / Target
  ///   environment name (`null` clears environment filtering).
  void setEnvironment(String? environment) {
    _environment = environment;
    WireLogger.debug(
      WireLogCategory.di,
      'Container environment set to "$environment".',
    );
  }

  /// 仅当当前环境匹配 [env] 时执行 [action]，适合条件化执行 `put` / `putAsync`。
  ///
  /// Executes [action] only when [environment] matches [env], ideal for
  /// conditionally running `put` or `putAsync` registrations.
  ///
  /// - [env]：允许执行的目标环境集合。 / Set of allowed environments.
  /// - [action]：环境匹配时执行的注册回调。 / Callback invoked when matched.
  FutureOr<void> whenEnv(
    Set<String> env,
    FutureOr<void> Function(WireContainer wire) action,
  ) {
    if (!_matchesEnv(env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'Skipped whenEnv($env) because current environment is "$_environment".',
      );
      return null;
    }
    return action(this);
  }

  // ---------------------------------------------------------------------------
  // 作用域栈管理 / Scope Stack Management
  // ---------------------------------------------------------------------------

  /// 当前栈顶作用域名称。
  ///
  /// Name of the active top-most scope layer.
  String get currentScopeName => _scopes.last.name;

  /// 按自底向上顺序返回当前所有活跃作用域名称的只读列表。
  ///
  /// Unmodifiable list of active scope names ordered from bottom (`base`) to top.
  List<String> get scopeNames => List<String>.unmodifiable(
    _scopes.map((WireScopeLayer layer) => layer.name),
  );

  /// 检查栈中是否存在名为 [name] 的作用域。
  ///
  /// Returns `true` if a scope named [name] currently exists in the stack.
  ///
  /// - [name]：待查询的作用域名称。 / Scope name to check.
  bool hasScope(String name) {
    return _scopes.any((WireScopeLayer layer) => layer.name == name);
  }

  /// 同步压入一个新的作用域层，并可选在 [init] 中注册该层依赖。
  ///
  /// Pushes a new scope layer onto the stack and optionally runs [init].
  ///
  /// 若 [name] 与现有作用域重名则抛出 [ArgumentError]；若 [init] 抛出异常，
  /// 将自动回滚并按 LIFO 逆序销毁该层已注册的全部依赖。
  ///
  /// Throws [ArgumentError] if [name] duplicates an existing scope. If [init]
  /// throws, automatically rolls back and disposes all entries registered in
  /// that new scope in LIFO order.
  ///
  /// - [name]：可选唯一作用域名称；未传时自动生成。 / Optional unique scope name.
  /// - [init]：可选同步初始化回调。 / Optional synchronous initialization callback.
  void pushScope({String? name, void Function(WireContainer wire)? init}) {
    final String scopeName = _resolveNewScopeName(name);
    final WireScopeLayer layer = WireScopeLayer(name: scopeName);
    _scopes.add(layer);
    WireLogger.info(WireLogCategory.di, 'Pushed scope "$scopeName".');

    if (init != null) {
      try {
        init(this);
      } catch (_) {
        _disposeScopeLayerSync(layer, removeFromStack: true);
        rethrow;
      }
    }
  }

  /// 异步压入一个新的作用域层，并可选在 [init] 中执行异步注册。
  ///
  /// Pushes a new scope layer onto the stack and optionally awaits [init].
  ///
  /// 若 [name] 重名则抛出 [ArgumentError]；若 [init] 抛出异常，将自动回滚并异步
  /// 销毁该层已注册的全部依赖及进行中的异步任务。
  ///
  /// Throws [ArgumentError] if [name] duplicates an existing scope. If [init]
  /// throws, rolls back and asynchronously disposes all entries and pending
  /// tasks created in that layer.
  ///
  /// - [name]：可选唯一作用域名称；未传时自动生成。 / Optional unique scope name.
  /// - [init]：可选异步初始化回调。 / Optional async initialization callback.
  Future<void> pushScopeAsync({
    String? name,
    Future<void> Function(WireContainer wire)? init,
  }) async {
    final String scopeName = _resolveNewScopeName(name);
    final WireScopeLayer layer = WireScopeLayer(name: scopeName);
    _scopes.add(layer);
    WireLogger.info(WireLogCategory.di, 'Pushed async scope "$scopeName".');

    if (init != null) {
      try {
        await init(this);
      } catch (_) {
        await _disposeScopeLayerAsync(layer, removeFromStack: true);
        rethrow;
      }
    }
  }

  /// 弹出栈顶非 `base` 作用域，并按 LIFO 逆序销毁该层全部条目（含该层内常驻服务）。
  ///
  /// Pops the top-most non-`base` scope and disposes all its entries
  /// (including `permanent` entries in that scope) in LIFO order with exception
  /// isolation.
  ///
  /// 当仅剩根作用域 `base` 时不执行弹出并返回 `false`。
  /// Returns `false` without popping if only the root `base` scope remains.
  bool popScope() {
    if (_scopes.length <= 1) {
      WireLogger.warning(
        WireLogCategory.di,
        'popScope() ignored because only the root "$baseScopeName" scope remains.',
      );
      return false;
    }
    final WireScopeLayer layer = _scopes.last;
    _disposeScopeLayerSync(layer, removeFromStack: true);
    return true;
  }

  /// 异步弹出栈顶非 `base` 作用域，按 LIFO 逆序完整等待所有异步清理回调。
  ///
  /// Asynchronously pops the top-most non-`base` scope and awaits all sync and
  /// async disposers in LIFO order with exception isolation.
  Future<bool> popScopeAsync() async {
    if (_scopes.length <= 1) {
      WireLogger.warning(
        WireLogCategory.di,
        'popScopeAsync() ignored because only the root "$baseScopeName" scope remains.',
      );
      return false;
    }
    final WireScopeLayer layer = _scopes.last;
    await _disposeScopeLayerAsync(layer, removeFromStack: true);
    return true;
  }

  /// 按名称安全移除栈中任意非 `base` 作用域并按 LIFO 逆序销毁其全部条目。
  ///
  /// Safely removes any non-`base` scope named [name] from the stack and
  /// disposes all its entries in LIFO order.
  ///
  /// - [name]：待移除的作用域名称（不可为 `'base'`）。 / Name of the scope to
  ///   drop (cannot be `'base'`).
  bool dropScope(String name) {
    final WireScopeLayer? layer = _findDroppableScope(name, 'dropScope');
    if (layer == null) {
      return false;
    }
    _disposeScopeLayerSync(layer, removeFromStack: true);
    return true;
  }

  /// 按名称异步安全移除栈中任意非 `base` 作用域并等待其全部异步清理完成。
  ///
  /// Asynchronously removes any non-`base` scope named [name] and awaits all
  /// sync and async disposers in LIFO order.
  ///
  /// - [name]：待移除的作用域名称（不可为 `'base'`）。 / Name of the scope to
  ///   drop (cannot be `'base'`).
  Future<bool> dropScopeAsync(String name) async {
    final WireScopeLayer? layer = _findDroppableScope(name, 'dropScopeAsync');
    if (layer == null) {
      return false;
    }
    await _disposeScopeLayerAsync(layer, removeFromStack: true);
    return true;
  }

  /// 从栈顶持续弹出作用域直到名为 [name] 的作用域为止（绝不弹出 `base`）。
  ///
  /// Pops scopes from the top of the stack until reaching [name] (never
  /// popping `base`).
  ///
  /// - [name]：目标作用域名称。 / Target scope name.
  /// - [inclusive]：为 `true`（默认）时连同 [name] 自身一起弹出（若其非 `base`）；
  ///   为 `false` 时保留 [name] 并仅弹出其上方作用域。 / When `true` (default),
  ///   also pops [name] itself (unless it is `base`); when `false`, stops above
  ///   [name].
  bool popScopesTill(String name, {bool inclusive = true}) {
    final int targetIndex = _scopes.indexWhere(
      (WireScopeLayer layer) => layer.name == name,
    );
    if (targetIndex == -1) {
      WireLogger.warning(
        WireLogCategory.di,
        'popScopesTill("$name") skipped: scope not found.',
      );
      return false;
    }

    final int stopIndex = inclusive
        ? (targetIndex == 0 ? 1 : targetIndex)
        : targetIndex + 1;
    if (_scopes.length <= stopIndex) {
      return false;
    }

    Object? firstError;
    StackTrace? firstStackTrace;
    while (_scopes.length > stopIndex) {
      try {
        _disposeScopeLayerSync(_scopes.last, removeFromStack: true);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }

    if (firstError != null && firstStackTrace != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace);
    }
    return true;
  }

  /// 异步从栈顶持续弹出作用域直到名为 [name] 的作用域为止（绝不弹出 `base`）。
  ///
  /// Asynchronously pops scopes from the top until reaching [name] (never
  /// popping `base`), awaiting all async disposers.
  ///
  /// - [name]：目标作用域名称。 / Target scope name.
  /// - [inclusive]：是否连同 [name] 一并弹出（默认 `true`）。 / Whether to
  ///   also pop [name] (default `true`).
  Future<bool> popScopesTillAsync(String name, {bool inclusive = true}) async {
    final int targetIndex = _scopes.indexWhere(
      (WireScopeLayer layer) => layer.name == name,
    );
    if (targetIndex == -1) {
      WireLogger.warning(
        WireLogCategory.di,
        'popScopesTillAsync("$name") skipped: scope not found.',
      );
      return false;
    }

    final int stopIndex = inclusive
        ? (targetIndex == 0 ? 1 : targetIndex)
        : targetIndex + 1;
    if (_scopes.length <= stopIndex) {
      return false;
    }

    Object? firstError;
    StackTrace? firstStackTrace;
    while (_scopes.length > stopIndex) {
      try {
        await _disposeScopeLayerAsync(_scopes.last, removeFromStack: true);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }

    if (firstError != null && firstStackTrace != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace);
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // 模块化安装 / Modular Installation
  // ---------------------------------------------------------------------------

  /// 同步安装单个 [WireModule]（自动按 `module.env` 过滤）。
  ///
  /// Synchronously installs a [WireModule], filtering by `module.env`.
  ///
  /// 若 `module.register` 返回 [Future]，将抛出 [StateError] 提示改用
  /// [installAsync]。
  /// Throws [StateError] if `module.register` returns a [Future], directing
  /// the caller to use [installAsync].
  ///
  /// - [module]：待安装的依赖模块。 / Module to install.
  void install(WireModule module) {
    final String label = module.name ?? '${module.runtimeType}';
    if (!_matchesEnv(module.env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'Skipped module "$label" because env ${module.env} does not match "$_environment".',
      );
      return;
    }
    WireLogger.debug(WireLogCategory.di, 'Installing module "$label".');
    final FutureOr<void> result = module.register(this);
    if (result is Future<void>) {
      unawaited(
        result.catchError((Object error, StackTrace stackTrace) {
          WireLogger.error(
            WireLogCategory.di,
            'Async module "$label" failed after being passed to synchronous install().',
            error: error,
            stackTrace: stackTrace,
          );
        }),
      );
      throw StateError(
        'WireModule "$label" returned a Future from register(). '
        'Use installAsync() or installAllAsync() instead of install().',
      );
    }
  }

  /// 按顺序同步安装多个 [WireModule]。
  ///
  /// Synchronously installs an iterable of [WireModule]s in order.
  ///
  /// - [modules]：待安装的模块集合。 / Modules to install.
  void installAll(Iterable<WireModule> modules) {
    for (final WireModule module in modules) {
      install(module);
    }
  }

  /// 异步安装单个 [WireModule]（支持同步与异步 `register`，自动按 `module.env` 过滤）。
  ///
  /// Asynchronously installs a [WireModule], supporting both sync and async
  /// `register` methods and filtering by `module.env`.
  ///
  /// - [module]：待安装的依赖模块。 / Module to install.
  Future<void> installAsync(WireModule module) async {
    final String label = module.name ?? '${module.runtimeType}';
    if (!_matchesEnv(module.env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'Skipped async module "$label" because env ${module.env} does not match "$_environment".',
      );
      return;
    }
    WireLogger.debug(WireLogCategory.di, 'Installing async module "$label".');
    await module.register(this);
  }

  /// 按顺序异步安装多个 [WireModule]。
  ///
  /// Asynchronously installs an iterable of [WireModule]s sequentially.
  ///
  /// - [modules]：待安装的模块集合。 / Modules to install.
  Future<void> installAllAsync(Iterable<WireModule> modules) async {
    for (final WireModule module in modules) {
      await installAsync(module);
    }
  }

  // ---------------------------------------------------------------------------
  // 同步注册 / Synchronous Registration
  // ---------------------------------------------------------------------------

  /// 立即注册一个类型为 [T] 的实例到当前栈顶作用域并返回最终生效的实例。
  ///
  /// Registers an instance of type [T] into the current top scope and returns
  /// the active instance.
  ///
  /// 若 `onInit()` 抛出异常，会自动回滚容器状态（`force: true` 替换失败时恢复旧条目且
  /// 不销毁旧实例）并对半初始化失败实例执行安全清理。
  ///
  /// Rolls back container state if `onInit()` throws (restoring the previous
  /// entry intact on `force: true` failures) and safely cleans up the
  /// half-initialized instance.
  ///
  /// 当实例同时实现 [WireDisposable] 且传入了 [dispose] 回调时，销毁顺序为先
  /// `internalClose()` / `internalCloseAsync()`，后执行 [dispose]（两步异常隔离）。
  ///
  /// - [instance]：待注册的实例对象。 / Instance to register.
  /// - [tag]：可选标签，用于区分同类型多实例。 / Optional tag.
  /// - [permanent]：是否常驻保护；未传时对 [WireService] 自动为 `true`。 /
  ///   Optional permanent flag; defaults to `true` for [WireService].
  /// - [force]：是否强制替换当前栈顶作用域的已有条目并销毁旧实例。 / Whether
  ///   to forcibly replace and dispose an existing entry in the top scope.
  /// - [dispose]：可选自定义释放回调（支持非 `WireDisposable` 对象）。 /
  ///   Optional custom disposal callback.
  T put<T>(
    T instance, {
    String? tag,
    bool? permanent,
    bool force = false,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    _assertNotDynamic<T>('put');
    final WireKey key = WireKey(T, tag);
    final WireScopeLayer topScope = _scopes.last;
    final WireEntry<Object?>? existing = topScope.entries[key];
    final bool effectivePermanent = permanent ?? (instance is WireService);

    if (existing != null && existing.hasInstance) {
      final T existingInstance = existing.instance as T;
      if (identical(existingInstance, instance)) {
        WireLogger.verbose(
          WireLogCategory.di,
          'put() ignored because the exact same instance is already registered.',
          type: T,
          tag: tag,
        );
        return existingInstance;
      }

      if (!force) {
        WireLogger.warning(
          WireLogCategory.di,
          'Already registered. Returning existing instance; pass `force: true` to replace and dispose the old instance.',
          type: T,
          tag: tag,
        );
        return existingInstance;
      }
    }

    if (instance is WireAsyncInitMixin) {
      WireLogger.warning(
        WireLogCategory.di,
        'Instance mixes in WireAsyncInitMixin; use putAsync() or lazyPutAsync() so onInitAsync() is executed.',
        type: T,
        tag: tag,
      );
    }

    if (force) {
      _cancelPendingTask(topScope, key);
    }

    final WireEntry<Object?>? previousEntry = existing;
    final WireEntry<Object?> newEntry = WireEntry<Object?>(
      kind: WireEntryKind.singleton,
      registrationOrder: ++_orderCounter,
      hasInstance: true,
      instance: instance,
      explicitPermanent: permanent,
      permanent: effectivePermanent,
      fenix: false,
      disposeCallback: _wrapDispose<T>(dispose),
    );
    topScope.entries[key] = newEntry;

    try {
      _initializeLifecycleSync(instance);
    } catch (_) {
      // 回滚容器状态：恢复旧条目（不销毁旧实例）或移除新键，并清理半初始化对象。
      if (previousEntry != null) {
        topScope.entries[key] = previousEntry;
      } else {
        topScope.entries.remove(key);
      }
      _cleanupFailedSyncInstance(instance, newEntry.disposeCallback, key);
      rethrow;
    }

    if (force && previousEntry != null) {
      WireLogger.info(
        WireLogCategory.di,
        'Forcibly replaced existing entry (permanent=$effectivePermanent).',
        type: T,
        tag: tag,
      );
      _notifyReplacementListeners(key);
      if (previousEntry.hasInstance) {
        _safeCloseReplacedEntry(previousEntry, key);
      }
    } else if (effectivePermanent) {
      WireLogger.info(
        WireLogCategory.di,
        'Registered permanent instance.',
        type: T,
        tag: tag,
      );
    } else {
      WireLogger.debug(
        WireLogCategory.di,
        'Registered instance.',
        type: T,
        tag: tag,
      );
    }

    return instance;
  }

  /// 若当前容器任意可见作用域已存在类型为 [T] 的活跃实例则直接复用（不调用 [builder]）；
  /// 否则调用 [builder] 构造并注册到当前栈顶作用域。
  ///
  /// Returns the existing active instance of type [T] without calling
  /// [builder] if already instantiated; otherwise calls [builder] and
  /// registers the new instance into the current top scope.
  ///
  /// - [builder]：仅在未存在活跃实例时调用的构造函数。 / Factory called only
  ///   when no active instance exists.
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [permanent]：是否常驻保护。 / Optional permanent flag.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  T putIfAbsent<T>(
    T Function() builder, {
    String? tag,
    bool? permanent,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    _assertNotDynamic<T>('putIfAbsent');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? existing = _lookupEntry(key);
    if (existing != null && existing.hasInstance) {
      WireLogger.verbose(
        WireLogCategory.di,
        'putIfAbsent() reused existing active instance without invoking builder.',
        type: T,
        tag: tag,
      );
      return existing.instance as T;
    }

    late final T created;
    _pushSyncResolving(key);
    try {
      created = builder();
    } finally {
      _syncResolvingStack.removeLast();
    }

    final T active = put<T>(
      created,
      tag: tag,
      permanent: permanent,
      dispose: dispose,
    );
    if (!identical(active, created)) {
      _cleanupFailedSyncInstance(created, _wrapDispose<T>(dispose), key);
    }
    return active;
  }

  /// 注册一个同步懒加载依赖工厂，仅在首次调用 [find] 时才实例化。
  ///
  /// Registers a synchronous lazy factory instantiated on the first [find].
  ///
  /// - [builder]：同步工厂函数。 / Synchronous builder callback.
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [fenix]：若为 `true`，普通 `delete` 后保留工厂并在下次 `find` 重建。 /
  ///   If `true`, retains the builder after non-forced deletion.
  /// - [permanent]：显式指定常驻保护；传入 `false` 时即使构建出 [WireService]
  ///   也不会被自动改为 `true`。 / Explicit permanent flag; `false` is respected
  ///   even for [WireService].
  /// - [force]：是否强制替换当前栈顶作用域已有条目（并安全释放旧活跃实例）。 /
  ///   Whether to forcibly replace an existing entry in the top scope.
  /// - [env]：可选允许注册的环境集合；环境不匹配时跳过注册。 / Optional set of
  ///   allowed environments.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  void lazyPut<T>(
    T Function() builder, {
    String? tag,
    bool fenix = false,
    bool? permanent,
    bool force = false,
    Set<String>? env,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    _assertNotDynamic<T>('lazyPut');
    if (!_matchesEnv(env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'lazyPut() skipped due to environment mismatch (env=$env, current=$_environment).',
        type: T,
        tag: tag,
      );
      return;
    }

    final WireKey key = WireKey(T, tag);
    final WireScopeLayer topScope = _scopes.last;
    final WireEntry<Object?>? existing = topScope.entries[key];
    if (!force && existing != null && existing.hasInstance) {
      WireLogger.warning(
        WireLogCategory.di,
        'lazyPut() ignored because an active instance is already registered. Pass `force: true` to replace.',
        type: T,
        tag: tag,
      );
      return;
    }

    if (force) {
      _cancelPendingTask(topScope, key);
    }

    final bool effectivePermanent = permanent ?? (<T>[] is List<WireService>);
    topScope.entries[key] = WireEntry<Object?>(
      kind: WireEntryKind.lazySingleton,
      registrationOrder: ++_orderCounter,
      hasInstance: false,
      builder: () => builder(),
      explicitPermanent: permanent,
      permanent: effectivePermanent,
      fenix: fenix,
      disposeCallback: _wrapDispose<T>(dispose),
    );
    WireLogger.debug(
      WireLogCategory.di,
      'Registered lazy factory (fenix=$fenix, permanent=$effectivePermanent, force=$force).',
      type: T,
      tag: tag,
    );

    if (force && existing != null) {
      _notifyReplacementListeners(key);
      if (existing.hasInstance) {
        _safeCloseReplacedEntry(existing, key);
      }
    }
  }

  /// 注册一个无参瞬态工厂：每次 [find] / [tryFind] 均构造全新实例且不缓存到容器。
  ///
  /// Registers a parameterless transient factory: each [find] / [tryFind]
  /// creates a fresh instance without caching it in the container.
  ///
  /// 若构造结果实现 [WireDisposable]，容器会自动触发其 `onInit()`（及按需 `onReady()`）。
  ///
  /// - [builder]：实例构造函数。 / Factory builder callback.
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [env]：可选允许注册的环境集合。 / Optional allowed environments.
  /// - [force]：是否强制替换当前栈顶作用域的已有条目。 / Whether to forcibly
  ///   replace an existing entry in the top scope.
  void factory<T>(
    T Function() builder, {
    String? tag,
    Set<String>? env,
    bool force = false,
  }) {
    _assertNotDynamic<T>('factory');
    if (!_matchesEnv(env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'factory() skipped due to environment mismatch (env=$env, current=$_environment).',
        type: T,
        tag: tag,
      );
      return;
    }

    final WireKey key = WireKey(T, tag);
    final WireScopeLayer topScope = _scopes.last;
    final WireEntry<Object?>? existing = topScope.entries[key];
    if (!force && existing != null) {
      WireLogger.warning(
        WireLogCategory.di,
        'factory() ignored because key is already registered. Pass `force: true` to replace.',
        type: T,
        tag: tag,
      );
      return;
    }

    if (force) {
      _cancelPendingTask(topScope, key);
    }

    topScope.entries[key] = WireEntry<Object?>(
      kind: WireEntryKind.factory,
      registrationOrder: ++_orderCounter,
      hasInstance: false,
      builder: () => builder(),
      explicitPermanent: false,
      permanent: false,
      fenix: false,
    );
    WireLogger.debug(
      WireLogCategory.di,
      'Registered transient factory (force=$force).',
      type: T,
      tag: tag,
    );

    if (force && existing != null) {
      _notifyReplacementListeners(key);
      if (existing.hasInstance) {
        _safeCloseReplacedEntry(existing, key);
      }
    }
  }

  /// 注册一个编译期强类型双参瞬态工厂，配合 [findParam] / [tryFindParam] 使用。
  ///
  /// Registers a strongly-typed two-parameter transient factory resolved via
  /// [findParam] or [tryFindParam].
  ///
  /// - [builder]：接收 [P1] 与 [P2] 的构造函数。 / Builder accepting [P1] & [P2].
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [env]：可选允许注册的环境集合。 / Optional allowed environments.
  /// - [force]：是否强制替换已有条目。 / Whether to forcibly replace an existing
  ///   entry.
  void factoryParam<T, P1, P2>(
    T Function(P1 param1, P2 param2) builder, {
    String? tag,
    Set<String>? env,
    bool force = false,
  }) {
    _assertNotDynamic<T>('factoryParam');
    if (!_matchesEnv(env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'factoryParam() skipped due to environment mismatch (env=$env, current=$_environment).',
        type: T,
        tag: tag,
      );
      return;
    }

    final WireKey key = WireKey(T, tag);
    final WireScopeLayer topScope = _scopes.last;
    final WireEntry<Object?>? existing = topScope.entries[key];
    if (!force && existing != null) {
      WireLogger.warning(
        WireLogCategory.di,
        'factoryParam() ignored because key is already registered. Pass `force: true` to replace.',
        type: T,
        tag: tag,
      );
      return;
    }

    if (force) {
      _cancelPendingTask(topScope, key);
    }

    topScope.entries[key] = WireEntry<Object?>(
      kind: WireEntryKind.factoryParam,
      registrationOrder: ++_orderCounter,
      hasInstance: false,
      paramBuilder: (Object? p1, Object? p2) => builder(p1 as P1, p2 as P2),
      paramArity: 2,
      param1Type: P1,
      param2Type: P2,
      acceptsParam1: (Object? v) => v is P1,
      acceptsParam2: (Object? v) => v is P2,
      explicitPermanent: false,
      permanent: false,
      fenix: false,
    );
    WireLogger.debug(
      WireLogCategory.di,
      'Registered 2-param factory<$T, $P1, $P2> (force=$force).',
      type: T,
      tag: tag,
    );

    if (force && existing != null) {
      _notifyReplacementListeners(key);
      if (existing.hasInstance) {
        _safeCloseReplacedEntry(existing, key);
      }
    }
  }

  /// 注册一个编译期强类型单参瞬态工厂（支持 Dart 3 Record 传多参），配合
  /// [findParam1] / [tryFindParam1] 使用。
  ///
  /// Registers a strongly-typed single-parameter transient factory (also ideal
  /// for passing multiple named fields via a Dart 3 Record), resolved via
  /// [findParam1] or [tryFindParam1].
  ///
  /// - [builder]：接收单参 [P] 的构造函数。 / Builder accepting [P].
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [env]：可选允许注册的环境集合。 / Optional allowed environments.
  /// - [force]：是否强制替换已有条目。 / Whether to forcibly replace an existing
  ///   entry.
  void factoryParam1<T, P>(
    T Function(P param) builder, {
    String? tag,
    Set<String>? env,
    bool force = false,
  }) {
    _assertNotDynamic<T>('factoryParam1');
    if (!_matchesEnv(env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'factoryParam1() skipped due to environment mismatch (env=$env, current=$_environment).',
        type: T,
        tag: tag,
      );
      return;
    }

    final WireKey key = WireKey(T, tag);
    final WireScopeLayer topScope = _scopes.last;
    final WireEntry<Object?>? existing = topScope.entries[key];
    if (!force && existing != null) {
      WireLogger.warning(
        WireLogCategory.di,
        'factoryParam1() ignored because key is already registered. Pass `force: true` to replace.',
        type: T,
        tag: tag,
      );
      return;
    }

    if (force) {
      _cancelPendingTask(topScope, key);
    }

    topScope.entries[key] = WireEntry<Object?>(
      kind: WireEntryKind.factoryParam,
      registrationOrder: ++_orderCounter,
      hasInstance: false,
      paramBuilder: (Object? p1, Object? _) => builder(p1 as P),
      paramArity: 1,
      param1Type: P,
      acceptsParam1: (Object? v) => v is P,
      explicitPermanent: false,
      permanent: false,
      fenix: false,
    );
    WireLogger.debug(
      WireLogCategory.di,
      'Registered 1-param factory<$T, $P> (force=$force).',
      type: T,
      tag: tag,
    );

    if (force && existing != null) {
      _notifyReplacementListeners(key);
      if (existing.hasInstance) {
        _safeCloseReplacedEntry(existing, key);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // 同步查找 / Synchronous Lookup
  // ---------------------------------------------------------------------------

  /// 自栈顶向下查找并返回类型为 [T] 的依赖实例。
  ///
  /// Resolves and returns the dependency of type [T] from the top-most
  /// matching scope.
  ///
  /// 若目标条目尚未实例化（`lazyPut`）或为瞬态工厂（`factory`），将在本次调用中
  /// 同步构造并带循环依赖检测与 `onInit()` 异常回滚保护；未注册时记录错误日志并抛出
  /// [WireNotFoundException]。
  ///
  /// - [tag]：可选实例标签。 / Optional tag matching the registered dependency.
  T find<T>({String? tag}) {
    _assertNotDynamic<T>('find');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    if (entry == null) {
      final WireNotFoundException exception = WireNotFoundException(
        type: T,
        tag: tag,
      );
      WireLogger.error(
        WireLogCategory.di,
        'Lookup failed: dependency not registered.',
        type: T,
        tag: tag,
        error: exception,
      );
      throw exception;
    }

    return _resolveSyncEntry<T>(entry, key);
  }

  /// 安全查找类型为 [T] 的依赖实例；未注册时返回 `null`，不抛异常且不输出 `ERROR` 日志。
  ///
  /// Safely resolves the dependency of type [T], returning `null` if not
  /// registered without throwing or logging an `ERROR`.
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  T? tryFind<T>({String? tag}) {
    _assertNotDynamic<T>('tryFind');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    if (entry == null) {
      return null;
    }
    if (entry.kind == WireEntryKind.lazyAsyncSingleton && !entry.hasInstance) {
      return null;
    }
    if (entry.kind == WireEntryKind.factoryParam) {
      return null;
    }
    return _resolveSyncEntry<T>(entry, key);
  }

  /// 调用已通过 [factoryParam] 注册的双参瞬态工厂并构造新实例。
  ///
  /// Invokes a 2-parameter transient factory registered via [factoryParam].
  ///
  /// - [param1]：第一个参数。 / First argument.
  /// - [param2]：第二个参数。 / Second argument.
  /// - [tag]：可选实例标签。 / Optional tag.
  T findParam<T, P1, P2>(P1 param1, P2 param2, {String? tag}) {
    _assertNotDynamic<T>('findParam');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    if (entry == null) {
      final WireNotFoundException exception = WireNotFoundException(
        type: T,
        tag: tag,
      );
      WireLogger.error(
        WireLogCategory.di,
        'findParam() failed: factory not registered.',
        type: T,
        tag: tag,
        error: exception,
      );
      throw exception;
    }
    return _invokeParamFactory<T, P1, P2>(
      entry,
      key,
      param1,
      param2,
      expectedArity: 2,
    );
  }

  /// 安全调用双参瞬态工厂；未注册时返回 `null`。
  ///
  /// Safely invokes a 2-parameter transient factory, returning `null` if not
  /// registered.
  ///
  /// - [param1]：第一个参数。 / First argument.
  /// - [param2]：第二个参数。 / Second argument.
  /// - [tag]：可选实例标签。 / Optional tag.
  T? tryFindParam<T, P1, P2>(P1 param1, P2 param2, {String? tag}) {
    _assertNotDynamic<T>('tryFindParam');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    if (entry == null ||
        entry.kind != WireEntryKind.factoryParam ||
        entry.paramArity != 2) {
      return null;
    }
    return _invokeParamFactory<T, P1, P2>(
      entry,
      key,
      param1,
      param2,
      expectedArity: 2,
    );
  }

  /// 调用已通过 [factoryParam1] 注册的单参瞬态工厂并构造新实例。
  ///
  /// Invokes a single-parameter transient factory registered via [factoryParam1].
  ///
  /// - [param]：工厂参数。 / Factory argument.
  /// - [tag]：可选实例标签。 / Optional tag.
  T findParam1<T, P>(P param, {String? tag}) {
    _assertNotDynamic<T>('findParam1');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    if (entry == null) {
      final WireNotFoundException exception = WireNotFoundException(
        type: T,
        tag: tag,
      );
      WireLogger.error(
        WireLogCategory.di,
        'findParam1() failed: factory not registered.',
        type: T,
        tag: tag,
        error: exception,
      );
      throw exception;
    }
    return _invokeParamFactory<T, P, void>(
      entry,
      key,
      param,
      null,
      expectedArity: 1,
    );
  }

  /// 安全调用单参瞬态工厂；未注册时返回 `null`。
  ///
  /// Safely invokes a single-parameter transient factory, returning `null` if
  /// not registered.
  ///
  /// - [param]：工厂参数。 / Factory argument.
  /// - [tag]：可选实例标签。 / Optional tag.
  T? tryFindParam1<T, P>(P param, {String? tag}) {
    _assertNotDynamic<T>('tryFindParam1');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    if (entry == null ||
        entry.kind != WireEntryKind.factoryParam ||
        entry.paramArity != 1) {
      return null;
    }
    return _invokeParamFactory<T, P, void>(
      entry,
      key,
      param,
      null,
      expectedArity: 1,
    );
  }

  // ---------------------------------------------------------------------------
  // 异步注册与依赖编排 / Async Registration & Orchestration
  // ---------------------------------------------------------------------------

  /// 异步构造并注册一个类型为 [T] 的实例到当前栈顶作用域。
  ///
  /// Asynchronously constructs and registers an instance of type [T] into the
  /// current top scope.
  ///
  /// 严格执行顺序：`dependsOn` 就绪等待 -> `builder()` -> `onInit()` ->
  /// `await onInitAsync()`（若混入 [WireAsyncInitMixin]）-> `onReady()`（若混入
  /// [WireReadyMixin]）-> 原子发布进容器。
  ///
  /// 具备并发去重、循环依赖检测、失败回滚及竞态取消保护：若执行期间发生 `reset`、
  /// `delete`、`popScope` 或新的 `force: true` 注册，旧任务将被取消且其孤儿实例会被安全释放。
  ///
  /// - [builder]：异步构造函数。 / Async builder callback.
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [permanent]：是否常驻保护；未传时对 [WireService] 自动为 `true`。 /
  ///   Optional permanent flag.
  /// - [force]：是否强制取消旧任务并替换已有实例。 / Whether to forcibly
  ///   replace an existing entry or in-flight task.
  /// - [dependsOn]：执行 [builder] 前需等待就绪的前置依赖类型列表。 /
  ///   Prerequisite dependency types to await before invoking [builder].
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  Future<T> putAsync<T>(
    Future<T> Function() builder, {
    String? tag,
    bool? permanent,
    bool force = false,
    List<Type>? dependsOn,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    _assertNotDynamic<T>('putAsync');
    final WireKey key = WireKey(T, tag);
    final WireScopeLayer topScope = _scopes.last;
    final WireEntry<Object?>? existing = topScope.entries[key];

    if (!force && existing != null && existing.hasInstance) {
      WireLogger.warning(
        WireLogCategory.di,
        'putAsync() skipped because instance is already registered; returning existing instance.',
        type: T,
        tag: tag,
      );
      return Future<T>.value(existing.instance as T);
    }

    final WirePendingTask? existingPending = topScope.pendingAsync[key];
    if (!force && existingPending != null && !existingPending.cancelled) {
      _checkAsyncCycle(key);
      WireLogger.debug(
        WireLogCategory.di,
        'Reusing in-flight putAsync() task.',
        type: T,
        tag: tag,
      );
      return _awaitPendingWithDeadlockCheck<Object?>(
        key,
        existingPending.future,
      ).then((Object? value) => value as T);
    }

    if (force) {
      _cancelPendingTask(topScope, key);
    }

    WireLogger.debug(
      WireLogCategory.di,
      'Starting putAsync() initialization (force=$force).',
      type: T,
      tag: tag,
    );

    _checkAsyncCycle(key);
    final WirePendingTask task = WirePendingTask(
      key: key,
      permanent: permanent ?? (<T>[] is List<WireService>),
      scopeName: topScope.name,
    );
    final FutureOr<void> Function(Object? instance)? wrappedDispose =
        _wrapDispose<T>(dispose);
    topScope.pendingAsync[key] = task;

    final Future<T> taskFuture = _runInAsyncResolvingZone<T>(key, () async {
      T? created;
      bool hasCreated = false;
      bool initCalled = false;

      try {
        if (dependsOn != null && dependsOn.isNotEmpty) {
          await _waitForDependencies(dependsOn);
        }
        _ensureTaskActive(task, topScope);

        final T built = await builder();
        created = built;
        hasCreated = true;
        _ensureTaskActive(task, topScope);

        if (built is WireDisposable) {
          built.internalInit();
          initCalled = true;
        }
        if (built is WireAsyncInitMixin) {
          await built.internalInitAsync();
        }
        _ensureTaskActive(task, topScope);

        final bool effectivePermanent = permanent ?? (built is WireService);
        final WireEntry<Object?>? previousEntry = topScope.entries[key];
        if (!force && previousEntry != null && previousEntry.hasInstance) {
          // 并发期间已有同步 put 写入，安全清理当前孤儿实例并返回已有实例。
          await _cleanupOrphanAsync(
            built,
            initCalled: initCalled,
            disposeCallback: wrappedDispose,
            key: key,
          );
          return previousEntry.instance as T;
        }

        final WireEntry<Object?> newEntry = WireEntry<Object?>(
          kind: WireEntryKind.asyncSingleton,
          registrationOrder: ++_orderCounter,
          hasInstance: true,
          instance: built,
          explicitPermanent: permanent,
          permanent: effectivePermanent,
          fenix: false,
          dependsOn: dependsOn,
          disposeCallback: wrappedDispose,
        );
        topScope.entries[key] = newEntry;

        if (built is WireReadyMixin) {
          built.internalReady();
        }

        if (force && previousEntry != null) {
          WireLogger.info(
            WireLogCategory.di,
            'putAsync() forcibly replaced existing entry (permanent=$effectivePermanent).',
            type: T,
            tag: tag,
          );
          _notifyReplacementListeners(key);
          if (previousEntry.hasInstance) {
            _safeCloseReplacedEntry(previousEntry, key);
          }
        } else {
          WireLogger.debug(
            WireLogCategory.di,
            'putAsync() registered instance (permanent=$effectivePermanent).',
            type: T,
            tag: tag,
          );
        }

        return built;
      } catch (error, stackTrace) {
        if (hasCreated) {
          await _cleanupOrphanAsync(
            created,
            initCalled: initCalled,
            disposeCallback: wrappedDispose,
            key: key,
          );
        }
        if (error is! WireCircularDependencyException) {
          WireLogger.error(
            WireLogCategory.di,
            'putAsync() failed.',
            type: T,
            tag: tag,
            error: error,
            stackTrace: stackTrace,
          );
        }
        rethrow;
      } finally {
        if (identical(topScope.pendingAsync[key], task)) {
          topScope.pendingAsync.remove(key);
        }
      }
    });

    task.future = taskFuture;
    return taskFuture;
  }

  /// 注册一个异步懒加载依赖工厂，仅在首次调用 [findAsync] 或 [isReady] 时才异步构造。
  ///
  /// Registers an asynchronous lazy factory instantiated on the first
  /// [findAsync] or [isReady] call.
  ///
  /// - [builder]：异步工厂函数。 / Async builder callback.
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [fenix]：销毁后下次 [findAsync] 是否自动重建。 / Whether to retain the
  ///   builder after non-forced deletion.
  /// - [permanent]：是否常驻保护。 / Optional explicit permanent flag.
  /// - [force]：是否强制替换已有条目并取消进行中任务。 / Whether to forcibly
  ///   replace an existing entry.
  /// - [env]：可选允许注册的环境集合。 / Optional allowed environments.
  /// - [dependsOn]：构造前自动等待就绪的前置依赖类型列表。 / Prerequisite
  ///   dependency types awaited before construction.
  /// - [dispose]：可选自定义释放回调。 / Optional custom disposal callback.
  void lazyPutAsync<T>(
    Future<T> Function() builder, {
    String? tag,
    bool fenix = false,
    bool? permanent,
    bool force = false,
    Set<String>? env,
    List<Type>? dependsOn,
    FutureOr<void> Function(T instance)? dispose,
  }) {
    _assertNotDynamic<T>('lazyPutAsync');
    if (!_matchesEnv(env)) {
      WireLogger.verbose(
        WireLogCategory.di,
        'lazyPutAsync() skipped due to environment mismatch (env=$env, current=$_environment).',
        type: T,
        tag: tag,
      );
      return;
    }

    final WireKey key = WireKey(T, tag);
    final WireScopeLayer topScope = _scopes.last;
    final WireEntry<Object?>? existing = topScope.entries[key];
    if (!force && existing != null && existing.hasInstance) {
      WireLogger.warning(
        WireLogCategory.di,
        'lazyPutAsync() ignored because an active instance is already registered. Pass `force: true` to replace.',
        type: T,
        tag: tag,
      );
      return;
    }

    if (force) {
      _cancelPendingTask(topScope, key);
    }

    final bool effectivePermanent = permanent ?? (<T>[] is List<WireService>);
    topScope.entries[key] = WireEntry<Object?>(
      kind: WireEntryKind.lazyAsyncSingleton,
      registrationOrder: ++_orderCounter,
      hasInstance: false,
      asyncBuilder: () => builder(),
      explicitPermanent: permanent,
      permanent: effectivePermanent,
      fenix: fenix,
      dependsOn: dependsOn,
      disposeCallback: _wrapDispose<T>(dispose),
    );
    WireLogger.debug(
      WireLogCategory.di,
      'Registered lazy async factory (fenix=$fenix, permanent=$effectivePermanent, force=$force).',
      type: T,
      tag: tag,
    );

    if (force && existing != null) {
      _notifyReplacementListeners(key);
      if (existing.hasInstance) {
        _safeCloseReplacedEntry(existing, key);
      }
    }
  }

  /// 异步解析类型为 [T] 的依赖实例，统一支持同步单例、同步懒加载、进行中 `putAsync`
  /// 以及触发并缓存 `lazyPutAsync`。
  ///
  /// Asynchronously resolves a dependency of type [T], supporting sync
  /// singletons, sync lazy factories, in-flight `putAsync` tasks, and
  /// `lazyPutAsync` factories with concurrent deduplication and cycle checks.
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  Future<T> findAsync<T>({String? tag}) {
    _assertNotDynamic<T>('findAsync');
    final WireKey key = WireKey(T, tag);
    return _resolveAsyncByKey(key).then((Object? value) => value as T);
  }

  /// 等待指定类型为 [T] 的依赖就绪（若为未启动的 `lazyPutAsync` 会自动触发初始化）。
  ///
  /// Waits until the dependency of type [T] is ready (triggering `lazyPutAsync`
  /// if not yet started). Throws [TimeoutException] if [timeout] elapses.
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [timeout]：可选超时时间。 / Optional timeout duration.
  Future<void> isReady<T>({String? tag, Duration? timeout}) {
    _assertNotDynamic<T>('isReady');
    final WireKey key = WireKey(T, tag);
    return _isReadyByKey(key, timeout: timeout);
  }

  /// 并发等待当前容器中所有正在进行中的异步注册任务全部就绪（含级联触发的新任务）。
  ///
  /// Waits for all in-flight asynchronous registration tasks across all scopes
  /// to complete, including cascading tasks spawned while waiting.
  ///
  /// - [timeout]：可选总超时时间，超时抛出 [TimeoutException]。 / Optional
  ///   timeout throwing [TimeoutException].
  Future<void> allReady({Duration? timeout}) {
    Future<void> waitLoop() async {
      while (true) {
        final List<WirePendingTask> tasks = <WirePendingTask>[];
        for (final WireScopeLayer layer in _scopes) {
          for (final WirePendingTask task in layer.pendingAsync.values) {
            if (!task.cancelled) {
              tasks.add(task);
            }
          }
        }
        if (tasks.isEmpty) {
          break;
        }
        await Future.wait<void>(
          tasks.map((WirePendingTask task) async {
            try {
              await task.future;
            } catch (_) {
              if (!task.cancelled) {
                rethrow;
              }
            }
          }),
        );
      }
    }

    final Future<void> work = waitLoop();
    if (timeout != null) {
      return work.timeout(timeout);
    }
    return work;
  }

  // ---------------------------------------------------------------------------
  // 销毁与重置 / Deletion & Reset
  // ---------------------------------------------------------------------------

  /// 同步销毁并移除类型为 [T] 的依赖（自栈顶向下匹配首个存在该键的作用域）。
  ///
  /// Synchronously deletes and disposes the dependency of type [T] from the
  /// top-most scope containing it.
  ///
  /// - 对未实例化的 `fenix: true` 条目调用 `delete(force: false)` 返回 `false`。
  /// - 对进行中的异步任务调用 `delete` 会立即取消该任务（非常驻任务或 `force: true`）。
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [force]：是否强制删除 `permanent` 条目并彻底移除 `fenix` 工厂。 /
  ///   Whether to bypass `permanent` protection and remove `fenix` factories.
  bool delete<T>({String? tag, bool force = false}) {
    _assertNotDynamic<T>('delete');
    final WireKey key = WireKey(T, tag);
    final WireScopeLayer? layer = _findScopeContainingKey(key);
    if (layer == null) {
      WireLogger.verbose(
        WireLogCategory.di,
        'delete() skipped: dependency not registered.',
        type: T,
        tag: tag,
      );
      return false;
    }

    final WirePendingTask? pending = layer.pendingAsync[key];
    final WireEntry<Object?>? entry = layer.entries[key];

    if (entry == null && pending != null) {
      if (pending.permanent && !force) {
        WireLogger.warning(
          WireLogCategory.di,
          'delete() blocked because pending async task is permanent. Pass `force: true` to cancel.',
          type: T,
          tag: tag,
        );
        return false;
      }
      _cancelPendingTask(layer, key);
      return true;
    }

    if (entry == null) {
      return false;
    }

    if (entry.permanent && !force) {
      WireLogger.warning(
        WireLogCategory.di,
        'delete() blocked because instance is permanent. Pass `force: true` to dispose.',
        type: T,
        tag: tag,
      );
      return false;
    }

    if (entry.fenix && !force && !entry.hasInstance) {
      if (pending != null) {
        _cancelPendingTask(layer, key);
        return true;
      }
      WireLogger.verbose(
        WireLogCategory.di,
        'delete() skipped: fenix factory has no active instance. Pass `force: true` to remove factory.',
        type: T,
        tag: tag,
      );
      return false;
    }

    if (pending != null) {
      _cancelPendingTask(layer, key);
    }

    final bool hadInstance = entry.hasInstance;
    final Object? instance = entry.instance;
    final FutureOr<void> Function(Object? instance)? disposeCallback =
        entry.disposeCallback;

    if (entry.fenix && !force) {
      entry.clearInstance();
      entry.widgetRefCount = 0;
      WireLogger.info(
        WireLogCategory.di,
        'Disposed fenix instance while retaining factory for recreation.',
        type: T,
        tag: tag,
      );
    } else {
      layer.entries.remove(key);
      WireLogger.debug(
        WireLogCategory.di,
        'Deleted dependency (force=$force).',
        type: T,
        tag: tag,
      );
    }

    if (hadInstance) {
      _disposeInstanceSync(instance, disposeCallback, key);
    }
    return true;
  }

  /// 异步销毁并移除类型为 [T] 的依赖，完整等待 `autoDisposeAsync` 与自定义异步 `dispose`。
  ///
  /// Asynchronously deletes and disposes the dependency of type [T], awaiting
  /// all `autoDisposeAsync` and custom async `dispose` callbacks.
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  /// - [force]：是否强制删除 `permanent` 条目并彻底移除 `fenix` 工厂。 /
  ///   Whether to bypass `permanent` protection and remove `fenix` factories.
  Future<bool> deleteAsync<T>({String? tag, bool force = false}) async {
    _assertNotDynamic<T>('deleteAsync');
    final WireKey key = WireKey(T, tag);
    final WireScopeLayer? layer = _findScopeContainingKey(key);
    if (layer == null) {
      WireLogger.verbose(
        WireLogCategory.di,
        'deleteAsync() skipped: dependency not registered.',
        type: T,
        tag: tag,
      );
      return false;
    }

    final WirePendingTask? pending = layer.pendingAsync[key];
    final WireEntry<Object?>? entry = layer.entries[key];

    if (entry == null && pending != null) {
      if (pending.permanent && !force) {
        WireLogger.warning(
          WireLogCategory.di,
          'deleteAsync() blocked because pending async task is permanent. Pass `force: true` to cancel.',
          type: T,
          tag: tag,
        );
        return false;
      }
      _cancelPendingTask(layer, key);
      return true;
    }

    if (entry == null) {
      return false;
    }

    if (entry.permanent && !force) {
      WireLogger.warning(
        WireLogCategory.di,
        'deleteAsync() blocked because instance is permanent. Pass `force: true` to dispose.',
        type: T,
        tag: tag,
      );
      return false;
    }

    if (entry.fenix && !force && !entry.hasInstance) {
      if (pending != null) {
        _cancelPendingTask(layer, key);
        return true;
      }
      WireLogger.verbose(
        WireLogCategory.di,
        'deleteAsync() skipped: fenix factory has no active instance. Pass `force: true` to remove factory.',
        type: T,
        tag: tag,
      );
      return false;
    }

    if (pending != null) {
      _cancelPendingTask(layer, key);
    }

    final bool hadInstance = entry.hasInstance;
    final Object? instance = entry.instance;
    final FutureOr<void> Function(Object? instance)? disposeCallback =
        entry.disposeCallback;

    if (entry.fenix && !force) {
      entry.clearInstance();
      entry.widgetRefCount = 0;
      WireLogger.info(
        WireLogCategory.di,
        'Disposed fenix instance asynchronously while retaining factory.',
        type: T,
        tag: tag,
      );
    } else {
      layer.entries.remove(key);
      WireLogger.debug(
        WireLogCategory.di,
        'Deleted dependency asynchronously (force=$force).',
        type: T,
        tag: tag,
      );
    }

    if (hadInstance) {
      await _disposeInstanceAsync(instance, disposeCallback, key);
    }
    return true;
  }

  /// 同步清空容器中的依赖（按 LIFO 逆序销毁且逐项异常隔离）。
  ///
  /// Synchronously resets the container in LIFO order with per-entry exception
  /// isolation.
  ///
  /// - [clearPermanent]：为 `false`（默认）时保留常驻条目与进行中常驻异步任务；
  ///   为 `true` 时销毁包括常驻服务在内的全部依赖、取消全部异步任务并重置作用域栈至 `base`。
  ///   When `false` (default), preserves `permanent` entries and permanent
  ///   pending tasks; when `true`, disposes everything, cancels all pending
  ///   tasks, and collapses the scope stack back to `base`.
  void reset({bool clearPermanent = false}) {
    final List<({WireKey key, WireEntry<Object?> entry})> toDispose =
        _collectResetEntries(clearPermanent: clearPermanent);

    if (toDispose.isNotEmpty) {
      WireLogger.info(
        WireLogCategory.di,
        'Container reset removed ${toDispose.length} entry(ies) (clearPermanent=$clearPermanent).',
      );
    }

    _disposeEntriesSync(toDispose);
  }

  /// 异步清空容器中的依赖（按 LIFO 逆序完整等待异步清理且逐项异常隔离）。
  ///
  /// Asynchronously resets the container in LIFO order, awaiting all
  /// `autoDisposeAsync` and custom async `dispose` callbacks with per-entry
  /// exception isolation.
  ///
  /// - [clearPermanent]：是否连同常驻服务与全部作用域一并清空。 / Whether to
  ///   clear permanent entries and collapse all pushed scopes.
  Future<void> resetAsync({bool clearPermanent = false}) async {
    final List<({WireKey key, WireEntry<Object?> entry})> toDispose =
        _collectResetEntries(clearPermanent: clearPermanent);

    if (toDispose.isNotEmpty) {
      WireLogger.info(
        WireLogCategory.di,
        'Container resetAsync removed ${toDispose.length} entry(ies) (clearPermanent=$clearPermanent).',
      );
    }

    await _disposeEntriesAsync(toDispose);
  }

  // ---------------------------------------------------------------------------
  // 状态查询 / Status Queries
  // ---------------------------------------------------------------------------

  /// 检查类型为 [T]（及可选 [tag]）的依赖是否已在任意作用域注册（含懒工厂与瞬态工厂）。
  ///
  /// Returns `true` if a dependency of type [T] (and optional [tag]) is
  /// registered in any active scope (singleton, lazy, or factory).
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  bool isRegistered<T>({String? tag}) {
    _assertNotDynamic<T>('isRegistered');
    final WireKey key = WireKey(T, tag);
    return _lookupEntry(key) != null;
  }

  /// 检查类型为 [T]（及可选 [tag]）的依赖是否已通过懒工厂预备但尚未实例化。
  ///
  /// Returns `true` if a dependency of type [T] is registered via `lazyPut` or
  /// `lazyPutAsync` and has not yet been instantiated.
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  bool isPrepared<T>({String? tag}) {
    _assertNotDynamic<T>('isPrepared');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    return entry != null &&
        !entry.hasInstance &&
        (entry.kind == WireEntryKind.lazySingleton ||
            entry.kind == WireEntryKind.lazyAsyncSingleton);
  }

  /// 检查类型为 [T]（及可选 [tag]）的依赖是否已存在构造完成的活跃实例。
  ///
  /// Returns `true` only when an active instantiated object of type [T] is
  /// currently stored in the container (returns `false` for uninstantiated
  /// lazy factories and transient factories).
  ///
  /// - [tag]：可选实例标签。 / Optional tag.
  bool isInstantiated<T>({String? tag}) {
    _assertNotDynamic<T>('isInstantiated');
    final WireKey key = WireKey(T, tag);
    final WireEntry<Object?>? entry = _lookupEntry(key);
    return entry != null && entry.hasInstance;
  }

  // ---------------------------------------------------------------------------
  // 调试自检与可观测性 / Diagnostics & Observability
  // ---------------------------------------------------------------------------

  /// 返回当前容器全部作用域中所有已注册条目的不可变快照列表（不触发任何懒加载）。
  ///
  /// Returns an unmodifiable list of [WireEntrySnapshot]s across all scopes
  /// without triggering any lazy builders.
  List<WireEntrySnapshot> get registeredEntries {
    final List<WireEntrySnapshot> result = <WireEntrySnapshot>[];
    for (final WireScopeLayer layer in _scopes) {
      for (final MapEntry<WireKey, WireEntry<Object?>> pair
          in layer.entries.entries) {
        final WireKey key = pair.key;
        final WireEntry<Object?> entry = pair.value;
        result.add(
          WireEntrySnapshot(
            scopeName: layer.name,
            type: key.type,
            tag: key.tag,
            kind: entry.kind,
            isInstantiated: entry.hasInstance,
            permanent: entry.permanent,
            fenix: entry.fenix,
            widgetRefCount: entry.widgetRefCount,
          ),
        );
      }
    }
    return List<WireEntrySnapshot>.unmodifiable(result);
  }

  /// 生成结构化、易读的容器作用域栈与全部依赖状态文本，便于调试与泄漏排查。
  ///
  /// Produces a structured human-readable dump of the container environment,
  /// scope stack, registered entries, and in-flight async tasks.
  String debugDump() {
    final StringBuffer buffer = StringBuffer();
    int totalEntries = 0;
    int totalPending = 0;
    for (final WireScopeLayer layer in _scopes) {
      totalEntries += layer.entries.length;
      totalPending += layer.pendingAsync.length;
    }

    buffer.writeln(
      'WireContainer(env: ${_environment ?? 'none'}, '
      'scopes: ${_scopes.length}, entries: $totalEntries, '
      'pendingAsync: $totalPending)',
    );

    for (int i = _scopes.length - 1; i >= 0; i--) {
      final WireScopeLayer layer = _scopes[i];
      final String marker = i == _scopes.length - 1 ? ' (top)' : '';
      buffer.writeln(
        '  Scope "${layer.name}"$marker '
        '[entries=${layer.entries.length}, pendingAsync=${layer.pendingAsync.length}]',
      );
      for (final MapEntry<WireKey, WireEntry<Object?>> pair
          in layer.entries.entries) {
        final WireKey key = pair.key;
        final WireEntry<Object?> entry = pair.value;
        buffer.writeln(
          '    - $key | kind=${entry.kind.name} | '
          'instantiated=${entry.hasInstance} | permanent=${entry.permanent} | '
          'fenix=${entry.fenix} | widgetRefCount=${entry.widgetRefCount}',
        );
      }
      for (final WireKey pendingKey in layer.pendingAsync.keys) {
        buffer.writeln('    * [pendingAsync] $pendingKey');
      }
    }
    return buffer.toString().trimRight();
  }

  // ---------------------------------------------------------------------------
  // 内部视图层协作接口 / Internal Widget Collaboration Hooks
  // ---------------------------------------------------------------------------

  /// 无副作用地查看指定键的内部条目（绝不触发 `lazyPut` 或输出错误日志）。
  ///
  /// Side-effect-free lookup of the internal [WireEntry] (never triggers lazy
  /// instantiation or logs errors).
  @internal
  WireEntry<Object?>? peekEntry<T>({String? tag}) {
    final WireKey key = WireKey(T, tag);
    return _lookupEntry(key);
  }

  /// 无副作用地查看指定键的活跃实例；未实例化或未注册时返回 `null`。
  ///
  /// Side-effect-free lookup of an active instance, returning `null` if absent
  /// or not yet instantiated.
  @internal
  T? peekInstance<T>({String? tag}) {
    final WireEntry<Object?>? entry = peekEntry<T>(tag: tag);
    if (entry != null && entry.hasInstance) {
      return entry.instance as T;
    }
    return null;
  }

  /// 订阅指定键的 `force: true` 强替换通知，返回取消订阅函数。
  ///
  /// Subscribes to `force: true` replacement events for `(T, tag)` and returns
  /// an unsubscribe callback.
  @internal
  VoidCallback addReplacementListener<T>({
    String? tag,
    required VoidCallback listener,
  }) {
    final WireKey key = WireKey(T, tag);
    final Set<VoidCallback> listeners = _replacementListeners.putIfAbsent(
      key,
      () => <VoidCallback>{},
    );
    listeners.add(listener);
    return () {
      final Set<VoidCallback>? set = _replacementListeners[key];
      if (set == null) {
        return;
      }
      set.remove(listener);
      if (set.isEmpty) {
        _replacementListeners.remove(key);
      }
    };
  }

  /// 统一的视图控制器挂载绑定协议，支持引用计数防路由转场误删与避免无谓构造。
  ///
  /// Unified widget controller binding protocol supporting reference counting
  /// across overlapping route transitions and avoiding redundant construction.
  @internal
  ({T controller, bool ownsRef})
  bindWidgetController<T extends WireController>({
    String? tag,
    required T? Function() createCandidate,
    required bool alwaysCreates,
  }) {
    final WireEntry<Object?>? existing = peekEntry<T>(tag: tag);

    if (existing != null && existing.hasInstance) {
      final T existingInstance = existing.instance as T;
      if (existing.widgetRefCount == 0) {
        // 外部 Wire.put 注册的实例：直接附着，不构造候选对象，不接管销毁权。
        return (controller: existingInstance, ownsRef: false);
      }

      // 已有创建型视图托管（widgetRefCount > 0，例如路由转场重叠期或子视图附着）。
      if (alwaysCreates) {
        existing.widgetRefCount++;
        return (controller: existingInstance, ownsRef: true);
      }

      // 需调用 wire() 区分“创建型视图”与“附着型视图”。
      final T? candidate = createCandidate();
      if (candidate == null) {
        return (controller: existingInstance, ownsRef: false);
      }

      // 释放未注册候选对象在构造期已登记的内部 disposer，且不触发用户 onClose()。
      candidate.internalDisposeResourcesOnly();
      existing.widgetRefCount++;
      return (controller: existingInstance, ownsRef: true);
    }

    final T? created = createCandidate();
    if (created != null) {
      final T active = put<T>(created, tag: tag);
      final bool isOwner = identical(active, created);
      if (isOwner) {
        final WireEntry<Object?>? entry = peekEntry<T>(tag: tag);
        if (entry != null) {
          entry.widgetRefCount++;
        }
      }
      return (controller: active, ownsRef: isOwner);
    }

    final T found = find<T>(tag: tag);
    return (controller: found, ownsRef: false);
  }

  /// 统一的视图控制器卸载解绑协议（无副作用，绝不触发未实例化 `lazyPut`）。
  ///
  /// Unified widget controller unbinding protocol with zero side effects
  /// (never triggers uninstantiated `lazyPut` factories).
  @internal
  void unbindWidgetController<T extends WireController>({
    String? tag,
    required T? ownedInstance,
    required bool ownsRef,
  }) {
    if (!ownsRef) {
      return;
    }

    final WireEntry<Object?>? entry = peekEntry<T>(tag: tag);
    if (entry == null || !entry.hasInstance) {
      return;
    }

    if (ownedInstance != null && !identical(entry.instance, ownedInstance)) {
      WireLogger.info(
        WireLogCategory.widget,
        'Skipped widget unbind delete because controller was replaced externally.',
        type: T,
        tag: tag,
      );
      return;
    }

    if (entry.widgetRefCount > 0) {
      entry.widgetRefCount--;
    }

    if (entry.widgetRefCount == 0) {
      delete<T>(tag: tag);
    }
  }

  // ---------------------------------------------------------------------------
  // 内部辅助实现 / Internal Helpers
  // ---------------------------------------------------------------------------

  /// 校验泛型参数 [T] 不是隐式 `dynamic`。
  ///
  /// Validates that generic type argument [T] is not `dynamic`.
  void _assertNotDynamic<T>(String methodName) {
    if (T == dynamic) {
      throw ArgumentError(
        'Explicit type argument <T> is required for $methodName<T>(). '
        'Implicit `dynamic` is not allowed.',
      );
    }
  }

  /// 检查当前容器环境是否满足目标 [env] 集合。
  ///
  /// Returns `true` when [env] is `null` or contains [_environment].
  bool _matchesEnv(Set<String>? env) {
    if (env == null) {
      return true;
    }
    return _environment != null && env.contains(_environment);
  }

  /// 生成或校验新作用域名称。
  ///
  /// Resolves a new scope name and rejects duplicates.
  String _resolveNewScopeName(String? name) {
    final String scopeName = name ?? 'scope_${++_anonymousScopeCounter}';
    if (hasScope(scopeName)) {
      throw ArgumentError(
        'Scope "$scopeName" already exists in the scope stack.',
      );
    }
    return scopeName;
  }

  /// 查找可被 `dropScope` 移除的非 `base` 作用域层。
  ///
  /// Looks up a droppable non-`base` scope layer by [name].
  WireScopeLayer? _findDroppableScope(String name, String methodName) {
    if (name == baseScopeName) {
      WireLogger.warning(
        WireLogCategory.di,
        '$methodName("$baseScopeName") ignored because the root scope cannot be dropped.',
      );
      return null;
    }
    for (int i = _scopes.length - 1; i >= 0; i--) {
      if (_scopes[i].name == name) {
        return _scopes[i];
      }
    }
    WireLogger.warning(
      WireLogCategory.di,
      '$methodName("$name") skipped: scope not found.',
    );
    return null;
  }

  /// 自栈顶向下查找首个包含 [key] 的条目。
  ///
  /// Searches from top scope to base scope for the first entry matching [key].
  WireEntry<Object?>? _lookupEntry(WireKey key) {
    for (int i = _scopes.length - 1; i >= 0; i--) {
      final WireEntry<Object?>? entry = _scopes[i].entries[key];
      if (entry != null) {
        return entry;
      }
    }
    return null;
  }

  /// 自栈顶向下查找首个包含 [key]（条目或进行中异步任务）的作用域层。
  ///
  /// Searches from top scope to base for the first layer holding [key].
  WireScopeLayer? _findScopeContainingKey(WireKey key) {
    for (int i = _scopes.length - 1; i >= 0; i--) {
      final WireScopeLayer layer = _scopes[i];
      if (layer.entries.containsKey(key) ||
          layer.pendingAsync.containsKey(key)) {
        return layer;
      }
    }
    return null;
  }

  /// 同步解析已查找到的条目（支持活跃实例、`lazyPut` 懒构造与 `factory` 瞬态构造）。
  ///
  /// Synchronously resolves a matched [WireEntry] with cycle detection and
  /// rollback on `onInit()` failure.
  T _resolveSyncEntry<T>(WireEntry<Object?> entry, WireKey key) {
    if (entry.hasInstance) {
      WireLogger.verbose(
        WireLogCategory.di,
        'Resolved active instance.',
        type: key.type,
        tag: key.tag,
      );
      return entry.instance as T;
    }

    if (entry.kind == WireEntryKind.lazyAsyncSingleton) {
      throw StateError(
        '$key was registered with lazyPutAsync() and has not been instantiated yet. '
        'Use findAsync<${key.type}>() or await isReady<${key.type}>() first.',
      );
    }

    if (entry.kind == WireEntryKind.factoryParam) {
      throw StateError(
        '$key was registered as a parameterized factory. '
        'Use findParam() or findParam1() instead of find().',
      );
    }

    final Object? Function()? builder = entry.builder;
    if (builder == null) {
      final WireNotFoundException exception = WireNotFoundException(
        type: key.type,
        tag: key.tag,
      );
      WireLogger.error(
        WireLogCategory.di,
        'Lookup failed: missing builder.',
        type: key.type,
        tag: key.tag,
        error: exception,
      );
      throw exception;
    }

    _pushSyncResolving(key);
    try {
      final T created = builder() as T;
      if (entry.kind == WireEntryKind.factory) {
        try {
          _initializeLifecycleSync(created);
        } catch (_) {
          _cleanupFailedSyncInstance(created, null, key);
          rethrow;
        }
        WireLogger.verbose(
          WireLogCategory.di,
          'Created transient factory instance.',
          type: key.type,
          tag: key.tag,
        );
        return created;
      }

      // lazyPut / fenix 单例实例化
      final bool previousPermanent = entry.permanent;
      entry.setInstance(created);
      if (entry.explicitPermanent == null && created is WireService) {
        entry.permanent = true;
      }

      try {
        _initializeLifecycleSync(created);
      } catch (_) {
        entry.clearInstance();
        entry.permanent = previousPermanent;
        _cleanupFailedSyncInstance(created, entry.disposeCallback, key);
        rethrow;
      }

      if (entry.fenix) {
        WireLogger.info(
          WireLogCategory.di,
          'Instantiated lazy/fenix dependency.',
          type: key.type,
          tag: key.tag,
        );
      } else {
        WireLogger.debug(
          WireLogCategory.di,
          'Instantiated lazy dependency.',
          type: key.type,
          tag: key.tag,
        );
      }
      return created;
    } finally {
      _syncResolvingStack.removeLast();
    }
  }

  /// 调用带参瞬态工厂并校验参数个数与参数类型。
  ///
  /// Invokes a parameterized factory entry after verifying arity and parameter
  /// types.
  T _invokeParamFactory<T, P1, P2>(
    WireEntry<Object?> entry,
    WireKey key,
    P1 param1,
    P2 param2, {
    required int expectedArity,
  }) {
    if (entry.kind != WireEntryKind.factoryParam ||
        entry.paramBuilder == null) {
      throw StateError(
        '$key is not registered as a parameterized factory (kind=${entry.kind.name}).',
      );
    }
    if (entry.paramArity != expectedArity) {
      throw ArgumentError(
        '$key expects ${entry.paramArity} parameter(s), but was invoked with $expectedArity.',
      );
    }
    final bool p1Valid = entry.acceptsParam1?.call(param1) ?? true;
    final bool p2Valid =
        expectedArity < 2 || (entry.acceptsParam2?.call(param2) ?? true);
    if (!p1Valid || !p2Valid) {
      throw ArgumentError(
        'Parameter type mismatch for $key: expected '
        '(${entry.param1Type}${expectedArity == 2 ? ', ${entry.param2Type}' : ''}), '
        'got (${param1.runtimeType}${expectedArity == 2 ? ', ${param2.runtimeType}' : ''}).',
      );
    }

    _pushSyncResolving(key);
    try {
      final T created = entry.paramBuilder!(param1, param2) as T;
      try {
        _initializeLifecycleSync(created);
      } catch (_) {
        _cleanupFailedSyncInstance(created, null, key);
        rethrow;
      }
      return created;
    } finally {
      _syncResolvingStack.removeLast();
    }
  }

  /// 将 [key] 压入同步解析栈，若检测到环路则抛出 [WireCircularDependencyException]。
  ///
  /// Pushes [key] onto the sync resolving stack, throwing
  /// [WireCircularDependencyException] if a cycle is detected.
  void _pushSyncResolving(WireKey key) {
    final int cycleStart = _syncResolvingStack.indexOf(key);
    if (cycleStart != -1) {
      final List<String> chain = <String>[
        ..._syncResolvingStack
            .sublist(cycleStart)
            .map((WireKey k) => k.toString()),
        key.toString(),
      ];
      throw WireCircularDependencyException(dependencyChain: chain);
    }
    _syncResolvingStack.add(key);
  }

  /// 检查当前异步解析 [Zone] 链及统一异步等待图 `_asyncWaitingOn` 中是否存在涉及 [key] 的环路。
  ///
  /// Checks both the current async resolution [Zone] chain and the unified
  /// `_asyncWaitingOn` wait-for graph for a cycle involving [key].
  void _checkAsyncCycle(WireKey key) {
    final List<WireKey> chain =
        (Zone.current[_asyncResolvingZoneKey] as List<WireKey>?) ??
        const <WireKey>[];
    final int cycleStart = chain.indexOf(key);
    if (cycleStart != -1) {
      final List<String> formatted = <String>[
        ...chain.sublist(cycleStart).map((WireKey k) => k.toString()),
        key.toString(),
      ];
      throw WireCircularDependencyException(dependencyChain: formatted);
    }
    if (chain.isNotEmpty) {
      final WireKey parent = chain.last;
      final List<WireKey>? cyclePath = _findAsyncWaitPath(key, parent);
      if (cyclePath != null) {
        final List<String> formatted = <String>[
          parent.toString(),
          ...cyclePath.map((WireKey k) => k.toString()),
        ];
        throw WireCircularDependencyException(dependencyChain: formatted);
      }
    }
  }

  /// 在携带 [key] 的异步解析 [Zone] 中执行 [action]，并在嵌套解析时记录 `parent -> key` 等待边。
  ///
  /// Executes [action] inside a child [Zone] recording [key] in the async
  /// resolution chain, and records a `parent -> key` wait edge in
  /// `_asyncWaitingOn` when nested inside another async resolution Zone.
  Future<R> _runInAsyncResolvingZone<R>(
    WireKey key,
    Future<R> Function() action,
  ) {
    _checkAsyncCycle(key);
    final List<WireKey> current =
        (Zone.current[_asyncResolvingZoneKey] as List<WireKey>?) ??
        const <WireKey>[];
    final WireKey? parent = current.isNotEmpty ? current.last : null;
    if (parent != null) {
      _addAsyncWaitEdge(parent, key);
    }

    final List<WireKey> next = List<WireKey>.unmodifiable(<WireKey>[
      ...current,
      key,
    ]);
    try {
      final Future<R> result = runZoned<Future<R>>(
        action,
        zoneValues: <Object, Object>{_asyncResolvingZoneKey: next},
      );
      if (parent != null) {
        return result.whenComplete(() => _removeAsyncWaitEdge(parent, key));
      }
      return result;
    } catch (_) {
      if (parent != null) {
        _removeAsyncWaitEdge(parent, key);
      }
      rethrow;
    }
  }

  /// 异步解析指定 [key] 的依赖实例。
  ///
  /// Asynchronously resolves the dependency identified by [key].
  Future<Object?> _resolveAsyncByKey(WireKey key) async {
    for (int i = _scopes.length - 1; i >= 0; i--) {
      final WireScopeLayer layer = _scopes[i];
      final WirePendingTask? pending = layer.pendingAsync[key];
      if (pending != null && !pending.cancelled) {
        _checkAsyncCycle(key);
        return _awaitPendingWithDeadlockCheck<Object?>(key, pending.future);
      }

      final WireEntry<Object?>? entry = layer.entries[key];
      if (entry != null) {
        if (entry.hasInstance) {
          return entry.instance;
        }
        if (entry.kind == WireEntryKind.lazyAsyncSingleton) {
          return _instantiateLazyAsyncEntry(layer, key, entry);
        }
        return _resolveSyncEntry<Object?>(entry, key);
      }
    }

    final WireNotFoundException exception = WireNotFoundException(
      type: key.type,
      tag: key.tag,
    );
    WireLogger.error(
      WireLogCategory.di,
      'Async lookup failed: dependency not registered.',
      type: key.type,
      tag: key.tag,
      error: exception,
    );
    throw exception;
  }

  /// 触发并缓存 `lazyPutAsync` 条目的异步实例化（带并发去重、竞态取消与失败回滚）。
  ///
  /// Triggers and caches asynchronous instantiation for a `lazyPutAsync` entry.
  Future<Object?> _instantiateLazyAsyncEntry(
    WireScopeLayer layer,
    WireKey key,
    WireEntry<Object?> entry,
  ) {
    final WirePendingTask? existingPending = layer.pendingAsync[key];
    if (existingPending != null && !existingPending.cancelled) {
      _checkAsyncCycle(key);
      return _awaitPendingWithDeadlockCheck<Object?>(
        key,
        existingPending.future,
      );
    }

    final Future<Object?> Function()? asyncBuilder = entry.asyncBuilder;
    if (asyncBuilder == null) {
      throw WireNotFoundException(type: key.type, tag: key.tag);
    }

    _checkAsyncCycle(key);
    final WirePendingTask task = WirePendingTask(
      key: key,
      permanent: entry.permanent,
      scopeName: layer.name,
    );
    layer.pendingAsync[key] = task;

    final Future<Object?>
    taskFuture = _runInAsyncResolvingZone<Object?>(key, () async {
      Object? created;
      bool hasCreated = false;
      bool initCalled = false;

      try {
        final List<Type>? deps = entry.dependsOn;
        if (deps != null && deps.isNotEmpty) {
          await _waitForDependencies(deps);
        }
        _ensureTaskActive(task, layer);

        created = await asyncBuilder();
        hasCreated = true;
        _ensureTaskActive(task, layer);

        if (created is WireDisposable) {
          created.internalInit();
          initCalled = true;
        }
        if (created is WireAsyncInitMixin) {
          await created.internalInitAsync();
        }
        _ensureTaskActive(task, layer);

        if (!identical(layer.entries[key], entry)) {
          await _cleanupOrphanAsync(
            created,
            initCalled: initCalled,
            disposeCallback: entry.disposeCallback,
            key: key,
          );
          throw StateError(
            'Lazy async registration for $key was replaced before completion.',
          );
        }

        entry.setInstance(created);
        if (entry.explicitPermanent == null && created is WireService) {
          entry.permanent = true;
        }

        if (created is WireReadyMixin) {
          created.internalReady();
        }

        WireLogger.debug(
          WireLogCategory.di,
          'Instantiated lazyPutAsync dependency (fenix=${entry.fenix}).',
          type: key.type,
          tag: key.tag,
        );
        return created;
      } catch (error, stackTrace) {
        if (hasCreated) {
          await _cleanupOrphanAsync(
            created,
            initCalled: initCalled,
            disposeCallback: entry.disposeCallback,
            key: key,
          );
        }
        if (error is! WireCircularDependencyException) {
          WireLogger.error(
            WireLogCategory.di,
            'lazyPutAsync() instantiation failed.',
            type: key.type,
            tag: key.tag,
            error: error,
            stackTrace: stackTrace,
          );
        }
        rethrow;
      } finally {
        if (identical(layer.pendingAsync[key], task)) {
          layer.pendingAsync.remove(key);
        }
      }
    });

    task.future = taskFuture;
    return taskFuture;
  }

  /// 等待指定 [key] 就绪，支持可选超时。
  ///
  /// Waits for [key] to become ready with optional [timeout].
  Future<void> _isReadyByKey(WireKey key, {Duration? timeout}) {
    Future<void> work() async {
      for (int i = _scopes.length - 1; i >= 0; i--) {
        final WireScopeLayer layer = _scopes[i];
        final WirePendingTask? pending = layer.pendingAsync[key];
        if (pending != null && !pending.cancelled) {
          _checkAsyncCycle(key);
          await _awaitPendingWithDeadlockCheck<Object?>(key, pending.future);
          return;
        }

        final WireEntry<Object?>? entry = layer.entries[key];
        if (entry != null) {
          if (entry.hasInstance ||
              entry.kind == WireEntryKind.factory ||
              entry.kind == WireEntryKind.factoryParam) {
            return;
          }
          if (entry.kind == WireEntryKind.lazyAsyncSingleton) {
            await _instantiateLazyAsyncEntry(layer, key, entry);
            return;
          }
          _resolveSyncEntry<Object?>(entry, key);
          return;
        }
      }

      throw WireNotFoundException(type: key.type, tag: key.tag);
    }

    final Future<void> future = work();
    if (timeout != null) {
      return future.timeout(timeout);
    }
    return future;
  }

  /// 在跨任务等待图 `_asyncWaitingOn` 中校验环路后等待挂起异步任务，防止独立异步任务互等死锁。
  ///
  /// Awaits [future] for [targetKey] while recording a wait edge in
  /// `_asyncWaitingOn` and detecting cross-task deadlocks via DFS.
  Future<R> _awaitPendingWithDeadlockCheck<R>(
    WireKey targetKey,
    Future<R> future,
  ) async {
    final List<WireKey> chain =
        (Zone.current[_asyncResolvingZoneKey] as List<WireKey>?) ??
        const <WireKey>[];
    final WireKey? waiter = chain.isNotEmpty ? chain.last : null;
    if (waiter == null) {
      return future;
    }

    final List<WireKey>? cyclePath = _findAsyncWaitPath(targetKey, waiter);
    if (cyclePath != null) {
      final List<String> formatted = <String>[
        waiter.toString(),
        ...cyclePath.map((WireKey k) => k.toString()),
      ];
      throw WireCircularDependencyException(dependencyChain: formatted);
    }

    _addAsyncWaitEdge(waiter, targetKey);
    try {
      return await future;
    } finally {
      _removeAsyncWaitEdge(waiter, targetKey);
    }
  }

  /// 向异步等待有向图 `_asyncWaitingOn` 添加有向边 `waiter -> target`。
  ///
  /// Adds a directed edge `waiter -> target` to `_asyncWaitingOn`.
  void _addAsyncWaitEdge(WireKey waiter, WireKey target) {
    _asyncWaitingOn.putIfAbsent(waiter, () => <WireKey>{}).add(target);
  }

  /// 从异步等待有向图 `_asyncWaitingOn` 移除有向边 `waiter -> target`。
  ///
  /// Removes the directed edge `waiter -> target` from `_asyncWaitingOn`.
  void _removeAsyncWaitEdge(WireKey waiter, WireKey target) {
    final Set<WireKey>? waiterEdges = _asyncWaitingOn[waiter];
    if (waiterEdges == null) {
      return;
    }
    waiterEdges.remove(target);
    if (waiterEdges.isEmpty) {
      _asyncWaitingOn.remove(waiter);
    }
  }

  /// 使用深度优先搜索（DFS）检查从 [start] 出发沿 `_asyncWaitingOn` 是否可达 [goal]。
  ///
  /// Uses DFS on `_asyncWaitingOn` to find a path from [start] to [goal].
  List<WireKey>? _findAsyncWaitPath(WireKey start, WireKey goal) {
    final Set<WireKey> visited = <WireKey>{};
    final List<WireKey> path = <WireKey>[];

    bool dfs(WireKey current) {
      if (!visited.add(current)) {
        return false;
      }
      path.add(current);
      if (current == goal) {
        return true;
      }
      final Set<WireKey>? nextNodes = _asyncWaitingOn[current];
      if (nextNodes != null) {
        for (final WireKey next in nextNodes) {
          if (dfs(next)) {
            return true;
          }
        }
      }
      path.removeLast();
      return false;
    }

    return dfs(start) ? path : null;
  }

  /// 并行等待 `dependsOn` 声明的前置依赖全部就绪。
  ///
  /// Concurrently awaits all prerequisite dependency types in `dependsOn`.
  Future<void> _waitForDependencies(List<Type> dependsOn) async {
    await Future.wait<void>(
      dependsOn.map((Type depType) => _isReadyByKey(WireKey(depType, null))),
    );
  }

  /// 校验异步注册任务是否仍处于活跃有效状态，已取消时抛出 [StateError]。
  ///
  /// Throws [StateError] if [task] was cancelled or evicted from [layer].
  void _ensureTaskActive(WirePendingTask task, WireScopeLayer layer) {
    if (task.cancelled || !identical(layer.pendingAsync[task.key], task)) {
      throw StateError(
        'Async registration for ${task.key} was cancelled before completion.',
      );
    }
  }

  /// 取消并移出指定作用域层中的进行中异步任务。
  ///
  /// Cancels and removes an in-flight async task from [layer].
  void _cancelPendingTask(WireScopeLayer layer, WireKey key) {
    final WirePendingTask? task = layer.pendingAsync.remove(key);
    if (task != null) {
      task.cancelled = true;
      WireLogger.debug(
        WireLogCategory.di,
        'Cancelled in-flight async registration task.',
        type: key.type,
        tag: key.tag,
      );
    }
  }

  /// 收集待 `reset` 的条目并按 `registrationOrder` 降序（LIFO）排序，同时取消对应异步任务。
  ///
  /// Collects entries to reset in descending `registrationOrder` (LIFO) and
  /// cancels matching pending async tasks.
  List<({WireKey key, WireEntry<Object?> entry})> _collectResetEntries({
    required bool clearPermanent,
  }) {
    final List<({WireKey key, WireEntry<Object?> entry})> collected =
        <({WireKey key, WireEntry<Object?> entry})>[];

    for (int i = _scopes.length - 1; i >= 0; i--) {
      final WireScopeLayer layer = _scopes[i];

      // 取消该层符合条件的进行中异步任务。
      final List<WireKey> pendingKeys = layer.pendingAsync.keys.toList(
        growable: false,
      );
      for (final WireKey key in pendingKeys) {
        final WirePendingTask? task = layer.pendingAsync[key];
        if (task != null && (clearPermanent || !task.permanent)) {
          _cancelPendingTask(layer, key);
        }
      }

      // 收集该层符合条件的条目。
      final List<MapEntry<WireKey, WireEntry<Object?>>> snapshot = layer
          .entries
          .entries
          .toList(growable: false);
      for (final MapEntry<WireKey, WireEntry<Object?>> pair in snapshot) {
        if (pair.value.permanent && !clearPermanent) {
          continue;
        }
        layer.entries.remove(pair.key);
        collected.add((key: pair.key, entry: pair.value));
      }
    }

    if (clearPermanent && _scopes.length > 1) {
      _scopes.removeRange(1, _scopes.length);
    }

    collected.sort(
      (
        ({WireKey key, WireEntry<Object?> entry}) a,
        ({WireKey key, WireEntry<Object?> entry}) b,
      ) => b.entry.registrationOrder.compareTo(a.entry.registrationOrder),
    );
    return collected;
  }

  /// 同步销毁整个作用域层（取消全部异步任务，按 LIFO 逆序销毁全部条目，含该层内常驻服务）。
  ///
  /// Synchronously disposes all entries and pending tasks in [layer] in LIFO
  /// order with exception isolation.
  void _disposeScopeLayerSync(
    WireScopeLayer layer, {
    required bool removeFromStack,
  }) {
    if (removeFromStack) {
      _scopes.remove(layer);
    }
    final List<({WireKey key, WireEntry<Object?> entry})> toDispose =
        _drainScopeLayer(layer);
    WireLogger.info(
      WireLogCategory.di,
      'Disposed scope "${layer.name}" with ${toDispose.length} entry(ies).',
    );
    _disposeEntriesSync(toDispose);
  }

  /// 异步销毁整个作用域层（取消全部异步任务，按 LIFO 逆序等待全部异步清理）。
  ///
  /// Asynchronously disposes all entries and pending tasks in [layer] in LIFO
  /// order with exception isolation.
  Future<void> _disposeScopeLayerAsync(
    WireScopeLayer layer, {
    required bool removeFromStack,
  }) async {
    if (removeFromStack) {
      _scopes.remove(layer);
    }
    final List<({WireKey key, WireEntry<Object?> entry})> toDispose =
        _drainScopeLayer(layer);
    WireLogger.info(
      WireLogCategory.di,
      'Disposed async scope "${layer.name}" with ${toDispose.length} entry(ies).',
    );
    await _disposeEntriesAsync(toDispose);
  }

  /// 清空指定作用域层中的全部任务与条目，并按 LIFO 逆序返回待销毁列表。
  ///
  /// Cancels all pending tasks and drains all entries from [layer] in LIFO
  /// order.
  List<({WireKey key, WireEntry<Object?> entry})> _drainScopeLayer(
    WireScopeLayer layer,
  ) {
    final List<WireKey> pendingKeys = layer.pendingAsync.keys.toList(
      growable: false,
    );
    for (final WireKey key in pendingKeys) {
      _cancelPendingTask(layer, key);
    }

    final List<({WireKey key, WireEntry<Object?> entry})> items = layer
        .entries
        .entries
        .map(
          (MapEntry<WireKey, WireEntry<Object?>> pair) =>
              (key: pair.key, entry: pair.value),
        )
        .toList(growable: false);
    layer.entries.clear();

    items.sort(
      (
        ({WireKey key, WireEntry<Object?> entry}) a,
        ({WireKey key, WireEntry<Object?> entry}) b,
      ) => b.entry.registrationOrder.compareTo(a.entry.registrationOrder),
    );
    return items;
  }

  /// 同步异常隔离销毁一批条目，全部执行完毕后重抛首个捕获的异常。
  ///
  /// Synchronously disposes a batch of entries with per-entry exception
  /// isolation, rethrowing the first captured error after all entries finish.
  void _disposeEntriesSync(
    List<({WireKey key, WireEntry<Object?> entry})> items,
  ) {
    Object? firstError;
    StackTrace? firstStackTrace;

    for (final ({WireKey key, WireEntry<Object?> entry}) item in items) {
      if (!item.entry.hasInstance) {
        continue;
      }
      try {
        _disposeInstanceSync(
          item.entry.instance,
          item.entry.disposeCallback,
          item.key,
        );
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }

    if (firstError != null && firstStackTrace != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace);
    }
  }

  /// 异步异常隔离销毁一批条目，全部执行完毕后重抛首个捕获的异常。
  ///
  /// Asynchronously disposes a batch of entries with per-entry exception
  /// isolation, rethrowing the first captured error after all entries finish.
  Future<void> _disposeEntriesAsync(
    List<({WireKey key, WireEntry<Object?> entry})> items,
  ) async {
    Object? firstError;
    StackTrace? firstStackTrace;

    for (final ({WireKey key, WireEntry<Object?> entry}) item in items) {
      if (!item.entry.hasInstance) {
        continue;
      }
      try {
        await _disposeInstanceAsync(
          item.entry.instance,
          item.entry.disposeCallback,
          item.key,
        );
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }

    if (firstError != null && firstStackTrace != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace);
    }
  }

  /// 同步销毁单个实例：先 `internalClose()`，后执行自定义 `dispose`（异常隔离）。
  ///
  /// Synchronously disposes a single instance: `internalClose()` first, then
  /// custom `dispose` callback, both exception-isolated.
  void _disposeInstanceSync(
    Object? instance,
    FutureOr<void> Function(Object? instance)? disposeCallback,
    WireKey key,
  ) {
    Object? firstError;
    StackTrace? firstStackTrace;

    if (instance is WireDisposable) {
      try {
        instance.internalClose();
      } catch (error, stackTrace) {
        firstError = error;
        firstStackTrace = stackTrace;
        WireLogger.error(
          WireLogCategory.di,
          'Exception thrown while closing WireDisposable.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (disposeCallback != null) {
      try {
        final FutureOr<void> result = disposeCallback(instance);
        if (result is Future<void>) {
          WireLogger.warning(
            WireLogCategory.di,
            'Custom dispose callback returned a Future during synchronous disposal; '
            'prefer deleteAsync()/resetAsync()/popScopeAsync().',
            type: key.type,
            tag: key.tag,
          );
          unawaited(
            result.catchError((Object error, StackTrace stackTrace) {
              WireLogger.error(
                WireLogCategory.di,
                'Async exception thrown inside custom dispose callback.',
                type: key.type,
                tag: key.tag,
                error: error,
                stackTrace: stackTrace,
              );
            }),
          );
        }
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
        WireLogger.error(
          WireLogCategory.di,
          'Exception thrown inside custom dispose callback.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (firstError != null && firstStackTrace != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace);
    }
  }

  /// 异步销毁单个实例：先 `internalCloseAsync()`，后 `await dispose`（异常隔离）。
  ///
  /// Asynchronously disposes a single instance: `internalCloseAsync()` first,
  /// then awaits custom `dispose` callback, both exception-isolated.
  Future<void> _disposeInstanceAsync(
    Object? instance,
    FutureOr<void> Function(Object? instance)? disposeCallback,
    WireKey key,
  ) async {
    Object? firstError;
    StackTrace? firstStackTrace;

    if (instance is WireDisposable) {
      try {
        await instance.internalCloseAsync();
      } catch (error, stackTrace) {
        firstError = error;
        firstStackTrace = stackTrace;
        WireLogger.error(
          WireLogCategory.di,
          'Exception thrown while asynchronously closing WireDisposable.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (disposeCallback != null) {
      try {
        await disposeCallback(instance);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
        WireLogger.error(
          WireLogCategory.di,
          'Exception thrown inside custom async dispose callback.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (firstError != null && firstStackTrace != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace);
    }
  }

  /// 清理同步 `onInit()` 失败的半初始化实例（仅清理资源，不抛二次异常）。
  ///
  /// Safely cleans up a half-initialized instance after synchronous `onInit()`
  /// failure without masking the original exception.
  void _cleanupFailedSyncInstance(
    Object? instance,
    FutureOr<void> Function(Object? instance)? disposeCallback,
    WireKey key,
  ) {
    if (instance is WireDisposable) {
      instance.internalDisposeResourcesOnly();
    }
    if (disposeCallback != null) {
      try {
        final FutureOr<void> result = disposeCallback(instance);
        if (result is Future<void>) {
          unawaited(
            result.catchError((Object error, StackTrace stackTrace) {
              WireLogger.error(
                WireLogCategory.di,
                'Async rollback dispose callback failed.',
                type: key.type,
                tag: key.tag,
                error: error,
                stackTrace: stackTrace,
              );
            }),
          );
        }
      } catch (error, stackTrace) {
        WireLogger.error(
          WireLogCategory.di,
          'Rollback dispose callback failed.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
  }

  /// 安全释放被取消或初始化失败的异步孤儿实例（不遮蔽原异常）。
  ///
  /// Safely disposes an orphan instance created by a cancelled or failed async
  /// registration task without masking the original error.
  Future<void> _cleanupOrphanAsync(
    Object? instance, {
    required bool initCalled,
    required FutureOr<void> Function(Object? instance)? disposeCallback,
    required WireKey key,
  }) async {
    if (instance is WireDisposable) {
      try {
        if (initCalled) {
          await instance.internalCloseAsync();
        } else {
          await instance.internalDisposeResourcesOnlyAsync();
        }
      } catch (error, stackTrace) {
        WireLogger.error(
          WireLogCategory.di,
          'Exception thrown while cleaning up orphan async WireDisposable.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (disposeCallback != null) {
      try {
        await disposeCallback(instance);
      } catch (error, stackTrace) {
        WireLogger.error(
          WireLogCategory.di,
          'Exception thrown inside orphan async dispose callback.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
  }

  /// 触发同步实例的 `onInit()` 与按需 `onReady()`。
  ///
  /// Triggers `onInit()` and optional post-frame `onReady()`.
  void _initializeLifecycleSync(Object? instance) {
    if (instance is WireDisposable) {
      instance.internalInit();
    }
    if (instance is WireReadyMixin) {
      instance.internalReady();
    }
  }

  /// 帧安全销毁被 `force: true` 替换下来的旧条目。
  ///
  /// Frame-safely disposes an old entry replaced by `force: true`.
  void _safeCloseReplacedEntry(WireEntry<Object?> oldEntry, WireKey key) {
    final Object? oldInstance = oldEntry.instance;
    final FutureOr<void> Function(Object? instance)? disposeCallback =
        oldEntry.disposeCallback;

    SchedulerBinding? scheduler;
    try {
      scheduler = SchedulerBinding.instance;
    } catch (_) {
      scheduler = null;
    }

    if (scheduler != null &&
        scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WireLogger.debug(
        WireLogCategory.di,
        'Deferring old instance disposal to post-frame callback during active build.',
        type: key.type,
        tag: key.tag,
      );
      scheduler.addPostFrameCallback((_) {
        _disposeInstanceSync(oldInstance, disposeCallback, key);
      });
      return;
    }

    _disposeInstanceSync(oldInstance, disposeCallback, key);
  }

  /// 通知订阅了 [key] 强替换事件的全部视图监听器。
  ///
  /// Notifies all widget listeners subscribed to `force: true` swaps on [key].
  void _notifyReplacementListeners(WireKey key) {
    final Set<VoidCallback>? listeners = _replacementListeners[key];
    if (listeners == null || listeners.isEmpty) {
      return;
    }
    final List<VoidCallback> snapshot = List<VoidCallback>.of(listeners);
    for (final VoidCallback listener in snapshot) {
      try {
        listener();
      } catch (error, stackTrace) {
        WireLogger.error(
          WireLogCategory.widget,
          'Exception thrown inside replacement listener.',
          type: key.type,
          tag: key.tag,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
  }

  /// 将强类型自定义释放回调包装为类型擦除的内部回调。
  ///
  /// Wraps a typed `dispose` callback into a type-erased internal callback.
  FutureOr<void> Function(Object? instance)? _wrapDispose<T>(
    FutureOr<void> Function(T instance)? dispose,
  ) {
    if (dispose == null) {
      return null;
    }
    return (Object? instance) => dispose(instance as T);
  }
}
