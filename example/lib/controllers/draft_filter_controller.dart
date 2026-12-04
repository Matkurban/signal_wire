import 'package:flutter/scheduler.dart';
import 'package:signal_wire/signal_wire.dart';

import '../models/draft_document_meta.dart';

/// 草稿列表筛选控制器，作为 `MultiWireScope` 的首个托管控制器，负责分类筛选及
/// 记录当前打开的草稿标识（供路由 `onExit` 守卫读取）。
///
/// Draft list filter controller hosted inside `MultiWireScope`, managing
/// category filtering and tracking the active editor draft ID for `onExit`.
class DraftFilterController extends WireController {
  /// 预置的示例协作文档元数据列表。
  ///
  /// Built-in collaborative draft document catalog.
  static const List<DraftDocumentMeta> catalog = <DraftDocumentMeta>[
    DraftDocumentMeta(
      id: 'doc-arch',
      title: 'WireDesk DI Architecture RFC',
      category: 'RFC',
      initialContent: 'Layered WireModule bootstrap and stacked scope design.',
      initialRating: 4,
    ),
    DraftDocumentMeta(
      id: 'doc-api',
      title: 'Adaptive Pane Navigation Spec',
      category: 'Spec',
      initialContent:
          'One declarative route table for 1-column and 2-column layouts.',
      initialRating: 5,
    ),
    DraftDocumentMeta(
      id: 'doc-ops',
      title: 'Production Incident Runbook',
      category: 'Runbook',
      initialContent:
          'Verify fenix recreation, scope stack, and WireLogger stream.',
      initialRating: 3,
    ),
  ];

  /// 当前选中的文档分类过滤条件（`'All'` 表示不限分类）。
  ///
  /// Selected document category filter (`'All'` shows every draft).
  late final Signal<String> selectedCategory;

  /// 当前过滤后的草稿元数据列表计算信号。
  ///
  /// Filtered list of draft metadata items.
  late final Computed<List<DraftDocumentMeta>> filteredDrafts;

  /// 当前编辑器内正在编辑的草稿 ID（支持同页动态切换 `tag` 后与 `onExit` 联动）。
  ///
  /// Active draft ID currently edited in `DraftEditorPage` (kept in sync on
  /// dynamic `tag` switches so `AdaptiveRoute.onExit` checks the live draft).
  late final Signal<String?> activeEditorDraftId;

  @override
  void onInit() {
    super.onInit();
    selectedCategory = createSignal<String>('All');
    activeEditorDraftId = createSignal<String?>(null);
    filteredDrafts = createComputed<List<DraftDocumentMeta>>(() {
      final String category = selectedCategory.value;
      if (category == 'All') {
        return catalog;
      }
      return catalog
          .where((DraftDocumentMeta item) => item.category == category)
          .toList(growable: false);
    });
  }

  /// 更新分类筛选条件。
  ///
  /// Selects [category] as the active filter.
  void selectCategory(String category) {
    selectedCategory.value = category;
  }

  /// 帧安全地更新当前活跃编辑器的草稿编号（避免在 `onInit`/`onClose` 构建期触发重绘冲突）。
  ///
  /// Frame-safely updates [activeEditorDraftId] without triggering rebuild
  /// assertions during widget lifecycle transitions (`onInit` / `onClose`).
  ///
  /// - [draftId]：当前活跃草稿编号，或 `null` 表示已退出编辑。 / Active draft ID
  ///   or `null` when closed.
  void setActiveEditorDraft(String? draftId) {
    if (isClosed) {
      return;
    }

    void apply() {
      if (isClosed) {
        return;
      }
      activeEditorDraftId.value = draftId;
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

  /// 根据 [draftId] 查找草稿元数据；不存在时回退首条默认文档。
  ///
  /// Looks up metadata by [draftId], falling back to the first catalog entry.
  static DraftDocumentMeta metaFor(String draftId) {
    for (final DraftDocumentMeta item in catalog) {
      if (item.id == draftId) {
        return item;
      }
    }
    return catalog.first;
  }
}
