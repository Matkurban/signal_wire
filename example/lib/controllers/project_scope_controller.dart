import 'dart:collection';

import 'package:signal_wire/signal_wire.dart';

import '../models/room_notice_payload.dart';

/// 协作房间作用域控制器（模式 C：`WireScope` + 无 `swapVersion` 的 `force: true` 原生刷新）。
///
/// Project room controller (Mode C: `WireScope` with zero-hack `force: true`
/// replacement) covering `createMapSignal`, `createQueueSignal`,
/// `createIterableSignal`, `createLazySignal`, `createReadonlySignal`,
/// `createAsyncSignal`, `createComputedAsync`, `createComputedFrom`,
/// `trackSignal`, and `Wire.findParam1`.
class ProjectScopeController extends WireController {
  /// 为指定房间创建作用域控制器。
  ///
  /// Creates a [ProjectScopeController] for [roomId].
  ///
  /// - [roomId]：房间唯一标签（如 `alpha`、`beta`、`release`）。 / Room tag ID.
  /// - [roomName]：房间展示名称。 / Human-readable room title.
  ProjectScopeController({required this.roomId, required this.roomName});

  /// 全局实例代次计数器，用于直观验证 `force: true` 强替换后的新实例编号。
  ///
  /// Monotonic instance counter proving `force: true` constructs a fresh
  /// controller and refreshes `WireScope` automatically.
  static int _instanceCounter = 0;

  /// 房间唯一标签。
  ///
  /// Room identifier matching `WireScope.tag`.
  final String roomId;

  /// 房间展示名称。
  ///
  /// Display name of this room.
  final String roomName;

  /// 当前控制器的实例序号。
  ///
  /// Unique instance generation number.
  late final int instanceId;

  /// 成员在线状态映射表信号（`createMapSignal`）。
  ///
  /// Member presence map signal (`createMapSignal`).
  late final MapSignal<String, String> memberPresence;

  /// 最近房间通知事件队列信号（`createQueueSignal`）。
  ///
  /// Recent room event queue signal (`createQueueSignal`).
  late final QueueSignal<String> recentEvents;

  /// 只读成员名单视图信号（`createIterableSignal`）。
  ///
  /// Iterable view of active room members (`createIterableSignal`).
  late final IterableSignal<String> activeRoster;

  /// 延迟初始化房间公告信号（`createLazySignal`）。
  ///
  /// Lazily assigned room announcement signal (`createLazySignal`).
  late final FlutterSignal<String> announcement;

  /// 是否已对 [announcement] 赋值。
  ///
  /// Whether [announcement] has been assigned a value yet.
  late final Signal<bool> hasAnnouncement;

  /// 房间只读元信息信号（`createReadonlySignal`）。
  ///
  /// Immutable room metadata badge (`createReadonlySignal`).
  late final ReadonlySignal<String> roomMeta;

  /// 手动驱动的异步同步状态信号（`createAsyncSignal`）。
  ///
  /// Manually controlled async sync status signal (`createAsyncSignal`).
  late final AsyncSignal<String> syncBanner;

  /// 隐式追踪同步依赖的异步派生健康摘要（`createComputedAsync`）。
  ///
  /// Async derived health report using `createComputedAsync`.
  late final FutureSignal<String> healthReport;

  /// 显式声明依赖列表的异步派生指标摘要（`createComputedFrom`，无异步间隙丢依赖）。
  ///
  /// Explicit-dependency async computed summary via `createComputedFrom`.
  late final FutureSignal<String> telemetrySummary;

  /// 外部创建后通过 `trackSignal` 纳入自动回收的点赞脉冲计数信号。
  ///
  /// Externally created signal registered via `trackSignal` for auto-disposal.
  late final Signal<int> externalPulseCount;

  /// 事件序号计数器。
  ///
  /// Counter for generated room notice events.
  int _eventSeq = 0;

  @override
  void onInit() {
    super.onInit();
    instanceId = ++_instanceCounter;

    memberPresence = createMapSignal<String, String>(<String, String>{
      'Alice': 'online',
      'Bob': 'reviewing',
      'Chloe': 'idle',
    });

    recentEvents = createQueueSignal<String>(
      Queue<String>.from(<String>['Room "$roomId" initialized (#$instanceId)']),
    );

    activeRoster = createIterableSignal<String>(
      memberPresence.entries
          .map((MapEntry<String, String> e) => '${e.key} (${e.value})')
          .toList(growable: false),
    );
    announcement = createLazySignal<String>();
    hasAnnouncement = createSignal<bool>(false);
    roomMeta = createReadonlySignal<String>(
      'Room $roomName ($roomId) · Instance #$instanceId',
    );
    syncBanner = createAsyncSignal<String>(
      AsyncState<String>.data('Connected to room "$roomId" (#$instanceId)'),
    );

    // 演示 trackSignal：托管外部构造的 signal。
    externalPulseCount = trackSignal<Signal<int>>(signal<int>(1));

    // 演示 createComputedAsync：同步读取 memberPresence 长度后执行异步汇总。
    healthReport = createComputedAsync<String>(() async {
      final int online = memberPresence.values
          .where((String status) => status == 'online')
          .length;
      final int total = memberPresence.length;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return '$online/$total online in $roomId';
    });

    // 演示 createComputedFrom：显式传入依赖列表，彻底避免异步间隙依赖丢失。
    telemetrySummary = createComputedFrom<String, Object?>(
      <ReadonlySignal<Object?>>[externalPulseCount, hasAnnouncement],
      (List<Object?> args) async {
        final int pulses = args[0] as int;
        final bool announced = args[1] as bool;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        return 'Pulses: $pulses · Announcement: ${announced ? 'Published' : 'Pending'}';
      },
    );
  }

  /// 切换某位成员的在线状态并同步更新 `activeRoster`。
  ///
  /// Cycles presence status for [member] and updates [activeRoster].
  void cycleMemberStatus(String member) {
    final String current = memberPresence[member] ?? 'idle';
    final String next = switch (current) {
      'online' => 'reviewing',
      'reviewing' => 'idle',
      _ => 'online',
    };
    memberPresence[member] = next;
    activeRoster.value = memberPresence.entries
        .map((MapEntry<String, String> e) => '${e.key} (${e.value})')
        .toList(growable: false);
  }

  /// 通过 `Wire.findParam1`（单参 Record 工厂）生成房间通知并压入 `recentEvents` 队列。
  ///
  /// Broadcasts a room notice created via `Wire.findParam1` and enqueues it
  /// into [recentEvents].
  void broadcastNotice({String author = 'Alice'}) {
    _eventSeq += 1;
    final RoomNoticePayload payload =
        Wire.findParam1<
          RoomNoticePayload,
          ({String roomId, String author, String text})
        >((
          roomId: roomId,
          author: author,
          text: 'Checkpoint #$_eventSeq synced',
        ));
    recentEvents.addFirst(payload.toEventLine());
    if (recentEvents.length > 6) {
      recentEvents.removeLast();
    }
  }

  /// 为延迟信号 [announcement] 首次赋值或更新公告。
  ///
  /// Assigns or updates the lazy [announcement] signal.
  void publishAnnouncement(String text) {
    announcement.value = text;
    hasAnnouncement.value = true;
  }

  /// 递增通过 `trackSignal` 托管的外部脉冲计数。
  ///
  /// Increments the externally created, tracked [externalPulseCount] signal.
  void sendPulse() {
    externalPulseCount.value += 1;
  }

  /// 触发一次异步同步状态刷新（演示 `createAsyncSignal`）。
  ///
  /// Refreshes [syncBanner] through loading -> data states.
  Future<void> refreshSyncBanner() async {
    syncBanner.value = AsyncState<String>.loading();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (isClosed) {
      return;
    }
    syncBanner.value = AsyncState<String>.data(
      'Synced "$roomId" at pulse ${externalPulseCount.value}',
    );
  }
}
