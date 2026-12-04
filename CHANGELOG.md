## 1.1.0

* **Breaking Changes**: None (100% backwards-compatible with `1.0.0`).
* **Bug Fixes**:
  * **Circular Dependency Detection & `onInit()` Rollback**: Added synchronous, zone-scoped asynchronous, and unified cross-task/hybrid async wait-graph cycle detection throwing `WireCircularDependencyException` with the full cycle path (e.g. `A -> B -> A`), automatic container rollback on `onInit()` / `onInitAsync()` errors (preserving previous entries intact on `force: true` swaps), and explicit `<T>` validation rejecting implicit `dynamic`.
  * **Race-Safe `putAsync` Cancellation & Orphan Cleanup**: Assigned cancellable task tokens so `reset(clearPermanent: false/true)`, `delete`, `popScope`/`dropScope`, and `force: true` replacements cancel in-flight async tasks, prevent zombie write-backs, dispose orphan instances safely, and surface `StateError` to cancelled callers.
  * **`lazyPut` Semantics**: Preserved explicit `permanent: false` even for `WireService`, added `force: true` support, distinguished instantiated state via an explicit boolean flag (supporting nullable types), and ensured non-forced `delete()` on an uninstantiated `fenix: true` entry returns `false`.
  * **LIFO & Exception-Isolated `reset()`**: Changed disposal order from FIFO to strict LIFO with per-entry exception isolation, rethrowing the first captured error only after all remaining entries are disposed.
  * **Side-Effect-Free View Unmount**: Switched view unmount checks to internal `peek` hooks so replacing a key with an uninstantiated `lazyPut` never triggers lazy construction during `dispose` / `unmount`.
  * **`WireStateMixin` Dynamic `tag` Switching**: Added `didUpdateWidget` support to rebind and dispose old controllers when `tag` or `isolated` changes.
  * **`createEffect` Early Cleanup**: Removed manually cleaned effect closures from the internal `_disposers` list immediately to prevent accumulation in long-lived services.
* **New Features**:
  * **Multi-Container & Stacked Scopes**: Added `WireContainer`, `Wire.instance`, `Wire.createContainer`, `WireContainerScope` (with dynamic container switching/rebinding and `{bool listen = true}` context lookup), and scope stack APIs (`pushScope`, `pushScopeAsync`, `popScope`, `popScopeAsync`, `dropScope`, `dropScopeAsync`, `popScopesTill`, `popScopesTillAsync`, `currentScopeName`, `scopeNames`, `hasScope`) with top-down shadowing.
  * **Expanded Registration & Strongly-Typed Factories**: Added `tryFind`, `putIfAbsent`, `isInstantiated`, custom `dispose` callbacks for third-party objects, parameterless `factory<T>`, and compile-time strongly-typed `factoryParam<T, P1, P2>` / `findParam` / `tryFindParam` and `factoryParam1<T, P>` / `findParam1` / `tryFindParam1` with runtime subtype and nullability parameter matching.
  * **Async Orchestration & Async Lifecycle**: Added `lazyPutAsync`, `findAsync`, `isReady`, `allReady`, `dependsOn`, opt-in `WireAsyncInitMixin` (`onInitAsync` + `isAsyncInitialized`), `WireDisposable.autoDisposeAsync`, and async disposal APIs (`deleteAsync`, `resetAsync`, `popScopeAsync`, `dropScopeAsync`, `popScopesTillAsync`).
  * **Modular Registration & Environment Isolation**: Added `WireEnv` (`dev`, `prod`, `test`), `Wire.configure(environment: ...)`, `env` filters on void registration APIs, `whenEnv`, and `WireModule` (`install`, `installAll`, `installAsync`, `installAllAsync`).
  * **View Layer Robustness & Composition**: Added reference-counted route-transition protection (`widgetRefCount`), `isolated: true` mode across `WireView` (with `controllerOf(context, listen: ...)`), `WireStateMixin`, and `WireScope`, automatic UI refresh on `force: true` swaps without manual revision signals, `WireScope.of<T>(context, listen: ...)` / `maybeOf<T>(context, listen: ...)` (directly usable inside `WireScope.builder`), and flat `MultiWireScope` + `WireScopeEntry` (with optional `key`).
  * **Container Diagnostics**: Added immutable `WireEntrySnapshot`, `WireEntryKind`, `registeredEntries` (side-effect-free), and `debugDump()`.
  * **Example App (WireDesk)**: Rebuilt `example/` as an adaptive 1/2-column collaborative workspace powered by `xue_hua_adaptive_sliding_layout`, covering 100% of `signal_wire` v1.1.0 features with compact & expanded widget tests.

## 1.0.0

* Initial stable release of `signal_wire`, a pure-Dart Flutter state management, dependency injection, and automatic lifecycle disposal package built on `signals_flutter`.
* **Three-Tier Lifecycle Architecture**:
  * `WireDisposable`: Idempotent `onInit()` / `onClose()` hooks with LIFO exception-safe automatic disposal for the full `signals_flutter` signal family (`createSignal`, `createLazySignal`, `createReadonlySignal`, `createComputed`, `createEffect`, `createListSignal`, `createSetSignal`, `createMapSignal`, `createIterableSignal`, `createQueueSignal`, `createChangeStackSignal`, `createTrackedSignal`, `createAsyncSignal`, `createFutureSignal`, `createStreamSignal`, `createComputedAsync`, `createComputedFrom`, `createTimerSignal`, `createConnect`, `trackSignal`, and `autoDispose`).
  * `WireController` & `WireReadyMixin`: Page-scoped controller with zero default post-frame callback overhead; opt-in `WireReadyMixin` provides post-frame `onReady()` with early-close protection.
  * `WireService`: Globally persistent service automatically registered with `permanent: true`.
* **Minimal Static DI Container (`Wire`)**:
  * Supports `put` (with duplicate-registration warning and frame-safe `force: true` replacement), `putAsync` (with concurrent deduplication), `lazyPut` (with `fenix: true` recreation), `find` (with clear `WireNotFoundException`), `delete`, `isRegistered`, `isPrepared`, and `reset`.
* **Three View Binding Modes (Zero Routing Lock-In)**:
  * Mode A: `WireView<T extends WireController>` backed by a custom `ComponentElement`.
  * Mode B: `WireStateMixin<W, T extends WireController>` compatible with `SignalsMixin`, `TickerProviderStateMixin`, and `SignalStatefulWidget`.
  * Mode C: `WireScope<T extends WireController>` supporting `builder`, `child`, and dynamic `tag` switching.
* **Structured Logging (`WireLogger`)**:
  * Configurable verbosity (`WireLogLevel`), subsystem categories (`WireLogCategory`), immutable `WireLogRecord`, pluggable custom `handler`, and re-entrancy protection.
