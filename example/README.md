# WireDesk · `signal_wire` v1.1.0 Example App

**WireDesk** is a production-style adaptive multi-column collaborative workspace demonstrating **100% of `signal_wire` v1.1.0** alongside declarative 1/2-column sliding navigation powered by [`xue_hua_adaptive_sliding_layout`](https://pub.dev/packages/xue_hua_adaptive_sliding_layout) — proving `signal_wire`'s zero-routing-intrusion design.

## Architecture Overview

- **Adaptive Master-Detail Routing (`lib/router/`)**:
  - `MaterialApp.router` + `AdaptiveRouter` + `AdaptiveShellRoute` with compact `NavigationBar` (`< 600px`) and medium/expanded `NavigationRail` + resizable 2-column sliding viewport (`>= 840px`).
  - 4 business branches (`/tasks`, `/drafts`, `/rooms`, `/ops`) with sibling right-pane detail switching (`pushNamedAndRemoveUntil` from left-pane root lists and `pushReplacementNamed` for related detail swaps so the left pane always stays on the branch root list and never stacks two sibling details side by side), active-item selection highlighting, and `AdaptiveRoute.onExit` guarding unsaved drafts.
- **Modular Bootstrap & Environment Filtering (`lib/modules/`, `lib/services/`)**:
  - `WireDeskBootstrap.initialize()` configures `WireEnv.dev`, attaches `WorkspaceLogService` to `WireLogger`, installs `CoreSyncModule` (`Wire.installAll`) and `CoreAsyncModule` (`Wire.installAllAsync`), and awaits `Wire.allReady()` / `Wire.isReady<AuthService>()`.
  - Demonstrates `WireService`, `WireAsyncInitMixin`, `dependsOn`, `putIfAbsent` + custom async `dispose` (`AuditStreamClient`), `Wire.factory`, `Wire.factoryParam`, `Wire.factoryParam1`, `Wire.lazyPut(fenix: true)`, `Wire.lazyPutAsync(fenix: true)` with `autoDisposeAsync` (`MetricsFeedService`), and stacked `'session'` scope shadowing (`SessionModule`).
- **Four Feature Branches (`lib/pages/`, `lib/controllers/`, `lib/widgets/`)**:
  1. **Tasks (`/tasks` -> `:taskId`)**: Mode A `WireView<TaskBoardController>` + `WireReadyMixin` (`ListSignal`, `SetSignal`, `FutureSignal`, `Computed`, manually stoppable `Effect`, `factory` / `findParam`), sibling right-pane `TaskDetailPage` switching (`pushNamedAndRemoveUntil` / `pushReplacementNamed`), and side-by-side `isolated: true` checklist cards (`IsolatedCheckCard`) without `tag`.
  2. **Drafts (`/drafts` -> `:draftId`)**: Flat `MultiWireScope` + `WireScopeEntry` list and Mode B `WireStateMixin` + `SignalsMixin` editor (`TrackedSignal`, `ChangeStackSignal` Undo/Redo, `TimerSignal`, `StreamSignal`, `Connect`, dynamic `tag` switching, and `AdaptiveRoute.onExit` confirmation on both back navigation and left-pane draft switches).
  3. **Rooms (`/rooms` -> `:roomId`)**: Mode C `WireScope<ProjectScopeController>` (`MapSignal`, `QueueSignal`, `IterableSignal`, `LazySignal`, `ReadonlySignal`, `AsyncSignal`, `ComputedAsync`, `ComputedFrom`, `trackSignal`, `findParam1`) with zero-hack `Wire.put(..., force: true)` auto-refresh and direct `WireScope.of` inside `builder`.
  4. **Ops & Sandbox (`/ops` -> `sandbox`)**: Stacked scope controls (`pushScopeAsync`, `popScopeAsync`, `pushScope`, `dropScopeAsync`, `popScopesTillAsync`), `fenix` lazy recreation & `autoDisposeAsync` lab, safe `WireCircularDependencyException` demo, `Wire.registeredEntries`, `Wire.debugDump()`, filterable `WireLogger` stream, and `WireContainerScope` dynamic multi-container switching (`Wire.createContainer`).

## Running & Testing

```bash
cd example
flutter test
dart analyze
```
