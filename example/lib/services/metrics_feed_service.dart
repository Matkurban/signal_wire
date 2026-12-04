import 'package:signal_wire/signal_wire.dart';

/// 异步懒加载指标推送服务，通过 `Wire.lazyPutAsync(..., fenix: true, dependsOn: [ConfigService])`
/// 注册，演示按需异步初始化、普通异步删除与 `fenix` 重建。
///
/// Lazily initialized async metrics feed service registered via
/// `Wire.lazyPutAsync(..., fenix: true, dependsOn: [ConfigService])`.
class MetricsFeedService extends WireService {
  /// 创建异步指标服务实例。
  ///
  /// Creates a [MetricsFeedService].
  ///
  /// - [endpoint]：从 `ConfigService` 读取的指标接口地址。 / Resolved metrics endpoint.
  MetricsFeedService({required this.endpoint});

  /// 全局构造代次计数器，用于直观展示 `fenix` 重建后的代次变化。
  ///
  /// Generation counter illustrating `fenix` recreation.
  static int _generationCounter = 0;

  /// 指标接口地址。
  ///
  /// Metrics feed endpoint derived from `ConfigService`.
  final String endpoint;

  /// 当前实例的构造代次编号。
  ///
  /// Generation number of this instance.
  late final int generation;

  /// 当前采集到的吞吐指标（req/s）。
  ///
  /// Reactive throughput metric (requests/sec).
  late final Signal<int> throughputRps;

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
    throughputRps = createSignal<int>(120 + generation * 15);
  }

  /// 模拟刷新一次远端指标采样。
  ///
  /// Simulates refreshing the live throughput metric.
  void sampleNext() {
    throughputRps.value += 7;
  }
}
