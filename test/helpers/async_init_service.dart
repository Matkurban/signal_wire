import 'package:signal_wire/signal_wire.dart';

/// 混入 [WireAsyncInitMixin] 的测试常驻服务，记录完整生命周期执行顺序。
///
/// Test service mixing in [WireAsyncInitMixin] to verify lifecycle ordering
/// and async initialization failure rollback.
class AsyncInitService extends WireService with WireAsyncInitMixin {
  /// 创建一个异步初始化测试服务。
  ///
  /// Creates an [AsyncInitService].
  AsyncInitService({
    required this.events,
    this.label = 'async_svc',
    this.delay = const Duration(milliseconds: 10),
    this.throwInAsyncInit = false,
  });

  /// 外部共享事件序列，用于断言严格生命周期顺序。
  ///
  /// Shared event log recording lifecycle step ordering.
  final List<String> events;

  /// 服务标识。
  ///
  /// Service label.
  final String label;

  /// 模拟异步初始化耗时。
  ///
  /// Simulated async initialization delay.
  final Duration delay;

  /// 是否在 [onInitAsync] 中抛出异常以测试回滚。
  ///
  /// Whether [onInitAsync] should throw to test rollback.
  final bool throwInAsyncInit;

  /// 同步初始化阶段创建的信号。
  ///
  /// Signal created in [onInit].
  late final FlutterSignal<String> status;

  @override
  void onInit() {
    super.onInit();
    events.add('$label:onInit');
    status = createSignal<String>('init');
  }

  @override
  Future<void> onInitAsync() async {
    await super.onInitAsync();
    events.add('$label:onInitAsync:start');
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (throwInAsyncInit) {
      throw StateError('$label async init failed');
    }
    status.value = 'ready';
    events.add('$label:onInitAsync:done');
  }

  @override
  void onClose() {
    events.add('$label:onClose');
    super.onClose();
  }
}
