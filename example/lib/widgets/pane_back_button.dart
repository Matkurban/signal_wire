import 'package:material_ui/material_ui.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

/// 适配单栏与双栏滑动栈的统一返回按钮，点击时调用 `AdaptiveRouter.maybePopFrom(context)`
/// 以正确触发 `AdaptiveRoute.onExit` 等离开守卫。
///
/// Adaptive back button that invokes `AdaptiveRouter.maybePopFrom(context)` in
/// both 1-column and 2-column layouts so `AdaptiveRoute.onExit` guards run.
class PaneBackButton extends StatelessWidget {
  /// 创建一个统一返回按钮。
  ///
  /// Creates a [PaneBackButton].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  /// - [tooltip]：无障碍提示文本。 / Accessibility tooltip.
  const PaneBackButton({super.key, this.tooltip = 'Back'});

  /// 无障碍提示文本。
  ///
  /// Tooltip text for the button.
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final AdaptivePaneScope? paneScope = AdaptivePaneScope.maybeOf(context);
    final AdaptiveRouter? router = AdaptiveRouter.maybeOf(context);
    final bool canGoBack = paneScope != null
        ? paneScope.showBack
        : (router?.canPop() ?? false);

    if (!canGoBack) {
      return const SizedBox.shrink();
    }

    return IconButton(
      key: const Key('btn_pane_back'),
      tooltip: tooltip,
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        AdaptiveRouter.of(context).maybePopFrom(context);
      },
    );
  }
}
