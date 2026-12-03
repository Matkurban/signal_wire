import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import '../core/wire_controller.dart';
import '../di/wire.dart';
import '../di/wire_container.dart';
import '../di/wire_entry.dart';
import '../di/wire_entry_kind.dart';
import '../log/wire_log_category.dart';
import '../log/wire_logger.dart';
import 'wire_container_scope.dart';

/// 视图层统一控制器绑定引擎，供 `WireViewElement`、`WireStateMixin` 与 `WireScope` 共用。
///
/// Unified internal controller binding engine shared by `WireViewElement`,
/// `WireStateMixin`, and `WireScope`.
///
/// 统一处理容器解析（`WireContainerScope` 回退 `Wire.instance`）、`isolated` 独立键分配、
/// 引用计数防路由转场误删、`force: true` 强替换自动刷新以及无副作用卸载回收。
///
/// Centralizes container resolution, `isolated` unique key allocation,
/// reference counting across overlapping route transitions, `force: true`
/// auto-refresh subscriptions, and side-effect-free disposal.
@internal
final class WireWidgetBinding<T extends WireController> {
  /// 创建一个视图绑定引擎实例。
  ///
  /// Creates a [WireWidgetBinding] helper.
  ///
  /// - [ownerLabel]：日志中使用的宿主组件名称（如 `WireView`、`WireStateMixin`、`WireScope`）。
  ///   Host widget label used in structured log messages.
  WireWidgetBinding({required this.ownerLabel});

  /// 全局单调递增的独立实例键计数器。
  ///
  /// Global monotonically increasing counter for `isolated` unique keys.
  static int _isolatedIdCounter = 0;

  /// 日志标识名称。
  ///
  /// Host label for structured diagnostics.
  final String ownerLabel;

  /// 当前绑定的目标容器。
  ///
  /// Container currently bound to this widget.
  WireContainer _container = Wire.instance;

  /// 当前缓存的控制器实例。
  ///
  /// Currently cached controller instance.
  T? _controller;

  /// 当前视图是否持有该控制器条目的引用计数归属权。
  ///
  /// Whether this widget holds a reference-counted ownership claim.
  bool _ownsRef = false;

  /// 绑定时实际关联的受管控制器引用（用于防止外部 `force: true` 替换后误删新实例）。
  ///
  /// Owned controller reference recorded at bind time so external `force: true`
  /// swaps are never accidentally deleted on unmount.
  T? _ownedInstance;

  /// 实际生效的内部标签（`isolated: true` 时为唯一内部标签）。
  ///
  /// Effective internal tag (unique generated tag when `isolated` is `true`).
  String? _effectiveTag;

  /// 外部传入的原始标签。
  ///
  /// Original user-provided tag recorded at bind time.
  String? _rawTag;

  /// 绑定时的独立实例模式开关。
  ///
  /// Whether `isolated` mode was active when bound.
  bool _isolated = false;

  /// 强替换事件的取消订阅回调。
  ///
  /// Unsubscribe handle for container `force: true` replacement notifications.
  VoidCallback? _unsubscribeReplacement;

  /// 当前绑定的目标容器。
  ///
  /// Active [WireContainer] resolved for this binding.
  WireContainer get container => _container;

  /// 当前实际生效的内部标签。
  ///
  /// Effective tag currently bound in [container].
  String? get effectiveTag => _effectiveTag;

  /// 绑定时记录的用户原始标签。
  ///
  /// Raw user-supplied tag recorded when bound.
  String? get rawTag => _rawTag;

  /// 绑定时的 `isolated` 配置状态。
  ///
  /// Whether `isolated` mode is currently active.
  bool get isolated => _isolated;

  /// 从 [context] 无依赖地读取最近的 [WireContainer]，未包裹时回退至 [Wire.instance]。
  ///
  /// Resolves the nearest [WireContainer] from [context] without registering
  /// an inherited dependency (safe in `mount` / `initState`).
  static WireContainer resolveContainer(BuildContext context) {
    return WireContainerScope.of(context, listen: false);
  }

  /// 执行绑定：解析容器、创建或附着控制器并订阅 `force: true` 替换事件。
  ///
  /// Binds the controller into the resolved [WireContainer] and subscribes to
  /// `force: true` replacement events.
  ///
  /// - [context]：当前挂载上下文。 / Current widget context.
  /// - [tag]：用户传入的可选标签。 / Optional user tag.
  /// - [isolated]：是否启用独立隔离实例模式。 / Whether to allocate an isolated
  ///   instance key.
  /// - [createCandidate]：控制器创建回调（`null` 返回表示附着外部实例）。 /
  ///   Factory callback (`null` return indicates attaching to an external entry).
  /// - [alwaysCreates]：宿主是否恒为创建型（如 `WireScope` 为 `true`）。 /
  ///   Whether the host always creates (e.g. `true` for `WireScope`).
  /// - [onNeedsRebuild]：发生 `force: true` 替换时触发宿主重建的回调。 /
  ///   Callback invoked to schedule a rebuild after `force: true` swaps.
  /// - [isMounted]：检查宿主是否仍处于挂载状态的谓词。 / Predicate returning
  ///   whether the host is still mounted.
  T bind({
    required BuildContext context,
    required String? tag,
    required bool isolated,
    required T? Function() createCandidate,
    required bool alwaysCreates,
    required VoidCallback onNeedsRebuild,
    required bool Function() isMounted,
  }) {
    _container = resolveContainer(context);
    _rawTag = tag;
    _isolated = isolated;
    _effectiveTag = isolated ? _nextIsolatedTag(tag) : tag;

    final T? Function() guardedCreator = isolated
        ? () {
            final T? candidate = createCandidate();
            if (candidate == null) {
              throw StateError(
                '$ownerLabel has `isolated: true`, so `wire()` must be overridden '
                'to return a non-null $T instance.',
              );
            }
            return candidate;
          }
        : createCandidate;

    final ({T controller, bool ownsRef}) result = _container
        .bindWidgetController<T>(
          tag: _effectiveTag,
          createCandidate: guardedCreator,
          alwaysCreates: alwaysCreates,
        );

    _controller = result.controller;
    _ownsRef = result.ownsRef;
    _ownedInstance = result.ownsRef ? result.controller : null;

    _unsubscribeReplacement?.call();
    _unsubscribeReplacement = _container.addReplacementListener<T>(
      tag: _effectiveTag,
      listener: () {
        _handleExternalReplacement(
          onNeedsRebuild: onNeedsRebuild,
          isMounted: isMounted,
        );
      },
    );

    WireLogger.debug(
      WireLogCategory.widget,
      '$ownerLabel mounted and bound controller '
      '(ownsRef=$_ownsRef, isolated=$isolated).',
      type: T,
      tag: _effectiveTag,
    );
    return result.controller;
  }

  /// 获取当前活跃的控制器实例；若旧实例被外部关闭则自动同步至容器最新实例。
  ///
  /// Returns the currently active controller, transparently refreshing if the
  /// previously cached instance was closed by an external replacement.
  T resolveActive() {
    final T? cached = _controller;
    if (cached != null && !cached.isClosed) {
      return cached;
    }

    WireLogger.info(
      WireLogCategory.widget,
      '$ownerLabel refreshed controller reference after external replacement.',
      type: T,
      tag: _effectiveTag,
    );
    final T refreshed = _container.find<T>(tag: _effectiveTag);
    _controller = refreshed;
    return refreshed;
  }

  /// 安全解绑控制器、取消替换监听并按引用计数决定是否销毁（绝不触发 `lazyPut`）。
  ///
  /// Unbinds the controller, unsubscribes replacement listeners, and releases
  /// reference-counted ownership without triggering lazy factories.
  void unbind() {
    _unsubscribeReplacement?.call();
    _unsubscribeReplacement = null;

    final bool ownsRef = _ownsRef;
    final T? ownedInstance = _ownedInstance;
    final String? tagToUnbind = _effectiveTag;

    _ownsRef = false;
    _ownedInstance = null;
    _controller = null;
    _effectiveTag = null;
    _rawTag = null;
    _isolated = false;

    if (ownsRef) {
      _container.unbindWidgetController<T>(
        tag: tagToUnbind,
        ownedInstance: ownedInstance,
        ownsRef: true,
      );
    }
  }

  /// 处理容器发出的 `force: true` 强替换通知并帧安全地触发宿主重建。
  ///
  /// Handles a `force: true` replacement notification from [_container] and
  /// triggers a frame-safe rebuild on the host widget.
  void _handleExternalReplacement({
    required VoidCallback onNeedsRebuild,
    required bool Function() isMounted,
  }) {
    final WireEntry<Object?>? entry = _container.peekEntry<T>(
      tag: _effectiveTag,
    );
    final T? latest = entry != null && entry.hasInstance
        ? entry.instance as T
        : null;

    if (!identical(latest, _ownedInstance)) {
      // 只要最新实例与原自有实例不再相同（含被替换为未实例化懒工厂），立即清零原所有权。
      _ownsRef = false;
      _ownedInstance = null;
    }

    if (entry != null &&
        !entry.hasInstance &&
        (entry.kind == WireEntryKind.lazyAsyncSingleton ||
            entry.kind == WireEntryKind.factoryParam)) {
      WireLogger.warning(
        WireLogCategory.widget,
        '$ownerLabel skipped auto-rebuild because replacement entry is '
        'uninstantiated ${entry.kind.name} and cannot be resolved synchronously.',
        type: T,
        tag: _effectiveTag,
      );
      return;
    }

    _controller = latest;

    if (!isMounted()) {
      return;
    }

    SchedulerBinding? scheduler;
    try {
      scheduler = SchedulerBinding.instance;
    } catch (_) {
      scheduler = null;
    }

    if (scheduler != null &&
        scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) {
        if (isMounted()) {
          onNeedsRebuild();
        }
      });
      return;
    }

    onNeedsRebuild();
  }

  /// 生成全局唯一的 `isolated` 内部标签。
  ///
  /// Generates a globally unique internal tag for `isolated: true` mode.
  static String _nextIsolatedTag(String? baseTag) {
    final int id = ++_isolatedIdCounter;
    if (baseTag == null) {
      return '__wire_isolated_$id';
    }
    return '__wire_isolated_${id}_$baseTag';
  }
}
