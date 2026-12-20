// 跨端 OTA 更新界面回归测试：覆盖手机（390×844）、Windows 宽屏（1280×800）与 Android TV（960×540），
// 验证浅深色主题下的设置页/关于弹层检查入口、底部抽屉/居中弹窗布局切换、进度展示、取消/Escape 关闭与遥控器激活路径。
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_device_profile.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/core/theme/tv_theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/update/app_update_models.dart';
import 'package:luma/data/update/lan_update_installer.dart';
import 'package:luma/features/settings/dialogs/about_luma_dialog.dart';
import 'package:luma/features/settings/settings_page.dart';
import 'package:luma/features/update/update_controller.dart';
import 'package:luma/features/update/widgets/update_dialog.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  const sampleSha =
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

  AppUpdateRelease releaseFor(UpdatePlatformTrack track) => AppUpdateRelease(
    versionName: '1.6.2',
    versionCode: 6,
    appId: 'com.xinghe98.luma',
    platform: track,
    downloadUrl:
        'http://192.168.31.9:8090/luma/${track.pathSegment}/releases/pkg${track.expectedExtension}',
    fileName: 'pkg${track.expectedExtension}',
    sizeBytes: 40 * 1024 * 1024,
    sha256: sampleSha,
    note: '1. 修复内网切网重连\n2. 优化桌面与电视端播放体验',
    builtAt: '2026-12-20 20:15:00 +08:00',
  );

  void setViewport(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  AppDependencies createDependencies({
    required UpdateController updateController,
    AppDeviceProfile profile = AppDeviceProfile.standard,
  }) {
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: MockConnectionService(),
      deviceProfile: profile,
      updateController: updateController,
    );
    dependencies.session.connect(
      const ServerProfile(
        name: '家庭媒体库',
        address: 'http://192.168.31.9:8080',
        token: 'token',
        hostName: 'home.local',
        sourceCount: 2,
      ),
    );
    return dependencies;
  }

  group('手机与宽屏桌面设置页 OTA 交互（浅/深色）', () {
    for (final (label, size, theme, track, exitsAfter) in [
      (
        '手机浅色',
        const Size(390, 844),
        LumaTheme.light(),
        UpdatePlatformTrack.android,
        false,
      ),
      (
        '宽屏深色',
        const Size(1280, 800),
        LumaTheme.dark(),
        UpdatePlatformTrack.win,
        true,
      ),
    ]) {
      testWidgets('$label 从设置页手动检查更新、查看下载进度并安全取消与 Escape 关闭', (tester) async {
        setViewport(tester, size);
        final downloadStream =
            StreamController<UpdateDownloadEvent>.broadcast();
        addTearDown(downloadStream.close);
        final port = _ControlledUpdatePort(
          track: track,
          checkResult: UpdateAvailable(releaseFor(track)),
          downloadStream: downloadStream,
        );
        final installer = _SpyInstaller(exitsAfterLaunch: exitsAfter);
        final controller = UpdateController(
          updater: port,
          installer: installer,
        );
        final dependencies = createDependencies(updateController: controller);
        addTearDown(dependencies.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(theme: theme, home: const SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('检查更新'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.widgetWithText(LumaTile, '检查更新'), findsOneWidget);

        await tester.tap(find.text('检查更新'));
        await tester.pumpAndSettle();

        // 窄屏渲染底部抽屉，宽屏渲染居中大圆角弹窗。
        expect(
          find.byKey(
            ValueKey(
              size.width >= LumaLayout.actionWidthBreakpoint
                  ? 'luma-sheet-dialog'
                  : 'luma-sheet-bottom',
            ),
          ),
          findsOneWidget,
        );
        expect(find.byKey(LumaUpdateDialogKeys.sheetBody), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(LumaUpdateDialogKeys.sheetBody),
            matching: find.text('发现新版本 v1.6.2'),
          ),
          findsOneWidget,
        );
        if (exitsAfter) {
          expect(find.textContaining('自动退出当前窗口'), findsOneWidget);
        }

        // Escape 键正常关闭且不残留弹层或遮罩。
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(LumaUpdateDialogKeys.sheetBody), findsNothing);
        expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsNothing);
        expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsNothing);

        // 再次检查进入下载状态并验证进度条与取消下载。
        await tester.tap(find.text('检查更新'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(LumaUpdateDialogKeys.downloadButton));
        await tester.pump();
        downloadStream.add(
          const UpdateDownloadProgress(
            downloadedBytes: 10 * 1024 * 1024,
            totalBytes: 40 * 1024 * 1024,
          ),
        );
        await tester.pump();
        expect(find.byKey(LumaUpdateDialogKeys.progressBar), findsOneWidget);
        expect(find.textContaining('25%'), findsOneWidget);

        await tester.tap(find.byKey(LumaUpdateDialogKeys.cancelButton));
        await tester.pumpAndSettle();
        expect(find.byKey(LumaUpdateDialogKeys.sheetBody), findsNothing);
        expect(controller.state.isDownloading, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('关于弹层在启用 OTA 时支持手动检查并给出已是最新轻提示', (tester) async {
    setViewport(tester, const Size(390, 844));
    final controller = UpdateController(
      updater: _ControlledUpdatePort(
        track: UpdatePlatformTrack.android,
        checkResult: const UpdateUpToDate(),
      ),
      installer: _SpyInstaller(),
    );
    final dependencies = createDependencies(updateController: controller);
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          theme: LumaTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showAboutLumaDialog(context),
                  child: const Text('打开关于'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开关于'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(LumaButton, '检查更新'), findsOneWidget);

    await tester.tap(find.widgetWithText(LumaButton, '检查更新'));
    await tester.pumpAndSettle();
    expect(find.text('当前已是最新版本'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android TV 设置页支持遥控器进入检查更新、居中弹窗与 56dp 主按钮', (tester) async {
    setViewport(tester, const Size(960, 540));
    final controller = UpdateController(
      updater: _ControlledUpdatePort(
        track: UpdatePlatformTrack.tv,
        checkResult: UpdateAvailable(releaseFor(UpdatePlatformTrack.tv)),
      ),
      installer: _SpyInstaller(canInstall: false),
    );
    final dependencies = createDependencies(
      updateController: controller,
      profile: AppDeviceProfile.television,
    );
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          theme: applyTvTheme(LumaTheme.dark()),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('tv-settings-update')), findsOneWidget);
    // 遥控器下移三次：theme -> alias -> cache -> update，OK 激活。
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(LumaUpdateDialogKeys.sheetBody),
        matching: find.text('发现新版本 v1.6.2'),
      ),
      findsOneWidget,
    );
    final primarySize = tester.getSize(
      find.byKey(LumaUpdateDialogKeys.downloadButton),
    );
    expect(
      primarySize.height,
      greaterThanOrEqualTo(LumaTvLayout.controlMinHeight),
    );

    // 系统 Back 关闭更新弹窗，不残留遮罩。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(LumaUpdateDialogKeys.sheetBody), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

final class _ControlledUpdatePort implements AppUpdatePort {
  _ControlledUpdatePort({
    required this.track,
    required this.checkResult,
    this.downloadStream,
  });

  @override
  bool get isEnabled => true;

  @override
  final UpdatePlatformTrack track;

  final UpdateCheckResult checkResult;
  final StreamController<UpdateDownloadEvent>? downloadStream;

  @override
  Future<UpdateCheckResult> checkForUpdate() async => checkResult;

  @override
  Stream<UpdateDownloadEvent> downloadUpdate(AppUpdateRelease release) =>
      downloadStream?.stream ?? const Stream<UpdateDownloadEvent>.empty();

  @override
  Future<void> sweepStalePackages() async {}
}

final class _SpyInstaller implements AppUpdateInstaller {
  _SpyInstaller({this.canInstall = true, this.exitsAfterLaunch = false});

  final bool canInstall;
  final bool exitsAfterLaunch;

  @override
  bool get exitsAppAfterInstallLaunch => exitsAfterLaunch;

  @override
  Future<Directory?> resolveUpdateCacheDir() async => null;

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<void> openUnknownSourcesSettings() async {}

  @override
  Future<bool> launchInstaller(String filePath) async => true;
}
