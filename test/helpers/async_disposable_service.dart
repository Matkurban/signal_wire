import 'package:signal_wire/signal_wire.dart';

/// 用于测试同步与异步清理回调（`autoDispose` / `autoDisposeAsync`）LIFO 顺序与异常隔离的测试类。
///
/// Test disposable verifying strict LIFO execution order and exception
/// isolation across mixed `autoDispose` and `autoDisposeAsync` callbacks.
class AsyncDisposableService extends WireDisposable {
  /// 创建一个包含混合同步/异步清理回调的测试服务。
  ///
  /// Creates an [AsyncDisposableService].
  AsyncDisposableService({
    required this.events,
    required this.name,
    this.throwOnClose = false,
    this.throwInAsyncCleanup = false,
  });

  /// 共享清理事件记录表。
  ///
  /// Shared cleanup event log.
  final List<String> events;

  /// 实例名称。
  ///
  /// Instance name.
  final String name;

  /// 是否在 `onClose()` 中抛出异常。
  ///
  /// Whether [onClose] should throw.
  final bool throwOnClose;

  /// 是否在异步清理回调中抛出异常。
  ///
  /// Whether the async disposer should throw.
  final bool throwInAsyncCleanup;

  @override
  void onInit() {
    super.onInit();
    autoDispose(() {
      events.add('$name:sync_1');
    });
    autoDisposeAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (throwInAsyncCleanup) {
        throw StateError('$name async cleanup failed');
      }
      events.add('$name:async_2');
    });
    autoDispose(() {
      events.add('$name:sync_3');
    });
  }

  @override
  void onClose() {
    events.add('$name:onClose');
    if (throwOnClose) {
      throw StateError('$name onClose failed');
    }
    super.onClose();
  }
}
