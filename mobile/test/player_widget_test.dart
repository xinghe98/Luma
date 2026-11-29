import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/fixtures/media_fixtures.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/features/player/player_controller.dart';
import 'package:luma/features/player/player_device_controls.dart';
import 'package:luma/features/player/player_interaction_controller.dart';
import 'package:luma/features/player/player_selection_controller.dart';
import 'package:luma/features/player/widgets/player_control_button.dart';
import 'package:luma/features/player/widgets/player_controls.dart';
import 'package:luma/features/player/widgets/player_ended_overlay.dart';
import 'package:luma/features/player/widgets/player_feedback_hud.dart';
import 'package:luma/features/player/widgets/player_gesture_layer.dart';
import 'package:luma/features/player/widgets/player_scene.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  testWidgets('right-side double tap seeks and shows Chinese feedback', (
    tester,
  ) async {
    final harness = _WidgetHarness.create();
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                PlayerGestureLayer(interaction: harness.interaction),
                PlayerFeedbackHud(interaction: harness.interaction),
              ],
            ),
          ),
        ),
      );

      final rect = tester.getRect(find.byType(PlayerGestureLayer));
      final point = Offset(rect.right - 80, rect.center.dy);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(point);
      await tester.pump();

      expect(find.text('快进 10 秒'), findsOneWidget);
      expect(harness.interaction.hudKind, PlayerHudKind.forward);
      await tester.pump(const Duration(milliseconds: 800));
    } finally {
      harness.dispose();
    }
  });

  testWidgets('locked controls expose a clear 48dp circular unlock button', (
    tester,
  ) async {
    final harness = _WidgetHarness.create();
    try {
      harness.player.setLocked(true);

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark(),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: harness.player,
              builder: (context, _) => PlayerControls(
                controller: harness.player,
                onBack: () {},
                onRotate: () {},
              ),
            ),
          ),
        ),
      );

      final unlock = find.byKey(const ValueKey('player-unlock-button'));
      expect(unlock, findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      expect(find.byTooltip('已锁定，点击解锁'), findsOneWidget);
      expect(find.bySemanticsLabel('已锁定，点击解锁'), findsOneWidget);

      final unlockRect = tester.getRect(unlock);
      expect(unlockRect.width, greaterThanOrEqualTo(48));
      expect(unlockRect.height, greaterThanOrEqualTo(48));
      expect(unlockRect.left, lessThan(80));

      await tester.tap(unlock);
      await tester.pump();
      expect(harness.player.locked, isFalse);
      expect(find.byTooltip('旋转屏幕'), findsOneWidget);
    } finally {
      harness.dispose();
    }
  });

  testWidgets('locked circular button unlocks via keyboard focus and Enter', (
    tester,
  ) async {
    final harness = _WidgetHarness.create();
    try {
      harness.player.setLocked(true);

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: harness.player,
              builder: (context, _) => PlayerControls(
                controller: harness.player,
                onBack: () {},
                onRotate: () {},
              ),
            ),
          ),
        ),
      );

      final unlock = find.byKey(const ValueKey('player-unlock-button'));
      final focus = Focus.of(
        tester.element(
          find.descendant(of: unlock, matching: find.byIcon(Icons.lock_rounded)),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(harness.player.locked, isFalse);
    } finally {
      harness.dispose();
    }
  });

  for (final spec in [
    (size: const Size(390, 844), desktop: false, label: 'phone-portrait'),
    (size: const Size(844, 390), desktop: false, label: 'phone-landscape'),
    (size: const Size(1280, 800), desktop: true, label: 'desktop'),
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
        'player chrome renders hierarchy, semantic resolution, and text pills '
        '(${spec.label}, dark=$dark)',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = spec.size;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final harness = _WidgetHarness.create(resolution: '3840x2160');
          final selection = _MinimalSelection();
          try {
            await tester.pumpWidget(
              MaterialApp(
                theme: dark ? LumaTheme.dark() : LumaTheme.light(),
                home: Scaffold(
                  body: PlayerControls(
                    controller: harness.player,
                    selection: selection,
                    onBack: () {},
                    onMinimize: () {},
                    onRotate: spec.desktop ? null : () {},
                    isDesktop: spec.desktop,
                    onToggleFullScreen: spec.desktop ? () {} : null,
                  ),
                ),
              ),
            );

            // 顶栏使用语义分辨率胶囊，不展示原始 3840x2160 像素串。
            final badge = find.byKey(const ValueKey('player-resolution-badge'));
            expect(badge, findsOneWidget);
            expect(
              find.descendant(of: badge, matching: find.text('4K')),
              findsOneWidget,
            );
            expect(find.textContaining('3840x2160'), findsNothing);

            // 中央控制群：72dp 居中播放键 + 左右 56dp 快退/快进键 + 充裕间距。
            final rewind = tester.getRect(find.byTooltip('快退 10 秒'));
            final play = tester.getRect(find.byTooltip('播放'));
            final forward = tester.getRect(find.byTooltip('快进 10 秒'));
            expect(play.width, 72);
            expect(play.height, 72);
            expect(rewind.width, 56);
            expect(rewind.height, 56);
            expect(forward.width, 56);
            expect(forward.height, 56);
            expect(play.left - rewind.right, closeTo(LumaSpacing.xl, 0.5));
            expect(forward.left - play.right, closeTo(LumaSpacing.xl, 0.5));

            // 底部工具栏使用中文文字胶囊且热区不小于 48dp，不含裸 Material 按钮。
            expect(find.byType(IconButton), findsNothing);
            expect(find.byType(FilledButton), findsNothing);
            expect(find.byType(OutlinedButton), findsNothing);
            expect(find.byType(TextButton), findsNothing);
            expect(find.byType(PlayerPillButton), findsWidgets);
            for (final tooltip in ['返回', '小窗播放', '选集', '清晰度', '播放速度']) {
              final rect = tester.getRect(find.byTooltip(tooltip));
              expect(rect.height, greaterThanOrEqualTo(48));
              expect(rect.width, greaterThanOrEqualTo(48));
              expect(rect.right, lessThanOrEqualTo(spec.size.width));
            }
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('player-episodes-button')),
                matching: find.text('选集'),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('player-quality-button')),
                matching: find.text('4K'),
              ),
              findsOneWidget,
            );
            expect(find.text('1.0×'), findsOneWidget);
            expect(tester.takeException(), isNull);
          } finally {
            selection.dispose();
            harness.dispose();
          }
        },
      );
    }
  }

  testWidgets('center controls scale down safely on 320px narrow portrait', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final harness = _WidgetHarness.create(resolution: '');
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark(),
          home: Scaffold(
            body: PlayerControls(
              controller: harness.player,
              onBack: () {},
              onRotate: () {},
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('player-resolution-badge')), findsNothing);
      final play = tester.getRect(find.byTooltip('播放'));
      final rewind = tester.getRect(find.byTooltip('快退 10 秒'));
      final forward = tester.getRect(find.byTooltip('快进 10 秒'));
      expect(play.width, 64);
      expect(rewind.width, 50);
      expect(forward.right, lessThanOrEqualTo(320));
      expect(rewind.left, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull);
    } finally {
      harness.dispose();
    }
  });

  for (final dark in [false, true]) {
    testWidgets(
      'ended overlay renders dark-viewer LumaButtons with next-episode action '
      '(dark=$dark)',
      (tester) async {
        final harness = _WidgetHarness.create();
        var nextCalls = 0;
        var exitCalls = 0;
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? LumaTheme.dark() : LumaTheme.light(),
              home: Scaffold(
                backgroundColor: LumaColors.playerInk,
                body: PlayerEndedOverlay(
                  controller: harness.player,
                  onNextEpisode: () => nextCalls++,
                  onExit: () => exitCalls++,
                ),
              ),
            ),
          );

          expect(find.text('已播放完毕'), findsOneWidget);
          expect(find.byType(FilledButton), findsNothing);
          expect(find.byType(OutlinedButton), findsNothing);
          expect(find.byType(LumaButton), findsNWidgets(3));
          expect(find.text('下一集'), findsOneWidget);
          expect(find.text('重播'), findsOneWidget);
          expect(find.text('返回'), findsOneWidget);

          // 即便外层是浅色主题，结束层按钮仍落在深色观影主题（亮琥珀主钮 + 深石墨次钮）。
          final nextSurface = tester
              .widget<AnimatedContainer>(
                find.descendant(
                  of: find.widgetWithText(LumaButton, '下一集'),
                  matching: find.byType(AnimatedContainer),
                ),
              )
              .decoration! as BoxDecoration;
          expect(nextSurface.color, LumaColors.darkPrimaryCta);

          await tester.tap(find.text('下一集'));
          await tester.tap(find.text('返回'));
          await tester.pump();
          expect(nextCalls, 1);
          expect(exitCalls, 1);
        } finally {
          harness.dispose();
        }
      },
    );
  }

  testWidgets('playback errors are announced and can retry in place', (
    tester,
  ) async {
    final harness = _WidgetHarness.create(status: 'processing');
    try {
      harness.player.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: PlayerScene(
              controller: harness.player,
              interaction: harness.interaction,
              onBack: () {},
              onMinimize: () {},
              onRotate: null,
            ),
          ),
        ),
      );

      expect(find.text('重试播放'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('媒体尚未就绪')), findsOneWidget);
      await tester.tap(find.text('重试播放'));
      await tester.pump();
      expect(find.text('重试播放'), findsOneWidget);
    } finally {
      harness.dispose();
    }
  });

  testWidgets('buffering overlay shows Chinese status text', (tester) async {
    final harness = _WidgetHarness.create();
    try {
      harness.player.debugSetBuffering(true);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: PlayerScene(
              controller: harness.player,
              interaction: harness.interaction,
              onBack: () {},
              onMinimize: () {},
              onRotate: null,
            ),
          ),
        ),
      );

      expect(find.text('正在缓冲'), findsOneWidget);
      expect(find.text('重试播放'), findsNothing);
    } finally {
      harness.dispose();
    }
  });

  testWidgets('buffering timeout upgrades to retryable error', (tester) async {
    final harness = _WidgetHarness.create(
      bufferingTimeout: const Duration(milliseconds: 20),
    );
    try {
      harness.player.debugSetBuffering(true);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: PlayerScene(
              controller: harness.player,
              interaction: harness.interaction,
              onBack: () {},
              onMinimize: () {},
              onRotate: null,
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 30));
      expect(find.text('播放缓冲超时，请稍后重试'), findsOneWidget);
      expect(find.text('重试播放'), findsOneWidget);
    } finally {
      harness.dispose();
    }
  });

  testWidgets('desktop player exposes volume and keyboard controls', (
    tester,
  ) async {
    final harness = _WidgetHarness.create();
    var fullscreenToggles = 0;
    var escapeCalls = 0;
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: PlayerScene(
              controller: harness.player,
              interaction: harness.interaction,
              onBack: () {},
              onMinimize: () {},
              onRotate: null,
              isDesktop: true,
              onToggleFullScreen: () => fullscreenToggles++,
              onEscape: () => escapeCalls++,
            ),
          ),
        ),
      );

      expect(find.byTooltip('静音'), findsOneWidget);
      expect(find.byTooltip('进入全屏'), findsOneWidget);
      expect(find.byTooltip('锁定控制'), findsNothing);
      expect(find.byTooltip('旋转屏幕'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(harness.player.muted, isTrue);
      expect(harness.player.volume, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(fullscreenToggles, 1);
      expect(escapeCalls, 1);
    } finally {
      harness.dispose();
    }
  });
  test('NativePlayer policy keeps short startup and rebuffer reserve', () {
    expect(
      PlayerController.nativeBufferingProperties,
      allOf([
        containsPair('demuxer-readahead-secs', '2'),
        containsPair('cache-pause-initial', 'no'),
        containsPair('cache-pause', 'yes'),
        containsPair('cache-pause-wait', '3'),
      ]),
    );
  });

  testWidgets(
    'initialization timeout shows retry copy and cannot notify later',
    (tester) async {
      final harness = _WidgetHarness.create(
        initializationTimeout: const Duration(milliseconds: 20),
      );
      var notifications = 0;
      harness.player.addListener(() => notifications++);
      try {
        harness.player.debugBeginInitialization();
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: PlayerScene(
                controller: harness.player,
                interaction: harness.interaction,
                onBack: () {},
                onMinimize: () {},
                onRotate: null,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 25));
        expect(find.text('视频准备时间过长，请重试'), findsOneWidget);
        expect(find.text('重试播放'), findsOneWidget);
        final notifiedBeforeDispose = notifications;
        harness.player.dispose();
        await tester.pump(const Duration(milliseconds: 100));
        expect(notifications, notifiedBeforeDispose);
      } finally {
        harness.dispose();
      }
    },
  );

  testWidgets('initialization does not arm the rebuffer watchdog', (
    tester,
  ) async {
    final harness = _WidgetHarness.create(
      initializationTimeout: const Duration(seconds: 1),
      bufferingTimeout: const Duration(milliseconds: 20),
    );
    try {
      harness.player.debugBeginInitialization();
      harness.player.debugSetBuffering(true);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: PlayerScene(
              controller: harness.player,
              interaction: harness.interaction,
              onBack: () {},
              onMinimize: () {},
              onRotate: null,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.text('播放缓冲超时，请稍后重试'), findsNothing);
      expect(find.text('视频准备时间过长，请重试'), findsNothing);
      expect(find.text('正在缓冲'), findsOneWidget);
    } finally {
      harness.dispose();
    }
  });
}

class _WidgetHarness {
  const _WidgetHarness(this.media, this.player, this.interaction);

  final MediaController media;
  final PlayerController player;
  final PlayerInteractionController interaction;

  static _WidgetHarness create({
    String? status,
    String? resolution,
    Duration bufferingTimeout = const Duration(seconds: 45),
    Duration initializationTimeout = const Duration(seconds: 20),
  }) {
    final media = MediaController(MockMediaRepository());
    final baseItem = buildMediaFixtures().first;
    var item = status == null ? baseItem : baseItem.copyWith(status: status);
    if (resolution != null) {
      item = item.copyWith(resolution: resolution);
    }
    final player = PlayerController(
      item: item,
      media: media,
      bufferingTimeout: bufferingTimeout,
      initializationTimeout: initializationTimeout,
    );
    final interaction = PlayerInteractionController(
      player: player,
      deviceControls: _NoopDeviceControls(),
    );
    return _WidgetHarness(media, player, interaction);
  }

  void dispose() {
    interaction.dispose();
    player.dispose();
    media.dispose();
  }
}

class _MinimalSelection extends ChangeNotifier
    implements PlayerSelectionController {
  @override
  bool get showEpisodes => true;
  @override
  bool get loading => false;
  @override
  bool get switching => false;
  @override
  String? get error => null;
  @override
  String? get selectedEpisodeMediaId => 'e-1';
  @override
  String get selectedQualityMediaId => 'q-1';
  @override
  List<PlayerMediaChoice> get episodes => const [
    PlayerMediaChoice(mediaId: 'e-1', label: '第 1 集', season: 1, episode: 1),
    PlayerMediaChoice(mediaId: 'e-2', label: '第 2 集', season: 1, episode: 2),
  ];
  @override
  List<PlayerMediaChoice> get qualities => const [
    PlayerMediaChoice(mediaId: 'q-1', label: '4K'),
    PlayerMediaChoice(mediaId: 'q-2', label: '1080p'),
  ];
  @override
  Future<void> refresh() async {}
  @override
  Future<bool> selectEpisode(String mediaId) async => true;
  @override
  Future<bool> selectQuality(String mediaId) async => true;
}

class _NoopDeviceControls implements PlayerDeviceControls {
  @override
  Future<PlayerDeviceState> readState() async => const PlayerDeviceState(
    volume: 0.5,
    brightness: 0.5,
    volumeAvailable: true,
    brightnessAvailable: true,
  );

  @override
  Future<void> restoreBrightness() async {}

  @override
  Future<bool> setBrightness(double value) async => true;

  @override
  Future<bool> setVolume(double value) async => true;
}
