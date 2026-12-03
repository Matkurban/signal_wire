import 'package:flutter/widgets.dart';

import '../core/wire_controller.dart';
import '../di/wire.dart';
import '../di/wire_not_found_exception.dart';
import 'wire_container_scope.dart';
import 'wire_view_element.dart';

/// 模式 A：极简视图基类，直接继承 [Widget] 并由自定义 [ComponentElement] 托管控制器生命周期。
///
/// Mode A: Minimal reactive view base class extending [Widget] directly with
/// a custom [ComponentElement] managing controller lifecycle.
///
/// 泛型 [T] 严格约束为 [WireController]，在编译期防止误将全局常驻服务
/// `WireService` 绑定到页面生命周期中。自动支持 `WireContainerScope` 局部容器隔离、
/// 路由转场重叠期引用计数防误删、[isolated] 多实例隔离以及 `force: true` 强替换自动刷新。
///
/// Type parameter [T] is strictly constrained to [WireController]. Supports
/// `WireContainerScope`, reference-counted route transitions, [isolated]
/// per-instance isolation, and automatic rebuild on `force: true` replacement.
abstract class WireView<T extends WireController> extends Widget {
  /// 创建一个极简视图组件。
  ///
  /// Creates a [WireView] widget.
  ///
  /// - [key]：可选的 Flutter [Key]。 / Optional Flutter widget key.
  const WireView({super.key});

  /// 可选的控制器实例标签，用于区分同类型多实例。
  ///
  /// Optional tag used to distinguish multiple instances of the same
  /// controller type [T].
  String? get tag => null;

  /// 是否启用独立隔离实例模式（默认 `false`）。
  ///
  /// Whether to allocate a unique isolated controller instance per mounted
  /// element (defaults to `false`).
  ///
  /// 启用后，连续压入多个同类型详情页时各页面持有完全独立的控制器实例，互不串台，
  /// 且各自随自身卸载自动销毁。
  ///
  /// When `true`, pushing multiple pages of the same [WireView] type gives
  /// each page its own isolated controller instance disposed on its own unmount.
  bool get isolated => false;

  /// 可选的控制器创建方法。
  ///
  /// Optional factory method to create and bind a controller to this view's
  /// lifecycle.
  ///
  /// - 返回非空实例：由当前 [WireView] 负责注册并在卸载时自动回收。
  /// - 返回 `null`（默认）：从容器查找外部已注册的实例，卸载时不销毁。
  ///
  /// - Returning a non-null instance makes this [WireView] own its
  ///   registration and automatic disposal on unmount.
  /// - Returning `null` (default) resolves an externally registered instance
  ///   without disposing it on unmount.
  T? wire() => null;

  /// 获取当前视图绑定的控制器实例。
  ///
  /// Returns the controller instance bound to this view.
  ///
  /// 在 [build] 执行期间访问时，无论使用默认容器、`WireContainerScope` 还是
  /// `isolated: true`，均能精准命中当前元素绑定的控制器实例。
  /// 当 `isolated: true` 或同一个 `const` 视图同时挂载在多个不同容器中且在
  /// [build] 之外直接访问此 getter 时，将抛出 [StateError] 引导在 [build] 顶部
  /// 捕获 `final ctrl = controller;` 或使用 [controllerOf]。
  ///
  /// Inside [build], always resolves the exact bound controller across default
  /// containers, `WireContainerScope`, and `isolated: true`. Outside [build],
  /// throws [StateError] when `isolated` is `true` or when the same `const`
  /// widget instance is mounted across multiple different containers.
  T get controller {
    final WireViewElement<T>? activeElement = WireViewElement.activeElementFor(
      this,
    );
    if (activeElement != null) {
      return activeElement.activeController;
    }
    if (isolated) {
      throw StateError(
        'Cannot access `controller` outside build() when `isolated` is true on '
        '$runtimeType. Capture `final ctrl = controller;` at the top of build() '
        'or call `controllerOf(context)` instead.',
      );
    }
    final WireViewElement<T>? mountedElement =
        WireViewElement.mountedElementFor(this);
    if (mountedElement != null) {
      return mountedElement.activeController;
    }
    return Wire.find<T>(tag: tag);
  }

  /// 通过 [BuildContext] 以 O(1) 精准获取当前 [WireView] 绑定的控制器实例，
  /// 适合在子 `SignalBuilder` 或任意事件回调中使用（全面支持 `isolated: true`）。
  ///
  /// Resolves the bound controller for this view in O(1) using [context], safe
  /// inside descendant `SignalBuilder`s and callbacks including `isolated: true`.
  ///
  /// - [context]：当前或其子树中的 [BuildContext]。 / Build context of this
  ///   view or any descendant widget.
  /// - [listen]：为 `true`（默认）时订阅控制器替换通知；为 `false` 时仅一次性读取，
  ///   适合在事件回调中安全调用。 / Whether to register an inherited dependency
  ///   (defaults to `true`); pass `false` inside event callbacks.
  T controllerOf(BuildContext context, {bool listen = true}) {
    final T? found = WireViewElement.controllerOfContext<T>(
      context,
      listen: listen,
    );
    if (found != null) {
      return found;
    }
    if (isolated) {
      throw WireNotFoundException(type: T, tag: tag);
    }
    return WireContainerScope.of(context, listen: listen).find<T>(tag: tag);
  }

  /// 构建当前视图的用户界面。
  ///
  /// Describes the part of the user interface represented by this view.
  ///
  /// - [context]：当前构建上下文。 / The build context for this widget.
  Widget build(BuildContext context);

  @override
  Element createElement() => WireViewElement<T>(this);
}
