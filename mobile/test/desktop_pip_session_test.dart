// 验证桌面壳层桥接、PlayerController 外部窗口热切换队列、PlayerSessionController 独立桌面小窗会话管理、
// MiniPlayerOverlay 双小窗互斥以及 PlayerPage 收起/托盘隐藏自动转小窗的完整行为契约。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/app/desktop_shell_bridge.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/api/api_session.dart';
import 'package:luma/data/fixtures/media_fixtures.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/services/connection_service.dart';
import 'package:luma/features/player/player_controller.dart';
import 'package:luma/features/player/player_page.dart';
import 'package:luma/features/player/player_session_controller.dart';
import 'package:luma/features/player/widgets/mini_player_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MediaItem sampleVideo({
    String id = 'video-desktop-1',
    double progress = 0.25,
    double aspectRatio = 16 / 9,
  }) {
    final base = buildMediaFixtures().firstWhere(
      (item) => item.type == MediaType.video,
    );
    return MediaItem(
      id: id,
      title: '桌面小窗测试影片-$id',
      type: MediaType.video,
      duration: const Duration(seconds: 200),
      resolution: base.resolution,
      format: base.format,
      fileSize: base.fileSize,
      directory: base.directory,
      tags: base.tags,
      addedAt: base.addedAt,
      artSeed: base.artSeed,
      aspectRatio: aspectRatio,
      progress: progress,
      status: 'ready',
    );
  }

  group('DesktopShellBridge 通道契约与异常兜底', () {
    test('MethodChannelDesktopShellBridge 双向消息映射与异常兜底正常', () async {
      const channel = MethodChannel('luma/desktop_shell_test');
      final calls = <MethodCall>[];
      int? nextHwnd = 4096;
      bool throwPlatformError = false;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (throwPlatformError) {
              throw PlatformException(code: 'ERR', message: 'native error');
            }
            return switch (call.method) {
              'shell.isMainWindowVisible' => false,
              'pip.show' => nextHwnd,
              _ => null,
            };
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelDesktopShellBridge(
        channel: channel,
        isSupported: true,
      );
      addTearDown(bridge.dispose);

      var closeCount = 0;
      var exitCount = 0;
      var activatedCount = 0;
      final actions = <DesktopPipAction>[];
      bridge
        ..onCloseRequested = (() => closeCount++)
        ..onExitRequested = (() => exitCount++)
        ..onMainWindowActivated = (() => activatedCount++)
        ..onPipAction = actions.add;

      await bridge.configure(hideToTrayOnClose: true, tooltip: '轻影 Luma');
      expect(await bridge.isMainWindowVisible(), isFalse);
      await bridge.showMainWindow();
      await bridge.hideMainWindow();
      await bridge.confirmExit();

      const snapshot = DesktopPlaybackSnapshot(
        active: true,
        playing: true,
        muted: false,
        detached: true,
        title: '测试片名',
        positionMs: 12000,
        durationMs: 60000,
        aspectRatio: 16 / 9,
      );
      await bridge.updatePlaybackState(snapshot);

      final hwnd = await bridge.showPip(
        aspectRatio: 16 / 9,
        title: '测试片名',
        playing: true,
        muted: false,
        positionMs: 12000,
        durationMs: 60000,
      );
      expect(hwnd, 4096);

      nextHwnd = 0;
      expect(
        await bridge.showPip(
          aspectRatio: 16 / 9,
          title: '测试片名',
          playing: true,
          muted: false,
          positionMs: 0,
          durationMs: 60000,
        ),
        isNull,
      );
      await bridge.hidePip();

      expect(
        calls.map((c) => c.method),
        containsAll(<String>[
          'shell.configure',
          'shell.isMainWindowVisible',
          'shell.showMainWindow',
          'shell.hideMainWindow',
          'shell.confirmExit',
          'shell.updatePlaybackState',
          'pip.show',
          'pip.hide',
        ]),
      );

      // 模拟原生侧主动向 Dart 发送窗口生命周期与 PiP 控制事件。
      const codec = StandardMethodCodec();
      Future<void> emitFromNative(String method, [Object? args]) async {
        final completer = Completer<void>();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              channel.name,
              codec.encodeMethodCall(MethodCall(method, args)),
              (_) => completer.complete(),
            );
        await completer.future;
      }

      await emitFromNative('shell.onCloseRequested');
      await emitFromNative('shell.onExitRequested');
      await emitFromNative('shell.onMainWindowActivated');
      for (final entry in const <(String, DesktopPipActionType, double?)>[
        ('togglePlay', DesktopPipActionType.togglePlay, null),
        ('seekBackward', DesktopPipActionType.seekBackward, null),
        ('seekForward', DesktopPipActionType.seekForward, null),
        ('seekFraction', DesktopPipActionType.seekFraction, 0.42),
        ('volumeDelta', DesktopPipActionType.volumeDelta, -0.1),
        ('toggleMute', DesktopPipActionType.toggleMute, null),
        ('expand', DesktopPipActionType.expand, null),
        ('close', DesktopPipActionType.close, null),
      ]) {
        await emitFromNative('pip.onAction', <String, Object?>{
          'action': entry.$1,
          if (entry.$3 != null) 'value': entry.$3,
        });
      }

      expect(closeCount, 1);
      expect(exitCount, 1);
      expect(activatedCount, 1);
      expect(actions, const <DesktopPipAction>[
        DesktopPipAction(DesktopPipActionType.togglePlay),
        DesktopPipAction(DesktopPipActionType.seekBackward),
        DesktopPipAction(DesktopPipActionType.seekForward),
        DesktopPipAction(DesktopPipActionType.seekFraction, value: 0.42),
        DesktopPipAction(DesktopPipActionType.volumeDelta, value: -0.1),
        DesktopPipAction(DesktopPipActionType.toggleMute),
        DesktopPipAction(DesktopPipActionType.expand),
        DesktopPipAction(DesktopPipActionType.close),
      ]);

      // PlatformException 与 MissingPluginException 均不向外抛出阻塞业务。
      throwPlatformError = true;
      await bridge.configure(hideToTrayOnClose: false);
      expect(await bridge.isMainWindowVisible(), isTrue);
      expect(
        await bridge.showPip(
          aspectRatio: 16 / 9,
          title: 'x',
          playing: false,
          muted: false,
          positionMs: 0,
          durationMs: 1000,
        ),
        isNull,
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await bridge.hideMainWindow();
      await bridge.hidePip();
    });

    test('NoOpDesktopShellBridge 保持不支持状态且所有调用安全返回', () async {
      const bridge = NoOpDesktopShellBridge();
      expect(bridge.isSupported, isFalse);
      await bridge.configure(hideToTrayOnClose: true);
      await bridge.showMainWindow();
      await bridge.hideMainWindow();
      expect(await bridge.isMainWindowVisible(), isTrue);
      await bridge.confirmExit();
      await bridge.updatePlaybackState(DesktopPlaybackSnapshot.inactive);
      expect(
        await bridge.showPip(
          aspectRatio: 16 / 9,
          title: 't',
          playing: false,
          muted: false,
          positionMs: 0,
          durationMs: 0,
        ),
        isNull,
      );
      await bridge.hidePip();
    });
  });

  group('PlayerController 外部窗口串行切换与比例定位', () {
    test('setExternalVideoWindow 串行化并发切换并折叠中间过时目标', () async {
      final media = MediaController(MockMediaRepository());
      final gate = Completer<void>();
      final applied = <int?>[];

      final controller = PlayerController(
        item: sampleVideo(),
        media: media,
        debugExternalWindowBinder: (hwnd) async {
          applied.add(hwnd);
          if (hwnd == 1001) {
            await gate.future;
          }
        },
      );
      addTearDown(() {
        controller.dispose();
        media.dispose();
      });

      final f1 = controller.setExternalVideoWindow(1001);
      // 1001 正在切换中，连续快速发起解绑与重绑新句柄，中间态应折叠为最终目标 2002。
      final f2 = controller.setExternalVideoWindow(null);
      final f3 = controller.setExternalVideoWindow(2002);
      expect(applied, <int?>[1001]);
      expect(controller.externalVideoWindowHandle, isNull);

      gate.complete();
      await Future.wait(<Future<void>>[f1, f2, f3]);

      expect(applied, <int?>[1001, 2002]);
      expect(controller.externalVideoWindowHandle, 2002);

      // 非正数句柄规范化为 null 解绑。
      await controller.setExternalVideoWindow(-1);
      expect(applied, <int?>[1001, 2002, null]);
      expect(controller.externalVideoWindowHandle, isNull);
    });

    test('seekToFraction 钳制在 0..1 区间并精确换算目标毫秒', () {
      final media = MediaController(MockMediaRepository());
      final controller = PlayerController(
        item: sampleVideo(progress: 0),
        media: media,
      );
      addTearDown(() {
        controller.dispose();
        media.dispose();
      });

      controller.seekToFraction(0.5);
      expect(controller.position, const Duration(seconds: 100));

      controller.seekToFraction(1.5);
      expect(controller.position, const Duration(seconds: 200));

      controller.seekToFraction(-0.4);
      expect(controller.position, Duration.zero);

      controller.seekToFraction(double.nan);
      expect(controller.position, Duration.zero);
    });
  });

  group('桌面独立小窗会话与 MiniPlayerOverlay 互斥', () {
    testWidgets('minimizeToPreferredTarget 绑定外部 HWND 且不渲染应用内重复小窗', (
      tester,
    ) async {
      final media = MediaController(MockMediaRepository());
      final shell = _FakeDesktopShellBridge(nextPipHwnd: 8801);
      final boundHandles = <int?>[];
      final session = PlayerSessionController(
        media: media,
        apiSession: ApiSession(),
        desktopShell: shell,
        debugPlayerFactory: (item, {startFromBeginning = false}) =>
            PlayerController(
              item: item,
              media: media,
              startFromBeginning: startFromBeginning,
              debugExternalWindowBinder: (hwnd) async {
                boundHandles.add(hwnd);
              },
            ),
      );
      addTearDown(() {
        session.dispose();
        shell.dispose();
        media.dispose();
      });

      // 非法比例在 showPip 时回退到 16:9。
      final item = sampleVideo(aspectRatio: double.nan);
      session.start(item);

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark(),
          home: Scaffold(
            body: Stack(
              children: [MiniPlayerOverlay(session: session, onExpand: (_) {})],
            ),
          ),
        ),
      );

      await session.minimizeToPreferredTarget();
      await tester.pump();

      expect(shell.showPipCalls, 1);
      expect(shell.lastShowPipAspectRatio, closeTo(16 / 9, 0.0001));
      expect(boundHandles, <int?>[8801]);
      expect(session.player!.externalVideoWindowHandle, 8801);
      expect(session.minimized, isTrue);
      expect(session.detachedToDesktop, isTrue);
      expect(session.inAppMinimized, isFalse);
      expect(shell.snapshots.last.active, isTrue);
      expect(shell.snapshots.last.detached, isTrue);
      // 桌面独立小窗激活期间应用内不渲染重复的 MiniPlayerCard。
      expect(find.byKey(const ValueKey('mini-player-card')), findsNothing);
      await session.close();
    });

    test('原生 DesktopPipAction 全量动作准确驱动播放器与会话并节流同步状态', () async {
      final media = MediaController(MockMediaRepository());
      final shell = _FakeDesktopShellBridge(nextPipHwnd: 9001);
      final events = <String>[];
      final expandedIds = <String>[];
      final session = PlayerSessionController(
        media: media,
        apiSession: ApiSession(),
        desktopShell: shell,
        onExpandFromDesktop: (id) {
          events.add('onExpandFromDesktop:$id');
          expandedIds.add(id);
        },
        debugPlayerFactory: (item, {startFromBeginning = false}) =>
            PlayerController(
              item: item,
              media: media,
              startFromBeginning: startFromBeginning,
              debugExternalWindowBinder: (hwnd) async {
                events.add('bind:$hwnd');
              },
            ),
      );
      shell.onLifecycleEvent = events.add;
      addTearDown(() {
        session.dispose();
        shell.dispose();
        media.dispose();
      });

      final item = sampleVideo(progress: 0.25); // 初始位置 50s / 200s
      session.start(item);
      await session.minimizeToPreferredTarget();
      final player = session.player!;
      expect(player.position, const Duration(seconds: 50));
      expect(player.playing, isFalse);

      // 1. togglePlay
      shell.emitAction(const DesktopPipAction(DesktopPipActionType.togglePlay));
      expect(player.playing, isTrue);
      expect(shell.snapshots.last.playing, isTrue);

      // 2. seekBackward (-10s -> 40s)
      shell.emitAction(
        const DesktopPipAction(DesktopPipActionType.seekBackward),
      );
      expect(player.position, const Duration(seconds: 40));

      // 3. seekForward (+10s -> 50s)
      shell.emitAction(
        const DesktopPipAction(DesktopPipActionType.seekForward),
      );
      expect(player.position, const Duration(seconds: 50));

      // 4. seekFraction (0.6 -> 120s)
      shell.emitAction(
        const DesktopPipAction(DesktopPipActionType.seekFraction, value: 0.6),
      );
      expect(player.position, const Duration(seconds: 120));
      expect(shell.snapshots.last.positionMs, 120000);

      // 5. volumeDelta (-0.3 -> 0.7)
      shell.emitAction(
        const DesktopPipAction(DesktopPipActionType.volumeDelta, value: -0.3),
      );
      expect(player.volume, closeTo(0.7, 0.001));

      // 6. toggleMute
      shell.emitAction(const DesktopPipAction(DesktopPipActionType.toggleMute));
      expect(player.muted, isTrue);
      expect(shell.snapshots.last.muted, isTrue);
      shell.emitAction(const DesktopPipAction(DesktopPipActionType.toggleMute));
      expect(player.muted, isFalse);
      expect(player.volume, closeTo(0.7, 0.001));

      // 纯进度推进节流：< 250ms 不重复推送，>= 250ms 推送最新快照。
      final countBeforeTicks = shell.snapshots.length;
      player.syncPosition(const Duration(milliseconds: 120100));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(shell.snapshots.length, countBeforeTicks);

      player.syncPosition(const Duration(milliseconds: 120400));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(shell.snapshots.length, greaterThan(countBeforeTicks));
      expect(shell.snapshots.last.positionMs, 120400);

      // 7. expand：严格按 解绑外部窗口(null) -> hidePip -> showMainWindow -> onExpandFromDesktop 顺序执行。
      events.clear();
      await session.expandFromDesktop();
      expect(events, <String>[
        'bind:null',
        'hidePip',
        'showMainWindow',
        'onExpandFromDesktop:${item.id}',
      ]);
      expect(expandedIds, <String>[item.id]);
      expect(session.detachedToDesktop, isFalse);
      expect(session.minimized, isFalse);
      expect(shell.snapshots.last.detached, isFalse);
      expect(shell.snapshots.last.active, isTrue);

      // 8. 再次进入桌面小窗后通过原生 close 动作关闭会话。
      await session.minimizeToPreferredTarget();
      expect(session.detachedToDesktop, isTrue);
      shell.emitAction(const DesktopPipAction(DesktopPipActionType.close));
      await pumpEventQueue();
      expect(session.player, isNull);
      expect(session.minimized, isFalse);
      expect(session.detachedToDesktop, isFalse);
      expect(shell.pipVisible, isFalse);
      expect(shell.snapshots.last.active, isFalse);
      expect(shell.snapshots.last.detached, isFalse);
    });

    testWidgets('showPip 返回 null 时优雅降级为应用内 MiniPlayerOverlay', (tester) async {
      final media = MediaController(MockMediaRepository());
      final shell = _FakeDesktopShellBridge(nextPipHwnd: null);
      final boundHandles = <int?>[];
      final session = PlayerSessionController(
        media: media,
        apiSession: ApiSession(),
        desktopShell: shell,
        debugPlayerFactory: (item, {startFromBeginning = false}) =>
            PlayerController(
              item: item,
              media: media,
              startFromBeginning: startFromBeginning,
              debugExternalWindowBinder: (hwnd) async {
                boundHandles.add(hwnd);
              },
            ),
      );
      addTearDown(() {
        session.dispose();
        shell.dispose();
        media.dispose();
      });

      session.start(sampleVideo());
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: Scaffold(
            body: Stack(
              children: [MiniPlayerOverlay(session: session, onExpand: (_) {})],
            ),
          ),
        ),
      );

      await session.minimizeToPreferredTarget();
      await tester.pump();

      expect(shell.showPipCalls, 1);
      expect(boundHandles, isEmpty);
      expect(session.minimized, isTrue);
      expect(session.inAppMinimized, isTrue);
      expect(session.detachedToDesktop, isFalse);
      expect(find.byKey(const ValueKey('mini-player-card')), findsOneWidget);
      await session.close();
    });

    test('prepareForMainWindowHideToTray 在全屏播放态自动转入桌面小窗，已在小窗态保持不动', () async {
      final media = MediaController(MockMediaRepository());
      final shell = _FakeDesktopShellBridge(nextPipHwnd: 7701);
      final boundHandles = <int?>[];
      final session = PlayerSessionController(
        media: media,
        apiSession: ApiSession(),
        desktopShell: shell,
        debugPlayerFactory: (item, {startFromBeginning = false}) =>
            PlayerController(
              item: item,
              media: media,
              startFromBeginning: startFromBeginning,
              debugExternalWindowBinder: (hwnd) async {
                boundHandles.add(hwnd);
              },
            ),
      );
      addTearDown(() {
        session.dispose();
        shell.dispose();
        media.dispose();
      });

      // 无播放会话时不触发任何小窗操作。
      await session.prepareForMainWindowHideToTray();
      expect(shell.showPipCalls, 0);

      // 全屏播放态：自动切入独立桌面小窗。
      session.start(sampleVideo());
      await session.prepareForMainWindowHideToTray();
      expect(shell.showPipCalls, 1);
      expect(session.detachedToDesktop, isTrue);
      expect(boundHandles, <int?>[7701]);

      // 已处于桌面小窗态：再次触发保持现有小窗，不重复创建。
      await session.prepareForMainWindowHideToTray();
      expect(shell.showPipCalls, 1);
      expect(session.detachedToDesktop, isTrue);
    });

    testWidgets('PlayerPage 打开期间主窗口隐藏到托盘会先卸下纹理、切入桌面小窗并退栈', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        connectionService: _StubConnectionService(),
      );
      final shell = _FakeDesktopShellBridge(nextPipHwnd: 6601);
      dependencies.playerSession.attachDesktopShell(shell);
      addTearDown(() {
        shell.dispose();
        dependencies.dispose();
      });

      final item = sampleVideo();
      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: Builder(
              builder: (context) => Scaffold(
                body: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      transitionDuration: Duration.zero,
                      reverseTransitionDuration: Duration.zero,
                      pageBuilder: (_, _, _) =>
                          PlayerPage(mediaId: item.id, initialItem: item),
                    ),
                  ),
                  child: const Text('打开播放器'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开播放器'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(PlayerPage), findsOneWidget);
      expect(dependencies.playerSession.minimized, isFalse);

      final prepareFuture = dependencies.playerSession
          .prepareForMainWindowHideToTray();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await prepareFuture;
      await tester.pump();

      expect(shell.showPipCalls, 1);
      expect(dependencies.playerSession.detachedToDesktop, isTrue);
      expect(dependencies.playerSession.player, isNotNull);
      expect(find.byType(PlayerPage), findsNothing);
      await dependencies.playerSession.close();
    });

    testWidgets('PlayerPage 点击右上角小窗播放按钮在桌面端进入独立小窗并退栈', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        connectionService: _StubConnectionService(),
      );
      final shell = _FakeDesktopShellBridge(nextPipHwnd: 6602);
      dependencies.playerSession.attachDesktopShell(shell);
      addTearDown(() {
        shell.dispose();
        dependencies.dispose();
      });

      final playableItem = sampleVideo().copyWith(status: 'processing');
      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: Builder(
              builder: (context) => Scaffold(
                body: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      transitionDuration: Duration.zero,
                      reverseTransitionDuration: Duration.zero,
                      pageBuilder: (_, _, _) => PlayerPage(
                        mediaId: playableItem.id,
                        initialItem: playableItem,
                      ),
                    ),
                  ),
                  child: const Text('打开播放器'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开播放器'));
      await tester.pump();
      // 清除初始错误提示使控制层恢复可点击，随后点击右上角「小窗播放」。
      dependencies.playerSession.player!.debugBeginInitialization();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.byTooltip('小窗播放'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(shell.showPipCalls, 1);
      expect(dependencies.playerSession.detachedToDesktop, isTrue);
      expect(dependencies.playerSession.inAppMinimized, isFalse);
      expect(find.byType(PlayerPage), findsNothing);
      await dependencies.playerSession.close();
    });
  });

  group('移动端与不支持原生壳层回退行为', () {
    testWidgets('isSupported 为 false 时 minimizeToPreferredTarget 保持应用内小窗行为', (
      tester,
    ) async {
      final media = MediaController(MockMediaRepository());
      const shell = NoOpDesktopShellBridge();
      final session = PlayerSessionController(
        media: media,
        apiSession: ApiSession(),
        desktopShell: shell,
      );
      addTearDown(() {
        session.dispose();
        media.dispose();
      });

      final item = sampleVideo();
      session.start(item);
      var expandedMediaId = '';

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: Scaffold(
            body: Stack(
              children: [
                MiniPlayerOverlay(
                  session: session,
                  onExpand: (id) => expandedMediaId = id,
                ),
              ],
            ),
          ),
        ),
      );

      await session.minimizeToPreferredTarget();
      await tester.pump();

      expect(session.minimized, isTrue);
      expect(session.inAppMinimized, isTrue);
      expect(session.detachedToDesktop, isFalse);
      expect(find.byKey(const ValueKey('mini-player-card')), findsOneWidget);

      session.onExpandFromDesktop = (id) => expandedMediaId = id;
      await session.expandFromDesktop();
      await tester.pump();

      expect(session.minimized, isFalse);
      expect(expandedMediaId, item.id);
      expect(find.byKey(const ValueKey('mini-player-card')), findsNothing);
      await session.close();
    });
  });
}

class _FakeDesktopShellBridge extends DesktopShellBridge {
  _FakeDesktopShellBridge({this.nextPipHwnd = 1001});

  int? nextPipHwnd;
  int showPipCalls = 0;
  int hidePipCalls = 0;
  int showMainWindowCalls = 0;
  int hideMainWindowCalls = 0;
  bool pipVisible = false;
  bool mainWindowVisible = true;
  double? lastShowPipAspectRatio;
  final List<DesktopPlaybackSnapshot> snapshots = <DesktopPlaybackSnapshot>[];
  ValueChanged<String>? onLifecycleEvent;

  @override
  bool get isSupported => true;

  @override
  VoidCallback? onCloseRequested;

  @override
  VoidCallback? onExitRequested;

  @override
  VoidCallback? onMainWindowActivated;

  @override
  ValueChanged<DesktopPipAction>? onPipAction;

  void emitAction(DesktopPipAction action) {
    onPipAction?.call(action);
  }

  @override
  Future<void> configure({
    required bool hideToTrayOnClose,
    String? tooltip,
  }) async {}

  @override
  Future<void> showMainWindow() async {
    showMainWindowCalls++;
    mainWindowVisible = true;
    onLifecycleEvent?.call('showMainWindow');
  }

  @override
  Future<void> hideMainWindow() async {
    hideMainWindowCalls++;
    mainWindowVisible = false;
    onLifecycleEvent?.call('hideMainWindow');
  }

  @override
  Future<bool> isMainWindowVisible() async => mainWindowVisible;

  @override
  Future<void> confirmExit() async {
    onLifecycleEvent?.call('confirmExit');
  }

  @override
  Future<void> updatePlaybackState(DesktopPlaybackSnapshot snapshot) async {
    snapshots.add(snapshot);
  }

  @override
  Future<int?> showPip({
    required double aspectRatio,
    required String title,
    required bool playing,
    required bool muted,
    required int positionMs,
    required int durationMs,
  }) async {
    showPipCalls++;
    lastShowPipAspectRatio = aspectRatio;
    final hwnd = nextPipHwnd;
    if (hwnd != null && hwnd > 0) {
      pipVisible = true;
      onLifecycleEvent?.call('showPip:$hwnd');
      return hwnd;
    }
    return null;
  }

  @override
  Future<void> hidePip() async {
    hidePipCalls++;
    pipVisible = false;
    onLifecycleEvent?.call('hidePip');
  }

  @override
  void dispose() {
    onCloseRequested = null;
    onExitRequested = null;
    onMainWindowActivated = null;
    onPipAction = null;
  }
}

class _StubConnectionService implements ConnectionService {
  @override
  ServerProfile? get connectedProfile => null;

  @override
  Future<void> disconnect() async {}

  @override
  Future<ConnectionResult> login(
    String address,
    LoginCredentials credentials,
  ) async => ConnectionResult.unreachable;

  @override
  Future<ConnectionResult> restore(String address, String sessionToken) async =>
      ConnectionResult.unauthorized;
}
