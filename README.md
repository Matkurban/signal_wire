# signal_wire

English | [简体中文](README_ZH.md)

`signal_wire` is a lightweight, pure-Dart Flutter package that combines the fine-grained reactivity of `signals_flutter` with minimal dependency injection (Service Locator), stacked scopes, async orchestration, and automatic lifecycle disposal.

## Strict Boundaries & Philosophy

- **Zero Routing Lock-In**: No custom `MaterialApp`, no `Navigator` hijack — works seamlessly with Flutter's native `Navigator`, `go_router`, `auto_route`, `xue_hua_adaptive_sliding_layout`, or any router of your choice.
- **No All-in-One Bloat**: No i18n, theme wrappers, Snackbars/Dialogs, or HTTP clients.
- **100% Powered by `signals_flutter`**: Re-exports the entire `signals_flutter` library (`signal`, `computed`, `effect`, `SignalBuilder`, `SignalStatefulWidget`, `SignalsMixin`, etc.) without reinventing reactive primitives.
- **Pure Dart, All Platforms**: Works out of the box on Android, iOS, macOS, Windows, Linux, and Web with zero code-generation runtime dependencies.

## Installation

Add `signal_wire` to your `pubspec.yaml`:

```yaml
dependencies:
  signal_wire: ^1.1.0
```

Import a single entry point (automatically re-exports `signals_flutter`):

```dart
import 'package:signal_wire/signal_wire.dart';
```

## 1. Lifecycle Architecture & Full Signals Auto-Disposal

### `WireDisposable` (Base Class)
Provides idempotent `onInit()` and `onClose()` hooks and automatically tracks every reactive primitive and custom cleanup callback. When `onClose()` fires, all tracked resources are disposed in strict LIFO order — even if a subclass throws inside `onClose()`.

Supported lifecycle-managed factories (all accept standard `signals_flutter` `options`):
- **Core**: `createSignal`, `createLazySignal`, `createReadonlySignal`, `createComputed`, `createEffect` (calling the returned cleanup early removes the closure immediately so long-lived services never accumulate stale closures)
- **Collections**: `createListSignal`, `createSetSignal`, `createMapSignal`, `createIterableSignal`, `createQueueSignal`
- **History & Tracking**: `createChangeStackSignal` (Undo / Redo), `createTrackedSignal` (`initialValue` / `previousValue`)
- **Async & Streams**: `createAsyncSignal`, `createFutureSignal`, `createStreamSignal`, `createComputedAsync`, `createComputedFrom`, `createTimerSignal`, `createConnect`
- **Generic & Custom Disposal**: `trackSignal` (for `LinkedSignal`, `PersistedSignal`, `TickerSignal`, etc.), `autoDispose(VoidCallback)`, and `autoDisposeAsync(Future<void> Function())` (awaited in full by `deleteAsync`, `resetAsync`, `popScopeAsync`, `dropScopeAsync`, and `popScopesTillAsync`)

### `WireController extends WireDisposable` & `WireReadyMixin`
Designed for page-scoped or widget-scoped logic. Plain `WireController` subclasses register **zero** post-frame callbacks by default. When you genuinely need a callback after the first rendered frame, mix in `WireReadyMixin` on demand (`class HomeController extends WireController with WireReadyMixin`) to opt into `onReady()` via `WidgetsBinding.instance.addPostFrameCallback` (automatically skipped if closed before the frame completes).

### `WireService extends WireDisposable`
Designed for globally persistent services (auth, IM socket, local storage). Decoupled from UI frames (no `onReady()`) and automatically registered with `permanent: true` unless explicitly overridden with `permanent: false`.

### `WireAsyncInitMixin` (Async Initialization Hook)
Opt-in mixin usable on both `WireService` and `WireController`. When registered via `putAsync` or `lazyPutAsync`, the container executes `onInit()` synchronously, awaits `onInitAsync()`, and only then publishes the instance to the container (rolling back and cleaning up on error):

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
    // Restore persisted session token before the service is published.
    username.value = await loadCachedUsername();
  }
}
```

## 2. Dependency Injection, Factories, Async Orchestration & Safety

All registration and lookup methods support an optional `tag` to isolate multiple instances of the same type, and enforce explicit `<T>` (rejecting implicit `dynamic` with `ArgumentError`).

### Singletons, Lazy Factories & Status Checks

```dart
// Immediate registration (WireService defaults to permanent: true)
final auth = Wire.put<AuthService>(AuthService());

// Duplicate put returns existing instance and logs a WARNING;
// pass `force: true` to atomically swap in the new instance and dispose the old one safely.
final freshCtrl = Wire.put<TaskController>(TaskController(), force: true);

// Safe lookup (returns null without throwing or logging ERROR)
final maybeCtrl = Wire.tryFind<TaskController>();

// Lazy construction only when absent + custom sync/async dispose for third-party objects
final client = Wire.putIfAbsent<AuditClient>(
  () => AuditClient(),
  dispose: (c) => c.closeAsync(),
);

// Lazy factory (fenix: true recreates automatically on next find after delete;
// supports force: true and explicit permanent: false even for WireService)
Wire.lazyPut<AnalyticsSummaryService>(
  AnalyticsSummaryService.new,
  tag: 'global_analytics',
  fenix: true,
  permanent: false,
  force: true,
);

// Status queries (none of these trigger lazy builders)
final registered = Wire.isRegistered<AnalyticsSummaryService>(tag: 'global_analytics');
final prepared = Wire.isPrepared<AnalyticsSummaryService>(tag: 'global_analytics');
final instantiated = Wire.isInstantiated<AnalyticsSummaryService>(tag: 'global_analytics');

// Lookup (throws WireNotFoundException with exact Type & tag if missing)
final analytics = Wire.find<AnalyticsSummaryService>(tag: 'global_analytics');

// Sync / Async deletion & LIFO exception-isolated reset
Wire.delete<AnalyticsSummaryService>(tag: 'global_analytics');
await Wire.deleteAsync<AuditClient>(force: true);
await Wire.resetAsync(clearPermanent: true);
```

### Transient & Strongly-Typed Parameterized Factories

Parameterized factories validate argument compatibility using runtime subtype & nullability checks (`String` matches `String?`, `int` matches `num`, subclasses match supertypes):

```dart
// Parameterless transient factory (fresh instance every find)
Wire.factory<QuickTicketDraft>(() => QuickTicketDraft());
final draft = Wire.find<QuickTicketDraft>();

// Strongly-typed 2-parameter factory
Wire.factoryParam<TaskTemplate, String, String>(
  (category, priority) => TaskTemplate(category: category, priority: priority),
);
final template = Wire.findParam<TaskTemplate, String, String>('Core', 'P0');
final maybeTemplate = Wire.tryFindParam<TaskTemplate, String, String>('Core', 'P0');

// Strongly-typed 1-parameter factory (ideal for Dart 3 Records)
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

### Async Orchestration (`dependsOn`, `lazyPutAsync`, `isReady`, `allReady`)

```dart
// Concurrent async registration with dependency ordering
Wire.putAsync<ConfigService>(() async => ConfigService.load());
Wire.putAsync<AuthService>(
  () async => AuthService(),
  dependsOn: [ConfigService],
);

// Lazy async singleton (instantiated on first findAsync / isReady)
Wire.lazyPutAsync<MetricsFeedService>(
  () async => MetricsFeedService(config: Wire.find<ConfigService>()),
  fenix: true,
  dependsOn: [ConfigService],
);

// Wait for specific or all in-flight async tasks
await Wire.isReady<AuthService>(timeout: const Duration(seconds: 5));
await Wire.allReady(timeout: const Duration(seconds: 5));

final metrics = await Wire.findAsync<MetricsFeedService>();
```

### Built-in Safety Guarantees
- **Cycle & Deadlock Detection**: Detects synchronous cycles (`lazyPut` / `factory` / `putIfAbsent`), nested Zone async cycles, and cross-task/hybrid async deadlocks, throwing `WireCircularDependencyException` with the full `formattedChain` (e.g. `A -> B -> A`).
- **Exception Rollback**: If `onInit()` or `onInitAsync()` throws, container state is rolled back cleanly (preserving the previous entry intact on `force: true` swaps) and half-initialized resources are disposed.
- **Race-Safe Cancellation**: Cancelling an in-flight `putAsync`/`lazyPutAsync` via `reset`, `delete`, `popScope`/`dropScope`, or `force: true` prevents zombie write-backs and disposes orphan instances safely.
- **LIFO Exception-Isolated Reset**: `reset` / `resetAsync` and scope pops dispose entries in reverse registration order, continuing through every remaining disposer before rethrowing the first captured error.

## 3. Multi-Container, Stacked Scopes, Modules & Diagnostics

### Standalone Containers & `WireContainerScope`

```dart
final sandbox = Wire.createContainer(environment: WireEnv.test);
sandbox.put<SandboxController>(SandboxController());

// Subtree widgets bind to `sandbox` automatically and rebind if `container` changes dynamically.
WireContainerScope(
  container: sandbox,
  child: Builder(
    builder: (context) {
      final active = WireContainerScope.of(context);
      // Use listen: false inside event callbacks or initState.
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

### Stacked Scopes & Shadowing

```dart
// Push a session scope that shadows base registrations
await Wire.pushScopeAsync(
  name: 'session',
  init: (wire) async {
    wire.put<WorkspacePolicy>(const WorkspacePolicy(tier: 'Pro'));
    await wire.putAsync<SessionInboxService>(() async => SessionInboxService());
  },
);

// Inspect scope stack
final top = Wire.currentScopeName; // 'session'
final stack = Wire.scopeNames; // ['base', 'session']
final active = Wire.hasScope('session'); // true

// Pop or drop scopes with LIFO sync/async disposal (base scope is never popped)
await Wire.popScopeAsync();
await Wire.dropScopeAsync('sprint_overlay');
await Wire.popScopesTillAsync(WireContainer.baseScopeName, inclusive: false);
```

### Modular Registration & Environment Filtering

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

### Diagnostics & Introspection (Side-Effect-Free)

```dart
// Inspect immutable snapshots across all scopes without triggering lazy builders
final List<WireEntrySnapshot> entries = Wire.registeredEntries;
for (final WireEntrySnapshot snap in entries) {
  // snap.scopeName, snap.type, snap.tag, snap.kind (WireEntryKind),
  // snap.isInstantiated, snap.permanent, snap.fenix, snap.widgetRefCount
}

// Human-readable container dump
debugPrint(Wire.debugDump());
```

## 4. Three View-Binding Modes & Composition

All three modes strictly enforce `T extends WireController` (preventing `WireService` from being tied to a page lifecycle at compile time), follow **"whoever creates, disposes"**, protect overlapping route transitions with reference counting, automatically refresh UI on `Wire.put(..., force: true)`, and resolve against the nearest `WireContainerScope` (rebindable when the container switches dynamically).

### Mode A: `WireView<T extends WireController>` (Custom `ComponentElement`)

Directly extends `Widget` with no `StatefulWidget` boilerplate. Override `wire()` to own controller creation/disposal, or omit `wire()` to consume an externally registered instance. Set `isolated => true` for completely independent per-mount instances without a `tag`; inside `build()`, capture `final ctrl = controller;` at the top or use `controllerOf(context)` (and `controllerOf(context, listen: false)` inside callbacks):

```dart
class TaskBoardPage extends WireView<TaskBoardController> {
  const TaskBoardPage({super.key});

  @override
  bool get isolated => false; // Set `true` for per-mount isolated instances

  @override
  TaskBoardController wire() => TaskBoardController();

  @override
  Widget build(BuildContext context) {
    final ctrl = controllerOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Task Board')),
      body: SignalBuilder(
        builder: (context) => Text('Tasks: ${ctrl.tasks.length}'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => controllerOf(context, listen: false).addQuickTask(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

### Mode B: `WireStateMixin<W, T extends WireController>` (`StatefulWidget` Mixin)

Built for pages that already need a `StatefulWidget` — supports dynamic `tag` switching, `isolated: true`, and dynamic `WireContainerScope` switching, and composes cleanly alongside `SignalStatefulWidget`, `SignalsMixin`, `TickerProviderStateMixin`, or `AutomaticKeepAliveClientMixin`:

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
  String? get tag => widget.draftId; // Changing draftId disposes old & binds new automatically

  @override
  DraftEditorController wire() => DraftEditorController(draftId: widget.draftId);

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) => Column(
        children: [
          Text('Rating: ${controller.rating.value}'),
          FilledButton(
            onPressed: () => controller.adjustRating(1),
            child: const Text('+1 Rating'),
          ),
        ],
      ),
    );
  }
}
```

### Mode C: `WireScope<T extends WireController>` & `MultiWireScope`

Wraps any widget and binds controller lifecycles strictly to the scope subtree. Supports `WireScope.of<T>(context, listen: ...)` / `WireScope.maybeOf<T>(context, listen: ...)` directly inside `builder` or descendants (pass `listen: false` in callbacks/`initState`), and flat multi-controller composition via `MultiWireScope` + `WireScopeEntry`:

```dart
WireScope<ProjectScopeController>(
  tag: activeRoomTag,
  isolated: false,
  create: () => ProjectScopeController(roomId: activeRoomTag),
  builder: (context, controller) {
    // WireScope.of works directly inside builder as well as descendant widgets
    final active = WireScope.of<ProjectScopeController>(context);
    return SignalBuilder(
      builder: (context) => Text('Room ${active.roomId}: #${active.instanceId}'),
    );
  },
)

// Flat multi-controller composition with WireScopeEntry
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
      builder: (context) => Text('Category: ${filter.selectedCategory.value}'),
    );
  },
)
```

## 5. Structured Logging (`WireLogger`)

`WireLogger` is enabled in debug mode and silent in release mode by default. Filter by `WireLogLevel` (using `priority`), inspect `WireLogCategory`, or plug in your own log sink with built-in re-entrancy protection:

```dart
WireLogger.configure(
  enabled: true,
  minLevel: WireLogLevel.info,
  handler: (WireLogRecord record) {
    debugPrint(record.format());
  },
);
```

## 6. Example App (WireDesk)

See the complete **WireDesk** adaptive multi-column collaborative workspace in [`example/lib/main.dart`](example/lib/main.dart) (powered by [`xue_hua_adaptive_sliding_layout`](https://pub.dev/packages/xue_hua_adaptive_sliding_layout) for 1/2-column declarative sliding navigation), demonstrating 100% of `signal_wire` v1.1.0 with zero routing lock-in:
- **Modular Bootstrap & Async Orchestration**: `WireEnv`, `WireModule` (`CoreSyncModule`, `CoreAsyncModule`, `SessionModule`), `Wire.installAll` / `installAllAsync`, `dependsOn`, `WireAsyncInitMixin`, `allReady`, `isReady`, `putIfAbsent` with custom async `dispose`, and `factory` / `factoryParam` / `factoryParam1`
- **Branch 1 (`/tasks` -> `:taskId`) — Mode A (`WireView` + `WireReadyMixin`)**: `ListSignal`, `SetSignal`, `FutureSignal`, `Computed`, manually stoppable `Effect`, sibling right-pane detail switching (`pushNamedAndRemoveUntil` / `pushReplacementNamed`), and side-by-side `isolated: true` checklist cards (`IsolatedCheckCard`) without `tag`
- **Branch 2 (`/drafts` -> `:draftId`) — `MultiWireScope` + Mode B (`WireStateMixin`)**: Flat `MultiWireScope` list + editor with `TrackedSignal`, `ChangeStackSignal` (Undo/Redo), `TimerSignal`, `StreamSignal`, `Connect`, dynamic `tag` switching, and `AdaptiveRoute.onExit` unsaved-draft guard (triggered both on back navigation and sibling draft switches)
- **Branch 3 (`/rooms` -> `:roomId`) — Mode C (`WireScope`)**: `MapSignal`, `QueueSignal`, `IterableSignal`, `LazySignal`, `ReadonlySignal`, `AsyncSignal`, `ComputedAsync`, `ComputedFrom`, `trackSignal`, direct `WireScope.of` inside `builder`, and zero-hack `Wire.put(..., force: true)` auto-refresh
- **Branch 4 (`/ops` -> `sandbox`) — Ops, Scopes & Multi-Container**: Stacked scopes (`pushScopeAsync`, `popScopeAsync`, `dropScopeAsync`, `popScopesTillAsync`) with policy shadowing, `lazyPut` / `lazyPutAsync` `fenix` recreation & `autoDisposeAsync`, `WireCircularDependencyException` lab, `registeredEntries` / `debugDump()`, filterable `WireLogger` stream, and `WireContainerScope` dynamic container switching (`Wire.createContainer`)

## License

MIT License — see [LICENSE](LICENSE) for details.
