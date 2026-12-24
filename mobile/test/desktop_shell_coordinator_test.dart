// 验证 DesktopShellCoordinator 根层协调与 LumaApp 端到端路由回归：
// 覆盖关闭偏好实时同步、关闭退托盘（全屏播放自动转桌面小窗/已在小窗保持播放）、
// exitApp 与托盘退出清理确认，以及桌面小窗播放期间打开图片预览再还原播放器时的弹层清理。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/desktop_shell_bridge.dart';
import 'package:luma/app/desktop_shell_coordinator.dart';
import 'package:luma/data/api/api_session.dart';
import 'package:luma/data/fixtures/media_fixtures.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/storage/desktop_preference_store.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/app/controllers/settings_controller.dart';
import 'package:luma/features/details/dialogs/image_preview_dialog.dart';
import 'package:luma/features/player/player_controller.dart';
import 'package:luma/features/player/player_page.dart';
import 'package:luma/features/player/player_session_controller.dart';
import 'package:luma/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MediaItem sampleVideo() => buildMediaFixtures().firstWhere(
    (item) => item.type == MediaType.video,
  );

  MediaItem sampleImage() => buildMediaFixtures().firstWhere(
    (item) => item.type == MediaType.image,
  );

  ServerProfile connectedProfile() => const ServerProfile(
    name: '测试影音服务器',
    address: 'http://127.0.0.1:8080',
    token: 'test-token',
    hostName: '127.0.0.1',
    sourceCount: 1,
    version: 'dev',
    platform: 'windows',
    architecture: 'amd64',
    database: 'ok',
  );

  group('DesktopShellCoordinator 偏好同步与生命周期编排', () {
    test('attach 同步初始 closeBehavior 并实时响应运行期切换', () async {
      final shell = _FakeDesktopShellBridge();
      final settings = SettingsController(
        supportsDesktopShell: true,
        initialCloseBehavior: DesktopCloseBehavior.hideToTray,
      );
      final media = MediaController(MockMediaRepository());
      final playerSession = PlayerSessionController(
        media: media,
        apiSession: ApiSession(),
        desktopShell: shell,
      );
      final coordinator = DesktopShellCoordinator(
        shell: shell,
        settings: settings,
        playerSession: playerSession,
        onCleanupBeforeExit: () async {},
        onExpandPlayerRoute: (_) {},
      )..attach();
      addTearDown(() {
        coordinator.dispose();
        playerSession.dispose();
        settings.dispose();
        media.dispose();
        shell.dispose();
      });

      expect(shell.configureHistory, <bool>[true]);

      settings.setCloseBehavior(DesktopCloseBehavior.exitApp);
      await pumpEventQueue();
      expect(shell.configureHistory, <bool>[true, false]);

      // 重复设置相同值不会触发冗余 configure。
      settings.setCloseBehavior(DesktopCloseBehavior.exitApp);
      await pumpEventQueue();
      expect(shell.configureHistory, <bool>[true, false]);

      settings.setCloseBehavior(DesktopCloseBehavior.hideToTray);
      await pumpEventQueue();
      expect(shell.configureHistory, <bool>[true, false, true]);
    });

    test('hideToTray 关闭主窗口：全屏播放自动转桌面小窗，已在小窗则保持播放并仅隐藏主窗口', () async {
      final events = <String>[];
      final shell = _FakeDesktopShellBridge(
        nextPipHwnd: 5101,
        onEvent: events.add,
      );
      final settings = SettingsController(
        supportsDesktopShell: true,
        initialCloseBehavior: DesktopCloseBehavior.hideToTray,
      );
      final media = MediaController(MockMediaRepository());
      final boundHandles = <int?>[];
      final playerSession = PlayerSessionController(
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
                events.add('bind:$hwnd');
              },
            ),
      );
      var cleanupCalls = 0;
      final coordinator = DesktopShellCoordinator(
        shell: shell,
        settings: settings,
        playerSession: playerSession,
        onCleanupBeforeExit: () async {
          cleanupCalls++;
        },
        onExpandPlayerRoute: (_) {},
      )..attach();
      addTearDown(() {
        coordinator.dispose();
        playerSession.dispose();
        settings.dispose();
        media.dispose();
        shell.dispose();
      });

      // 1. 全屏播放态点击主窗口关闭：先自动切入独立桌面小窗，再隐藏主窗口，播放不关闭。
      final item = sampleVideo();
      playerSession.start(item);
      expect(playerSession.detachedToDesktop, isFalse);

      shell.onCloseRequested?.call();
      await pumpEventQueue();

      expect(playerSession.detachedToDesktop, isTrue);
      expect(playerSession.player, isNotNull);
      expect(boundHandles, <int?>[5101]);
      expect(shell.showPipCalls, 1);
      expect(shell.hideMainWindowCalls, 1);
      expect(shell.confirmExitCalls, 0);
      expect(cleanupCalls, 0);
      expect(events, <String>['showPip:5101', 'bind:5101', 'hideMainWindow']);

      // 2. 已处于桌面独立小窗态再次关闭主窗口：直接隐藏主窗口，不重复创建或关闭小窗。
      events.clear();
      shell.onCloseRequested?.call();
      await pumpEventQueue();

      expect(playerSession.detachedToDesktop, isTrue);
      expect(playerSession.player, isNotNull);
      expect(shell.showPipCalls, 1);
      expect(shell.hidePipCalls, 0);
      expect(shell.hideMainWindowCalls, 2);
      expect(shell.confirmExitCalls, 0);
      expect(cleanupCalls, 0);
      expect(events, <String>['hideMainWindow']);

      await playerSession.close();
    });

    test('exitApp 关闭主窗口与托盘退出均先执行清理回调再 confirmExit', () async {
      // 场景 A：exitApp 模式下点击主窗口关闭。
      final eventsA = <String>[];
      final shellA = _FakeDesktopShellBridge(onEvent: eventsA.add);
      final settingsA = SettingsController(
        supportsDesktopShell: true,
        initialCloseBehavior: DesktopCloseBehavior.exitApp,
      );
      final mediaA = MediaController(MockMediaRepository());
      final playerSessionA = PlayerSessionController(
        media: mediaA,
        apiSession: ApiSession(),
        desktopShell: shellA,
      );
      final coordinatorA = DesktopShellCoordinator(
        shell: shellA,
        settings: settingsA,
        playerSession: playerSessionA,
        onCleanupBeforeExit: () async {
          eventsA.add('cleanup');
          await playerSessionA.close(invalidateCatalog: false);
        },
        onExpandPlayerRoute: (_) {},
      )..attach();
      addTearDown(() {
        coordinatorA.dispose();
        playerSessionA.dispose();
        settingsA.dispose();
        mediaA.dispose();
        shellA.dispose();
      });

      playerSessionA.start(sampleVideo());
      shellA.onCloseRequested?.call();
      await pumpEventQueue();

      expect(playerSessionA.player, isNull);
      expect(shellA.hideMainWindowCalls, 0);
      expect(shellA.confirmExitCalls, 1);
      expect(eventsA, <String>['cleanup', 'confirmExit']);

      // 场景 B：hideToTray 模式下从托盘请求退出，仍会执行清理并 confirmExit。
      final eventsB = <String>[];
      final shellB = _FakeDesktopShellBridge(
        nextPipHwnd: 5202,
        onEvent: eventsB.add,
      );
      final settingsB = SettingsController(
        supportsDesktopShell: true,
        initialCloseBehavior: DesktopCloseBehavior.hideToTray,
      );
      final mediaB = MediaController(MockMediaRepository());
      final playerSessionB = PlayerSessionController(
        media: mediaB,
        apiSession: ApiSession(),
        desktopShell: shellB,
        debugPlayerFactory: (item, {startFromBeginning = false}) =>
            PlayerController(
              item: item,
              media: mediaB,
              startFromBeginning: startFromBeginning,
              debugExternalWindowBinder: (_) async {},
            ),
      );
      final coordinatorB = DesktopShellCoordinator(
        shell: shellB,
        settings: settingsB,
        playerSession: playerSessionB,
        onCleanupBeforeExit: () async {
          eventsB.add('cleanup');
          await playerSessionB.close(invalidateCatalog: false);
        },
        onExpandPlayerRoute: (_) {},
      )..attach();
      addTearDown(() {
        coordinatorB.dispose();
        playerSessionB.dispose();
        settingsB.dispose();
        mediaB.dispose();
        shellB.dispose();
      });

      playerSessionB.start(sampleVideo());
      await playerSessionB.minimizeToPreferredTarget();
      eventsB.clear();

      shellB.onExitRequested?.call();
      await pumpEventQueue();

      expect(playerSessionB.player, isNull);
      expect(shellB.pipVisible, isFalse);
      expect(shellB.confirmExitCalls, 1);
      expect(eventsB, <String>['cleanup', 'hidePip', 'confirmExit']);
    });
  });

  group('LumaApp 边看电视边看图端到端路由回归', () {
    for (final entry in const <(String, Size)>[
      ('宽屏 1280×800', Size(1280, 800)),
      ('手机 390×844', Size(390, 844)),
    ]) {
      testWidgets('${entry.$1}：独立小窗与图片预览互不冲突，expand 自动退掉预览并置顶播放器', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = entry.$2;
        addTearDown(tester.view.reset);

        final shell = _FakeDesktopShellBridge(nextPipHwnd: 6101);
        final dependencies = AppDependencies(
          mediaRepository: MockMediaRepository(),
          connectionService: MockConnectionService(),
          desktopShell: shell,
        );
        dependencies.session.connect(connectedProfile());
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          dependencies.dispose();
          shell.dispose();
        });

        await tester.pumpWidget(LumaApp(dependencies: dependencies));
        // 推进超过开屏片头最短展示时间与淡出动画，进入已连接主界面。
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 2700));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();

        // 1. 启动视频播放并切入桌面独立小窗。
        final video = sampleVideo();
        final image = sampleImage();
        dependencies.playerSession.start(video);
        await dependencies.playerSession.minimizeToPreferredTarget();
        await tester.pump();

        expect(dependencies.playerSession.detachedToDesktop, isTrue);
        expect(shell.pipVisible, isTrue);
        expect(find.byType(PlayerPage), findsNothing);

        // 2. 主窗口打开全屏图片预览：图片预览与桌面独立小窗播放互不冲突。
        final hostContext = tester.element(find.byType(Navigator).first);
        final previewDone = Completer<ImagePreviewAction?>();
        unawaited(
          showImagePreviewDialog(
            hostContext,
            image,
          ).then(previewDone.complete),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(ImagePreviewDialog), findsOneWidget);
        expect(dependencies.playerSession.detachedToDesktop, isTrue);
        expect(dependencies.playerSession.player, isNotNull);
        expect(shell.pipVisible, isTrue);

        // 3. 从桌面独立小窗触发 expand：自动退掉顶层图片预览并将 /player/:mediaId 推到最顶层。
        final expandFuture = dependencies.playerSession.expandFromDesktop();
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await expandFuture;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(dependencies.playerSession.detachedToDesktop, isFalse);
        expect(dependencies.playerSession.minimized, isFalse);
        expect(shell.pipVisible, isFalse);
        expect(shell.showMainWindowCalls, greaterThanOrEqualTo(1));
        expect(find.byType(ImagePreviewDialog), findsNothing);
        expect(find.byType(PlayerPage), findsOneWidget);
        expect(previewDone.isCompleted, isTrue);

        await dependencies.playerSession.close();
        await tester.pump();
      });
    }
  });
}

class _FakeDesktopShellBridge extends DesktopShellBridge {
  _FakeDesktopShellBridge({this.nextPipHwnd = 1001, this.onEvent});

  final ValueChanged<String>? onEvent;
  int? nextPipHwnd;
  int showPipCalls = 0;
  int hidePipCalls = 0;
  int showMainWindowCalls = 0;
  int hideMainWindowCalls = 0;
  int confirmExitCalls = 0;
  bool pipVisible = false;
  bool mainWindowVisible = true;
  final List<bool> configureHistory = <bool>[];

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

  @override
  Future<void> configure({
    required bool hideToTrayOnClose,
    String? tooltip,
  }) async {
    configureHistory.add(hideToTrayOnClose);
  }

  @override
  Future<void> showMainWindow() async {
    showMainWindowCalls++;
    mainWindowVisible = true;
    onEvent?.call('showMainWindow');
  }

  @override
  Future<void> hideMainWindow() async {
    hideMainWindowCalls++;
    mainWindowVisible = false;
    onEvent?.call('hideMainWindow');
  }

  @override
  Future<bool> isMainWindowVisible() async => mainWindowVisible;

  @override
  Future<void> confirmExit() async {
    confirmExitCalls++;
    onEvent?.call('confirmExit');
  }

  @override
  Future<void> updatePlaybackState(DesktopPlaybackSnapshot snapshot) async {}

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
    final hwnd = nextPipHwnd;
    if (hwnd != null && hwnd > 0) {
      pipVisible = true;
      onEvent?.call('showPip:$hwnd');
      return hwnd;
    }
    return null;
  }

  @override
  Future<void> hidePip() async {
    hidePipCalls++;
    pipVisible = false;
    onEvent?.call('hidePip');
  }

  @override
  void dispose() {
    onCloseRequested = null;
    onExitRequested = null;
    onMainWindowActivated = null;
    onPipAction = null;
  }
}
