import 'package:signal_wire/signal_wire.dart';

/// 页内独立核验卡片控制器，配合 `IsolatedCheckCard`（`WireView` 且 `isolated => true`）
/// 在同一页面同时挂载多个相同类型的无 `tag` 视图，直观验证互不串台与自动回收。
///
/// Independent checklist card controller paired with [IsolatedCheckCard]
/// (`WireView` with `isolated => true` and no `tag`) to demonstrate multiple
/// same-type views on screen without state collision.
class IsolatedCheckController extends WireController {
  /// 创建一个独立核验卡片控制器。
  ///
  /// Creates an [IsolatedCheckController].
  ///
  /// - [title]：核验卡片标题（如 `QA Sign-off`、`Security Sign-off`）。 /
  ///   Display title of this checklist card.
  IsolatedCheckController({required this.title});

  /// 递增实例序号，用于区分同一页面内的不同隔离控制器实例。
  ///
  /// Monotonic instance counter distinguishing concurrent isolated instances.
  static int _instanceCounter = 0;

  /// 核验卡片标题。
  ///
  /// Display title of this card.
  final String title;

  /// 当前隔离实例唯一编号。
  ///
  /// Unique instance ID assigned during [onInit].
  late final int instanceId;

  /// 当前卡片独立的通过核验计数信号。
  ///
  /// Isolated approval counter for this card.
  late final Signal<int> approvedCount;

  @override
  void onInit() {
    super.onInit();
    instanceId = ++_instanceCounter;
    approvedCount = createSignal<int>(0);
  }

  /// 递增当前卡片的独立核验计数。
  ///
  /// Increments this card's isolated approval counter.
  void approveOnce() {
    approvedCount.value += 1;
  }
}
