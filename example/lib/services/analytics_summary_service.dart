import 'package:signal_wire/signal_wire.dart';

/// 同步懒加载分析汇总服务，通过 `Wire.lazyPut(..., fenix: true, permanent: false, env: ...)`
/// 注册，用于演示按需实例化、普通删除与 `fenix` 涅槃重建。
///
/// Synchronously lazy-loaded analytics summary service registered via
/// `Wire.lazyPut(..., fenix: true, permanent: false, env: ...)` to demonstrate
/// on-demand instantiation, non-forced deletion, and `fenix` recreation.
class AnalyticsSummaryService extends WireDisposable {
  /// 全局构造代次计数器，用于直观展示 `fenix` 重建后的新实例序号。
  ///
  /// Monotonic generation counter illustrating `fenix` recreation.
  static int _generationCounter = 0;

  /// 当前实例的构造代次编号。
  ///
  /// Generation index of this instance.
  late final int generation;

  /// 当前汇总事件计数信号。
  ///
  /// Reactive count of summarized workspace events.
  late final Signal<int> summarizedEvents;

  /// 重置静态代次计数器（仅用于测试隔离）。
  ///
  /// Resets the static generation counter (for test isolation).
  static void resetCounter() {
    _generationCounter = 0;
  }

  @override
  void onInit() {
    super.onInit();
    generation = ++_generationCounter;
    summarizedEvents = createSignal<int>(generation * 10);
  }

  /// 模拟采集并累加一次分析事件。
  ///
  /// Simulates recording a new analytics event.
  void recordSample() {
    summarizedEvents.value += 1;
  }
}
