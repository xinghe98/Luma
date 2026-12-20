// 内网 OTA 核心单测：覆盖清单纯解析与安全边界、回环 HTTP 流式下载与 SHA-256 校验、
// 缓存复用与取消清理，以及 UpdateController 在 Android 权限衔接与 Windows 退出流程的状态机。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/data/update/app_update_models.dart';
import 'package:luma/data/update/lan_update_installer.dart';
import 'package:luma/data/update/lan_update_parser.dart';
import 'package:luma/data/update/lan_updater.dart';
import 'package:luma/features/update/update_controller.dart';

void main() {
  const appId = 'com.xinghe98.luma';
  const validSha =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  group('LanUpdateParser', () {
    test('合法清单解析绝对地址与相对路径，跨轨道/跨源/扩展名异常一律拒绝', () {
      const trackBase = 'http://192.168.31.9:8090/luma/android';

      final valid = LanUpdateParser.parseManifest(
        jsonText: jsonEncode({
          'appId': appId,
          'platform': 'android',
          'versionName': '1.6.2',
          'versionCode': 5,
          'filePath': 'releases/luma-1.6.2-b5-android-arm64-v8a.apk',
          'sizeBytes': 1024,
          'sha256': validSha.toUpperCase(),
          'note': '  修复播放问题  ',
          'builtAt': '2026-12-20 20:00:00 +08:00',
        }),
        trackBaseUrl: trackBase,
        expectedAppId: appId,
        expectedTrack: UpdatePlatformTrack.android,
      );
      expect(valid, isA<ManifestParseValid>());
      final release = (valid as ManifestParseValid).release;
      expect(
        release.downloadUrl,
        'http://192.168.31.9:8090/luma/android/releases/luma-1.6.2-b5-android-arm64-v8a.apk',
      );
      expect(release.sha256, validSha);
      expect(release.note, '修复播放问题');

      // 跨主机下载 URL 必须判定为 HostMismatch。
      final crossHost = LanUpdateParser.parseManifest(
        jsonText: jsonEncode({
          'appId': appId,
          'platform': 'android',
          'versionName': '1.6.2',
          'versionCode': 5,
          'downloadUrl': 'http://evil.example:8090/luma/android/releases/a.apk',
          'sizeBytes': 1024,
          'sha256': validSha,
        }),
        trackBaseUrl: trackBase,
        expectedAppId: appId,
        expectedTrack: UpdatePlatformTrack.android,
      );
      expect(crossHost, isA<ManifestParseHostMismatch>());

      // TV 轨道不能接受 android 手机清单，Windows 不能接受 .apk。
      final wrongTrack = LanUpdateParser.parseManifest(
        jsonText: jsonEncode({
          'appId': appId,
          'platform': 'android',
          'versionName': '1.6.2',
          'versionCode': 5,
          'filePath': 'releases/a.apk',
          'sizeBytes': 1024,
          'sha256': validSha,
        }),
        trackBaseUrl: 'http://192.168.31.9:8090/luma/tv',
        expectedAppId: appId,
        expectedTrack: UpdatePlatformTrack.tv,
      );
      expect(wrongTrack, isA<ManifestParseInvalid>());

      final wrongExt = LanUpdateParser.parseManifest(
        jsonText: jsonEncode({
          'appId': appId,
          'platform': 'win',
          'versionName': '1.6.2',
          'versionCode': 5,
          'filePath': 'releases/luma.apk',
          'sizeBytes': 1024,
          'sha256': validSha,
        }),
        trackBaseUrl: 'http://192.168.31.9:8090/luma/win',
        expectedAppId: appId,
        expectedTrack: UpdatePlatformTrack.win,
      );
      expect(wrongExt, isA<ManifestParseInvalid>());
    });

    test('版本比较不触发降级，文件名清洗隔绝路径穿越', () {
      expect(
        LanUpdateParser.isNewerVersion(
          remoteVersionCode: 2,
          remoteVersionName: '1.6.1',
          currentVersionCode: 1,
          currentVersionName: '1.6.1',
        ),
        isTrue,
      );
      expect(
        LanUpdateParser.isNewerVersion(
          remoteVersionCode: 1,
          remoteVersionName: '1.7.0',
          currentVersionCode: 2,
          currentVersionName: '1.6.1',
        ),
        isFalse,
      );
      expect(
        LanUpdateParser.isNewerVersion(
          remoteVersionCode: 2,
          remoteVersionName: '1.6.2',
          currentVersionCode: 2,
          currentVersionName: '1.6.1',
        ),
        isTrue,
      );

      final safe = LanUpdateParser.sanitizeFileName(
        '../../1.6.2/evil\\name',
        9,
        UpdatePlatformTrack.win,
      );
      expect(safe, isNot(contains('..')));
      expect(safe, isNot(contains('/')));
      expect(safe, isNot(contains(r'\')));
      expect(safe, endsWith('-b9-win.exe'));
    });
  });

  group('LanUpdater 本地回环端到端', () {
    late Directory tempDir;
    late HttpServer server;
    late List<int> payloadBytes;
    late String payloadSha;
    var downloadHits = 0;
    var serveCorruptedPayload = false;
    var redirectManifest = false;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('luma_updater_test_');
      payloadBytes = List<int>.generate(196 * 1024, (i) => (i * 31) & 0xff);
      payloadSha = sha256.convert(payloadBytes).toString();
      downloadHits = 0;
      serveCorruptedPayload = false;
      redirectManifest = false;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final path = request.uri.path;
        if (path == '/luma/win/version.json') {
          if (redirectManifest) {
            request.response.statusCode = HttpStatus.found;
            request.response.headers.set('location', 'http://evil.example/v');
            await request.response.close();
            return;
          }
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'appId': appId,
                'platform': 'win',
                'versionName': '1.6.2',
                'versionCode': 3,
                'fileName': 'luma-1.6.2-b3-windows-x64-setup.exe',
                'filePath': 'releases/luma-1.6.2-b3-windows-x64-setup.exe',
                'sizeBytes': payloadBytes.length,
                'sha256': payloadSha,
                'note': 'Windows 桌面版修复',
                'builtAt': '2026-12-20 20:05:00 +08:00',
              }),
            );
          await request.response.close();
          return;
        }
        if (path == '/luma/win/releases/luma-1.6.2-b3-windows-x64-setup.exe') {
          downloadHits++;
          request.response
            ..statusCode = HttpStatus.ok
            ..contentLength = payloadBytes.length;
          final body = serveCorruptedPayload
              ? <int>[...payloadBytes.take(payloadBytes.length - 1), 0x00]
              : payloadBytes;
          request.response.add(body);
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('检测新版、流式下载校验 SHA-256 并命中二次缓存复用', () async {
      final installer = _FakeInstaller(cacheDir: tempDir);
      final updater = LanUpdater(
        baseUrl: 'http://127.0.0.1:${server.port}/luma',
        track: UpdatePlatformTrack.win,
        currentVersionCode: 1,
        currentVersionName: '1.6.1',
        currentAppId: appId,
        installer: installer,
      );

      final check = await updater.checkForUpdate();
      expect(check, isA<UpdateAvailable>());
      final release = (check as UpdateAvailable).release;
      expect(release.versionCode, 3);

      final events = await updater.downloadUpdate(release).toList();
      expect(events.whereType<UpdateDownloadProgress>(), isNotEmpty);
      final ready = events.whereType<UpdateDownloadReady>().single;
      expect(File(ready.filePath).existsSync(), isTrue);
      expect(downloadHits, 1);

      // 再次下载同一版本时直接命中本地校验缓存，不再发 HTTP 请求。
      final cachedEvents = await updater.downloadUpdate(release).toList();
      expect(
        cachedEvents.whereType<UpdateDownloadReady>().single.filePath,
        ready.filePath,
      );
      expect(downloadHits, 1);
    });

    test('阻断 3xx 重定向，篡改字节校验失败后清理临时文件', () async {
      final installer = _FakeInstaller(cacheDir: tempDir);
      final updater = LanUpdater(
        baseUrl: 'http://127.0.0.1:${server.port}/luma',
        track: UpdatePlatformTrack.win,
        currentVersionCode: 1,
        currentVersionName: '1.6.1',
        currentAppId: appId,
        installer: installer,
      );

      redirectManifest = true;
      final redirected = await updater.checkForUpdate();
      expect(redirected, isA<UpdateCheckFailed>());

      redirectManifest = false;
      final available = await updater.checkForUpdate() as UpdateAvailable;
      serveCorruptedPayload = true;
      final events = await updater.downloadUpdate(available.release).toList();
      final failed = events.whereType<UpdateDownloadFailed>().single;
      expect(failed.reason, UpdateErrorReason.integrityMismatch);
      expect(tempDir.listSync(), isEmpty);
    });

    test('sweepStalePackages 清理 .part 与超期旧包', () async {
      final now = DateTime(2026, 12, 20, 20);
      final staleFile = File('${tempDir.path}${Platform.pathSeparator}old.apk')
        ..writeAsBytesSync([1, 2, 3])
        ..setLastModifiedSync(now.subtract(const Duration(hours: 30)));
      final partFile = File(
        '${tempDir.path}${Platform.pathSeparator}tmp.apk.part',
      )..writeAsBytesSync([4, 5, 6]);
      final freshFile = File('${tempDir.path}${Platform.pathSeparator}new.apk')
        ..writeAsBytesSync([7, 8, 9])
        ..setLastModifiedSync(now.subtract(const Duration(hours: 1)));

      final updater = LanUpdater(
        baseUrl: 'http://127.0.0.1:${server.port}/luma',
        track: UpdatePlatformTrack.android,
        currentVersionCode: 1,
        currentVersionName: '1.6.1',
        currentAppId: appId,
        installer: _FakeInstaller(cacheDir: tempDir),
        clock: () => now,
      );

      await updater.sweepStalePackages();
      expect(staleFile.existsSync(), isFalse);
      expect(partFile.existsSync(), isFalse);
      expect(freshFile.existsSync(), isTrue);
    });
  });

  group('UpdateController 状态机', () {
    final sampleRelease = AppUpdateRelease(
      versionName: '1.6.2',
      versionCode: 4,
      appId: appId,
      platform: UpdatePlatformTrack.android,
      downloadUrl: 'http://192.168.31.9:8090/luma/android/releases/a.apk',
      fileName: 'a.apk',
      sizeBytes: 2048,
      sha256: validSha,
      note: '修复音频同步',
      builtAt: '2026-12-20 20:10:00 +08:00',
    );

    test('Android 缺少未知来源权限时引导授权，回前台后自动续装', () async {
      final port = _FakeUpdatePort(
        checkResult: UpdateAvailable(sampleRelease),
        downloadEvents: [
          const UpdateDownloadProgress(downloadedBytes: 1024, totalBytes: 2048),
          UpdateDownloadReady(filePath: '/cache/a.apk', release: sampleRelease),
        ],
      );
      final installer = _FakeInstaller(canInstall: false);
      final controller = UpdateController(updater: port, installer: installer);
      addTearDown(controller.dispose);

      await controller.checkManually();
      expect(controller.state.dialogVisible, isTrue);

      await controller.startDownload();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.needsInstallPermission, isTrue);
      expect(installer.launchedPaths, isEmpty);

      await controller.openUnknownSourcesSettings();
      expect(installer.openedSettingsCount, 1);

      installer.canInstall = true;
      await controller.onAppResumed();
      expect(controller.state.needsInstallPermission, isFalse);
      expect(installer.launchedPaths, ['/cache/a.apk']);
    });

    test('Windows 拉起安装程序成功后触发平滑退出回调', () async {
      var exitRequested = 0;
      final port = _FakeUpdatePort(
        track: UpdatePlatformTrack.win,
        checkResult: UpdateAvailable(sampleRelease),
        downloadEvents: [
          UpdateDownloadReady(
            filePath: r'C:\Temp\setup.exe',
            release: sampleRelease,
          ),
        ],
      );
      final installer = _FakeInstaller(
        canInstall: true,
        exitsAfterLaunch: true,
      );
      final controller = UpdateController(
        updater: port,
        installer: installer,
        onRequestAppExit: () async => exitRequested++,
      );
      addTearDown(controller.dispose);

      await controller.checkManually();
      await controller.startDownload();
      await Future<void>.delayed(Duration.zero);

      expect(installer.launchedPaths, [r'C:\Temp\setup.exe']);
      expect(exitRequested, 1);
    });

    test('手动检查已是最新时发布一次性轻提示，忽略版本后静默不复弹', () async {
      final port = _FakeUpdatePort(checkResult: const UpdateUpToDate());
      final controller = UpdateController(
        updater: port,
        installer: _FakeInstaller(),
      );
      addTearDown(controller.dispose);

      await controller.checkManually();
      expect(controller.consumeNotice(), '当前已是最新版本');
      expect(controller.consumeNotice(), isNull);

      port.checkResult = UpdateAvailable(sampleRelease);
      controller.checkSilentlyOnStart();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.dialogVisible, isTrue);

      controller.dismissDialog();
      expect(controller.state.dialogVisible, isFalse);

      // 手动检查会清除忽略记录重新弹出。
      await controller.checkManually();
      expect(controller.state.dialogVisible, isTrue);
    });
  });
}

final class _FakeInstaller implements AppUpdateInstaller {
  _FakeInstaller({
    this.cacheDir,
    this.canInstall = true,
    this.exitsAfterLaunch = false,
  });

  final Directory? cacheDir;
  bool canInstall;
  final bool exitsAfterLaunch;
  final List<String> launchedPaths = <String>[];
  int openedSettingsCount = 0;

  @override
  bool get exitsAppAfterInstallLaunch => exitsAfterLaunch;

  @override
  Future<Directory?> resolveUpdateCacheDir() async => cacheDir;

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<void> openUnknownSourcesSettings() async {
    openedSettingsCount++;
  }

  @override
  Future<bool> launchInstaller(String filePath) async {
    launchedPaths.add(filePath);
    return true;
  }
}

final class _FakeUpdatePort implements AppUpdatePort {
  _FakeUpdatePort({
    required this.checkResult,
    this.downloadEvents = const [],
    this.track = UpdatePlatformTrack.android,
  });

  UpdateCheckResult checkResult;
  final List<UpdateDownloadEvent> downloadEvents;

  @override
  bool get isEnabled => true;

  @override
  final UpdatePlatformTrack track;

  @override
  Future<UpdateCheckResult> checkForUpdate() async => checkResult;

  @override
  Stream<UpdateDownloadEvent> downloadUpdate(AppUpdateRelease release) =>
      Stream<UpdateDownloadEvent>.fromIterable(downloadEvents);

  @override
  Future<void> sweepStalePackages() async {}
}
