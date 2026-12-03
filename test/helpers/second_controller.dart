import 'package:signal_wire/signal_wire.dart';

/// 第二个测试控制器类型，用于 `MultiWireScope` 多控制器组合测试。
///
/// Secondary test controller used in `MultiWireScope` composition tests.
class SecondController extends WireController {
  /// 创建一个辅助测试控制器。
  ///
  /// Creates a [SecondController].
  SecondController({this.title = 'second'});

  /// 控制器标题。
  ///
  /// Controller title.
  final String title;

  /// 响应式标题信号。
  ///
  /// Reactive title signal.
  late final FlutterSignal<String> titleSignal;

  @override
  void onInit() {
    super.onInit();
    titleSignal = createSignal<String>(title);
  }
}
