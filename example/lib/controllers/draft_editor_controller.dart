import 'dart:async';

import 'package:signal_wire/signal_wire.dart';

import 'draft_filter_controller.dart';
import 'draft_summary_controller.dart';

/// 文档草稿编辑器控制器（模式 B：`WireStateMixin` + `SignalsMixin` 共存 + 动态 `tag` 切换）。
///
/// Draft editor controller (Mode B: `WireStateMixin` + `SignalsMixin` with
/// dynamic `tag` switching) demonstrating `createTrackedSignal`,
/// `createChangeStackSignal`, `createTimerSignal`, `createStreamSignal`,
/// `createConnect`, `autoDispose`, and `autoDisposeAsync`.
class DraftEditorController extends WireController {
  /// 为指定草稿编号创建编辑器控制器。
  ///
  /// Creates a [DraftEditorController] bound to [draftId].
  ///
  /// - [draftId]：文档草稿编号。 / Draft document identifier.
  /// - [initialContent]：初始正文快照。 / Initial draft body text.
  /// - [initialRating]：初始评审分值。 / Initial review rating.
  DraftEditorController({
    required this.draftId,
    required this.initialContent,
    required this.initialRating,
  });

  /// 当前文档草稿编号。
  ///
  /// Identifier of the draft document managed by this controller.
  final String draftId;

  /// 初始正文内容。
  ///
  /// Initial draft content loaded at initialization.
  final String initialContent;

  /// 初始评审分值。
  ///
  /// Initial review score loaded at initialization.
  final int initialRating;

  /// 最近一次异步刷盘记录的草稿编号（供诊断与测试校验 `autoDisposeAsync`）。
  ///
  /// Last draft ID flushed asynchronously during `autoDisposeAsync`.
  static String? lastAsyncFlushedDraftId;

  /// 自动追踪初始值与上一次值的评审分信号。
  ///
  /// Tracked rating signal remembering initial and previous values.
  late final TrackedSignal<int> rating;

  /// 支持撤销/重做（Undo / Redo）的正文快照历史栈信号。
  ///
  /// Change-stack signal providing Undo / Redo history for draft body snapshots.
  late final ChangeStackSignal<String> bodyHistory;

  /// 自动保存周期滴答信号（销毁时自动取消底层定时流）。
  ///
  /// Periodic auto-save timer signal disposed automatically on close.
  late final TimerSignal autoSaveTicker;

  /// 协同编辑事件流信号。
  ///
  /// Stream signal observing collaborative peer edit events.
  late final StreamSignal<String> collabStream;

  /// 通过 `createConnect` 桥接协同事件流的目标信号。
  ///
  /// Target signal connected to the collaborative event stream via `createConnect`.
  late final Signal<String> latestPeerEvent;

  /// 是否存在未保存变更（联动 `AdaptiveRoute.onExit` 离开守卫）。
  ///
  /// Whether this draft has unsaved changes (checked by `AdaptiveRoute.onExit`).
  late final Signal<bool> hasUnsavedChanges;

  /// 模拟协同编辑事件广播控制器。
  ///
  /// Broadcast stream controller simulating collaborative peer updates.
  late final StreamController<String> _collabController;

  /// 协同事件序号计数器。
  ///
  /// Monotonic counter for simulated peer events.
  int _peerSeq = 0;

  @override
  void onInit() {
    super.onInit();
    _collabController = StreamController<String>.broadcast();
    autoDispose(_collabController.close);

    rating = createTrackedSignal<int>(initialRating);
    bodyHistory = createChangeStackSignal<String>(initialContent, limit: 20);
    autoSaveTicker = createTimerSignal(const Duration(seconds: 5));
    collabStream = createStreamSignal<String>(
      () => _collabController.stream,
      options: AsyncSignalOptions<String>(
        initialValue: 'Connected to $draftId',
      ),
    );
    latestPeerEvent = createSignal<String>('Idle on $draftId');
    final Connect<String, String> bridge = createConnect<String, String>(
      latestPeerEvent,
    );
    bridge.from(_collabController.stream);

    hasUnsavedChanges = createSignal<bool>(false);

    // 同步当前活跃草稿给 DraftFilterController，供 AdaptiveRoute.onExit 查询。
    final DraftFilterController? filter = Wire.tryFind<DraftFilterController>();
    filter?.activeEditorDraftId.value = draftId;

    // 注册异步清理回调，演示草稿卸载或 resetAsync 时的异步刷盘。
    autoDisposeAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      lastAsyncFlushedDraftId = draftId;
    });
  }

  /// 更新当前草稿未保存状态，并同步通知 [DraftSummaryController]。
  ///
  /// Updates [hasUnsavedChanges] and synchronizes the dirty badge in
  /// [DraftSummaryController].
  void _setUnsaved(bool dirty) {
    hasUnsavedChanges.value = dirty;
    final DraftSummaryController? summary =
        Wire.tryFind<DraftSummaryController>();
    summary?.setDraftDirty(draftId, isDirty: dirty);
  }

  /// 追加一段内容到正文历史栈并标记为未保存。
  ///
  /// Appends [snippet] to [bodyHistory] and marks the draft as unsaved.
  ///
  /// - [snippet]：待追加的文本片段。 / Text snippet to append.
  void appendSnippet(String snippet) {
    final String next = '${bodyHistory.value}\n- $snippet';
    bodyHistory.value = next;
    _setUnsaved(true);
  }

  /// 按指定步长调整评审分并标记为未保存。
  ///
  /// Adjusts [rating] by [delta] and marks the draft as unsaved.
  ///
  /// - [delta]：调整步长（正数增加、负数减少）。 / Step delta to apply.
  void adjustRating(int delta) {
    rating.value = (rating.value + delta).clamp(1, 10);
    _setUnsaved(true);
  }

  /// 执行一步撤销（Undo）。
  ///
  /// Undoes the latest body snapshot change if available.
  void undoBody() {
    if (bodyHistory.canUndo) {
      bodyHistory.undo();
      _setUnsaved(true);
    }
  }

  /// 执行一步重做（Redo）。
  ///
  /// Redoes the latest undone body snapshot change if available.
  void redoBody() {
    if (bodyHistory.canRedo) {
      bodyHistory.redo();
      _setUnsaved(true);
    }
  }

  /// 模拟收到一条协同编辑事件并通过流桥接更新信号。
  ///
  /// Emits a simulated collaborative peer event into the broadcast stream.
  void simulatePeerEvent() {
    if (_collabController.isClosed) {
      return;
    }
    _peerSeq += 1;
    _collabController.add('Peer #$_peerSeq reviewed $draftId');
  }

  /// 保存当前草稿，清除未保存变更标记。
  ///
  /// Saves the current draft and clears [hasUnsavedChanges].
  void saveDraft() {
    _setUnsaved(false);
  }

  @override
  void onClose() {
    final DraftSummaryController? summary =
        Wire.tryFind<DraftSummaryController>();
    summary?.setDraftDirty(draftId, isDirty: false);
    super.onClose();
  }
}
