import 'dart:async';

import 'package:meta/meta.dart';

import 'wire_entry_kind.dart';

/// 依赖注入容器内部条目模型，封装实例引用、构造器、释放回调与生命周期元数据。
///
/// Internal registry entry model storing an active instance, optional sync /
/// async / parameterized factory builders, custom disposal callback, and
/// lifecycle metadata.
@internal
final class WireEntry<T> {
  /// 创建一个容器注册条目。
  ///
  /// Creates a registry entry.
  ///
  /// - [kind]：注册类型。 / Registration kind.
  /// - [registrationOrder]：全局递增的注册序号，用于 LIFO 逆序销毁。 /
  ///   Monotonically increasing registration order for LIFO disposal.
  /// - [hasInstance]：是否已持有活跃实例（显式标记以兼容可空类型）。 /
  ///   Explicit flag indicating whether an active instance is present
  ///   (supports nullable types).
  /// - [instance]：当前已创建的实例。 / Currently active instance, if any.
  /// - [builder]：同步懒加载、涅槃重建或无参工厂构造函数。 / Synchronous
  ///   builder for lazy, fenix, or factory entries.
  /// - [asyncBuilder]：异步懒加载构造函数。 / Asynchronous builder for
  ///   `lazyPutAsync` entries.
  /// - [paramBuilder]：强类型带参瞬态工厂包装函数。 / Type-checked wrapper
  ///   for parameterized transient factories.
  /// - [paramArity]：带参工厂参数个数（`1` 或 `2`）。 / Parameter arity (`1`
  ///   or `2`) for parameterized factories.
  /// - [param1Type]：第一参数期望类型（用于错误提示）。 / Expected type of
  ///   parameter 1 (used in diagnostics).
  /// - [param2Type]：第二参数期望类型（单参时为 `null`）。 / Expected type of
  ///   parameter 2 (`null` for single-param factories).
  /// - [acceptsParam1]：校验第一参数运行期是否可赋值给 `P1`（兼容可空与子类型）。 /
  ///   Runtime assignability predicate for parameter 1 (supports nullability
  ///   and subtypes).
  /// - [acceptsParam2]：校验第二参数运行期是否可赋值给 `P2`（兼容可空与子类型）。 /
  ///   Runtime assignability predicate for parameter 2 (supports nullability
  ///   and subtypes).
  /// - [explicitPermanent]：用户是否显式指定了 `permanent`（`null` 表示自动推导）。
  ///   Whether `permanent` was explicitly provided (`null` means auto-infer).
  /// - [permanent]：当前生效的常驻保护标记。 / Effective permanent flag.
  /// - [fenix]：销毁实例后是否保留构造器以便下次查找自动重建。 / Whether to
  ///   retain the builder after non-forced deletion.
  /// - [dependsOn]：异步初始化前需等待就绪的前置依赖类型列表。 / Prerequisite
  ///   dependency types awaited before async construction.
  /// - [disposeCallback]：外部自定义释放回调。 / Optional custom disposal
  ///   callback for non-`WireDisposable` objects or extra teardown.
  WireEntry({
    required this.kind,
    required this.registrationOrder,
    required this._hasInstance,
    this._instance,
    this.builder,
    this.asyncBuilder,
    this.paramBuilder,
    this.paramArity = 0,
    this.param1Type,
    this.param2Type,
    this.acceptsParam1,
    this.acceptsParam2,
    required this.explicitPermanent,
    required this.permanent,
    required this.fenix,
    this.dependsOn,
    this.disposeCallback,
  });

  /// 条目的注册类型。
  ///
  /// Registration kind of this entry.
  final WireEntryKind kind;

  /// 全局递增的注册序号，用于保证 LIFO 逆序回收。
  ///
  /// Monotonically increasing registration order for deterministic LIFO
  /// disposal.
  final int registrationOrder;

  /// 显式标记是否已持有活跃实例（兼容可空类型 `T?` 的 `null` 值）。
  ///
  /// Explicit flag indicating whether an active instance exists (compatible
  /// with nullable `T?` holding `null`).
  bool _hasInstance;

  /// 当前已实例化的对象引用。
  ///
  /// Currently active instance reference.
  T? _instance;

  /// 同步懒加载、`fenix` 重建或无参瞬态工厂构造函数。
  ///
  /// Synchronous builder for lazy, fenix, or parameterless factory entries.
  final T Function()? builder;

  /// 异步懒加载（`lazyPutAsync`）构造函数。
  ///
  /// Asynchronous builder for `lazyPutAsync` entries.
  final Future<T> Function()? asyncBuilder;

  /// 带参瞬态工厂包装函数。
  ///
  /// Wrapper function for parameterized transient factories.
  final T Function(Object? param1, Object? param2)? paramBuilder;

  /// 带参工厂的参数个数（`0`、`1` 或 `2`）。
  ///
  /// Parameter count (`0`, `1`, or `2`) for parameterized factories.
  final int paramArity;

  /// 第一参数期望静态类型。
  ///
  /// Expected static type for the first factory parameter.
  final Type? param1Type;

  /// 第二参数期望静态类型。
  ///
  /// Expected static type for the second factory parameter.
  final Type? param2Type;

  /// 第一参数运行期类型兼容校验函数（`v is P1`）。
  ///
  /// Runtime type compatibility check for parameter 1 (`v is P1`).
  final bool Function(Object? value)? acceptsParam1;

  /// 第二参数运行期类型兼容校验函数（`v is P2`）。
  ///
  /// Runtime type compatibility check for parameter 2 (`v is P2`).
  final bool Function(Object? value)? acceptsParam2;

  /// 用户显式传入的 `permanent` 参数；`null` 表示由运行时类型自动推导。
  ///
  /// Explicit `permanent` flag passed by the caller, or `null` to auto-infer
  /// from `WireService`.
  final bool? explicitPermanent;

  /// 当前生效的常驻保护标记。
  ///
  /// Effective permanent protection flag.
  bool permanent;

  /// 销毁后再次查找时是否自动重建。
  ///
  /// Whether to recreate the instance on subsequent lookups after deletion.
  final bool fenix;

  /// 异步构建前自动等待就绪的前置依赖类型列表。
  ///
  /// Prerequisite dependency types awaited before async construction.
  final List<Type>? dependsOn;

  /// 可选的自定义释放回调（支持同步或异步返回）。
  ///
  /// Optional custom disposal callback supporting sync or async cleanup.
  final FutureOr<void> Function(Object? instance)? disposeCallback;

  /// 视图创建并托管该条目时的引用计数，用于防止路由转场重叠期误删控制器。
  ///
  /// Reference count of mounted creating widgets sharing this entry, preventing
  /// premature disposal during overlapping route transitions.
  int widgetRefCount = 0;

  /// 是否已持有活跃实例。
  ///
  /// Returns `true` if an active instance is currently stored.
  bool get hasInstance => _hasInstance;

  /// 当前已实例化的对象引用。
  ///
  /// Returns the currently active instance, or `null` if not instantiated.
  T? get instance => _instance;

  /// 写入活跃实例并标记 [_hasInstance] 为 `true`。
  ///
  /// Stores [value] as the active instance and sets [_hasInstance] to `true`.
  void setInstance(T value) {
    _instance = value;
    _hasInstance = true;
  }

  /// 清空活跃实例并将 [_hasInstance] 复位为 `false`。
  ///
  /// Clears the stored instance and resets [_hasInstance] to `false`.
  void clearInstance() {
    _instance = null;
    _hasInstance = false;
  }
}
