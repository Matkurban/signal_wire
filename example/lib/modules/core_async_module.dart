import 'package:signal_wire/signal_wire.dart';

import '../services/auth_service.dart';
import '../services/config_service.dart';
import '../services/metrics_feed_service.dart';

/// 核心异步依赖编排模块，演示 `putAsync`、`dependsOn` 前置依赖、`WireAsyncInitMixin`
/// 与 `lazyPutAsync(fenix: true)`。
///
/// Core asynchronous DI orchestration module demonstrating `putAsync`,
/// `dependsOn`, [WireAsyncInitMixin], and `lazyPutAsync(fenix: true)`.
class CoreAsyncModule extends WireModule {
  /// 创建核心异步依赖模块。
  ///
  /// Creates a [CoreAsyncModule].
  const CoreAsyncModule();

  @override
  String get name => 'CoreAsyncModule';

  @override
  Future<void> register(WireContainer wire) async {
    // 1. 异步加载远端配置服务。
    final Future<ConfigService> configFuture = wire.putAsync<ConfigService>(
      () async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return ConfigService(
          apiBaseUrl: 'https://example.invalid/wiredesk/v1',
          featureRegion: 'ap-sg',
        );
      },
    );

    // 2. 依赖 ConfigService 就绪后构造 AuthService，并由容器自动等待 onInitAsync()。
    final Future<AuthService> authFuture = wire.putAsync<AuthService>(
      () async => AuthService(),
      dependsOn: <Type>[ConfigService],
    );

    // 3. 异步懒加载指标推送服务（fenix: true + 显式 permanent: false 便于演示删除与重建）。
    wire.lazyPutAsync<MetricsFeedService>(
      () async {
        final ConfigService config = wire.find<ConfigService>();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return MetricsFeedService(endpoint: '${config.apiBaseUrl}/metrics');
      },
      fenix: true,
      permanent: false,
      dependsOn: <Type>[ConfigService],
    );

    await Future.wait<void>(<Future<void>>[configFuture, authFuture]);
  }
}
