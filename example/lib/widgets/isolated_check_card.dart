import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';

import '../controllers/isolated_check_controller.dart';

/// 开启 `isolated => true` 且不传 `tag` 的独立核验卡片视图。
///
/// Isolated checklist card (`WireView` with `isolated => true` and no `tag`).
/// Multiple instances can be mounted side by side on the same page with
/// completely independent [IsolatedCheckController] lifecycles.
class IsolatedCheckCard extends WireView<IsolatedCheckController> {
  /// 创建一个独立核验卡片视图。
  ///
  /// Creates an [IsolatedCheckCard].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  /// - [cardId]：用于定位测试键的卡片标识（不作为 DI `tag`）。 / Card key suffix
  ///   for UI testing (intentionally not used as a DI `tag`).
  /// - [title]：核验项标题。 / Checklist title.
  const IsolatedCheckCard({
    super.key,
    required this.cardId,
    required this.title,
  });

  /// 卡片展示键后缀（仅用于 Widget Key，不传给 DI `tag`）。
  ///
  /// Key suffix for UI identification (not passed to DI `tag`).
  final String cardId;

  /// 核验卡片标题。
  ///
  /// Card display title.
  final String title;

  @override
  bool get isolated => true;

  @override
  IsolatedCheckController wire() => IsolatedCheckController(title: title);

  @override
  Widget build(BuildContext context) {
    final IsolatedCheckController ctrl = controllerOf(context);
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Card(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              ctrl.title,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'isolated: true · #${ctrl.instanceId}',
              style: textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            SignalBuilder(
              builder: (BuildContext context) {
                return Text(
                  'Approvals: ${ctrl.approvedCount.value}',
                  key: Key('isolated_card_count_$cardId'),
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: Key('btn_isolated_card_inc_$cardId'),
              onPressed: () =>
                  controllerOf(context, listen: false).approveOnce(),
              icon: const Icon(Icons.verified_outlined, size: 16),
              label: const Text('Approve +1'),
            ),
          ],
        ),
      ),
    );
  }
}
