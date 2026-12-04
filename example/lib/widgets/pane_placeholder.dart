import 'package:material_ui/material_ui.dart';

/// 宽屏双栏模式下，当当前分支页面栈深度为 1 时的右栏空态占位组件。
///
/// Right-pane empty placeholder displayed in 2-column expanded layouts when
/// the active branch stack depth is 1.
class PanePlaceholder extends StatelessWidget {
  /// 创建一个右栏空态占位组件。
  ///
  /// Creates a [PanePlaceholder].
  ///
  /// - [icon]：展示图标。 / Illustrative icon.
  /// - [title]：占位标题。 / Headline text.
  /// - [subtitle]：引导副标题。 / Explanatory subtitle.
  const PanePlaceholder({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  /// 中心展示图标。
  ///
  /// Center icon.
  final IconData icon;

  /// 占位主标题。
  ///
  /// Placeholder title.
  final String title;

  /// 占位引导文案。
  ///
  /// Guidance subtitle.
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 48, color: colors.primary),
              const SizedBox(height: 16),
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
