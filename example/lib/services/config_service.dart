import 'package:signal_wire/signal_wire.dart';

/// 全局常驻远端配置服务，通过 `Wire.putAsync` 异步初始化，并作为
/// `AuthService` 与 `MetricsFeedService` 的 `dependsOn` 前置依赖。
///
/// Global permanent configuration service initialized via `Wire.putAsync` and
/// declared as a `dependsOn` prerequisite for `AuthService` and
/// `MetricsFeedService`.
class ConfigService extends WireService {
  /// 创建远端配置服务实例。
  ///
  /// Creates a [ConfigService].
  ///
  /// - [apiBaseUrl]：加载完成后的接口基础地址。 / Resolved API base URL.
  /// - [featureRegion]：当前工作台区域标识。 / Resolved workspace region tag.
  ConfigService({required this.apiBaseUrl, required this.featureRegion});

  /// 接口基础地址。
  ///
  /// Loaded API base URL.
  final String apiBaseUrl;

  /// 区域标识。
  ///
  /// Loaded workspace region tag.
  final String featureRegion;

  /// 配置版本号信号。
  ///
  /// Reactive configuration revision label.
  late final ReadonlySignal<String> revision;

  @override
  void onInit() {
    super.onInit();
    revision = createReadonlySignal<String>('cfg-v1.1.0-$featureRegion');
  }
}
