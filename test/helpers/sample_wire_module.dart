import 'dart:async';

import 'package:signal_wire/signal_wire.dart';

/// 用于测试 `WireModule` 同步/异步安装与环境过滤的测试模块。
///
/// Test [WireModule] verifying sync/async installation and environment filters.
class SampleWireModule extends WireModule {
  /// 创建一个可配置的测试模块。
  ///
  /// Creates a configurable [SampleWireModule].
  const SampleWireModule({
    this.moduleName,
    this.environments,
    required this.onRegister,
  });

  /// 模块名称。
  ///
  /// Optional module name.
  final String? moduleName;

  /// 允许的环境集合。
  ///
  /// Optional environment filter set.
  final Set<String>? environments;

  /// 注册回调。
  ///
  /// Registration callback.
  final FutureOr<void> Function(WireContainer wire) onRegister;

  @override
  String? get name => moduleName;

  @override
  Set<String>? get env => environments;

  @override
  FutureOr<void> register(WireContainer wire) => onRegister(wire);
}
