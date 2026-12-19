// iOS 能力隔离与相册选图兼容测试：验证代理能力判定、依赖装配、开源许可过滤、
// 连接页与关于弹层在手机/iPad 深浅主题下的呈现，以及各平台原生图片选择参数。
// 通过 debugDefaultTargetPlatformOverride 与可注入调用桩覆盖 iOS/Android/Windows 分支；
// 所有用例结束前均重置平台覆写、许可注册表、安全存储桩与依赖容器。
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_metadata.g.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/open_source_licenses.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/proxy/xray_bridge.dart';
import 'package:luma/features/connection/connection_page.dart';
import 'package:luma/features/connection/widgets/connection_brand_header.dart';
import 'package:luma/features/connection/widgets/connection_form.dart';
import 'package:luma/features/connection/widgets/vmess_proxy_control.dart';
import 'package:luma/features/settings/dialogs/about_luma_dialog.dart';
import 'package:luma/features/uploads/local_image_picker.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('XrayBridge 与依赖装配平台隔离', () {
    test('XrayBridge.isSupportedOn 仅对 Android 和 Windows 返回 true', () {
      expect(XrayBridge.isSupportedOn(TargetPlatform.android), isTrue);
      expect(XrayBridge.isSupportedOn(TargetPlatform.windows), isTrue);
      expect(XrayBridge.isSupportedOn(TargetPlatform.iOS), isFalse);
      expect(XrayBridge.isSupportedOn(TargetPlatform.macOS), isFalse);
      expect(XrayBridge.isSupportedOn(TargetPlatform.linux), isFalse);
      expect(XrayBridge.isSupportedOn(TargetPlatform.fuchsia), isFalse);
    });

    test('XrayBridge.isCurrentPlatformSupported 随目标平台切换', () {
      try {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        expect(XrayBridge.isCurrentPlatformSupported, isFalse);

        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        expect(XrayBridge.isCurrentPlatformSupported, isTrue);

        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        expect(XrayBridge.isCurrentPlatformSupported, isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('AppDependencies.create 在 iOS 上跳过代理并保留直连与本地媒体中继', () {
      FlutterSecureStorage.setMockInitialValues({});
      AppDependencies? dependencies;
      try {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        dependencies = AppDependencies.create();
        expect(dependencies.proxy, isNull);
        expect(dependencies.mediaRelay, isNotNull);
        expect(dependencies.proxyRoute, isNotNull);
        expect(
          dependencies.proxyRoute!.findProxy(
            Uri.parse('http://192.168.1.20:8080/api/media'),
          ),
          'DIRECT',
        );
      } finally {
        dependencies?.dispose();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('registerBundledLicenses 在 iOS 上不注册 libXray/Xray-core 许可', () async {
      LicenseRegistry.reset();
      resetBundledLicensesForTesting();
      try {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        registerBundledLicenses();
        final iosEntries = await LicenseRegistry.licenses.toList();
        final iosPackages = iosEntries.expand((entry) => entry.packages);
        expect(iosPackages, isNot(contains('libXray')));
        expect(iosPackages, isNot(contains('Xray-core')));

        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        registerBundledLicenses();
        // 重复调用保持幂等，不写入重复许可条目。
        registerBundledLicenses();
        final androidEntries = await LicenseRegistry.licenses.toList();
        final androidPackages = androidEntries
            .expand((entry) => entry.packages)
            .toList();
        expect(androidPackages.where((pkg) => pkg == 'libXray'), hasLength(1));
        expect(
          androidPackages.where((pkg) => pkg == 'Xray-core'),
          hasLength(1),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
        LicenseRegistry.reset();
        resetBundledLicensesForTesting();
      }
    });
  });

  group('iOS 连接页隐藏代理入口', () {
    for (final (label, size) in [
      ('手机 390x844', const Size(390, 844)),
      ('iPad 1024x768', const Size(1024, 768)),
    ]) {
      for (final brightness in Brightness.values) {
        testWidgets('$label ${brightness.name} 不渲染 VmessProxyTile 且布局无溢出', (
          tester,
        ) async {
          FlutterSecureStorage.setMockInitialValues({});
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          AppDependencies? dependencies;
          try {
            debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
            dependencies = AppDependencies.create();
            expect(dependencies.proxy, isNull);

            await tester.pumpWidget(
              MaterialApp(
                theme: brightness == Brightness.light
                    ? LumaTheme.light()
                    : LumaTheme.dark(),
                home: AppScope(
                  dependencies: dependencies,
                  child: const ConnectionPage(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.byType(VmessProxyTile), findsNothing);
            expect(find.text('网络与代理'), findsNothing);
            expect(find.byType(ConnectionBrandHeader), findsOneWidget);
            expect(find.byType(ConnectionForm), findsOneWidget);

            final formRect = tester.getRect(find.byType(ConnectionForm));
            expect(formRect.left, greaterThanOrEqualTo(0));
            expect(formRect.right, lessThanOrEqualTo(size.width));
            expect(
              formRect.width,
              lessThanOrEqualTo(LumaLayout.formMaxWidth + 1),
            );

            final connectButton = find.widgetWithText(LumaButton, '立即连接');
            expect(connectButton, findsOneWidget);
            expect(
              tester.getSize(connectButton).height,
              greaterThanOrEqualTo(48),
            );
            expect(tester.takeException(), isNull);
          } finally {
            dependencies?.dispose();
            debugDefaultTargetPlatformOverride = null;
          }
        });
      }
    }
  });

  group('关于轻影弹层按平台展示 Xray-core 声明', () {
    for (final (label, size, expectedSheetKey) in [
      ('手机 390x844', const Size(390, 844), 'luma-sheet-bottom'),
      ('iPad 1024x768', const Size(1024, 768), 'luma-sheet-dialog'),
    ]) {
      for (final brightness in Brightness.values) {
        testWidgets('iOS $label ${brightness.name} 隐藏 Xray-core 文案与许可副标题', (
          tester,
        ) async {
          LicenseRegistry.reset();
          LicenseRegistry.addLicense(
            () => Stream.value(
              const LicenseEntryWithLineBreaks(['sample_pkg'], '示例许可正文。'),
            ),
          );
          addTearDown(LicenseRegistry.reset);

          try {
            debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
            await _pumpAboutHost(tester, size: size, brightness: brightness);

            await tester.tap(find.text('关于轻影'));
            await tester.pumpAndSettle();

            expect(find.byKey(ValueKey(expectedSheetKey)), findsOneWidget);
            expect(find.textContaining(AppMetadata.version), findsOneWidget);
            expect(find.textContaining('MiSans'), findsOneWidget);
            expect(find.textContaining('Xray-core'), findsNothing);
            expect(find.textContaining('libXray'), findsNothing);

            await tester.tap(find.text('开源许可'));
            await tester.pumpAndSettle();

            final licensePage = tester.widget<LicensePage>(
              find.byType(LicensePage),
            );
            expect(licensePage.applicationLegalese, AppMetadata.copyright);
            expect(
              licensePage.applicationLegalese,
              isNot(contains('Xray-core')),
            );
            expect(licensePage.applicationLegalese, isNot(contains('libXray')));
            expect(tester.takeException(), isNull);
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        });
      }
    }

    for (final (label, size) in [
      ('手机 390x844', const Size(390, 844)),
      ('平板 1024x768', const Size(1024, 768)),
    ]) {
      testWidgets('Android $label 保留 Xray-core 源码声明与许可副标题', (tester) async {
        LicenseRegistry.reset();
        LicenseRegistry.addLicense(
          () => Stream.value(
            const LicenseEntryWithLineBreaks(['sample_pkg'], '示例许可正文。'),
          ),
        );
        addTearDown(LicenseRegistry.reset);

        try {
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
          await _pumpAboutHost(
            tester,
            size: size,
            brightness: Brightness.light,
          );

          await tester.tap(find.text('关于轻影'));
          await tester.pumpAndSettle();

          expect(find.textContaining('Xray-core v26.7.28'), findsOneWidget);

          await tester.tap(find.text('开源许可'));
          await tester.pumpAndSettle();

          final licensePage = tester.widget<LicensePage>(
            find.byType(LicensePage),
          );
          expect(
            licensePage.applicationLegalese,
            'libXray v26.7.28 · Xray-core v26.7.28',
          );
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  });

  group('NativeLocalImagePicker 平台选图参数', () {
    test('iOS 默认按 defaultTargetPlatform 走相册选图并启用 compatible 转码', () async {
      _RecordedPickCall? recorded;
      final picker = NativeLocalImagePicker(
        pickFiles:
            ({
              dialogTitle,
              required type,
              allowedExtensions,
              required darwinOptions,
            }) async {
              recorded = _RecordedPickCall(
                dialogTitle: dialogTitle,
                type: type,
                allowedExtensions: allowedExtensions,
                darwinOptions: darwinOptions,
              );
              return const [];
            },
      );

      try {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        final result = await picker.pick();
        expect(result, isNull);
        expect(recorded, isNotNull);
        expect(recorded!.dialogTitle, '选择上传图片');
        expect(recorded!.type, FileType.image);
        expect(recorded!.allowedExtensions, isNull);
        expect(
          recorded!.darwinOptions.assetRepresentationMode,
          DarwinAssetRepresentationMode.compatible,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('iOS 选图返回文件正确映射为 LocalImage', () async {
      final tempDir = await Directory.systemTemp.createTemp('luma_ios_picker_');
      addTearDown(() => tempDir.delete(recursive: true));
      final sampleFile = File('${tempDir.path}${Platform.pathSeparator}a.jpg');
      await sampleFile.writeAsBytes(const [1, 2, 3, 4]);

      _RecordedPickCall? recorded;
      final picker = NativeLocalImagePicker(
        platform: TargetPlatform.iOS,
        pickFiles:
            ({
              dialogTitle,
              required type,
              allowedExtensions,
              required darwinOptions,
            }) async {
              recorded = _RecordedPickCall(
                dialogTitle: dialogTitle,
                type: type,
                allowedExtensions: allowedExtensions,
                darwinOptions: darwinOptions,
              );
              return [_FakePlatformFile(sampleFile)];
            },
      );

      final picked = await picker.pick();
      expect(recorded?.type, FileType.image);
      expect(
        recorded?.darwinOptions.assetRepresentationMode,
        DarwinAssetRepresentationMode.compatible,
      );
      expect(picked, hasLength(1));
      expect(picked!.single.filename, 'a.jpg');
      expect(picked.single.path, sampleFile.path);
      expect(picked.single.contentLength, 4);
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      test('${platform.name} 保持 FileType.custom 与服务端扩展名白名单', () async {
        _RecordedPickCall? recorded;
        final picker = NativeLocalImagePicker(
          platform: platform,
          pickFiles:
              ({
                dialogTitle,
                required type,
                allowedExtensions,
                required darwinOptions,
              }) async {
                recorded = _RecordedPickCall(
                  dialogTitle: dialogTitle,
                  type: type,
                  allowedExtensions: allowedExtensions,
                  darwinOptions: darwinOptions,
                );
                return const [];
              },
        );

        final picked = await picker.pick();
        expect(picked, isNull);
        expect(recorded, isNotNull);
        expect(recorded!.dialogTitle, '选择上传图片');
        expect(recorded!.type, FileType.custom);
        expect(
          recorded!.allowedExtensions,
          kUploadImageExtensions.toList(growable: false),
        );
        expect(
          recorded!.darwinOptions.assetRepresentationMode,
          DarwinAssetRepresentationMode.automatic,
        );
      });
    }
  });
}

Future<void> _pumpAboutHost(
  WidgetTester tester, {
  required Size size,
  required Brightness brightness,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final dependencies = AppDependencies(
    mediaRepository: MockMediaRepository(),
    connectionService: MockConnectionService(),
  );
  addTearDown(dependencies.dispose);

  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp(
        theme: brightness == Brightness.light
            ? LumaTheme.light()
            : LumaTheme.dark(),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => LumaButton(
                label: '关于轻影',
                onPressed: () => showAboutLumaDialog(context),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final class _RecordedPickCall {
  const _RecordedPickCall({
    required this.dialogTitle,
    required this.type,
    required this.allowedExtensions,
    required this.darwinOptions,
  });

  final String? dialogTitle;
  final FileType type;
  final List<String>? allowedExtensions;
  final DarwinOptions darwinOptions;
}

final class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile(this._file);

  final File _file;

  @override
  String get name => _file.uri.pathSegments.last;

  @override
  Uri get uri => _file.uri;

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => _file.lengthSync();

  @override
  Future<int?> length() => _file.length();

  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() =>
      _file.openRead().map(Uint8List.fromList);
}
