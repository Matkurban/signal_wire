import 'package:meta/meta.dart';

import 'wire_entry_kind.dart';

/// 容器中单个依赖条目的只读调试快照。
///
/// Immutable diagnostic snapshot of a single dependency entry in a
/// `WireContainer`.
///
/// 通过 `WireContainer.registeredEntries` 或 `Wire.registeredEntries` 获取，
/// 读取快照不会触发任何懒加载构造器。
///
/// Returned by `WireContainer.registeredEntries` and `Wire.registeredEntries`
/// without triggering any lazy instantiation.
@immutable
final class WireEntrySnapshot {
  /// 创建一个不可变的容器条目快照。
  ///
  /// Creates an immutable [WireEntrySnapshot].
  ///
  /// - [scopeName]：所属作用域名称。 / Name of the owning scope layer.
  /// - [type]：依赖静态类型。 / Static Dart type of the dependency.
  /// - [tag]：可选实例标签。 / Optional tag distinguishing same-type entries.
  /// - [kind]：依赖注册类型。 / Registration kind ([WireEntryKind]).
  /// - [isInstantiated]：当前是否已持有活跃实例。 / Whether an active instance
  ///   is currently instantiated.
  /// - [permanent]：是否处于常驻保护状态。 / Whether protected from non-forced
  ///   deletion.
  /// - [fenix]：是否为 `fenix` 自动重建模式。 / Whether `fenix` recreation is
  ///   enabled.
  /// - [widgetRefCount]：当前挂载中的视图创建引用计数。 / Active widget-owned
  ///   reference count.
  const WireEntrySnapshot({
    required this.scopeName,
    required this.type,
    required this.tag,
    required this.kind,
    required this.isInstantiated,
    required this.permanent,
    required this.fenix,
    required this.widgetRefCount,
  });

  /// 所属作用域层名称（底层固定为 `'base'`）。
  ///
  /// Owning scope layer name (`'base'` for the root layer).
  final String scopeName;

  /// 依赖的静态类型。
  ///
  /// Static Dart type of the dependency.
  final Type type;

  /// 可选实例标签。
  ///
  /// Optional tag differentiating instances of the same [type].
  final String? tag;

  /// 条目的注册类型。
  ///
  /// Registration kind of this entry.
  final WireEntryKind kind;

  /// 当前是否已存在活跃实例。
  ///
  /// Whether an active instance is currently held by this entry.
  final bool isInstantiated;

  /// 是否启用常驻保护。
  ///
  /// Whether this entry is protected against non-forced deletion.
  final bool permanent;

  /// 是否启用 `fenix` 销毁后自动重建模式。
  ///
  /// Whether this entry recreates on lookup after non-forced deletion.
  final bool fenix;

  /// 当前绑定并共享该条目的创建型视图引用计数。
  ///
  /// Reference count of mounted creating widgets currently sharing this entry.
  final int widgetRefCount;

  @override
  String toString() {
    final String tagSegment = tag == null ? '' : ' (tag: "$tag")';
    return '[$scopeName] $type$tagSegment '
        'kind=${kind.name} instantiated=$isInstantiated '
        'permanent=$permanent fenix=$fenix widgetRefCount=$widgetRefCount';
  }
}
