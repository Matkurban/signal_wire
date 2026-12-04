import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

import '../controllers/draft_filter_controller.dart';
import '../controllers/draft_summary_controller.dart';
import '../models/draft_document_meta.dart';

/// 文档草稿列表页（Branch 2，演示扁平化 `MultiWireScope` + `WireScopeEntry`）。
///
/// Draft list page (Branch 2) showcasing flat composition with
/// `MultiWireScope` and `WireScopeEntry`, reading controllers via
/// `WireScope.of`, `WireScope.maybeOf`, and `WireScope.of(..., listen: false)`.
class DraftListPage extends StatelessWidget {
  /// 创建文档草稿列表页。
  ///
  /// Creates a [DraftListPage].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  const DraftListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiWireScope(
      scopes: <WireScopeEntry<WireController>>[
        WireScopeEntry<DraftFilterController>(
          key: const ValueKey<String>('scope_draft_filter'),
          create: DraftFilterController.new,
        ),
        WireScopeEntry<DraftSummaryController>(
          key: const ValueKey<String>('scope_draft_summary'),
          create: DraftSummaryController.new,
        ),
      ],
      child: const _DraftListBody(),
    );
  }
}

class _DraftListBody extends StatelessWidget {
  const _DraftListBody();

  @override
  Widget build(BuildContext context) {
    final DraftFilterController filter = WireScope.of<DraftFilterController>(
      context,
    );
    final DraftSummaryController? summary =
        WireScope.maybeOf<DraftSummaryController>(context);
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('WireDesk · Drafts')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'MultiWireScope · Flat Scoped Composition',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (summary != null)
                    SignalBuilder(
                      builder: (BuildContext context) {
                        return Chip(
                          key: const Key('draft_summary_chip'),
                          label: Text(summary.summaryText.value),
                          backgroundColor: colors.secondaryContainer,
                        );
                      },
                    ),
                  const SizedBox(height: 10),
                  SignalBuilder(
                    builder: (BuildContext context) {
                      final String selected = filter.selectedCategory.value;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <String>['All', 'RFC', 'Spec', 'Runbook']
                            .map((String category) {
                              return ChoiceChip(
                                key: Key('chip_draft_cat_$category'),
                                label: Text(category),
                                selected: selected == category,
                                onSelected: (_) {
                                  // 事件回调中使用 listen: false 安全访问。
                                  WireScope.of<DraftFilterController>(
                                    context,
                                    listen: false,
                                  ).selectCategory(category);
                                },
                              );
                            })
                            .toList(growable: false),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SignalBuilder(
            builder: (BuildContext context) {
              final AdaptiveRouter router = AdaptiveRouter.of(context);
              final String currentLocation = router.location.value;
              final List<DraftDocumentMeta> items = filter.filteredDrafts.value;
              final Set<String> dirtyIds =
                  summary?.dirtyDraftIds.value ?? const <String>{};
              return Column(
                children: items
                    .map((DraftDocumentMeta doc) {
                      final bool isDirty = dirtyIds.contains(doc.id);
                      final String target = router.namedLocation(
                        'draftEditor',
                        pathParameters: <String, String>{'draftId': doc.id},
                      );
                      final bool isSelected = currentLocation == target;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            key: Key('draft_item_${doc.id}'),
                            selected: isSelected,
                            leading: Icon(
                              isDirty
                                  ? Icons.edit_document
                                  : Icons.description_outlined,
                              color: isDirty ? colors.error : colors.primary,
                            ),
                            title: Text(doc.title),
                            subtitle: Text(
                              '${doc.category} · tag="${doc.id}"'
                              '${isDirty ? " · Unsaved" : ""}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              if (router.location.value == target) {
                                return;
                              }
                              while (router.canPop()) {
                                if (!await router.maybePop()) {
                                  return;
                                }
                              }
                              await router.pushNamedAndRemoveUntil(
                                target,
                                (AdaptiveRouteMatch match) =>
                                    match.matchedLocation == '/drafts',
                              );
                            },
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }
}
