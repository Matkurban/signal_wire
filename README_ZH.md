# signal_wire

[English](README.md) | 简体中文

`signal_wire` 是一个纯 Dart 编写的轻量级 Flutter 插件，将 `signals_flutter` 的细粒度响应式状态管理与极简依赖注入（Service Locator）、栈式作用域、异步依赖编排以及生命周期自动回收有机结合。

## 核心设计边界

- **绝对不包含路由功能**：无需自定义 `MaterialApp`，不接管 `Navigator`，完全兼容原生路由、`go_router`、`auto_route`、`xue_hua_adaptive_sliding_layout` 等任意路由方案。
- **拒绝全家桶冗余**：不包含国际化、主题切换、Snackbar/Dialog、HTTP 请求等无关功能。
- **100% 基于 `signals_flutter`**：不重复造响应式轮子，直接复用并完整导出 `signals_flutter`（`signal`、`computed`、`effect`、`SignalBuilder`、`SignalStatefulWidget`、`SignalsMixin` 等）。
- **纯 Dart 全平台通用**：零代码生成运行时依赖，原生支持 Android、iOS、macOS、Windows、Linux 与 Web。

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

## 1. 生命周期体系与全家族 Signals 自动回收

### `WireDisposable`（底层基类）
提供具备防重复初始化与防重复销毁保护的 `onInit()` / `onClose()` 钩子，并自动收集内部创建的所有响应式资源与清理回调。`onClose()` 触发时按严格后进先出（LIFO）顺序安全释放全部资源——即使子类在 `onClose()` 中抛出异常也不影响后续资源释放。

内置全家族托管工厂方法（均直接透传 `signals_flutter` 标准 `options`）：
- **核心原语**：`createSignal`、`createLazySignal`、`createReadonlySignal`、`createComputed`、`createEffect`（提前手动调用返回的清理函数会立即从内部释放队列移除闭包，杜绝长生命周期服务累积残留）
- **响应式集合**：`createListSignal`、`createSetSignal`、`createMapSignal`、`createIterableSignal`、`createQueueSignal`
- **历史与追踪**：`createChangeStackSignal`（撤销/重做 Undo/Redo）、`createTrackedSignal`（追踪初始值与上一次值）
- **异步与流**：`createAsyncSignal`、`createFutureSignal`、`createStreamSignal`、`createComputedAsync`、`createComputedFrom`、`createTimerSignal`、`createConnect`
- **通用与异步清理**：`trackSignal`（托管 `LinkedSignal`、`PersistedSignal`、`TickerSignal` 等任意外部信号）、`autoDispose(VoidCallback)` 与 `autoDisposeAsync(Future<void> Function())`（在 `deleteAsync`、`resetAsync`、`popScopeAsync`、`dropScopeAsync`、`popScopesTillAsync` 中完整 `await`）

### `WireController extends WireDisposable` 与 `WireReadyMixin`（按需首帧就绪）
面向 UI 视图层，默认随所属页面或作用域卸载而自动销毁。普通 `WireController` **默认不注册任何首帧回调**（零冗余开销）；仅在确实需要首帧渲染完成后执行逻辑时，按需混入 `WireReadyMixin`（`class HomeController extends WireController with WireReadyMixin`），即可获得经 `WidgetsBinding.instance.addPostFrameCallback` 调度的 `onReady()` 钩子（若在首帧前已被销毁则自动跳过）。

### `WireService extends WireDisposable`（全局常驻服务）
面向全局常驻能力（鉴权、IM 长连接、本地存储等），脱离 UI 渲染周期（无 `onReady()`）。注册进容器时默认开启 `permanent: true` 常驻保护（显式传入 `permanent: false` 时尊重调用方设置）。

### `WireAsyncInitMixin`（异步初始化钩子）
可按需混入 `WireService` 或 `WireController`。通过 `putAsync` 或 `lazyPutAsync` 注册时，容器先同步执行 `onInit()`，再自动 `await onInitAsync()`，全部成功后才原子发布进容器（失败则自动回滚并清理资源）：

```dart
class AuthService extends WireService with WireAsyncInitMixin {
  late final FlutterSignal<String?> username;
  late final FlutterComputed<bool> isSignedIn;

  @override
  void onInit() {
    super.onInit();
    username = createSignal<String?>(null);
    isSignedIn = createComputed<bool>(() => username.value != null);
  }

  @override
  Future<void> onInitAsync() async {
    await super.onInitAsync();
    // 在服务对外发布前恢复本地持久化会话。
    username.value = await loadCachedUsername();
  }
}
```

## 2. 依赖注入容器、工厂、异步编排与安全保护

所有注册与查找 API 均支持通过 `tag` 区分同类型多实例，并强制显式指定泛型 `<T>`（拒绝隐式 `dynamic`，否则抛出 `ArgumentError`）。

### 单例、懒加载与状态查询

```dart
// 立即注册（WireService 默认开启 permanent: true）
final auth = Wire.put<AuthService>(AuthService());

// 同键重复 put 默认返回已有实例并输出 WARNING 日志；
// 传入 force: true 时先原子初始化替换再帧安全销毁旧实例。
final freshCtrl = Wire.put<TaskController>(TaskController(), force: true);

// 安全查找（未注册时返回 null，不抛异常且不输出 ERROR 日志）
final maybeCtrl = Wire.tryFind<TaskController>();

// 不存在活跃实例时才调用 builder，并支持为非 WireDisposable 第三方对象托管自定义异步 dispose
final client = Wire.putIfAbsent<AuditClient>(
  () => AuditClient(),
  dispose: (c) => c.closeAsync(),
);

// 懒加载注册（fenix: true 销毁后下次 find 自动重建；支持 force: true 与显式 permanent: false）
Wire.lazyPut<AnalyticsSummaryService>(
  AnalyticsSummaryService.new,
  tag: 'global_analytics',
  fenix: true,
  permanent: false,
  force: true,
);

// 状态查询（均无副作用，绝不触发懒加载构造）
final registered = Wire.isRegistered<AnalyticsSummaryService>(tag: 'global_analytics');
final prepared = Wire.isPrepared<AnalyticsSummaryService>(tag: 'global_analytics');
final instantiated = Wire.isInstantiated<AnalyticsSummaryService>(tag: 'global_analytics');

// 查找实例（未注册时抛出包含明确 Type 与 tag 的 WireNotFoundException）
final analytics = Wire.find<AnalyticsSummaryService>(tag: 'global_analytics');

// 同步/异步删除与 LIFO 异常隔离重置
Wire.delete<AnalyticsSummaryService>(tag: 'global_analytics');
await Wire.deleteAsync<AuditClient>(force: true);
await Wire.resetAsync(clearPermanent: true);
```

### 瞬态工厂与编译期强类型带参工厂

带参工厂支持运行时子类型与可空参数兼容校验（如 `String` 传给 `String?`、`int` 传给 `num`、子类传给父类）：

```dart
// 无参瞬态工厂（每次 find 生成全新实例）
Wire.factory<QuickTicketDraft>(() => QuickTicketDraft());
final draft = Wire.find<QuickTicketDraft>();

// 编译期强类型双参工厂
Wire.factoryParam<TaskTemplate, String, String>(
  (category, priority) => TaskTemplate(category: category, priority: priority),
);
final template = Wire.findParam<TaskTemplate, String, String>('Core', 'P0');
final maybeTemplate = Wire.tryFindParam<TaskTemplate, String, String>('Core', 'P0');

// 编译期强类型单参工厂（天然适配 Dart 3 Record 传递多具名参数）
Wire.factoryParam1<RoomNoticePayload, ({String roomId, String author, String text})>(
  (args) => RoomNoticePayload(roomId: args.roomId, author: args.author, text: args.text),
);
final notice = Wire.findParam1<RoomNoticePayload, ({String roomId, String author, String text})>(
  (roomId: 'alpha', author: 'Alice', text: 'Ready'),
);
final maybeNotice = Wire.tryFindParam1<RoomNoticePayload, ({String roomId, String author, String text})>(
  (roomId: 'alpha', author: 'Alice', text: 'Ready'),
);
```

### 异步依赖编排（`dependsOn`、`lazyPutAsync`、`isReady`、`allReady`）

```dart
// 并发异步注册并声明前置依赖顺序
Wire.putAsync<ConfigService>(() async => ConfigService.load());
Wire.putAsync<AuthService>(
  () async => AuthService(),
  dependsOn: [ConfigService],
);

// 异步懒加载单例（首次 findAsync 或 isReady 时才触发构造）
Wire.lazyPutAsync<MetricsFeedService>(
  () async => MetricsFeedService(config: Wire.find<ConfigService>()),
  fenix: true,
  dependsOn: [ConfigService],
);

// 等待指定依赖或全部进行中异步任务就绪
await Wire.isReady<AuthService>(timeout: const Duration(seconds: 5));
await Wire.allReady(timeout: const Duration(seconds: 5));

final metrics = await Wire.findAsync<MetricsFeedService>();
```

### 内置安全保护机制
- **循环依赖与跨任务死锁检测**：覆盖同步（`lazyPut` / `factory` / `putIfAbsent`）、父子 Zone 异步及跨任务混合异步等待环路，第一时间抛出携带完整路径 `formattedChain`（如 `A -> B -> A`）的 `WireCircularDependencyException`。
- **初始化异常自动回滚**：`onInit()` 或 `onInitAsync()` 抛错时自动回滚容器状态（`force: true` 替换失败时完整保留旧条目不销毁），并安全清理半初始化对象。
- **异步竞态取消与孤儿回收**：在 `putAsync` / `lazyPutAsync` 执行期间发生 `reset`、`delete`、`popScope`/`dropScope` 或 `force: true` 替换时，立即取消旧任务，杜绝僵尸回写并安全释放孤儿实例。
- **LIFO 逆序且异常隔离的批量销毁**：`reset` / `resetAsync` 与作用域弹栈按注册逆序逐项销毁，单个销毁抛错不阻断其余条目回收。

## 3. 多容器、栈式作用域、模块化与环境隔离、诊断自检

### 独立容器与 `WireContainerScope`

```dart
final sandbox = Wire.createContainer(environment: WireEnv.test);
sandbox.put<SandboxController>(SandboxController());

// 子树视图自动绑定到 sandbox；当 container 动态切换时自动解绑旧容器并重绑新容器。
WireContainerScope(
  container: sandbox,
  child: Builder(
    builder: (context) {
      final active = WireContainerScope.of(context);
      // 事件回调或 initState 中请使用 listen: false。
      return FilledButton(
        onPressed: () {
          final current = WireContainerScope.of(context, listen: false);
          current.find<SandboxController>().increment();
        },
        child: Text('Env: ${active.environment}'),
      );
    },
  ),
);
```

### 栈式作用域与遮蔽（Shadowing）

```dart
// 压入用户态会话作用域，遮蔽 base 层默认策略
await Wire.pushScopeAsync(
  name: 'session',
  init: (wire) async {
    wire.put<WorkspacePolicy>(const WorkspacePolicy(tier: 'Pro'));
    await wire.putAsync<SessionInboxService>(() async => SessionInboxService());
  },
);

// 查询作用域栈状态
final top = Wire.currentScopeName; // 'session'
final stack = Wire.scopeNames; // ['base', 'session']
final active = Wire.hasScope('session'); // true

// 同步/异步弹栈或按名卸载（LIFO 逆序销毁该层全部条目，绝不弹出 base）
await Wire.popScopeAsync();
await Wire.dropScopeAsync('sprint_overlay');
await Wire.popScopesTillAsync(WireContainer.baseScopeName, inclusive: false);
```

### 模块化注册与环境隔离

```dart
class CoreSyncModule extends WireModule {
  @override
  String get name => 'CoreSyncModule';

  @override
  void register(WireContainer wire) {
    wire.put<WorkspacePolicy>(const WorkspacePolicy(tier: 'Base'), permanent: true);
    wire.lazyPut<AnalyticsSummaryService>(
      AnalyticsSummaryService.new,
      fenix: true,
      env: {WireEnv.dev, WireEnv.prod},
    );
    wire.whenEnv({WireEnv.dev}, (w) {
      w.find<AuditClient>().track('dev_bootstrapped');
    });
  }
}

Wire.configure(environment: WireEnv.dev);
Wire.installAll([CoreSyncModule()]);
await Wire.installAllAsync([const CoreAsyncModule()]);
```

### 容器调试自检（无副作用）

```dart
// 查看全部作用域的不可变条目快照（绝不触发懒加载）
final List<WireEntrySnapshot> entries = Wire.registeredEntries;
for (final WireEntrySnapshot snap in entries) {
  // snap.scopeName, snap.type, snap.tag, snap.kind (WireEntryKind),
  // snap.isInstantiated, snap.permanent, snap.fenix, snap.widgetRefCount
}

// 输出易读的容器结构诊断文本
debugPrint(Wire.debugDump());
```

## 4. 三种视图绑定模式与组合

三种模式在泛型上均严格约束为 `T extends WireController`（编译期禁止将全局 `WireService` 误绑到页面生命周期），遵循**“谁创建、谁销毁”**原则，原生支持路由转场重叠期引用计数保护、`Wire.put(..., force: true)` 自动刷新 UI，以及就近解析 `WireContainerScope`（支持容器动态切换自动重绑）。

### 模式 A：`WireView<T extends WireController>`（自定义 `ComponentElement`）

直接继承 `Widget`（零 `StatefulWidget` 样板代码）。重写 `wire()` 托管创建与销毁，不重写则复用外部实例。开启 `isolated => true` 时每次挂载完全独立隔离（无需 `tag`）；在 `build()` 顶部捕获 `final ctrl = controller;` 或使用 `controllerOf(context)`（事件回调中传入 `listen: false`）：

```dart
class TaskBoardPage extends WireView<TaskBoardController> {
  const TaskBoardPage({super.key});

  @override
  bool get isolated => false; // 设为 true 时每次挂载完全独立隔离

  @override
  TaskBoardController wire() => TaskBoardController();

  @override
  Widget build(BuildContext context) {
    final ctrl = controllerOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('任务看板')),
      body: SignalBuilder(
        builder: (context) => Text('任务总数: ${ctrl.tasks.length}'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => controllerOf(context, listen: false).addQuickTask(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

### 模式 B：`WireStateMixin<W, T extends WireController>`（`StatefulWidget` 混入）

专为需要使用 `StatefulWidget` 的页面设计——支持动态 `tag` 切换、`isolated: true` 与动态 `WireContainerScope` 切换，并可与 `SignalStatefulWidget`、`SignalsMixin`、`TickerProviderStateMixin`、`AutomaticKeepAliveClientMixin` 无缝共存：

```dart
class DraftEditorWorkspace extends StatefulWidget {
  const DraftEditorWorkspace({super.key, required this.draftId});

  final String draftId;

  @override
  State<DraftEditorWorkspace> createState() => _DraftEditorWorkspaceState();
}

class _DraftEditorWorkspaceState extends State<DraftEditorWorkspace>
    with WireStateMixin<DraftEditorWorkspace, DraftEditorController> {
  @override
  String? get tag => widget.draftId; // draftId 变更时自动销毁旧控制器并重绑新控制器

  @override
  DraftEditorController wire() => DraftEditorController(draftId: widget.draftId);

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) => Column(
        children: [
          Text('当前评分: ${controller.rating.value}'),
          FilledButton(
            onPressed: () => controller.adjustRating(1),
            child: const Text('+1 评分'),
          ),
        ],
      ),
    );
  }
}
```

### 模式 C：`WireScope<T extends WireController>` 与 `MultiWireScope`

包裹任意组件，将控制器生命周期严格绑定到子树作用域。支持在 `builder` 内部或任意子组件调用 `WireScope.of<T>(context, listen: ...)` / `WireScope.maybeOf<T>(context, listen: ...)`（事件回调/`initState` 中传 `listen: false`），并可通过 `MultiWireScope` + `WireScopeEntry` 扁平化组合多个控制器：

```dart
WireScope<ProjectScopeController>(
  tag: activeRoomTag,
  isolated: false,
  create: () => ProjectScopeController(roomId: activeRoomTag),
  builder: (context, controller) {
    // builder 内部与子组件均可直接调用 WireScope.of
    final active = WireScope.of<ProjectScopeController>(context);
    return SignalBuilder(
      builder: (context) => Text('房间 ${active.roomId}: #${active.instanceId}'),
    );
  },
)

// 使用 MultiWireScope + WireScopeEntry 扁平化组合多控制器
MultiWireScope(
  scopes: [
    WireScopeEntry<DraftFilterController>(
      key: const ValueKey('draft_filter'),
      create: DraftFilterController.new,
    ),
    WireScopeEntry<DraftSummaryController>(
      key: const ValueKey('draft_summary'),
      create: DraftSummaryController.new,
      isolated: true,
    ),
  ],
  builder: (context) {
    final filter = WireScope.of<DraftFilterController>(context);
    return SignalBuilder(
      builder: (context) => Text('当前分类: ${filter.selectedCategory.value}'),
    );
  },
)
```

## 5. 结构化日志系统（`WireLogger`）

`WireLogger` 默认在 Debug 模式开启、Release 模式静默，支持按 `WireLogLevel`（基于 `priority`）过滤、按 `WireLogCategory` 分类，并可通过自定义 `handler` 接入任意第三方日志框架或应用内调试面板（内置防重入保护）：

```dart
WireLogger.configure(
  enabled: true,
  minLevel: WireLogLevel.info,
  handler: (WireLogRecord record) {
    debugPrint(record.format());
  },
);
```

## 6. 示例应用（WireDesk）

完整的生产级自适应多栏协作工作台示例位于 [`example/lib/main.dart`](example/lib/main.dart)，集成 [`xue_hua_adaptive_sliding_layout`](https://pub.dev/packages/xue_hua_adaptive_sliding_layout) 实现 1/2 栏声明式滑动路由（验证 `signal_wire` 零路由侵入），完整覆盖 `signal_wire` v1.1.0 全部特性：
- **启动编排与模块化注册**：`WireEnv`、`WireModule`（`CoreSyncModule`、`CoreAsyncModule`、`SessionModule`）、`Wire.installAll` / `installAllAsync`、`dependsOn`、`WireAsyncInitMixin`、`allReady` / `isReady`、`putIfAbsent` 自定义异步 `dispose`、`factory` / `factoryParam` / `factoryParam1`
- **Branch 1（`/tasks` -> `:taskId`）— 模式 A（`WireView` + `WireReadyMixin`）**：`ListSignal`、`SetSignal`、`FutureSignal`、`Computed`、可手动提前停止的 `Effect`，主从同级详情页切换（`pushNamedAndRemoveUntil` / `pushReplacementNamed`），以及页内并排无 `tag` 的 `isolated: true` 核验卡片（`IsolatedCheckCard`）
- **Branch 2（`/drafts` -> `:draftId`）— `MultiWireScope` + 模式 B（`WireStateMixin`）**：扁平化 `MultiWireScope` 列表 + 支持 `TrackedSignal`、`ChangeStackSignal`（Undo/Redo）、`TimerSignal`、`StreamSignal`、`Connect`、动态 `tag` 切换与 `AdaptiveRoute.onExit` 未保存拦截守卫（返回与左栏切换草稿均触发）的草稿编辑器
- **Branch 3（`/rooms` -> `:roomId`）— 模式 C（`WireScope`）**：覆盖 `MapSignal`、`QueueSignal`、`IterableSignal`、`LazySignal`、`ReadonlySignal`、`AsyncSignal`、`ComputedAsync`、`ComputedFrom`、`trackSignal`，演示 `builder` 内直接调用 `WireScope.of` 与零 Hack `Wire.put(..., force: true)` 原生自动刷新
- **Branch 4（`/ops` -> `sandbox`）— 运维诊断与独立多容器沙箱**：栈式作用域压栈/遮蔽/弹栈（`pushScopeAsync` / `popScopeAsync` / `dropScopeAsync` / `popScopesTillAsync`）、`lazyPut` / `lazyPutAsync` `fenix` 重建与 `autoDisposeAsync` 实验、`WireCircularDependencyException` 安全捕获、`registeredEntries` / `debugDump()`、可筛选 `WireLogger` 实时流，以及 `WireContainerScope` 动态切换独立容器（`Wire.createContainer`）

## 开源协议

MIT License — 详见 [LICENSE](LICENSE)。
