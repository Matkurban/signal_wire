import 'package:signal_wire/signal_wire.dart';

/// 注册在 `'session'` 作用域内的用户收件箱长连接服务，演示 `autoDisposeAsync`
/// 在退出登录执行 `Wire.popScopeAsync()` 时的异步清理与离线队列冲刷。
///
/// Session-scoped inbox service demonstrating `autoDisposeAsync` flushing an
/// offline queue cleanly when `Wire.popScopeAsync()` runs on sign-out.
class SessionInboxService extends WireService {
  /// 最近一次异步冲刷的离线消息数（供运维与测试观测）。
  ///
  /// Number of queued messages flushed during the last `autoDisposeAsync` run.
  static int lastFlushedCount = 0;

  /// 待冲刷的未读会话消息队列计数信号。
  ///
  /// Reactive count of pending session inbox messages.
  late final Signal<int> pendingMessages;

  @override
  void onInit() {
    super.onInit();
    pendingMessages = createSignal<int>(3);
    autoDisposeAsync(() async {
      final int toFlush = pendingMessages.value;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      lastFlushedCount = toFlush;
    });
  }

  /// 模拟收到一条新会话消息。
  ///
  /// Simulates receiving an incoming session message.
  void enqueueMessage() {
    pendingMessages.value += 1;
  }
}
