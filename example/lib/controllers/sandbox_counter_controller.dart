import 'package:signal_wire/signal_wire.dart';

/// 独立沙箱容器计数器控制器，用于 `/ops/sandbox` 页面验证 `WireContainerScope`
/// 在多套 `Wire.createContainer(...)` 之间动态切换且与全局 `Wire.instance` 完全隔离。
///
/// Counter controller hosted inside isolated [WireContainer] instances via
/// `WireContainerScope` to demonstrate container switching without touching
/// global `Wire.instance`.
class SandboxCounterController extends WireController {
  /// 创建一个沙箱计数器控制器。
  ///
  /// Creates a [SandboxCounterController].
  ///
  /// - [sandboxName]：所属沙箱容器名称（如 `Sandbox A` / `Sandbox B`）。 /
  ///   Name of the owning sandbox container.
  /// - [initialCount]：初始计数值。 / Initial counter value.
  SandboxCounterController({required this.sandboxName, this.initialCount = 0});

  /// 所属沙箱名称。
  ///
  /// Label identifying the sandbox container.
  final String sandboxName;

  /// 初始计数值。
  ///
  /// Initial counter value.
  final int initialCount;

  /// 当前计数信号。
  ///
  /// Reactive counter signal scoped to this sandbox container.
  late final Signal<int> count;

  @override
  void onInit() {
    super.onInit();
    count = createSignal<int>(initialCount);
  }

  /// 计数加一。
  ///
  /// Increments [count] by 1.
  void increment() {
    count.value += 1;
  }

  /// 重置计数为初始值。
  ///
  /// Resets [count] back to [initialCount].
  void resetCount() {
    count.value = initialCount;
  }
}
