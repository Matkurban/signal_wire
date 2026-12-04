/// 非 `WireDisposable` 的第三方审计通道客户端封装，用于演示 `Wire.putIfAbsent`
/// 搭配自定义异步 `dispose` 回调自动回收外部资源。
///
/// Plain third-party audit stream client (intentionally NOT extending
/// `WireDisposable`) demonstrating `Wire.putIfAbsent` with a custom async
/// `dispose` callback for automatic cleanup.
class AuditStreamClient {
  /// 创建审计通道客户端。
  ///
  /// Creates an [AuditStreamClient].
  ///
  /// - [endpoint]：模拟审计上报端点。 / Simulated audit ingestion endpoint.
  AuditStreamClient({required this.endpoint});

  /// 审计上报端点地址。
  ///
  /// Audit ingestion endpoint URI.
  final String endpoint;

  /// 已记录的审计事件列表。
  ///
  /// Recorded audit event lines.
  final List<String> events = <String>[];

  /// 通道是否已关闭。
  ///
  /// Whether this client has been closed via its custom async disposer.
  bool isClosed = false;

  /// 上报一条审计事件。
  ///
  /// Records an audit event if the client is still open.
  ///
  /// - [event]：审计事件描述。 / Audit event description.
  void track(String event) {
    if (isClosed) {
      return;
    }
    events.add(event);
  }

  /// 模拟异步冲刷并关闭底层通道，由 `Wire.putIfAbsent(..., dispose: ...)` 托管调用。
  ///
  /// Simulates asynchronously flushing and closing the underlying connection,
  /// invoked automatically by `Wire`'s custom `dispose` callback.
  Future<void> closeAsync() async {
    if (isClosed) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
    isClosed = true;
  }
}
