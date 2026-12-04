import 'package:signal_wire/signal_wire.dart';

import '../modules/session_module.dart';

/// 全局常驻认证服务，混入 [WireAsyncInitMixin] 演示 `onInit()` -> `await onInitAsync()`
/// 异步会话恢复，并驱动 `'session'` 作用域的压栈与异步弹栈。
///
/// Global permanent authentication service mixing in [WireAsyncInitMixin] to
/// demonstrate `onInit()` -> `await onInitAsync()` session restoration and
/// managing the `'session'` DI scope stack.
class AuthService extends WireService with WireAsyncInitMixin {
  /// 当前登录用户名信号；未登录时为 `null`。
  ///
  /// Reactive username of the signed-in user, or `null` when signed out.
  late final Signal<String?> username;

  /// 是否已登录的计算属性。
  ///
  /// Computed flag indicating whether a user session is active.
  late final Computed<bool> isSignedIn;

  /// 异步会话恢复摘要（由 `onInitAsync()` 填充）。
  ///
  /// Summary populated during `onInitAsync()` when restoring session state.
  late final Signal<String> restoredSummary;

  /// 作用域变更版本号信号，供诊断面板监听作用域压栈/弹栈后立即刷新。
  ///
  /// Revision counter bumped whenever scope stack transitions complete so
  /// diagnostics widgets can reactively refresh.
  late final Signal<int> scopeRevision;

  @override
  void onInit() {
    super.onInit();
    username = createSignal<String?>(null);
    isSignedIn = createComputed<bool>(() => username.value != null);
    restoredSummary = createSignal<String>('Restoring session...');
    scopeRevision = createSignal<int>(0);
  }

  @override
  Future<void> onInitAsync() async {
    await super.onInitAsync();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    restoredSummary.value = 'Async session bootstrap complete (Guest)';
  }

  /// 登录并异步压入 `'session'` 作用域（安装 [SessionModule]，遮蔽 `WorkspacePolicy`）。
  ///
  /// Signs in as [name] and pushes the `'session'` scope asynchronously via
  /// [SessionModule], shadowing the base `WorkspacePolicy`.
  ///
  /// - [name]：登录用户名，默认 `'Alice'`。 / Username to sign in as.
  Future<void> signIn({String name = 'Alice'}) async {
    if (!Wire.hasScope(SessionModule.scopeName)) {
      await Wire.pushScopeAsync(
        name: SessionModule.scopeName,
        init: (WireContainer wire) => wire.installAsync(const SessionModule()),
      );
    }
    username.value = name;
    restoredSummary.value = 'Active session scope for $name';
    notifyScopeChanged();
  }

  /// 退出登录并异步卸载 `'session'` 作用域（等待 `SessionInboxService` 异步清理并恢复 `base` 策略）。
  ///
  /// Signs out and asynchronously drops the `'session'` scope, awaiting
  /// `SessionInboxService`'s `autoDisposeAsync` flush and restoring the base
  /// `WorkspacePolicy`.
  Future<void> signOut() async {
    if (Wire.hasScope(SessionModule.scopeName)) {
      if (Wire.currentScopeName == SessionModule.scopeName) {
        await Wire.popScopeAsync();
      } else {
        await Wire.dropScopeAsync(SessionModule.scopeName);
      }
    }
    username.value = null;
    restoredSummary.value = 'Signed out (restored base policy)';
    notifyScopeChanged();
  }

  /// 切换登录/登出状态。
  ///
  /// Toggles between signed-in and guest states.
  ///
  /// - [fallbackName]：登录时使用的默认用户名。 / Username used when signing in.
  Future<void> toggleAuth({String fallbackName = 'Alice'}) async {
    if (isSignedIn.value) {
      await signOut();
    } else {
      await signIn(name: fallbackName);
    }
  }

  /// 递增 [scopeRevision] 通知诊断视图刷新作用域与快照信息。
  ///
  /// Bumps [scopeRevision] so scope/diagnostics views refresh immediately.
  void notifyScopeChanged() {
    scopeRevision.value += 1;
  }
}
