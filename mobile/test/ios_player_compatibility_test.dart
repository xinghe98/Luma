// 覆盖播放器在 iOS 真机（iPhone 与 iPad）上的核心兼容契约：
// 1. PlayerVideoSurface 退后台暂停渲染策略与 keepAwake 透传；
// 2. PlayerScene 移动端常亮防锁屏与桌面/小窗关闭常亮；
// 3. PlayerPage 浅色状态栏覆盖与后台暂停（inactive 仅持久化不中断播放）；
// 4. PlayerSessionController 小窗退后台策略与无参向后兼容；
// 5. PlayerSystemUiSession 在 iPhone 与 iPad 上的桌面判定与系统 UI 安全兜底。
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/api/api_session.dart';
import 'package:luma/data/fixtures/media_fixtures.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/features/player/player_controller.dart';
import 'package:luma/features/player/player_device_controls.dart';
import 'package:luma/features/player/player_interaction_controller.dart';
import 'package:luma/features/player/player_page.dart';
import 'package:luma/features/player/player_session_controller.dart';
import 'package:luma/features/player/player_system_ui.dart';
import 'package:luma/features/player/widgets/mini_player_overlay.dart';
import 'package:luma/features/player/widgets/player_scene.dart';
import 'package:luma/features/player/widgets/player_video_surface.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

void main() {
  group('PlayerVideoSurface 后台暂停与常亮透传', () {
    for (final spec in [
      (platform: TargetPlatform.iOS, expectedDefault: true, label: 'iOS'),
      (
        platform: TargetPlatform.android,
        expectedDefault: false,
        label: 'Android',
      ),
      (
        platform: TargetPlatform.windows,
        expectedDefault: false,
        label: 'Windows',
      ),
    ]) {
      testWidgets('${spec.label} 平台正确解析后台暂停默认值、显式覆盖与 keepAwake', (
        tester,
      ) async {
        final harness = _VideoSurfaceHarness.create();
        debugDefaultTargetPlatformOverride = spec.platform;
        try {
          await harness.start(tester);
          await tester.pumpWidget(
            MaterialApp(
              theme: LumaTheme.dark(),
              home: Scaffold(
                body: PlayerVideoSurface(
                  controller: harness.player,
                  keepAwake: true,
                ),
              ),
            ),
          );
          await tester.pump();

          final defaultSurface = tester.widget<PlayerVideoSurface>(
            find.byType(PlayerVideoSurface),
          );
          final defaultVideo = tester.widget<Video>(find.byType(Video));
          expect(
            defaultSurface.effectivePauseUponEnteringBackground,
            spec.expectedDefault,
          );
          expect(
            defaultVideo.pauseUponEnteringBackgroundMode,
            spec.expectedDefault,
          );
          expect(defaultVideo.wakelock, isTrue);

          // 显式传值必须覆盖平台默认策略。
          await tester.pumpWidget(
            MaterialApp(
              theme: LumaTheme.dark(),
              home: Scaffold(
                body: PlayerVideoSurface(
                  controller: harness.player,
                  keepAwake: false,
                  pauseUponEnteringBackground: !spec.expectedDefault,
                ),
              ),
            ),
          );
          await tester.pump();

          final overriddenSurface = tester.widget<PlayerVideoSurface>(
            find.byType(PlayerVideoSurface),
          );
          final overriddenVideo = tester.widget<Video>(find.byType(Video));
          expect(
            overriddenSurface.effectivePauseUponEnteringBackground,
            !spec.expectedDefault,
          );
          expect(
            overriddenVideo.pauseUponEnteringBackgroundMode,
            !spec.expectedDefault,
          );
          expect(overriddenVideo.wakelock, isFalse);

          await tester.pumpWidget(const SizedBox.shrink());
        } finally {
          debugDefaultTargetPlatformOverride = null;
          harness.dispose();
        }
      });
    }

    testWidgets('iOS 下 Video 在 AppLifecycleState.paused 时自动暂停底层播放器', (
      tester,
    ) async {
      final harness = _VideoSurfaceHarness.create();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await harness.start(tester);
        await tester.pumpWidget(
          MaterialApp(
            theme: LumaTheme.dark(),
            home: Scaffold(
              body: PlayerVideoSurface(controller: harness.player),
            ),
          ),
        );
        await tester.pump();
        expect(harness.fake.state.playing, isTrue);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(harness.fake.state.playing, isFalse);
        expect(harness.fake.commands, contains('pause'));

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        debugDefaultTargetPlatformOverride = null;
        harness.dispose();
      }
    });
  });

  group('PlayerScene 移动端常亮与跨端布局', () {
    for (final spec in [
      (
        size: const Size(390, 844),
        isDesktop: false,
        platform: TargetPlatform.iOS,
        label: 'iPhone 390x844',
      ),
      (
        size: const Size(1024, 768),
        isDesktop: false,
        platform: TargetPlatform.iOS,
        label: 'iPad 1024x768',
      ),
      (
        size: const Size(1280, 800),
        isDesktop: true,
        platform: TargetPlatform.windows,
        label: '桌面 1280x800',
      ),
    ]) {
      for (final dark in [false, true]) {
        testWidgets(
          '${spec.label} (dark=$dark) 传递 keepAwake=${!spec.isDesktop} 且布局与交互正常',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = spec.size;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final harness = _VideoSurfaceHarness.create();
            debugDefaultTargetPlatformOverride = spec.platform;
            try {
              await harness.start(tester);
              await tester.pumpWidget(
                MaterialApp(
                  theme: dark ? LumaTheme.dark() : LumaTheme.light(),
                  home: Scaffold(
                    body: PlayerScene(
                      controller: harness.player,
                      interaction: harness.interaction,
                      onBack: () {},
                      onMinimize: () {},
                      onRotate: spec.isDesktop ? null : () {},
                      isDesktop: spec.isDesktop,
                      onToggleFullScreen: spec.isDesktop ? () {} : null,
                    ),
                  ),
                ),
              );
              await tester.pump();

              final surface = tester.widget<PlayerVideoSurface>(
                find.byType(PlayerVideoSurface),
              );
              final video = tester.widget<Video>(find.byType(Video));
              expect(surface.keepAwake, !spec.isDesktop);
              expect(video.wakelock, !spec.isDesktop);
              expect(video.pauseUponEnteringBackgroundMode, !spec.isDesktop);

              // 验证核心控制热区不小于 48dp 且未越界。
              final pauseFinder = find.byTooltip('暂停');
              expect(pauseFinder, findsOneWidget);
              final pauseRect = tester.getRect(pauseFinder);
              expect(pauseRect.width, greaterThanOrEqualTo(48));
              expect(pauseRect.height, greaterThanOrEqualTo(48));
              expect(pauseRect.right, lessThanOrEqualTo(spec.size.width));
              expect(pauseRect.bottom, lessThanOrEqualTo(spec.size.height));

              // 验证触控点击与键盘空格两条交互路径。
              await tester.tap(pauseFinder);
              await tester.pump();
              expect(harness.player.playing, isFalse);

              await tester.sendKeyEvent(LogicalKeyboardKey.space);
              await tester.pump();
              expect(harness.player.playing, isTrue);

              expect(tester.takeException(), isNull);
              await tester.pumpWidget(const SizedBox.shrink());
            } finally {
              debugDefaultTargetPlatformOverride = null;
              harness.dispose();
            }
          },
        );
      }
    }
  });

  group('PlayerPage iOS 状态栏浅色覆盖与退后台行为', () {
    for (final spec in [
      (size: const Size(390, 844), label: 'iPhone 390x844'),
      (size: const Size(1024, 768), label: 'iPad 1024x768'),
    ]) {
      for (final dark in [false, true]) {
        testWidgets(
          '${spec.label} (dark=$dark) 使用浅色状态栏且仅在 paused/detached 暂停播放',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = spec.size;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            _installNoopPlatformChannel(tester);

            final repository = _CountingMediaRepository();
            final dependencies = AppDependencies(
              mediaRepository: repository,
              connectionService: MockConnectionService(),
            );
            final item = buildMediaFixtures().firstWhere(
              (entry) => entry.type == MediaType.video,
            );

            debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
            try {
              await tester.pumpWidget(
                AppScope(
                  dependencies: dependencies,
                  child: MaterialApp(
                    theme: dark ? LumaTheme.dark() : LumaTheme.light(),
                    home: PlayerPage(mediaId: item.id, initialItem: item),
                  ),
                ),
              );
              await tester.pump();

              final region = tester
                  .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
                    find
                        .descendant(
                          of: find.byType(PlayerPage),
                          matching: find.byType(
                            AnnotatedRegion<SystemUiOverlayStyle>,
                          ),
                        )
                        .first,
                  );
              expect(region.value, SystemUiOverlayStyle.light);

              final surface = tester.widget<PlayerVideoSurface>(
                find.byType(PlayerVideoSurface),
              );
              expect(surface.keepAwake, isTrue);
              expect(surface.effectivePauseUponEnteringBackground, isTrue);

              final player = dependencies.playerSession.player!;
              player.togglePlay();
              await tester.pump();
              expect(player.playing, isTrue);
              final savesBeforeLifecycle = repository.progressUpdates;

              // 下拉控制中心/通知中心触发 inactive：仅持久化进度，不打断播放。
              tester.binding.handleAppLifecycleStateChanged(
                AppLifecycleState.inactive,
              );
              await tester.pump();
              expect(player.playing, isTrue);
              expect(repository.progressUpdates, savesBeforeLifecycle + 1);

              // 真正进入后台触发 paused：暂停播放并由 pause 内部保存进度，不重复写入。
              tester.binding.handleAppLifecycleStateChanged(
                AppLifecycleState.paused,
              );
              await tester.pump();
              expect(player.playing, isFalse);
              expect(repository.progressUpdates, savesBeforeLifecycle + 2);

              // 重复收到后台事件保持幂等，不重复保存进度。
              tester.binding.handleAppLifecycleStateChanged(
                AppLifecycleState.paused,
              );
              await tester.pump();
              expect(player.playing, isFalse);
              expect(repository.progressUpdates, savesBeforeLifecycle + 2);

              // 回到前台主动恢复播放后，detached 同样暂停播放。
              tester.binding.handleAppLifecycleStateChanged(
                AppLifecycleState.resumed,
              );
              await tester.pump();
              player.togglePlay();
              await tester.pump();
              expect(player.playing, isTrue);

              tester.binding.handleAppLifecycleStateChanged(
                AppLifecycleState.detached,
              );
              await tester.pump();
              expect(player.playing, isFalse);

              expect(tester.takeException(), isNull);
              // 先恢复前台生命周期，让框架正常绘制并卸载 PlayerPage，随后清完退出延时。
              tester.binding.handleAppLifecycleStateChanged(
                AppLifecycleState.resumed,
              );
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
            } finally {
              tester.binding.handleAppLifecycleStateChanged(
                AppLifecycleState.resumed,
              );
              debugDefaultTargetPlatformOverride = null;
              dependencies.dispose();
            }
          },
        );
      }
    }

    testWidgets('深链加载态与错误态同样包裹 SystemUiOverlayStyle.light', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _installNoopPlatformChannel(tester);

      final detailGate = Completer<MediaItem>();
      final repository = _PendingDetailRepository(detailGate);
      final dependencies = AppDependencies(
        mediaRepository: repository,
        connectionService: MockConnectionService(),
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(
              theme: LumaTheme.light(),
              home: const PlayerPage(mediaId: 'missing-video-id'),
            ),
          ),
        );
        await tester.pump();

        final loadingRegion = tester
            .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
              find
                  .descendant(
                    of: find.byType(PlayerPage),
                    matching: find.byType(
                      AnnotatedRegion<SystemUiOverlayStyle>,
                    ),
                  )
                  .first,
            );
        expect(loadingRegion.value, SystemUiOverlayStyle.light);
        expect(
          tester.widget<AppBar>(find.byType(AppBar)).systemOverlayStyle,
          SystemUiOverlayStyle.light,
        );

        detailGate.completeError(Exception('媒体不存在'));
        await tester.pump();
        await tester.pump();

        expect(find.text('重试'), findsOneWidget);
        final errorRegion = tester
            .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
              find
                  .descendant(
                    of: find.byType(PlayerPage),
                    matching: find.byType(
                      AnnotatedRegion<SystemUiOverlayStyle>,
                    ),
                  )
                  .first,
            );
        expect(errorRegion.value, SystemUiOverlayStyle.light);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        dependencies.dispose();
      }
    });

    testWidgets('Android 下 PlayerPage 收到 paused 保持原行为（仅持久化不暂停）', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _installNoopPlatformChannel(tester);

      final repository = _CountingMediaRepository();
      final dependencies = AppDependencies(
        mediaRepository: repository,
        connectionService: MockConnectionService(),
      );
      final item = buildMediaFixtures().firstWhere(
        (entry) => entry.type == MediaType.video,
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(
              theme: LumaTheme.dark(),
              home: PlayerPage(mediaId: item.id, initialItem: item),
            ),
          ),
        );
        await tester.pump();

        final player = dependencies.playerSession.player!;
        player.togglePlay();
        await tester.pump();
        final savesBefore = repository.progressUpdates;

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(player.playing, isTrue);
        expect(repository.progressUpdates, savesBefore + 1);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      } finally {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        debugDefaultTargetPlatformOverride = null;
        dependencies.dispose();
      }
    });
  });

  group('PlayerSessionController 悬浮小窗退后台策略', () {
    test('iOS 小窗模式在 paused/detached 暂停播放，inactive 与无参调用仅持久化', () async {
      final repository = _CountingMediaRepository();
      final media = MediaController(repository);
      late _FakePlatformPlayer fake;
      final apiSession = ApiSession();
      final session = PlayerSessionController(
        media: media,
        apiSession: apiSession,
        debugPlayerFactory: (item, {startFromBeginning = false}) =>
            PlayerController(
              item: item,
              media: media,
              apiSession: apiSession,
              startFromBeginning: startFromBeginning,
              debugPlatformPlayerFactory: (configuration) =>
                  fake = _FakePlatformPlayer(configuration: configuration),
              debugVideoControllerFactory: (_) => null,
            ),
      );
      final item = buildMediaFixtures()
          .firstWhere((entry) => entry.type == MediaType.video)
          .copyWith(streamUrl: 'http://127.0.0.1:19881/api/v1/media/v/stream');
      media.remember(item, notify: false);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        session.start(item);
        await pumpEventQueue();
        session.minimize();
        expect(session.minimized, isTrue);
        expect(session.player!.playing, isTrue);
        expect(fake.state.playing, isTrue);

        // inactive 不打断播放，仅保存进度。
        await session.onAppBackgrounded(state: AppLifecycleState.inactive);
        expect(session.player!.playing, isTrue);
        expect(fake.state.playing, isTrue);
        expect(repository.progressUpdates, 1);

        // paused 触发 iOS 后台暂停并保存进度。
        await session.onAppBackgrounded(state: AppLifecycleState.paused);
        await pumpEventQueue();
        expect(session.player!.playing, isFalse);
        expect(fake.state.playing, isFalse);
        expect(fake.commands, contains('pause'));
        expect(repository.progressUpdates, 2);

        // 无参调用保持向后兼容（仅持久化，不抛异常）。
        await session.onAppBackgrounded();
        expect(repository.progressUpdates, 3);

        // 恢复播放后，detached 同样暂停播放。
        session.player!.togglePlay();
        await pumpEventQueue();
        expect(session.player!.playing, isTrue);
        expect(fake.state.playing, isTrue);

        await session.onAppBackgrounded(state: AppLifecycleState.detached);
        await pumpEventQueue();
        expect(session.player!.playing, isFalse);
        expect(fake.state.playing, isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        session.dispose();
        media.dispose();
      }
    });

    test('Android 小窗模式收到 paused 保持原仅持久化行为，不暂停播放', () async {
      final repository = _CountingMediaRepository();
      final media = MediaController(repository);
      late _FakePlatformPlayer fake;
      final apiSession = ApiSession();
      final session = PlayerSessionController(
        media: media,
        apiSession: apiSession,
        debugPlayerFactory: (item, {startFromBeginning = false}) =>
            PlayerController(
              item: item,
              media: media,
              apiSession: apiSession,
              startFromBeginning: startFromBeginning,
              debugPlatformPlayerFactory: (configuration) =>
                  fake = _FakePlatformPlayer(configuration: configuration),
              debugVideoControllerFactory: (_) => null,
            ),
      );
      final item = buildMediaFixtures()
          .firstWhere((entry) => entry.type == MediaType.video)
          .copyWith(streamUrl: 'http://127.0.0.1:19882/api/v1/media/v/stream');
      media.remember(item, notify: false);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        session.start(item);
        await pumpEventQueue();
        session.minimize();
        expect(session.player!.playing, isTrue);

        await session.onAppBackgrounded(state: AppLifecycleState.paused);
        await pumpEventQueue();
        expect(session.player!.playing, isTrue);
        expect(fake.state.playing, isTrue);
        expect(fake.commands, isNot(contains('pause')));
        expect(repository.progressUpdates, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        session.dispose();
        media.dispose();
      }
    });

    testWidgets('iOS 悬浮小窗不启用屏幕常亮，但启用退后台暂停渲染', (tester) async {
      final media = MediaController(MockMediaRepository());
      final session = PlayerSessionController(
        media: media,
        apiSession: ApiSession(),
      );
      final item = buildMediaFixtures().firstWhere(
        (entry) => entry.type == MediaType.video,
      );
      session
        ..start(item)
        ..minimize();

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: LumaTheme.dark(),
            home: Scaffold(
              body: Stack(
                children: [
                  MiniPlayerOverlay(session: session, onExpand: (_) {}),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final surface = tester.widget<PlayerVideoSurface>(
          find.byType(PlayerVideoSurface),
        );
        expect(surface.keepAwake, isFalse);
        expect(surface.effectivePauseUponEnteringBackground, isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        debugDefaultTargetPlatformOverride = null;
        session.dispose();
        media.dispose();
      }
    });
  });

  group('PlayerSystemUiSession iOS 手机与 iPad 安全性', () {
    testWidgets('iPhone 启用方向锁与旋转，iPad 跳过方向锁以兼容分屏多任务', (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final iphoneSession = PlayerSystemUiSession();
        expect(iphoneSession.isDesktop, isFalse);
        await iphoneSession.enter(
          portraitVideo: false,
          entryOrientation: Orientation.portrait,
          shortestSide: 390,
        );
        expect(iphoneSession.canRotate, isTrue);
        await iphoneSession.rotate();
        final iphoneExit = iphoneSession.exit();
        await tester.pump(const Duration(milliseconds: 350));
        await iphoneExit;

        expect(
          calls.where(
            (call) => call.method == 'SystemChrome.setPreferredOrientations',
          ),
          isNotEmpty,
        );

        calls.clear();
        final ipadSession = PlayerSystemUiSession();
        expect(ipadSession.isDesktop, isFalse);
        await ipadSession.enter(
          portraitVideo: false,
          entryOrientation: Orientation.landscape,
          shortestSide: 768,
        );
        expect(ipadSession.canRotate, isFalse);
        await ipadSession.rotate();
        await ipadSession.exit();

        expect(
          calls.where(
            (call) => call.method == 'SystemChrome.setPreferredOrientations',
          ),
          isEmpty,
        );
        expect(
          calls
              .where(
                (call) => call.method == 'SystemChrome.setEnabledSystemUIMode',
              )
              .map((call) => call.arguments.toString()),
          containsAllInOrder([
            contains('immersiveSticky'),
            contains('edgeToEdge'),
          ]),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

void _installNoopPlatformChannel(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (_) async => null,
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

class _VideoSurfaceHarness {
  _VideoSurfaceHarness._(
    this.media,
    this.player,
    this.interaction,
    this.fakes,
    this.videoControllers,
  );

  final MediaController media;
  final PlayerController player;
  final PlayerInteractionController interaction;
  final List<_FakePlatformPlayer> fakes;
  final List<_FakeVideoController> videoControllers;

  _FakePlatformPlayer get fake => fakes.last;

  static _VideoSurfaceHarness create() {
    final media = MediaController(MockMediaRepository());
    final item = buildMediaFixtures()
        .firstWhere((entry) => entry.type == MediaType.video)
        .copyWith(streamUrl: 'http://127.0.0.1:19880/api/v1/media/v/stream');
    media.remember(item, notify: false);
    final fakes = <_FakePlatformPlayer>[];
    final videoControllers = <_FakeVideoController>[];
    final player = PlayerController(
      item: item,
      media: media,
      apiSession: ApiSession(),
      debugPlatformPlayerFactory: (configuration) {
        final fake = _FakePlatformPlayer(configuration: configuration);
        fakes.add(fake);
        return fake;
      },
      debugVideoControllerFactory: (nativePlayer) {
        final controller = _FakeVideoController(nativePlayer);
        videoControllers.add(controller);
        return controller;
      },
    );
    final interaction = PlayerInteractionController(
      player: player,
      deviceControls: _NoopDeviceControls(),
    );
    return _VideoSurfaceHarness._(
      media,
      player,
      interaction,
      fakes,
      videoControllers,
    );
  }

  Future<void> start(WidgetTester tester) async {
    player.start();
    await tester.pump();
    await tester.pump();
    expect(player.initialized, isTrue);
    expect(player.videoController, isNotNull);
  }

  void dispose() {
    interaction.dispose();
    player.dispose();
    media.dispose();
    for (final controller in videoControllers) {
      controller.dispose();
    }
  }
}

class _CountingMediaRepository extends MockMediaRepository {
  var progressUpdates = 0;

  @override
  Future<MediaItem> updateProgress(String id, int positionMs) async {
    progressUpdates++;
    return super.updateProgress(id, positionMs);
  }
}

class _PendingDetailRepository extends MockMediaRepository {
  _PendingDetailRepository(this.gate);

  final Completer<MediaItem> gate;

  @override
  Future<MediaItem> loadDetail(String id) => gate.future;
}

class _NoopDeviceControls implements PlayerDeviceControls {
  @override
  Future<PlayerDeviceState> readState() async => const PlayerDeviceState(
    volume: 0.5,
    brightness: 0.5,
    volumeAvailable: false,
    brightnessAvailable: false,
  );

  @override
  Future<void> restoreBrightness() async {}

  @override
  Future<bool> setBrightness(double value) async => true;

  @override
  Future<bool> setVolume(double value) async => true;
}

/// 最小假视频控制器：允许 widget 测试挂载真实 Video 组件而不访问原生纹理。
class _FakeVideoController implements VideoController {
  _FakeVideoController(this.player);

  @override
  final Player player;

  @override
  final Completer<PlatformVideoController> platform =
      Completer<PlatformVideoController>();

  @override
  final ValueNotifier<PlatformVideoController?> notifier =
      ValueNotifier<PlatformVideoController?>(null);

  @override
  final ValueNotifier<int?> id = ValueNotifier<int?>(null);

  @override
  final ValueNotifier<Rect?> rect = ValueNotifier<Rect?>(null);

  @override
  Future<void> setSize({int? width, int? height}) async {}

  @override
  Future<void> get waitUntilFirstFrameRendered async {}

  void dispose() {
    notifier.dispose();
    id.dispose();
    rect.dispose();
  }
}

/// 假平台播放器：记录播放与暂停命令并同步更新原生状态流。
class _FakePlatformPlayer extends PlatformPlayer {
  _FakePlatformPlayer({required super.configuration});

  final List<String> commands = [];

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    commands.add('open');
    state = state.copyWith(duration: const Duration(minutes: 10));
    if (play) await this.play();
  }

  @override
  Future<void> play() async {
    commands.add('play');
    state = state.copyWith(playing: true);
    playingController.add(true);
  }

  @override
  Future<void> pause() async {
    commands.add('pause');
    state = state.copyWith(playing: false);
    playingController.add(false);
  }

  @override
  Future<void> seek(Duration duration) async {
    commands.add('seek');
    state = state.copyWith(position: duration);
    positionController.add(duration);
  }

  @override
  Future<void> setVolume(double volume) async {
    state = state.copyWith(volume: volume);
  }

  @override
  Future<void> setRate(double rate) async {
    state = state.copyWith(rate: rate);
  }
}
