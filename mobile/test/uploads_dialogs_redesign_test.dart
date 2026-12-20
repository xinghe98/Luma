// 上传页与共享弹层去 Flutter 化回归测试：覆盖手机/宽屏/窄屏大字号、浅深主题、
// 响应式缩略图网格、目录单选弹层、悬浮操作栏、警告横幅与四类迁移弹层的完整交互与无残影退出。
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_device_profile.dart';
import 'package:luma/app/app_metadata.g.dart';
import 'package:luma/app/app_route.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/routes/media_routes.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/core/theme/tv_theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/api_source.dart';
import 'package:luma/data/models/image_upload_result.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/repositories/image_upload_repository.dart';
import 'package:luma/data/repositories/source_repository.dart';
import 'package:luma/data/storage/upload_target_store.dart';
import 'package:luma/features/settings/dialogs/about_luma_dialog.dart';
import 'package:luma/features/settings/dialogs/confirmation_dialog.dart';
import 'package:luma/features/settings/dialogs/server_alias_dialog.dart';
import 'package:luma/features/uploads/image_upload_controller.dart';
import 'package:luma/features/uploads/image_upload_page.dart';
import 'package:luma/features/uploads/local_image_picker.dart';
import 'package:luma/features/uploads/widgets/upload_queue_list.dart';
import 'package:luma/shared/branding/brand_mark.dart';
import 'package:luma/shared/media/image_delete_dialog.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  group('ImageUploadPage 响应式网格、选源弹层与悬浮操作栏', () {
    for (final brightness in Brightness.values) {
      testWidgets('手机 390x844 (${brightness.name}) 呈现 3 列缩略图网格与底抽屉选源', (
        tester,
      ) async {
        final targets = _MemoryTargetStore()..seed('origin|u1', 's1');
        final controller = _buildController(
          sources: [_source('s1', '家庭相册'), _source('s2', '旅行备份')],
          picker: _FakePicker([
            _image('/tmp/p1.jpg', bytes: 512 * 1024),
            _image('/tmp/p2.jpg', bytes: 1024 * 1024),
            _image('/tmp/p3.jpg', bytes: 256 * 1024),
            _image('/tmp/p4.jpg', bytes: 2048 * 1024),
          ]),
          targets: targets,
        );
        await _pumpUploadPage(
          tester,
          controller: controller,
          size: const Size(390, 844),
          brightness: brightness,
        );

        // 顶栏使用 LumaTopBar.detail，不含裸 AppBar。
        expect(find.byType(LumaTopBar), findsOneWidget);
        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(FilledButton), findsNothing);
        expect(find.byType(OutlinedButton), findsNothing);
        expect(find.byType(TextButton), findsNothing);

        // 3 列缩略图网格：前 3 项同行且从左到右排列，第 4 项落到第 2 行。
        final r0 = tester.getRect(find.byKey(const ValueKey('/tmp/p1.jpg')));
        final r1 = tester.getRect(find.byKey(const ValueKey('/tmp/p2.jpg')));
        final r2 = tester.getRect(find.byKey(const ValueKey('/tmp/p3.jpg')));
        final r3 = tester.getRect(find.byKey(const ValueKey('/tmp/p4.jpg')));
        expect(r0.top, closeTo(r1.top, 0.5));
        expect(r1.top, closeTo(r2.top, 0.5));
        expect(r0.right, lessThan(r1.left));
        expect(r1.right, lessThan(r2.left));
        expect(r3.top, greaterThan(r0.bottom));

        // 悬浮操作栏：含继续添加与带数量的开始上传主钮。
        expect(
          find.byKey(const ValueKey('upload-action-bar')),
          findsOneWidget,
        );
        expect(find.text('继续添加'), findsOneWidget);
        expect(find.text('开始上传（4）'), findsOneWidget);
        expect(find.text('已选 4 张 · 3.8 MB'), findsOneWidget);

        // 点击目录卡弹出底部抽屉（窄屏），含「上次使用」提示，Escape 关闭无残影。
        await tester.tap(find.byType(LumaTile));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsOneWidget);
        expect(find.text('保存到媒体源'), findsOneWidget);
        expect(find.text('上次使用'), findsWidgets);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsNothing);
        expect(find.byType(ModalBarrier).hitTestable(), findsNothing);

        // 移除首张待传图后数量同步递减。
        await tester.tap(find.byTooltip('移除').first);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('/tmp/p1.jpg')), findsNothing);
        expect(find.text('开始上传（3）'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('宽屏 1280x800 (${brightness.name}) 呈现 5 列网格与居中弹窗选源', (
        tester,
      ) async {
        final controller = _buildController(
          sources: [_source('s1', '家庭相册'), _source('s2', '工作资料')],
          picker: _FakePicker([
            for (var i = 1; i <= 5; i++) _image('/tmp/w$i.jpg', bytes: 2048),
          ]),
        );
        await _pumpUploadPage(
          tester,
          controller: controller,
          size: const Size(1280, 800),
          brightness: brightness,
        );

        // 5 列缩略图网格：5 张图全部位于第一行。
        final rects = [
          for (var i = 1; i <= 5; i++)
            tester.getRect(find.byKey(ValueKey('/tmp/w$i.jpg'))),
        ];
        for (var i = 1; i < rects.length; i++) {
          expect(rects[i].top, closeTo(rects[0].top, 0.5));
          expect(rects[i].left, greaterThan(rects[i - 1].right));
        }

        // 悬浮栏收紧至 16dp 圆角并限宽居中，内部按钮使用 M 档 36dp 视觉尺寸。
        final barFinder = find.byKey(const ValueKey('upload-action-bar'));
        final barRect = tester.getRect(barFinder);
        expect(barRect.width, lessThanOrEqualTo(420.01));
        expect(barRect.center.dx, closeTo(640, 1));
        expect(tester.widget<LumaSurface>(barFinder).radius, LumaRadii.large);
        for (final button in tester.widgetList<LumaButton>(
          find.descendant(of: barFinder, matching: find.byType(LumaButton)),
        )) {
          expect(button.size, LumaButtonSize.medium);
        }

        // 宽屏点击目录卡弹出居中圆角弹窗并可切换来源。
        await tester.tap(find.byType(LumaTile));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsOneWidget);
        await tester.tap(find.text('工作资料'));
        await tester.pumpAndSettle();
        expect(controller.selectedSourceId, 's2');
        expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsNothing);
        expect(find.byType(ModalBarrier).hitTestable(), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('上传中进度叠层、失败重试与选图警告横幅均使用 Luma 组件且无溢出', (tester) async {
      final uploads = _ControlledUploadRepository();
      final picker = _FakePicker([
        _image('/tmp/ok.jpg', bytes: 4096),
        _image('/tmp/oversize.jpg', bytes: 0),
      ]);
      final controller = _buildController(
        sources: [_source('s1', '家庭相册')],
        picker: picker,
        uploads: uploads,
      );
      await _pumpUploadPage(
        tester,
        controller: controller,
        size: const Size(390, 844),
      );

      // 0 字节文件被剔除后以 LumaBanner 警告态提示并可点「关闭」消除。
      expect(find.byType(LumaBanner), findsOneWidget);
      expect(find.text('选图提示'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(find.text('选图提示'), findsNothing);

      // 开始上传后显示上传中进度与禁用态操作栏。
      uploads.failNext = true;
      await tester.tap(find.text('开始上传（1）'));
      await tester.pump();
      uploads.emitProgress(2048, 4096);
      await tester.pump();
      expect(find.text('上传中...'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('上传中 50%'), findsOneWidget);
      final addBtn = tester.widget<LumaButton>(
        find.widgetWithText(LumaButton, '继续添加'),
      );
      expect(addBtn.onPressed, isNull);

      // 本次失败后展示失败角标与错误说明，并切换主操作为「重试失败」。
      uploads.finishCurrent();
      await tester.pumpAndSettle();
      expect(find.byTooltip('失败，可在下方重试'), findsOneWidget);
      expect(find.text('重试失败'), findsOneWidget);

      // 点击重试失败后成功，显示「已上传」与「完成」。
      uploads.failNext = false;
      await tester.tap(find.text('重试失败'));
      await tester.pump();
      uploads.finishCurrent();
      await tester.pumpAndSettle();
      expect(find.byTooltip('已上传'), findsOneWidget);
      expect(find.text('已上传'), findsOneWidget);
      expect(find.text('完成'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('待传队列按 Escape 弹出离开确认抽屉，再次 Escape 关闭确认无遮罩残影', (tester) async {
      final controller = _buildController(
        sources: [_source('s1', '家庭相册')],
        picker: _FakePicker([_image('/tmp/pending.jpg', bytes: 2048)]),
      );
      await _pumpUploadPage(
        tester,
        controller: controller,
        size: const Size(390, 844),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('放弃上传？'), findsOneWidget);
      expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('放弃上传？'), findsNothing);
      expect(find.byType(ModalBarrier).hitTestable(), findsNothing);
      expect(find.text('pending.jpg'), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      testWidgets('320px 最窄屏 1.5x 大字号 (${brightness.name}) 下无溢出', (
        tester,
      ) async {
        final controller = _buildController(
          sources: [_source('s1', '家庭照片目录')],
          picker: _FakePicker([
            _image('/tmp/a.jpg', bytes: 1024),
            _image('/tmp/b.jpg', bytes: 2048),
            _image('/tmp/c.jpg', bytes: 3072),
          ]),
        );
        await _pumpUploadPage(
          tester,
          controller: controller,
          size: const Size(320, 640),
          brightness: brightness,
          textScale: 1.5,
        );
        expect(find.byType(UploadQueueTile), findsNWidgets(3));
        expect(find.text('开始上传（3）'), findsOneWidget);
        expect(find.text('继续添加'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('未登录进入上传路由兜底页使用 LumaTopBar.detail 与 LumaButton 返回', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      final rootKey = GlobalKey<NavigatorState>();
      final router = GoRouter(
        navigatorKey: rootKey,
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: Center(
                child: LumaButton(
                  label: '进入上传',
                  onPressed: () =>
                      unawaited(context.pushNamed<bool>(AppRoute.imageUpload)),
                ),
              ),
            ),
          ),
          ...buildMediaRoutes(dependencies, rootKey),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp.router(
            theme: LumaTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('进入上传'));
      await tester.pumpAndSettle();
      expect(find.text('上传暂不可用'), findsOneWidget);
      expect(find.byType(LumaTopBar), findsOneWidget);
      expect(find.widgetWithText(LumaButton, '返回'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);

      await tester.tap(find.widgetWithText(LumaButton, '返回'));
      await tester.pumpAndSettle();
      expect(find.text('进入上传'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('迁移后的四类共享弹层（手机/宽屏/TV 与浅深主题）', () {
    for (final scenario in [
      (size: const Size(390, 844), sheetKey: 'luma-sheet-bottom'),
      (size: const Size(1280, 800), sheetKey: 'luma-sheet-dialog'),
    ]) {
      for (final brightness in Brightness.values) {
        testWidgets(
          'showConfirmationDialog ${scenario.size.width} ${brightness.name} 支持确认、取消与 Escape',
          (tester) async {
            bool? lastResult;
            await _pumpDialogHost(
              tester,
              size: scenario.size,
              brightness: brightness,
              onTrigger: (context) async {
                lastResult = await showConfirmationDialog(
                  context,
                  title: '断开服务器？',
                  message: '断开后需要重新连接。',
                  confirmLabel: '断开',
                  destructive: true,
                );
              },
            );

            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            expect(find.byKey(ValueKey(scenario.sheetKey)), findsOneWidget);
            expect(find.byType(AlertDialog), findsNothing);
            expect(find.byType(FilledButton), findsNothing);
            expect(find.byType(TextButton), findsNothing);

            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(lastResult, isFalse);
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);

            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('断开'));
            await tester.pumpAndSettle();
            expect(lastResult, isTrue);
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets(
          'confirmImageDeletion ${scenario.size.width} ${brightness.name} 单张/多张文案、零值保护与 Escape',
          (tester) async {
            var count = 0;
            bool? lastResult;
            await _pumpDialogHost(
              tester,
              size: scenario.size,
              brightness: brightness,
              onTrigger: (context) async {
                lastResult = await confirmImageDeletion(context, count: count);
              },
            );

            // count <= 0 直接返回 false 不开弹层。
            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            expect(lastResult, isFalse);
            expect(find.byKey(ValueKey(scenario.sheetKey)), findsNothing);

            // 单张删除标题与 Escape 返回 false。
            count = 1;
            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            expect(find.text('删除这张图片？'), findsOneWidget);
            expect(find.byKey(ValueKey(scenario.sheetKey)), findsOneWidget);
            expect(find.byType(AlertDialog), findsNothing);
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(lastResult, isFalse);
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);

            // 多张删除标题与点击「永久删除」返回 true。
            count = 3;
            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            expect(find.text('删除 3 张图片？'), findsOneWidget);
            await tester.tap(find.text('永久删除'));
            await tester.pumpAndSettle();
            expect(lastResult, isTrue);
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets(
          'showServerAliasDialog ${scenario.size.width} ${brightness.name} 恢复默认、保存与 Escape',
          (tester) async {
            String? result = 'unset';
            await _pumpDialogHost(
              tester,
              size: scenario.size,
              brightness: brightness,
              onTrigger: (context) async {
                result = await showServerAliasDialog(context, '客厅主机');
              },
            );

            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            expect(find.byKey(ValueKey(scenario.sheetKey)), findsOneWidget);
            expect(find.byType(LumaTextField), findsOneWidget);
            expect(find.byType(AlertDialog), findsNothing);
            expect(find.byType(FilledButton), findsNothing);
            expect(find.byType(TextButton), findsNothing);

            await tester.tap(find.text('恢复默认'));
            await tester.pumpAndSettle();
            expect(result, '');
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);

            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField), '书房影音');
            await tester.tap(find.text('保存'));
            await tester.pumpAndSettle();
            expect(result, '书房影音');

            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(result, isNull);
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets(
          'showAboutLumaDialog ${scenario.size.width} ${brightness.name} 保留品牌标识、声明与关闭',
          (tester) async {
            await _pumpDialogHost(
              tester,
              size: scenario.size,
              brightness: brightness,
              onTrigger: (context) async => showAboutLumaDialog(context),
            );

            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            expect(find.byKey(ValueKey(scenario.sheetKey)), findsOneWidget);
            expect(find.byType(AlertDialog), findsNothing);
            expect(find.byType(FilledButton), findsNothing);
            expect(find.byType(TextButton), findsNothing);
            final mark = tester.widget<BrandMark>(find.byType(BrandMark));
            expect(mark.variant, BrandMarkVariant.horizontal);
            expect(mark.height, 32);
            expect(find.textContaining(AppMetadata.version), findsOneWidget);
            expect(
              find.textContaining(AppMetadata.companyName),
              findsOneWidget,
            );
            expect(find.textContaining('MiSans'), findsOneWidget);
            expect(find.textContaining('Xray-core'), findsOneWidget);

            await tester.tap(find.text('知道了'));
            await tester.pumpAndSettle();
            expect(find.byKey(ValueKey(scenario.sheetKey)), findsNothing);
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);

            await tester.tap(find.text('触发'));
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(find.byKey(ValueKey(scenario.sheetKey)), findsNothing);
            expect(find.byType(ModalBarrier).hitTestable(), findsNothing);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('TV 端确认、删除与许可页均遵守焦点不变量且零裸 Material 按钮', (tester) async {
      LicenseRegistry.reset();
      addTearDown(LicenseRegistry.reset);
      LicenseRegistry.addLicense(
        () => Stream.value(
          const LicenseEntryWithLineBreaks(['tv_pkg'], 'TV 许可测试正文。'),
        ),
      );
      bool? confirmResult;
      bool? deleteResult;
      await _pumpDialogHost(
        tester,
        size: const Size(1280, 720),
        brightness: Brightness.dark,
        television: true,
        customBody: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LumaButton(
              label: '确认框',
              onPressed: () async {
                confirmResult = await showConfirmationDialog(
                  context,
                  title: '清理缓存？',
                  message: '清理后将重新加载缩略图。',
                  confirmLabel: '清理',
                  destructive: true,
                );
              },
            ),
            LumaButton(
              label: '删除框',
              onPressed: () async {
                deleteResult = await confirmImageDeletion(context, count: 2);
              },
            ),
            LumaButton(
              label: '关于框',
              onPressed: () => showAboutLumaDialog(context),
            ),
          ],
        ),
      );

      // 确认框默认焦点在「取消」，直接按 OK 返回 false。
      await tester.tap(find.text('确认框'));
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('取消'))).hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(confirmResult, isFalse);

      // 删除框默认焦点在「取消」，直接按 OK 返回 false。
      await tester.tap(find.text('删除框'));
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('取消'))).hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(deleteResult, isFalse);

      // 关于框打开 TV 许可页：顶部「关闭」使用 LumaButton 而非 TextButton。
      await tester.tap(find.text('关于框'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开源许可'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(LumaButton, '关闭'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      await tester.tap(find.widgetWithText(LumaButton, '关闭'));
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('开源许可'))).hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}

Future<void> _pumpUploadPage(
  WidgetTester tester, {
  required ImageUploadController controller,
  required Size size,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dependencies = AppDependencies(
    mediaRepository: MockMediaRepository(),
    connectionService: MockConnectionService(),
  );
  addTearDown(dependencies.dispose);
  dependencies.session.connect(
    const ServerProfile(
      name: '测试服',
      address: 'http://test',
      token: 't',
      hostName: 'test',
      userId: 'u1',
    ),
  );
  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp(
        theme: brightness == Brightness.dark
            ? LumaTheme.dark()
            : LumaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ImageUploadPage(controller: controller),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpDialogHost(
  WidgetTester tester, {
  required Size size,
  required Brightness brightness,
  Future<void> Function(BuildContext context)? onTrigger,
  Widget Function(BuildContext context)? customBody,
  bool television = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dependencies = AppDependencies(
    mediaRepository: MockMediaRepository(),
    connectionService: MockConnectionService(),
    deviceProfile: television
        ? AppDeviceProfile.television
        : AppDeviceProfile.standard,
  );
  addTearDown(dependencies.dispose);
  final base = brightness == Brightness.dark
      ? LumaTheme.dark()
      : LumaTheme.light();
  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp(
        theme: television ? applyTvTheme(base) : base,
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) =>
                  customBody?.call(context) ??
                  LumaButton(
                    label: '触发',
                    onPressed: () => unawaited(onTrigger!(context)),
                  ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ImageUploadController _buildController({
  List<Source> sources = const [],
  _FakePicker? picker,
  ImageUploadRepository? uploads,
  _MemoryTargetStore? targets,
}) {
  return ImageUploadController(
    sources: _StaticSourceRepository(sources),
    uploads: uploads ?? (_ControlledUploadRepository()..autoComplete = true),
    picker: picker ?? _FakePicker(const []),
    targets: targets ?? _MemoryTargetStore(),
    identityKey: 'origin|u1',
    apiEpochProvider: () => 1,
  );
}

Source _source(String id, String name) => Source(
  id: id,
  name: name,
  type: 'local',
  libraryKind: 'personal',
  enabled: true,
  status: 'online',
  lastScanId: null,
  lastSeenAt: null,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

LocalImage _image(String path, {int bytes = 1024}) => LocalImage(
  path: path,
  filename: path.split('/').last,
  contentLength: bytes,
  openRead: () => Stream<List<int>>.fromIterable([List<int>.filled(bytes, 1)]),
);

class _StaticSourceRepository implements SourceRepository {
  _StaticSourceRepository(this._items);

  final List<Source> _items;

  @override
  Future<Source?> find(String id) async {
    for (final source in _items) {
      if (source.id == id) return source;
    }
    return null;
  }

  @override
  Future<List<Source>> list({bool refresh = false}) async => _items;
}

class _FakePicker implements LocalImagePicker {
  _FakePicker(this._images);

  final List<LocalImage> _images;

  @override
  Future<List<LocalImage>?> pick() async => _images;
}

class _ControlledUploadRepository implements ImageUploadRepository {
  bool autoComplete = false;
  bool failNext = false;
  Completer<void>? _pending;
  void Function(int sent, int total)? _activeProgress;

  void emitProgress(int sent, int total) => _activeProgress?.call(sent, total);

  void finishCurrent() {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  @override
  Future<ImageUploadResult> upload({
    required String sourceId,
    required String filename,
    required Stream<List<int>> stream,
    required int contentLength,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    await for (final _ in stream) {}
    if (!autoComplete) {
      _activeProgress = onProgress;
      _pending = Completer<void>();
      await _pending!.future;
    }
    if (failNext) {
      throw DioException(
        requestOptions: RequestOptions(path: '/upload'),
        type: DioExceptionType.connectionError,
      );
    }
    onProgress?.call(contentLength, contentLength);
    return ImageUploadResult(mediaId: 'm-$filename', filename: filename);
  }
}

class _MemoryTargetStore implements UploadTargetStore {
  final _map = <String, String>{};

  void seed(String identityKey, String sourceId) =>
      _map[identityKey] = sourceId;

  @override
  Future<void> clear(String identityKey) async => _map.remove(identityKey);

  @override
  Future<String?> read(String identityKey) async => _map[identityKey];

  @override
  Future<void> write(String identityKey, String sourceId) async =>
      _map[identityKey] = sourceId;
}
