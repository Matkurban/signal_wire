import 'package:meta/meta.dart';

import '../log/wire_log_category.dart';
import '../log/wire_logger.dart';
import 'wire_disposable.dart';

/// 可选的异步初始化生命周期混入，[WireService] 与 [WireController] 均可按需混入。
///
/// Optional asynchronous initialization lifecycle mixin for both [WireService]
/// and [WireController] subclasses.
///
/// 通过 `Wire.putAsync` 或 `Wire.lazyPutAsync` 注册时，容器按以下严格顺序执行：
/// 1. `builder()` 构造实例
/// 2. `onInit()`（确保同步信号与依赖就绪）
/// 3. `await onInitAsync()`（执行本地存储加载、会话恢复、网络连接等异步准备）
/// 4. 若同时混入 `WireReadyMixin`，再排程首帧 `onReady()`
/// 5. 正式发布进容器
///
/// When registered via `putAsync` or `lazyPutAsync`, the container executes:
/// `builder()` -> `onInit()` -> `await onInitAsync()` -> (optional)
/// `onReady()` -> publish into container.
mixin WireAsyncInitMixin on WireDisposable {
  /// 标记 [onInitAsync] 是否已成功完成。
  ///
  /// Whether [onInitAsync] has completed successfully.
  bool _isAsyncInitialized = false;

  /// 标记 [onInitAsync] 是否正在执行中，防止重入重复调用。
  ///
  /// Guard flag preventing re-entrant duplicate [onInitAsync] execution.
  bool _isAsyncInitializing = false;

  /// 当前实例是否已完成异步初始化。
  ///
  /// Returns `true` after [onInitAsync] completes successfully.
  bool get isAsyncInitialized => _isAsyncInitialized;

  /// 异步初始化生命周期钩子，在 `onInit()` 之后由 `putAsync` / `lazyPutAsync` 自动等待执行。
  ///
  /// Asynchronous initialization hook awaited automatically by `putAsync` and
  /// `lazyPutAsync` immediately after `onInit()`.
  ///
  /// 若此方法抛出异常，容器将自动回滚注册并安全释放已创建的资源。
  /// If this method throws, the container rolls back registration and safely
  /// cleans up any resources already created.
  @protected
  @mustCallSuper
  Future<void> onInitAsync() async {}

  /// 内部异步初始化调度方法，供容器调用，具备防重入与防重复初始化保护。
  ///
  /// Internal entry point invoked by the DI container with re-entrancy and
  /// duplicate-init protection.
  @internal
  Future<void> internalInitAsync() async {
    if (_isAsyncInitialized || _isAsyncInitializing || isClosed) {
      WireLogger.verbose(
        WireLogCategory.lifecycle,
        'Skipped duplicate internalInitAsync() '
        '(asyncInitialized=$_isAsyncInitialized, initializing=$_isAsyncInitializing, closed=$isClosed).',
        type: runtimeType,
      );
      return;
    }

    _isAsyncInitializing = true;
    try {
      WireLogger.debug(
        WireLogCategory.lifecycle,
        'onInitAsync()',
        type: runtimeType,
      );
      await onInitAsync();
      _isAsyncInitialized = true;
    } finally {
      _isAsyncInitializing = false;
    }
  }
}
