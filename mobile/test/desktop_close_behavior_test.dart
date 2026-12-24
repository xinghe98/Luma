// 桌面窗口关闭行为偏好与设置页分段开关测试：覆盖 SecureDesktopPreferenceStore 读写及未知值兜底、
// SettingsController 恢复竞态与异常降级，以及 SettingsPage 在多视口×双主题下的布局限宽、点击与键盘激活。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_device_profile.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/settings_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/storage/desktop_preference_store.dart';
import 'package:luma/data/storage/secure_desktop_preference_store.dart';
import 'package:luma/features/settings/settings_page.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  group('SecureDesktopPreferenceStore', () {
    test('默认读取为空，按枚举 name 持久化与恢复两种桌面关闭行为', () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      const store = SecureDesktopPreferenceStore(storage);

      expect(await store.read(), isNull);

      await store.write(DesktopCloseBehavior.exitApp);
      expect(
        await storage.read(key: 'luma.desktop.close_behavior'),
        'exitApp',
      );
      expect(await store.read(), DesktopCloseBehavior.exitApp);

      await store.write(DesktopCloseBehavior.hideToTray);
      expect(
        await storage.read(key: 'luma.desktop.close_behavior'),
        'hideToTray',
      );
      expect(await store.read(), DesktopCloseBehavior.hideToTray);
    });

    test('安全存储中存在未知枚举字符串时安全返回 null', () async {
      FlutterSecureStorage.setMockInitialValues({
        'luma.desktop.close_behavior': 'minimize_legacy',
      });
      const store = SecureDesktopPreferenceStore(FlutterSecureStorage());

      expect(await store.read(), isNull);
    });
  });

  group('SettingsController 桌面关闭行为偏好', () {
    test('默认禁用桌面外壳支持且关闭行为默认为 hideToTray', () {
      final controller = SettingsController();
      addTearDown(controller.dispose);

      expect(controller.supportsDesktopShell, isFalse);
      expect(controller.closeBehavior, DesktopCloseBehavior.hideToTray);
    });

    test('支持持久化切换与重启后恢复，未写入值时保留初始偏好', () async {
      final store = _MemoryDesktopPreferenceStore();
      final first = SettingsController(
        desktopStore: store,
        supportsDesktopShell: true,
      );
      addTearDown(first.dispose);

      var notifications = 0;
      first.addListener(() => notifications++);

      await first.restoreDesktopPreferences();
      expect(first.closeBehavior, DesktopCloseBehavior.hideToTray);
      expect(notifications, 0);

      first.setCloseBehavior(DesktopCloseBehavior.exitApp);
      await Future<void>.delayed(Duration.zero);
      expect(first.closeBehavior, DesktopCloseBehavior.exitApp);
      expect(store.writes, [DesktopCloseBehavior.exitApp]);
      expect(notifications, 1);

      final restored = SettingsController(
        desktopStore: store,
        supportsDesktopShell: true,
      );
      addTearDown(restored.dispose);
      var restoredNotifications = 0;
      restored.addListener(() => restoredNotifications++);

      await restored.restoreDesktopPreferences();
      expect(restored.closeBehavior, DesktopCloseBehavior.exitApp);
      expect(restoredNotifications, 1);
    });

    test('异步恢复期间用户手动切换为新值时不被旧回包覆盖', () async {
      final store = _BlockingDesktopPreferenceStore(
        storedValue: DesktopCloseBehavior.hideToTray,
      );
      final controller = SettingsController(
        desktopStore: store,
        supportsDesktopShell: true,
      );
      addTearDown(controller.dispose);

      final restoreFuture = controller.restoreDesktopPreferences();
      await store.readStarted.future;

      controller.setCloseBehavior(DesktopCloseBehavior.exitApp);
      expect(controller.closeBehavior, DesktopCloseBehavior.exitApp);

      store.completeRead();
      await restoreFuture;

      expect(controller.closeBehavior, DesktopCloseBehavior.exitApp);
      expect(store.writes, [DesktopCloseBehavior.exitApp]);
    });

    test('异步恢复期间用户显式确认当前初始值时同样阻止旧盘面值回写内存与存储', () async {
      final store = _BlockingDesktopPreferenceStore(
        storedValue: DesktopCloseBehavior.exitApp,
      );
      final controller = SettingsController(
        desktopStore: store,
        supportsDesktopShell: true,
        initialCloseBehavior: DesktopCloseBehavior.hideToTray,
      );
      addTearDown(controller.dispose);

      final restoreFuture = controller.restoreDesktopPreferences();
      await store.readStarted.future;

      controller.setCloseBehavior(DesktopCloseBehavior.hideToTray);
      store.completeRead();
      await restoreFuture;
      await Future<void>.delayed(Duration.zero);

      expect(controller.closeBehavior, DesktopCloseBehavior.hideToTray);
      expect(store.writes, [DesktopCloseBehavior.hideToTray]);
    });

    test('存储读取或写入抛出异常时静默兜底且不中断内存状态更新', () async {
      final store = _ThrowingDesktopPreferenceStore();
      final controller = SettingsController(
        desktopStore: store,
        supportsDesktopShell: true,
      );
      addTearDown(controller.dispose);

      await controller.restoreDesktopPreferences();
      expect(controller.closeBehavior, DesktopCloseBehavior.hideToTray);

      var notified = 0;
      controller.addListener(() => notified++);
      controller.setCloseBehavior(DesktopCloseBehavior.exitApp);
      await Future<void>.delayed(Duration.zero);

      expect(controller.closeBehavior, DesktopCloseBehavior.exitApp);
      expect(notified, 1);
    });
  });

  group('SettingsPage 桌面窗口分组显隐、跨视口限宽与双输入交互', () {
    testWidgets('supportsDesktopShell 为 false 时不展示桌面窗口设置组', (tester) async {
      _setViewport(tester, const Size(1280, 800));
      final dependencies = _createDependencies(
        settingsController: SettingsController(supportsDesktopShell: false),
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.light(),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('外观'), findsOneWidget);
      expect(find.text('桌面窗口'), findsNothing);
      expect(
        find.byKey(const ValueKey('settings-close-behavior-segmented')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('TV 形态即使注入 supportsDesktopShell 也保持 TV 设置界面不展示桌面窗口分段', (
      tester,
    ) async {
      _setViewport(tester, const Size(1280, 720));
      final dependencies = _createDependencies(
        deviceProfile: AppDeviceProfile.television,
        settingsController: SettingsController(
          supportsDesktopShell: true,
          initialThemeMode: ThemeMode.dark,
        ),
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('桌面窗口'), findsNothing);
      expect(
        find.byKey(const ValueKey('settings-close-behavior-segmented')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    for (final (label, size) in [
      ('320×640 极窄视口', const Size(320, 640)),
      ('390×844 手机尺寸', const Size(390, 844)),
      ('960×640 桌面最小窗口', const Size(960, 640)),
      ('1280×800 桌面默认窗口', const Size(1280, 800)),
    ]) {
      for (final (themeLabel, theme) in [
        ('浅色', LumaTheme.light()),
        ('深色', LumaTheme.dark()),
      ]) {
        testWidgets('$label × $themeLabel 下无溢出、严守 720dp 限宽并支持点击切换落盘', (
          tester,
        ) async {
          _setViewport(tester, size);
          final store = _MemoryDesktopPreferenceStore();
          final settings = SettingsController(
            desktopStore: store,
            supportsDesktopShell: true,
          );
          final dependencies = _createDependencies(
            settingsController: settings,
          );
          addTearDown(dependencies.dispose);

          await tester.pumpWidget(
            AppScope(
              dependencies: dependencies,
              child: MaterialApp(theme: theme, home: const SettingsPage()),
            ),
          );
          await tester.pumpAndSettle();

          final segmentedFinder = find.byKey(
            const ValueKey('settings-close-behavior-segmented'),
          );
          await tester.scrollUntilVisible(
            segmentedFinder,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();

          expect(find.text('桌面窗口'), findsOneWidget);
          expect(
            find.text('最小化到托盘后，主窗口隐藏且正在播放的视频会保留在独立桌面小窗；可通过系统托盘菜单彻底退出。'),
            findsOneWidget,
          );
          expect(segmentedFinder, findsOneWidget);

          // 桌面窗口分组位于「外观」下方、「媒体库」上方。
          final appearanceTop = tester.getTopLeft(find.text('外观')).dy;
          final desktopTop = tester.getTopLeft(find.text('桌面窗口')).dy;
          expect(desktopTop, greaterThan(appearanceTop));

          // 分组卡片严守 720dp 限宽且不超出当前视口宽度，触控高度 >= 48dp。
          final desktopGroupFinder = find.ancestor(
            of: segmentedFinder,
            matching: find.byType(LumaGroup),
          );
          final groupRect = tester.getRect(desktopGroupFinder);
          expect(groupRect.width, lessThanOrEqualTo(720.01));
          expect(groupRect.left, greaterThanOrEqualTo(0));
          expect(groupRect.right, lessThanOrEqualTo(size.width + 0.01));
          if (size.width >= 960) {
            expect(
              (groupRect.center.dx - size.width / 2).abs(),
              lessThanOrEqualTo(1.0),
            );
          }
          final segmentedRect = tester.getRect(segmentedFinder);
          expect(
            segmentedRect.height,
            greaterThanOrEqualTo(LumaLayout.minTapTarget),
          );

          // 触控/鼠标点击切换到「直接退出应用」再切回「最小化到托盘」，并落盘持久化。
          await tester.tap(find.text('直接退出应用'));
          await tester.pumpAndSettle();
          expect(settings.closeBehavior, DesktopCloseBehavior.exitApp);
          expect(store.writes, [DesktopCloseBehavior.exitApp]);

          await tester.tap(find.text('最小化到托盘'));
          await tester.pumpAndSettle();
          expect(settings.closeBehavior, DesktopCloseBehavior.hideToTray);
          expect(store.writes, [
            DesktopCloseBehavior.exitApp,
            DesktopCloseBehavior.hideToTray,
          ]);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('320×640 极窄视口叠加 1.3x 大字体缩放时桌面窗口分段与说明无溢出', (
      tester,
    ) async {
      _setViewport(tester, const Size(320, 640));
      final dependencies = _createDependencies(
        settingsController: SettingsController(supportsDesktopShell: true),
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('settings-close-behavior-segmented')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('桌面窗口'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (themeLabel, theme) in [
      ('浅色', LumaTheme.light()),
      ('深色', LumaTheme.dark()),
    ]) {
      testWidgets('1280×800 $themeLabel 支持键盘 Tab 聚焦及 Enter / Space 激活切换落盘', (
        tester,
      ) async {
        _setViewport(tester, const Size(1280, 800));
        final store = _MemoryDesktopPreferenceStore();
        final settings = SettingsController(
          desktopStore: store,
          supportsDesktopShell: true,
        );
        final dependencies = _createDependencies(settingsController: settings);
        addTearDown(dependencies.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(theme: theme, home: const SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        FocusNode focusNodeForSegmentLabel(String label) {
          final focusFinder = find.ancestor(
            of: find.descendant(
              of: find.byKey(
                const ValueKey('settings-close-behavior-segmented'),
              ),
              matching: find.text(label),
            ),
            matching: find.byType(Focus),
          );
          return Focus.of(
            tester.element(
              find.descendant(
                of: focusFinder.first,
                matching: find.text(label),
              ),
            ),
          );
        }

        // 使用键盘 Tab 推进焦点直至「直接退出应用」选项获得主焦点，并用 Enter 激活。
        var reachedExitOption = false;
        for (var step = 0; step < 25; step++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          if (focusNodeForSegmentLabel('直接退出应用').hasPrimaryFocus) {
            reachedExitOption = true;
            break;
          }
        }
        expect(reachedExitOption, isTrue, reason: '应能通过 Tab 键聚焦到「直接退出应用」分段项');

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(settings.closeBehavior, DesktopCloseBehavior.exitApp);
        expect(store.writes, [DesktopCloseBehavior.exitApp]);

        // 使用 Shift+Tab 回到「最小化到托盘」选项，并用 Space 激活。
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(
          focusNodeForSegmentLabel('最小化到托盘').hasPrimaryFocus,
          isTrue,
          reason: '应能通过 Shift+Tab 聚焦回「最小化到托盘」分段项',
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(settings.closeBehavior, DesktopCloseBehavior.hideToTray);
        expect(store.writes, [
          DesktopCloseBehavior.exitApp,
          DesktopCloseBehavior.hideToTray,
        ]);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

AppDependencies _createDependencies({
  AppDeviceProfile deviceProfile = AppDeviceProfile.standard,
  SettingsController? settingsController,
}) {
  final dependencies = AppDependencies(
    mediaRepository: MockMediaRepository(),
    connectionService: MockConnectionService(),
    deviceProfile: deviceProfile,
    settingsController: settingsController,
  );
  dependencies.session.connect(
    const ServerProfile(
      name: '家庭媒体库',
      address: 'http://192.168.1.10:8080',
      token: 'token',
      hostName: 'home.local',
      sourceCount: 2,
      version: '0.9.0',
      platform: 'windows',
      architecture: 'amd64',
      database: 'ok',
      userRole: 'admin',
      capabilities: ['scans.manage', 'sources.manage', 'users.manage'],
    ),
  );
  return dependencies;
}

class _MemoryDesktopPreferenceStore implements DesktopPreferenceStore {
  final writes = <DesktopCloseBehavior>[];

  @override
  Future<DesktopCloseBehavior?> read() async =>
      writes.isEmpty ? null : writes.last;

  @override
  Future<void> write(DesktopCloseBehavior behavior) async =>
      writes.add(behavior);
}

class _BlockingDesktopPreferenceStore implements DesktopPreferenceStore {
  _BlockingDesktopPreferenceStore({required this.storedValue});

  final DesktopCloseBehavior? storedValue;
  final readStarted = Completer<void>();
  final _releaseRead = Completer<void>();
  final writes = <DesktopCloseBehavior>[];

  void completeRead() {
    if (!_releaseRead.isCompleted) {
      _releaseRead.complete();
    }
  }

  @override
  Future<DesktopCloseBehavior?> read() async {
    if (!readStarted.isCompleted) {
      readStarted.complete();
    }
    await _releaseRead.future;
    return storedValue;
  }

  @override
  Future<void> write(DesktopCloseBehavior behavior) async {
    writes.add(behavior);
  }
}

class _ThrowingDesktopPreferenceStore implements DesktopPreferenceStore {
  @override
  Future<DesktopCloseBehavior?> read() async {
    throw StateError('secure storage unavailable');
  }

  @override
  Future<void> write(DesktopCloseBehavior behavior) {
    throw StateError('secure storage write failed');
  }
}
