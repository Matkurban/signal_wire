import 'package:signal_wire/signal_wire.dart';

/// 在 `onInit()` 中先创建信号再抛出异常的测试资源类，用于验证异常回滚与防泄漏清理。
///
/// Test disposable that creates a signal inside `onInit()` before throwing,
/// used to verify container rollback and leak-free cleanup.
class ThrowingInitDisposable extends WireDisposable {
  /// 创建一个在初始化阶段抛异常的测试对象。
  ///
  /// Creates a [ThrowingInitDisposable].
  ThrowingInitDisposable({this.message = 'init failed'});

  /// 抛出的异常信息。
  ///
  /// Exception message thrown during [onInit].
  final String message;

  /// 在抛异常前创建的信号，用于断言回滚后已被释放。
  ///
  /// Signal created before throwing, verified as disposed after rollback.
  FlutterSignal<int>? createdSignal;

  /// 记录用户 `onClose()` 是否被误调用。
  ///
  /// Records whether user [onClose] was called.
  bool onCloseCalled = false;

  @override
  void onInit() {
    super.onInit();
    createdSignal = createSignal<int>(42);
    throw StateError(message);
  }

  @override
  void onClose() {
    onCloseCalled = true;
    super.onClose();
  }
}
