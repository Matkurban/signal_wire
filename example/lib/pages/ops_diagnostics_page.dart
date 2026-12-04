import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signal_wire/signal_wire.dart';
import 'package:xue_hua_adaptive_sliding_layout/xue_hua_adaptive_sliding_layout.dart';

import '../models/workspace_policy.dart';
import '../services/analytics_summary_service.dart';
import '../services/auth_service.dart';
import '../services/metrics_feed_service.dart';
import '../services/session_inbox_service.dart';
import '../services/workspace_log_service.dart';

/// 运维诊断与 DI 自检页（Branch 4 根页），集中展示栈式作用域、遮蔽策略、
/// 懒加载与 `fenix` 重建、循环依赖安全捕获、`registeredEntries` 快照、`debugDump()`
/// 以及支持按级别和分类筛选的实时 `WireLogger` 流。
///
/// Operations & DI diagnostics page (Branch 4 root) showcasing stacked scopes,
/// policy shadowing, `lazyPut`/`lazyPutAsync` + `fenix` recreation, safe
/// `WireCircularDependencyException` demonstration, `registeredEntries`,
/// `debugDump()`, and a filterable live `WireLogger` stream.
class OpsDiagnosticsPage extends StatefulWidget {
  /// 创建运维诊断页。
  ///
  /// Creates an [OpsDiagnosticsPage].
  ///
  /// - [key]：可选组件键。 / Optional widget key.
  const OpsDiagnosticsPage({super.key});

  @override
  State<OpsDiagnosticsPage> createState() => _OpsDiagnosticsPageState();
}

class _OpsDiagnosticsPageState extends State<OpsDiagnosticsPage> {
  static const String _sprintScopeName = 'sprint_overlay';

  bool _showDebugDump = false;
  String? _cycleErrorChain;
  String? _lazyActionNote;

  Future<void> _toggleSprintScope(AuthService auth) async {
    if (Wire.hasScope(_sprintScopeName)) {
      await Wire.dropScopeAsync(_sprintScopeName);
    } else {
      Wire.pushScope(
        name: _sprintScopeName,
        init: (WireContainer wire) {
          wire.put<WorkspacePolicy>(
            const WorkspacePolicy(
              tier: 'Sprint Boost Overlay',
              scopeSource: _sprintScopeName,
              maxConcurrentRooms: 24,
              canExportAudit: true,
            ),
          );
        },
      );
    }
    auth.notifyScopeChanged();
  }

  Future<void> _popToBase(AuthService auth) async {
    await Wire.popScopesTillAsync(
      WireContainer.baseScopeName,
      inclusive: false,
    );
    if (!Wire.hasScope('session') && auth.isSignedIn.value) {
      auth.username.value = null;
      auth.restoredSummary.value = 'Returned to base scope';
    }
    auth.notifyScopeChanged();
  }

  void _triggerCycleDemo() {
    // 在隔离容器中触发循环依赖，演示 WireCircularDependencyException 而不影响全局容器。
    final WireContainer isolated = Wire.createContainer(
      environment: WireEnv.test,
    );
    isolated.lazyPut<String>(() => isolated.find<int>().toString());
    isolated.lazyPut<int>(() => isolated.find<String>().length);
    try {
      isolated.find<String>();
    } on WireCircularDependencyException catch (error) {
      setState(() {
        _cycleErrorChain = error.formattedChain;
      });
    } finally {
      isolated.reset(clearPermanent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthService auth = Wire.find<AuthService>();
    final WorkspaceLogService logService = Wire.find<WorkspaceLogService>();
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('WireDesk · Ops & DI'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.tonalIcon(
              key: const Key('btn_open_sandbox'),
              onPressed: () {
                final AdaptiveRouter router = AdaptiveRouter.of(context);
                final String target = router.namedLocation('opsSandbox');
                if (router.location.value == target) {
                  return;
                }
                router.pushNamedAndRemoveUntil(
                  target,
                  (AdaptiveRouteMatch match) => match.matchedLocation == '/ops',
                );
              },
              icon: const Icon(Icons.science_outlined),
              label: const Text('Container Sandbox'),
            ),
          ),
        ],
      ),
      body: SignalBuilder(
        builder: (BuildContext context) {
          // 订阅 scopeRevision，确保作用域变更或懒加载操作后整个诊断视图实时刷新。
          final int revision = auth.scopeRevision.value;
          final WorkspacePolicy policy = Wire.find<WorkspacePolicy>();
          final List<String> scopes = Wire.scopeNames;
          final List<WireEntrySnapshot> entries = Wire.registeredEntries;
          final bool signedIn = auth.isSignedIn.value;
          final bool hasSprint = Wire.hasScope(_sprintScopeName);

          final bool analyticsReg =
              Wire.isRegistered<AnalyticsSummaryService>();
          final bool analyticsPrep = Wire.isPrepared<AnalyticsSummaryService>();
          final bool analyticsInst =
              Wire.isInstantiated<AnalyticsSummaryService>();
          final AnalyticsSummaryService? activeAnalytics = analyticsInst
              ? Wire.tryFind<AnalyticsSummaryService>()
              : null;

          final bool metricsReg = Wire.isRegistered<MetricsFeedService>();
          final bool metricsPrep = Wire.isPrepared<MetricsFeedService>();
          final bool metricsInst = Wire.isInstantiated<MetricsFeedService>();
          final MetricsFeedService? activeMetrics = metricsInst
              ? Wire.tryFind<MetricsFeedService>()
              : null;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              // 1. 会话与栈式作用域面板
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Session & Stacked Scopes (rev #$revision)',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          Chip(
                            key: const Key('ops_env_chip'),
                            label: Text('env: ${Wire.environment ?? "none"}'),
                          ),
                          Chip(
                            key: const Key('ops_scope_stack_chip'),
                            label: Text('scopes: ${scopes.join(" -> ")}'),
                            backgroundColor: colors.primaryContainer,
                          ),
                          Chip(
                            key: const Key('ops_current_scope_chip'),
                            label: Text('top: ${Wire.currentScopeName}'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Active Policy: ${policy.tier} '
                        '(from "${policy.scopeSource}", '
                        'maxRooms=${policy.maxConcurrentRooms}, '
                        'auditExport=${policy.canExportAudit})',
                        key: const Key('ops_active_policy_text'),
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Auth: ${auth.restoredSummary.value} · '
                        'Last SessionInbox flush: ${SessionInboxService.lastFlushedCount}',
                        key: const Key('ops_auth_summary_text'),
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          FilledButton.icon(
                            key: const Key('btn_ops_toggle_session'),
                            onPressed: () => auth.toggleAuth(),
                            icon: Icon(signedIn ? Icons.logout : Icons.login),
                            label: Text(
                              signedIn
                                  ? 'Sign Out (popScopeAsync)'
                                  : 'Sign In (pushScopeAsync)',
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btn_ops_toggle_sprint'),
                            onPressed: () => _toggleSprintScope(auth),
                            icon: const Icon(Icons.layers_outlined),
                            label: Text(
                              hasSprint
                                  ? 'Drop sprint_overlay'
                                  : 'Push sprint_overlay',
                            ),
                          ),
                          OutlinedButton(
                            key: const Key('btn_ops_pop_to_base'),
                            onPressed: scopes.length > 1
                                ? () => _popToBase(auth)
                                : null,
                            child: const Text('Pop Till Base'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 2. 懒加载 / Fenix / 环路保护实验区
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Lazy / Fenix & Circular Dependency Lab',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'AnalyticsSummaryService (lazyPut fenix): '
                        'reg=$analyticsReg, prep=$analyticsPrep, inst=$analyticsInst'
                        '${activeAnalytics != null ? " (gen #${activeAnalytics.generation})" : ""}',
                        key: const Key('ops_analytics_status'),
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          FilledButton.tonal(
                            key: const Key('btn_analytics_find'),
                            onPressed: () {
                              final AnalyticsSummaryService svc =
                                  Wire.find<AnalyticsSummaryService>();
                              svc.recordSample();
                              _lazyActionNote =
                                  'Found Analytics gen #${svc.generation}';
                              auth.notifyScopeChanged();
                            },
                            child: const Text('find() Analytics'),
                          ),
                          OutlinedButton(
                            key: const Key('btn_analytics_delete'),
                            onPressed: () {
                              final bool deleted =
                                  Wire.delete<AnalyticsSummaryService>();
                              _lazyActionNote =
                                  'delete() Analytics -> $deleted (fenix retained)';
                              auth.notifyScopeChanged();
                            },
                            child: const Text('delete() Analytics'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'MetricsFeedService (lazyPutAsync fenix): '
                        'reg=$metricsReg, prep=$metricsPrep, inst=$metricsInst'
                        '${activeMetrics != null ? " (gen #${activeMetrics.generation})" : ""}',
                        key: const Key('ops_metrics_status'),
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          FilledButton.tonal(
                            key: const Key('btn_metrics_find_async'),
                            onPressed: () async {
                              final MetricsFeedService svc =
                                  await Wire.findAsync<MetricsFeedService>();
                              if (!mounted) {
                                return;
                              }
                              svc.sampleNext();
                              _lazyActionNote =
                                  'findAsync() Metrics gen #${svc.generation}';
                              auth.notifyScopeChanged();
                            },
                            child: const Text('findAsync() Metrics'),
                          ),
                          OutlinedButton(
                            key: const Key('btn_metrics_delete_async'),
                            onPressed: () async {
                              final bool deleted =
                                  await Wire.deleteAsync<MetricsFeedService>();
                              if (!mounted) {
                                return;
                              }
                              _lazyActionNote =
                                  'deleteAsync() Metrics -> $deleted (fenix retained)';
                              auth.notifyScopeChanged();
                            },
                            child: const Text('deleteAsync() Metrics'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btn_trigger_cycle_demo'),
                            onPressed: _triggerCycleDemo,
                            icon: const Icon(Icons.loop),
                            label: const Text('Test Cycle Guard'),
                          ),
                        ],
                      ),
                      if (_lazyActionNote != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          _lazyActionNote!,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ],
                      if (_cycleErrorChain != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Caught WireCircularDependencyException: $_cycleErrorChain',
                            key: const Key('ops_cycle_caught_text'),
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3. 容器快照与 debugDump() 面板
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Registered Entries (${entries.length})',
                              key: const Key('ops_entries_header'),
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('btn_refresh_entries'),
                            tooltip: 'Refresh entries',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: auth.notifyScopeChanged,
                          ),
                          TextButton(
                            key: const Key('btn_toggle_debug_dump'),
                            onPressed: () {
                              setState(() {
                                _showDebugDump = !_showDebugDump;
                              });
                            },
                            child: Text(
                              _showDebugDump ? 'Hide Dump' : 'Show debugDump()',
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy debugDump()',
                            icon: const Icon(Icons.copy, size: 18),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: Wire.debugDump()),
                              );
                            },
                          ),
                        ],
                      ),
                      if (_showDebugDump) ...<Widget>[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: SelectableText(
                            Wire.debugDump(),
                            key: const Key('ops_debug_dump_text'),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      ...entries.map((WireEntrySnapshot snap) {
                        final String tagPart = snap.tag != null
                            ? ' [${snap.tag}]'
                            : '';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• (${snap.scopeName}) ${snap.type}$tagPart · '
                            '${snap.kind.name} · inst=${snap.isInstantiated} · '
                            'perm=${snap.permanent} · fenix=${snap.fenix} · '
                            'refs=${snap.widgetRefCount}',
                            style: textTheme.bodySmall,
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 4. 实时结构化 WireLogger 面板
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            'Live WireLogger Stream',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextButton(
                            key: const Key('btn_clear_logs'),
                            onPressed: logService.clear,
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SignalBuilder(
                        builder: (BuildContext context) {
                          final WireLogLevel? activeLevel =
                              logService.minLevelFilter.value;
                          return Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children:
                                <WireLogLevel?>[
                                      null,
                                      WireLogLevel.debug,
                                      WireLogLevel.info,
                                      WireLogLevel.warning,
                                      WireLogLevel.error,
                                    ]
                                    .map((WireLogLevel? level) {
                                      return ChoiceChip(
                                        key: Key(
                                          'chip_log_level_${level?.name ?? "all"}',
                                        ),
                                        label: Text(
                                          level?.name.toUpperCase() ?? 'ALL',
                                        ),
                                        selected: activeLevel == level,
                                        onSelected: (_) =>
                                            logService.setMinLevelFilter(level),
                                      );
                                    })
                                    .toList(growable: false),
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      SignalBuilder(
                        builder: (BuildContext context) {
                          final WireLogCategory? activeCat =
                              logService.categoryFilter.value;
                          return Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children:
                                <WireLogCategory?>[
                                      null,
                                      ...WireLogCategory.values,
                                    ]
                                    .map((WireLogCategory? category) {
                                      return ChoiceChip(
                                        key: Key(
                                          'chip_log_cat_${category?.name ?? "all"}',
                                        ),
                                        label: Text(
                                          category?.name ?? 'all cats',
                                        ),
                                        selected: activeCat == category,
                                        onSelected: (_) => logService
                                            .setCategoryFilter(category),
                                      );
                                    })
                                    .toList(growable: false),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      SignalBuilder(
                        builder: (BuildContext context) {
                          final List<WireLogRecord> items = logService
                              .filteredRecords
                              .value
                              .take(12)
                              .toList(growable: false);
                          if (items.isEmpty) {
                            return const Text(
                              'No matching log records.',
                              key: Key('ops_logs_empty'),
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: items
                                .map(
                                  (WireLogRecord rec) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      rec.format(),
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                )
                                .toList(growable: false),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
