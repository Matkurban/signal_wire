import 'package:flutter/scheduler.dart';
import 'package:signal_wire/signal_wire.dart';

/// 全局常驻日志收集服务，接收 [WireLogger] 结构化日志并支持按级别与分类实时筛选。
///
/// Global permanent log aggregation service capturing [WireLogger] records
/// with frame-safe buffering and reactive filtering by [WireLogLevel] and
/// [WireLogCategory].
class WorkspaceLogService extends WireService {
  /// 已收集的结构化日志列表（最新日志排在最前）。
  ///
  /// Collected structured log records ordered newest-first.
  late final ListSignal<WireLogRecord> records;

  /// 当前选中的最低展示日志级别过滤条件（`null` 表示显示全部级别）。
  ///
  /// Selected minimum [WireLogLevel] filter (`null` shows all levels).
  late final Signal<WireLogLevel?> minLevelFilter;

  /// 当前选中的日志分类过滤条件（`null` 表示显示全部分类）。
  ///
  /// Selected [WireLogCategory] filter (`null` shows all categories).
  late final Signal<WireLogCategory?> categoryFilter;

  /// 按当前级别与分类过滤后的日志只读列表。
  ///
  /// Filtered log records matching [minLevelFilter] and [categoryFilter].
  late final Computed<List<WireLogRecord>> filteredRecords;

  /// 帧构建期间暂存的日志缓冲队列，防止在 `build` / `dispose` 阶段同步触发重绘异常。
  ///
  /// Buffer holding records emitted during widget build/layout phases.
  final List<WireLogRecord> _pendingBuffer = <WireLogRecord>[];

  /// 是否已预约下一帧刷写缓冲队列。
  ///
  /// Whether a post-frame flush callback has already been scheduled.
  bool _flushScheduled = false;

  /// 最大保留日志条数。
  ///
  /// Maximum number of log entries retained in memory.
  static const int maxRecords = 120;

  @override
  void onInit() {
    super.onInit();
    records = createListSignal<WireLogRecord>(<WireLogRecord>[]);
    minLevelFilter = createSignal<WireLogLevel?>(null);
    categoryFilter = createSignal<WireLogCategory?>(null);
    filteredRecords = createComputed<List<WireLogRecord>>(() {
      final WireLogLevel? level = minLevelFilter.value;
      final WireLogCategory? category = categoryFilter.value;
      return records
          .where((WireLogRecord record) {
            if (level != null && record.level.priority < level.priority) {
              return false;
            }
            if (category != null && record.category != category) {
              return false;
            }
            return true;
          })
          .toList(growable: false);
    });
  }

  /// 向日志流追加一条结构化日志（帧安全）。
  ///
  /// Appends a structured [WireLogRecord] to the live stream in a frame-safe
  /// manner.
  ///
  /// - [record]：待记录的结构化日志条目。 / Structured log record to append.
  void append(WireLogRecord record) {
    if (isClosed) {
      return;
    }

    SchedulerBinding? scheduler;
    try {
      scheduler = SchedulerBinding.instance;
    } catch (_) {
      scheduler = null;
    }

    final bool shouldDefer =
        scheduler != null &&
        scheduler.schedulerPhase != SchedulerPhase.idle &&
        scheduler.schedulerPhase != SchedulerPhase.postFrameCallbacks;

    if (shouldDefer) {
      _pendingBuffer.add(record);
      if (!_flushScheduled) {
        _flushScheduled = true;
        scheduler.addPostFrameCallback((_) => _flushBuffer());
      }
      return;
    }

    _insertBatch(<WireLogRecord>[record]);
  }

  /// 更新最低日志级别过滤条件。
  ///
  /// Updates [minLevelFilter].
  ///
  /// - [level]：目标最低级别，`null` 表示不过滤。 / Target minimum level or `null`.
  void setMinLevelFilter(WireLogLevel? level) {
    minLevelFilter.value = level;
  }

  /// 更新日志分类过滤条件。
  ///
  /// Updates [categoryFilter].
  ///
  /// - [category]：目标日志分类，`null` 表示不过滤。 / Target category or `null`.
  void setCategoryFilter(WireLogCategory? category) {
    categoryFilter.value = category;
  }

  /// 清空当前所有日志记录与待刷写缓冲。
  ///
  /// Clears all retained records and any queued pending buffer.
  void clear() {
    _pendingBuffer.clear();
    records.clear();
  }

  void _flushBuffer() {
    _flushScheduled = false;
    if (isClosed || _pendingBuffer.isEmpty) {
      _pendingBuffer.clear();
      return;
    }
    final List<WireLogRecord> batch = List<WireLogRecord>.of(_pendingBuffer);
    _pendingBuffer.clear();
    _insertBatch(batch);
  }

  void _insertBatch(List<WireLogRecord> batch) {
    final List<WireLogRecord> merged = <WireLogRecord>[
      ...batch.reversed,
      ...records.value,
    ];
    if (merged.length > maxRecords) {
      merged.removeRange(maxRecords, merged.length);
    }
    records.value = merged;
  }
}
