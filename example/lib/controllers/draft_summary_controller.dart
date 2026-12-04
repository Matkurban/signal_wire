import 'package:flutter/scheduler.dart';
import 'package:signal_wire/signal_wire.dart';

import 'draft_filter_controller.dart';

/// 草稿摘要统计控制器，作为 `MultiWireScope` 的第二个托管控制器，实时汇总未保存草稿数。
///
/// Draft summary controller hosted alongside [DraftFilterController] inside
/// `MultiWireScope`, tracking unsaved draft counts reactively in a frame-safe
/// manner.
class DraftSummaryController extends WireController {
  /// 存在未保存变更的草稿编号集合。
  ///
  /// Set of draft IDs currently containing unsaved changes.
  late final SetSignal<String> dirtyDraftIds;

  /// 总草稿数与未保存草稿数摘要文本。
  ///
  /// Computed summary string combining total and unsaved draft counts.
  late final Computed<String> summaryText;

  @override
  void onInit() {
    super.onInit();
    dirtyDraftIds = createSetSignal<String>(<String>{});
    summaryText = createComputed<String>(() {
      final int total = DraftFilterController.catalog.length;
      final int dirty = dirtyDraftIds.length;
      return '$total drafts · $dirty unsaved';
    });
  }

  /// 更新指定草稿的未保存状态标记（帧安全，避免在 `didUpdateWidget`/`dispose` 期间触发构建冲突）。
  ///
  /// Marks or clears the dirty flag for [draftId] safely even when invoked
  /// during widget tree updates or disposal.
  ///
  /// - [draftId]：草稿编号。 / Draft identifier.
  /// - [isDirty]：是否有未保存修改。 / Whether the draft has unsaved changes.
  void setDraftDirty(String draftId, {required bool isDirty}) {
    if (isClosed) {
      return;
    }

    void apply() {
      if (isClosed) {
        return;
      }
      if (isDirty) {
        dirtyDraftIds.add(draftId);
      } else {
        dirtyDraftIds.remove(draftId);
      }
    }

    SchedulerBinding? scheduler;
    try {
      scheduler = SchedulerBinding.instance;
    } catch (_) {
      scheduler = null;
    }

    if (scheduler != null &&
        scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => apply());
      return;
    }

    apply();
  }
}
