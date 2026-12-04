import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';

import '../controllers/draft_editor_controller.dart';
import '../controllers/draft_filter_controller.dart';
import '../models/draft_document_meta.dart';

/// 草稿编辑工作区组件（模式 B：`SignalsMixin` + `WireStateMixin` 共存 + 动态 `tag` 切换）。
///
/// Draft editor workspace (Mode B: `SignalsMixin` + `WireStateMixin` with
/// dynamic `tag` switching). Changing [draftId] automatically disposes the
/// previous [DraftEditorController] and binds a fresh one while local
/// `SignalsMixin` UI state remains intact.
class DraftEditorWorkspace extends StatefulWidget {
  /// 创建草稿编辑工作区。
  ///
  /// Creates a [DraftEditorWorkspace] bound to [draftId].
  ///
  /// - [draftId]：当前编辑文档的唯一标识（用作 `WireStateMixin.tag`）。 /
  ///   Active draft identifier used as `WireStateMixin.tag`.
  const DraftEditorWorkspace({super.key, required this.draftId});

  /// 当前编辑文档标识。
  ///
  /// Identifier of the active draft document.
  final String draftId;

  @override
  State<DraftEditorWorkspace> createState() => _DraftEditorWorkspaceState();
}

class _DraftEditorWorkspaceState extends State<DraftEditorWorkspace>
    with
        // ignore: deprecated_member_use
        SignalsMixin,
        WireStateMixin<DraftEditorWorkspace, DraftEditorController> {
  /// 由 `SignalsMixin` 托管的局部评分调整步长信号（与控制器生命周期解耦）。
  ///
  /// Local rating step signal managed by `SignalsMixin` (preserved across
  /// dynamic controller `tag` switches).
  late final Signal<int> _ratingStep = createSignal<int>(1);

  /// 由 `SignalsMixin` 托管的局部 Markdown 预览开关信号。
  ///
  /// Local preview toggle signal managed by `SignalsMixin`.
  late final Signal<bool> _previewMode = createSignal<bool>(false);

  @override
  String? get tag => widget.draftId;

  @override
  DraftEditorController wire() {
    final DraftDocumentMeta meta = DraftFilterController.metaFor(
      widget.draftId,
    );
    return DraftEditorController(
      draftId: meta.id,
      initialContent: meta.initialContent,
      initialRating: meta.initialRating,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DraftDocumentMeta meta = DraftFilterController.metaFor(
      widget.draftId,
    );
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${meta.title} (${widget.draftId})',
                        key: const Key('draft_editor_heading'),
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SignalBuilder(
                      builder: (BuildContext context) {
                        final bool dirty = controller.hasUnsavedChanges.value;
                        return Chip(
                          key: const Key('draft_dirty_badge'),
                          label: Text(dirty ? 'Unsaved' : 'Saved'),
                          backgroundColor: dirty
                              ? colors.errorContainer
                              : colors.secondaryContainer,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    SignalBuilder(
                      builder: (BuildContext context) {
                        final AsyncState<TimerSignalEvent> tick =
                            controller.autoSaveTicker.value;
                        final String label = tick.map(
                          data: (TimerSignalEvent e) =>
                              'Auto-save tick #${e.iteration}',
                          error: (_) => 'Timer error',
                          loading: () => 'Auto-save armed',
                        );
                        return Chip(label: Text(label));
                      },
                    ),
                    SignalBuilder(
                      builder: (BuildContext context) {
                        return Chip(
                          key: const Key('draft_peer_connected'),
                          label: Text(
                            'Connect: ${controller.latestPeerEvent.value}',
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SignalBuilder(
                  builder: (BuildContext context) {
                    final String streamLabel = controller.collabStream.value
                        .map(
                          data: (String event) => 'Stream: $event',
                          error: (Object err) => 'Stream error: $err',
                          loading: () => 'Stream: connecting...',
                        );
                    return Text(
                      streamLabel,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'TrackedSignal Rating + SignalsMixin Local Step',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                SignalBuilder(
                  builder: (BuildContext context) {
                    return Text(
                      'Rating: ${controller.rating.value} '
                      '(prev: ${controller.rating.previousValue ?? "-"}, '
                      'init: ${controller.rating.initialValue})',
                      key: const Key('draft_rating_text'),
                    );
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.tonal(
                      key: const Key('btn_rating_inc'),
                      onPressed: () =>
                          controller.adjustRating(_ratingStep.value),
                      child: SignalBuilder(
                        builder: (BuildContext context) =>
                            Text('+${_ratingStep.value} Rating'),
                      ),
                    ),
                    OutlinedButton(
                      key: const Key('btn_toggle_local_step'),
                      onPressed: () {
                        _ratingStep.value = _ratingStep.value == 1 ? 2 : 1;
                      },
                      child: SignalBuilder(
                        builder: (BuildContext context) =>
                            Text('Local Step: ${_ratingStep.value}'),
                      ),
                    ),
                    SignalBuilder(
                      builder: (BuildContext context) {
                        return FilterChip(
                          key: const Key('chip_local_preview'),
                          label: const Text('Local Preview Mode'),
                          selected: _previewMode.value,
                          onSelected: (bool v) => _previewMode.value = v,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'ChangeStackSignal Body (Undo / Redo)',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                SignalBuilder(
                  builder: (BuildContext context) {
                    final String text = controller.bodyHistory.value;
                    final bool preview = _previewMode.value;
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: preview
                            ? colors.surfaceContainerHighest
                            : colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        preview ? '[PREVIEW]\n$text' : text,
                        key: const Key('draft_body_text'),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.icon(
                      key: const Key('btn_draft_append'),
                      onPressed: () => controller.appendSnippet(
                        'Revision note #${controller.bodyHistory.history.length + 1}',
                      ),
                      icon: const Icon(Icons.edit_note),
                      label: const Text('Append Revision'),
                    ),
                    SignalBuilder(
                      builder: (BuildContext context) {
                        // 读取 bodyHistory.value 以追踪历史栈变更。
                        controller.bodyHistory.value;
                        return OutlinedButton.icon(
                          key: const Key('btn_draft_undo'),
                          onPressed: controller.bodyHistory.canUndo
                              ? controller.undoBody
                              : null,
                          icon: const Icon(Icons.undo),
                          label: const Text('Undo'),
                        );
                      },
                    ),
                    SignalBuilder(
                      builder: (BuildContext context) {
                        controller.bodyHistory.value;
                        return OutlinedButton.icon(
                          key: const Key('btn_draft_redo'),
                          onPressed: controller.bodyHistory.canRedo
                              ? controller.redoBody
                              : null,
                          icon: const Icon(Icons.redo),
                          label: const Text('Redo'),
                        );
                      },
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn_draft_peer_event'),
                      onPressed: controller.simulatePeerEvent,
                      icon: const Icon(Icons.bolt),
                      label: const Text('Emit Peer Event'),
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('btn_draft_save'),
                      onPressed: controller.saveDraft,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save Draft'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
