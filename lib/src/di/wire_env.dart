/// 标准运行环境常量集合，用于按环境过滤依赖注册与模块安装。
///
/// Standard runtime environment constants for environment-scoped dependency
/// registration and module installation.
///
/// 所有环境标识均为纯 [String]，开发者除使用内置常量外，也可自由传入任意自定义环境名称
/// （如 `'staging'`、`'canary'`）。
///
/// Environment names are plain [String] values; in addition to these presets,
/// any custom environment string (such as `'staging'` or `'canary'`) is
/// supported.
abstract final class WireEnv {
  /// 开发环境标识。
  ///
  /// Development environment identifier.
  static const String dev = 'dev';

  /// 生产环境标识。
  ///
  /// Production environment identifier.
  static const String prod = 'prod';

  /// 测试环境标识。
  ///
  /// Testing environment identifier.
  static const String test = 'test';
}
