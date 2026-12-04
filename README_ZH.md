# signal_wire

[English](README.md) | 简体中文

`signal_wire` 是一个纯 Dart 编写的轻量级 Flutter 插件，将 `signals_flutter` 的细粒度响应式状态管理与极简依赖注入（Service Locator）、生命周期自动回收有机结合。

## 核心设计边界

- **绝对不包含路由功能**：无需自定义 `MaterialApp`，不接管 `Navigator`，完全兼容原生路由、`go_router`、`auto_route` 等任意路由方案。
- **拒绝全家桶冗余**：不包含国际化、主题切换、Snackbar/Dialog、HTTP 请求等无关功能。
- **100% 基于 `signals_flutter`**：不重复造响应式轮子，直接复用并完整导出 `signals_flutter`（`signal`、`computed`、`effect`、`SignalBuilder`、`SignalStatefulWidget`、`SignalsMixin` 等）。
- **纯 Dart 全平台通用**：原生支持 Android、iOS、macOS、Windows、Linux 与 Web。

## 安装

在 `pubspec.yaml` 中添加依赖：

```yaml
dependencies:
  signal_wire: ^1.1.0
```

只需引入唯一入口（已自动 re-export `signals_flutter`）：

```dart
import 'package:signal_wire/signal_wire.dart';
```

## 1. 三层生命周期与全家族 Signals 自动回收

### `WireDisposable`（底层基类）
提供具备防重复初始化与防重复销毁保护的 `onInit()` / `onClose()` 钩子，并自动收集内部创建的所有响应式资源与清理回调。`onClose()` 触发时按后进先出（LIFO）顺序安全释放全部资源，彻底杜绝内存泄漏。

内置全家族托管工厂方法（均直接透传 `signals_flutter` 标准 `options`）：
- **核心原语**：`createSignal`、`createLazySignal`、`createReadonlySignal`、`createComputed`、`createEffect`
- **响应式集合**：`createListSignal`、`createSetSignal`、`createMapSignal`、`createIterableSignal`、`createQueueSignal`
- **历史与追踪**：`createChangeStackSignal`（撤销/重做 Undo/Redo）、`createTrackedSignal`（追踪初始值与上一次值）
- **异步与流**：`createAsyncSignal`、`createFutureSignal`、`createStreamSignal`、`createComputedAsync`、`createComputedFrom`、`createTimerSignal`、`createConnect`
- **通用托管**：`trackSignal`（一键托管 `LinkedSignal`、`PersistedSignal`、`TickerSignal` 等任意信号）、`autoDispose(VoidCallback)` 与 `autoDisposeAsync(Future<void> Function())`

### `WireController extends WireDisposable` 与 `WireReadyMixin`（按需首帧就绪）
面向 UI 视图层，默认随所属页面或作用域卸载而自动销毁。普通 `WireController` **默认不注册任何首帧帧回调**（零冗余开销）；仅在确实需要首帧渲染完成后执行逻辑时，按需混入 `WireReadyMixin`（`class HomeController extends WireController with WireReadyMixin`），即可获得经 `WidgetsBinding.instance.addPostFrameCallback` 调度的 `onReady()` 钩子（若在首帧前已被销毁则自动跳过）。

### `WireService extends WireDisposable`（全局常驻服务）
面向全局常驻能力（用户鉴权、IM 长连接、本地存储等），脱离 UI 渲染周期（无 `onReady()`）。注册进容器时默认开启 `permanent: true` 常驻保护，防止被普通 `Wire.delete()` 误删（仅当显式传入 `force: true` 时销毁）。

```dart
class AuthService extends WireService {
  late final FlutterSignal<String?> username;
  late final FlutterComputed<bool> isSignedIn;

  @override
  void onInit() {
    super.onInit();
    username = createSignal<String?>(
      null,
      options: const SignalOptions<String?>(name: 'auth_username'),
    );
    isSignedIn = createComputed<bool>(
      () => username.value != null,
      options: const ComputedOptions<bool>(name: 'auth_is_signed_in'),
    );
  }

  void signIn(String name) => username.value = name;
  void signOut() => username.value = null;
}
```

## 2. 极简依赖注入容器（`Wire`）

所有 API 均支持通过 `tag` 区分同类型多实例：

```dart
// 立即注册（WireService 自动开启 permanent: true）
final auth = Wire.put<AuthService>(AuthService());

// 同键重复 put 默认返回已有实例并输出 WARNING 日志；
// 传入 force: true 时先原子初始化替换再帧安全销毁旧实例，保证界面零异常。
final freshCtrl = Wire.put<TaskController>(TaskController(), force: true);

// 异步初始化并注册（适合 runApp 前初始化 WireService，内置并发去重）
await Wire.putAsync<AuthService>(() async => AuthService());

// 懒加载注册（fenix: true 时销毁后再次 find 自动重建全新实例）
Wire.lazyPut<SearchController>(
  () => SearchController(),
  tag: 'global_search',
  fenix: true,
);

// 查找实例（未注册时抛出包含明确 Type 与 tag 的 WireNotFoundException）
final search = Wire.find<SearchController>(tag: 'global_search');

// 检查与销毁
if (Wire.isRegistered<SearchController>(tag: 'global_search')) {
  Wire.delete<SearchController>(tag: 'global_search');
}

// 强制销毁常驻服务
Wire.delete<AuthService>(force: true);

// 安全查找、不浪费构造的 putIfAbsent 与第三方对象自定义 dispose
final existing = Wire.tryFind<SearchController>(tag: 'global_search');
final client = Wire.putIfAbsent<HttpClient>(() => HttpClient(), dispose: (c) => c.close());

// 无参瞬态工厂与编译期强类型带参工厂
Wire.factory<OrderDraft>(() => OrderDraft());
Wire.factoryParam<ItemDetail, int, String>((id, title) => ItemDetail(id, title));
final detail = Wire.findParam<ItemDetail, int, String>(42, 'Specs');

// 批量重置容器（LIFO 逆序 + 异常隔离；含异步清理时使用 resetAsync）
await Wire.resetAsync(clearPermanent: true);
```

## 2.5. 多容器、栈式作用域、异步编排与模块化（v1.1.0）

```dart
// 独立容器实例与局部组件树隔离
final testWire = Wire.createContainer(environment: WireEnv.test);
WireContainerScope(container: testWire, child: const MyApp());

// 栈式作用域（上层遮蔽下层，弹出时 LIFO 自动销毁该层全部条目）
Wire.pushScope(
  name: 'session',
  init: (wire) => wire.put<SessionStore>(SessionStore()),
);
await Wire.popScopeAsync(); // 亦支持 dropScope / popScopesTill

// 异步依赖编排：WireAsyncInitMixin、lazyPutAsync、dependsOn、isReady、allReady
Wire.lazyPutAsync<AuthService>(() async => AuthService());
Wire.putAsync<UserRepo>(() async => UserRepo(), dependsOn: [AuthService]);
await Wire.allReady(timeout: const Duration(seconds: 5));

// 模块化注册与环境过滤
Wire.configure(environment: WireEnv.prod);
await Wire.installAllAsync([CoreModule(), AnalyticsModule()]);

// 容器调试自检（绝不触发懒加载）
debugPrint(Wire.debugDump());
```

## 3. 视图层与页面逻辑绑定的三种模式

三种模式在泛型上均严格约束为 `T extends WireController`（编译期禁止将全局 `WireService` 误绑到页面生命周期），并遵循**“谁创建、谁销毁”**原则。

### 模式 A：`WireView<T extends WireController>`（自定义 `ComponentElement`）

直接继承 `Widget`（无 `StatefulWidget` 样板代码）。重写 `wire()` 时自动在挂载期注册、卸载期回收；不重写 `wire()` 时默认通过 `Wire.find` 复用外部已注入实例且卸载不销毁。

```dart
class TaskBoardPage extends WireView<TaskBoardController> {
  const TaskBoardPage({super.key});

  @override
  TaskBoardController wire() => TaskBoardController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('任务看板')),
      body: SignalBuilder(
        builder: (context) => Text('任务总数: ${controller.tasks.length}'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: controller.addQuickTask,
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

### 模式 B：`WireStateMixin<W, T extends WireController>`（`StatefulWidget` 混入）

专为需要使用 `StatefulWidget` 的页面设计，可与 `SignalsMixin`、`TickerProviderStateMixin`、`AutomaticKeepAliveClientMixin` 或 `SignalStatefulWidget` 无缝混用。

```dart
class DraftEditorPage extends StatefulWidget {
  const DraftEditorPage({super.key});

  @override
  State<DraftEditorPage> createState() => _DraftEditorPageState();
}

class _DraftEditorPageState extends State<DraftEditorPage>
    with SignalsMixin, WireStateMixin<DraftEditorPage, DraftEditorController> {
  late final localStep = createSignal<int>(5);

  @override
  DraftEditorController wire() => DraftEditorController();

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) => Column(
        children: [
          Text('当前积分: ${controller.score.value}'),
          Text('局部步长: ${localStep.value}'),
          FilledButton(
            onPressed: () => controller.addScore(localStep.value),
            child: const Text('增加积分'),
          ),
        ],
      ),
    );
  }
}
```

### 模式 C：`WireScope<T extends WireController>`（作用域包裹）

可包裹任意组件（`StatelessWidget`、`StatefulWidget` 或第三方组件），将控制器的创建与销毁严格绑定到 `WireScope` 子树生命周期，支持 `builder` / `child` 与动态切换 `tag`。

```dart
WireScope<ProjectScopeController>(
  tag: activeRoomTag,
  isolated: false, // 设为 `true` 时每次挂载完全独立隔离
  create: () => ProjectScopeController(roomName: activeRoomTag),
  builder: (context, controller) {
    return SignalBuilder(
      builder: (context) => Text(
        '房间 ${controller.roomName}: ${controller.onlineCount.value} 人在线',
      ),
    );
  },
)

// 扁平化多控制器组合 + WireScope.of<T>(context)
MultiWireScope(
  scopes: [
    WireScopeEntry<FilterController>(create: () => FilterController(), isolated: true),
    WireScopeEntry<ListController>(create: () => ListController(), isolated: true),
  ],
  builder: (context) {
    final filter = WireScope.of<FilterController>(context);
    return Text('筛选条件: ${filter.query.value}');
  },
)
```

三种模式均原生支持 `Wire.put(..., force: true)` 自动刷新 UI、路由转场重叠期引用计数防误删以及 `isolated: true` 独立实例模式（`WireView` 提供 `controllerOf(context)`，`WireScope` 提供 `WireScope.of<T>(context)`）。

## 4. 结构化日志系统（`WireLogger`）

`WireLogger` 默认在 Debug 模式开启、Release 模式静默，支持按 `WireLogLevel` 过滤、按 `WireLogCategory` 分类，并可通过自定义 `handler` 接入任意第三方日志框架或应用内调试面板（内置防重入保护）：

```dart
WireLogger.configure(
  enabled: true,
  minLevel: WireLogLevel.info,
  handler: (WireLogRecord record) {
    debugPrint(record.format());
  },
);
```

## 示例应用（WireDesk）

完整的生产级自适应多栏协作工作台示例位于 [`example/lib/main.dart`](example/lib/main.dart)，集成 [`xue_hua_adaptive_sliding_layout`](https://pub.dev/packages/xue_hua_adaptive_sliding_layout) 实现 1/2 栏声明式滑动路由（验证 `signal_wire` 零路由侵入），完整覆盖 `signal_wire` v1.1.0 全部特性：
- **启动编排与模块化注册**：`WireEnv`、`WireModule`（`CoreSyncModule`、`CoreAsyncModule`、`SessionModule`）、`Wire.installAll` / `installAllAsync`、`dependsOn`、`WireAsyncInitMixin`、`allReady` / `isReady`、`putIfAbsent` 自定义异步 `dispose`、`factory` / `factoryParam` / `factoryParam1`
- **Branch 1（`/tasks` -> `:taskId`）— 模式 A（`WireView` + `WireReadyMixin`）**：`ListSignal`、`SetSignal`、`FutureSignal`、`Computed`、可手动提前停止的 `Effect`，以及支持递归压栈互不串台的 `isolated: true` 任务详情页
- **Branch 2（`/drafts` -> `:draftId`）— `MultiWireScope` + 模式 B（`WireStateMixin` + `SignalsMixin`）**：扁平化 `MultiWireScope` 列表 + 支持 `TrackedSignal`、`ChangeStackSignal`（Undo/Redo）、`TimerSignal`、`StreamSignal`、`Connect`、动态 `tag` 切换与 `AdaptiveRoute.onExit` 未保存拦截守卫的草稿编辑器
- **Branch 3（`/rooms` -> `:roomId`）— 模式 C（`WireScope`）**：覆盖 `MapSignal`、`QueueSignal`、`IterableSignal`、`LazySignal`、`ReadonlySignal`、`AsyncSignal`、`ComputedAsync`、`ComputedFrom`、`trackSignal`，演示 `builder` 内直接调用 `WireScope.of` 与零 Hack `Wire.put(..., force: true)` 原生自动刷新
- **Branch 4（`/ops` -> `sandbox`）— 运维诊断与独立多容器沙箱**：栈式作用域压栈/遮蔽/弹栈（`pushScopeAsync` / `popScopeAsync` / `dropScopeAsync` / `popScopesTillAsync`）、`lazyPut` / `lazyPutAsync` `fenix` 重建实验、`WireCircularDependencyException` 安全捕获、`registeredEntries` / `debugDump()`、可筛选 `WireLogger` 实时流，以及 `WireContainerScope` 动态切换独立容器（`Wire.createContainer`）

## 开源协议

MIT License — 详见 [LICENSE](LICENSE)。
