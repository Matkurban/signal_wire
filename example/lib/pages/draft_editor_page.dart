import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';

import '../controllers/draft_filter_controller.dart';
import '../models/draft_document_meta.dart';
import '../widgets/draft_editor_workspace.dart';
import '../widgets/pane_back_button.dart';

/// 文档草稿编辑器路由页（Branch 2 子路由），内嵌 [DraftEditorWorkspace] 并支持
/// 顶部快速切换草稿文档以触发 `WireStateMixin` 动态 `tag` 销毁与无缝重绑。
///
/// Draft editor route page (Branch 2 child route) hosting [DraftEditorWorkspace]
/// with an inline draft switcher bar that triggers dynamic `WireStateMixin.tag`
/// disposal and rebinding, synchronized with `AdaptiveRoute.onExit`.
class DraftEditorPage extends StatefulWidget {
  /// 创建文档草稿编辑器路由页。
  ///
  /// Creates a [DraftEditorPage] initially displaying [initialDraftId].
  ///
  /// - [initialDraftId]：由路由路径参数传入的初始草稿编号。 / Initial draft ID
  ///   from route path parameters.
  const DraftEditorPage({super.key, required this.initialDraftId});

  /// 路由传入的初始草稿编号。
  ///
  /// Initial draft document identifier.
  final String initialDraftId;

  @override
  State<DraftEditorPage> createState() => _DraftEditorPageState();
}

class _DraftEditorPageState extends State<DraftEditorPage> {
  late String _activeDraftId;

  @override
  void initState() {
    super.initState();
    _activeDraftId = widget.initialDraftId;
  }

  @override
  void didUpdateWidget(covariant DraftEditorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialDraftId != widget.initialDraftId) {
      _activeDraftId = widget.initialDraftId;
    }
  }

  void _switchDraft(String nextDraftId) {
    if (_activeDraftId == nextDraftId) {
      return;
    }
    setState(() {
      _activeDraftId = nextDraftId;
    });
    final DraftFilterController? filter = Wire.tryFind<DraftFilterController>();
    filter?.activeEditorDraftId.value = nextDraftId;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const PaneBackButton(),
        title: Text('Draft Editor · $_activeDraftId'),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: DraftFilterController.catalog
                    .map((DraftDocumentMeta meta) {
                      final bool selected = meta.id == _activeDraftId;
                      return ChoiceChip(
                        key: Key('chip_switch_draft_${meta.id}'),
                        label: Text('tag: ${meta.id}'),
                        selected: selected,
                        onSelected: (_) => _switchDraft(meta.id),
                      );
                    })
                    .toList(growable: false),
              ),
            ),
          ),
          Expanded(child: DraftEditorWorkspace(draftId: _activeDraftId)),
        ],
      ),
    );
  }
}
