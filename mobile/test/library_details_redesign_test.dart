// 照片页、个人视频页、画廊内置信息面板与单条详情页重构验证测试：
// 覆盖 320px / 390×844 / 960×640 / 1280×800 与浅深双主题的布局结构、顶栏几何对齐、
// 分段筛选栏、照片长按进多选与悬浮选择条、桌面右键菜单、画廊内置信息面板就地查看/编辑/删图/搜标签，
// 以及详情页统一 LumaKeyValueList 信息表、从头播放显隐与笔记弹层。
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/api_tag.dart';
import 'package:luma/data/models/media_filter.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/features/details/dialogs/image_preview_dialog.dart';
import 'package:luma/features/details/media_detail_page.dart';
import 'package:luma/features/library/library_page.dart';
import 'package:luma/features/library/widgets/library_sort_button.dart';
import 'package:luma/features/shell/app_destination.dart';
import 'package:luma/shared/interaction/luma_focusable_surface.dart';
import 'package:luma/shared/media/image_gallery_controller.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  void setSurface(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('照片页顶栏、贴顶筛选栏与长按多选', () {
    for (final (size, dark) in [
      (const Size(320, 640), false),
      (const Size(390, 844), false),
      (const Size(1280, 800), true),
    ]) {
      testWidgets('顶栏最多两颗圆钮且无裸 AppBar ${size.width}x${size.height} dark=$dark', (
        tester,
      ) async {
        setSurface(tester, size);
        final repo = _RedesignMediaRepository();
        final deps = AppDependencies(
          mediaRepository: repo,
          connectionService: MockConnectionService(),
        );
        addTearDown(deps.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: deps,
            child: MaterialApp(
              theme: dark ? LumaTheme.dark() : LumaTheme.light(),
              home: LibraryPage(
                inShell: true,
                type: MediaType.image,
                onOpenMedia: (_, {heroTag}) {},
                onOpenSearch: () {},
                onUploadImages: () async => false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(LumaTopBar), findsOneWidget);
        expect(find.text('照片'), findsOneWidget);
        expect(find.text('图片库'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(LumaTopBar),
            matching: find.byType(LumaIconButton),
          ),
          findsNWidgets(2),
        );
        expect(find.byTooltip('上传图片'), findsOneWidget);
        expect(find.byTooltip('选择照片'), findsOneWidget);
        expect(find.byType(LumaSegmented<bool>), findsOneWidget);
        expect(find.text('最新'), findsOneWidget);

        // 长按首张照片直接进入多选态并展示悬浮选择胶囊栏。
        final tile = find.byKey(const ValueKey('photo-1'));
        expect(tile, findsOneWidget);
        await tester.longPress(tile);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('library-selection-bar')), findsOneWidget);
        expect(find.text('已选 1 项'), findsOneWidget);
        expect(find.text('删除(1)'), findsOneWidget);

        // 点击「取消」退出选择态。
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('library-selection-bar')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('桌面端右键照片弹出快捷操作并可就地打开信息面板', (tester) async {
      setSurface(tester, const Size(1280, 800));
      final repo = _RedesignMediaRepository();
      final deps = AppDependencies(
        mediaRepository: repo,
        connectionService: MockConnectionService(),
      );
      addTearDown(deps.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: deps,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: LibraryPage(
              inShell: true,
              type: MediaType.image,
              onOpenMedia: (_, {heroTag}) {},
              onOpenSearch: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tile = find.byKey(const ValueKey('photo-1'));
      expect(tile, findsOneWidget);
      await tester.tap(tile, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      expect(find.text('查看信息'), findsOneWidget);
      expect(find.text('选择'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);

      await tester.tap(find.text('查看信息'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('image-info-sheet')), findsOneWidget);
      expect(find.text('详细信息'), findsOneWidget);
      expect(find.byType(LumaKeyValueList), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final size in [const Size(390, 844), const Size(320, 640)]) {
      testWidgets('窄屏照片页分段与排序折行落于顶栏内并左右齐平 ${size.width}x${size.height}', (
        tester,
      ) async {
        setSurface(tester, size);
        final repo = _RedesignMediaRepository();
        final deps = AppDependencies(
          mediaRepository: repo,
          connectionService: MockConnectionService(),
        );
        addTearDown(deps.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: deps,
            child: MaterialApp(
              theme: LumaTheme.light(),
              home: LibraryPage(
                inShell: true,
                type: MediaType.image,
                onOpenMedia: (_, {heroTag}) {},
                onOpenSearch: () {},
                onUploadImages: () async => false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final topBar = find.byType(LumaTopBar);
        final title = find.descendant(of: topBar, matching: find.text('照片'));
        final segmented = find.descendant(
          of: topBar,
          matching: find.byType(LumaSegmented<bool>),
        );
        final sort = find.descendant(
          of: topBar,
          matching: find.byType(LibrarySortButton),
        );
        final selectButton = find.descendant(
          of: topBar,
          matching: find.byWidgetPredicate(
            (w) => w is LumaIconButton && w.tooltip == '选择照片',
          ),
        );

        expect(segmented, findsOneWidget);
        expect(sort, findsOneWidget);

        final titleRect = tester.getRect(title);
        final segmentRect = tester.getRect(segmented);
        final sortRect = tester.getRect(sort);
        final selectRect = tester.getRect(selectButton);

        expect(segmentRect.top, greaterThanOrEqualTo(selectRect.bottom));
        expect(sortRect.top, greaterThanOrEqualTo(selectRect.bottom));
        expect(
          (segmentRect.left - titleRect.left).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(
          (sortRect.right - selectRect.right).abs(),
          lessThanOrEqualTo(1.0),
        );
        if (size.width >= 390) {
          expect(
            (segmentRect.center.dy - sortRect.center.dy).abs(),
            lessThanOrEqualTo(1.0),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }

    for (final (size, dark) in [
      (const Size(960, 640), false),
      (const Size(1280, 800), true),
    ]) {
      testWidgets(
        '宽屏照片页标题、分段、排序与操作钮单行垂直居中对齐 ${size.width}x${size.height} dark=$dark',
        (tester) async {
          setSurface(tester, size);
          final repo = _RedesignMediaRepository();
          final deps = AppDependencies(
            mediaRepository: repo,
            connectionService: MockConnectionService(),
          );
          addTearDown(deps.dispose);

          await tester.pumpWidget(
            AppScope(
              dependencies: deps,
              child: MaterialApp(
                theme: dark ? LumaTheme.dark() : LumaTheme.light(),
                home: LibraryPage(
                  inShell: true,
                  type: MediaType.image,
                  onOpenMedia: (_, {heroTag}) {},
                  onOpenSearch: () {},
                  onUploadImages: () async => false,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final topBar = find.byType(LumaTopBar);
          final title = find.descendant(of: topBar, matching: find.text('照片'));
          final segmented = find.descendant(
            of: topBar,
            matching: find.byType(LumaSegmented<bool>),
          );
          final track = find.descendant(
            of: segmented,
            matching: find.byKey(const ValueKey('luma-segmented-track')),
          );
          final sort = find.descendant(
            of: topBar,
            matching: find.byType(LibrarySortButton),
          );
          final uploadButton = find.descendant(
            of: topBar,
            matching: find.byWidgetPredicate(
              (w) => w is LumaIconButton && w.tooltip == '上传图片',
            ),
          );
          final selectButton = find.descendant(
            of: topBar,
            matching: find.byWidgetPredicate(
              (w) => w is LumaIconButton && w.tooltip == '选择照片',
            ),
          );
          final uploadCircle = find.descendant(
            of: uploadButton,
            matching: find.byType(AnimatedContainer),
          );

          expect(segmented, findsOneWidget);
          expect(track, findsOneWidget);
          expect(sort, findsOneWidget);
          expect(uploadCircle, findsOneWidget);

          final titleRect = tester.getRect(title);
          final segmentRect = tester.getRect(segmented);
          final trackRect = tester.getRect(track);
          final sortRect = tester.getRect(sort);
          final uploadRect = tester.getRect(uploadButton);
          final selectRect = tester.getRect(selectButton);
          final uploadCircleRect = tester.getRect(uploadCircle);

          expect(segmentRect.left, greaterThan(titleRect.right));
          expect(sortRect.left, greaterThan(segmentRect.right));
          expect(sortRect.right, lessThan(uploadRect.left));
          expect(uploadRect.right, lessThan(selectRect.left));

          expect(
            (segmentRect.center.dy - titleRect.center.dy).abs(),
            lessThanOrEqualTo(1.0),
          );
          expect(
            (sortRect.center.dy - titleRect.center.dy).abs(),
            lessThanOrEqualTo(1.0),
          );
          expect(
            (uploadRect.center.dy - titleRect.center.dy).abs(),
            lessThanOrEqualTo(1.0),
          );
          expect(
            (selectRect.center.dy - titleRect.center.dy).abs(),
            lessThanOrEqualTo(1.0),
          );
          expect(
            (trackRect.top - uploadCircleRect.top).abs(),
            lessThanOrEqualTo(0.5),
          );
          expect(
            (trackRect.bottom - uploadCircleRect.bottom).abs(),
            lessThanOrEqualTo(0.5),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('极窄屏 320x640 且 1.5x 文字缩放下照片页顶栏无溢出', (tester) async {
      setSurface(tester, const Size(320, 640));
      final repo = _RedesignMediaRepository();
      final deps = AppDependencies(
        mediaRepository: repo,
        connectionService: MockConnectionService(),
      );
      addTearDown(deps.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: deps,
          child: MaterialApp(
            theme: LumaTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: LibraryPage(
              inShell: true,
              type: MediaType.image,
              onOpenMedia: (_, {heroTag}) {},
              onOpenSearch: () {},
              onUploadImages: () async => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final topBar = find.byType(LumaTopBar);
      final segmented = find.descendant(
        of: topBar,
        matching: find.byType(LumaSegmented<bool>),
      );
      final sort = find.descendant(
        of: topBar,
        matching: find.byType(LibrarySortButton),
      );
      final selectButton = find.descendant(
        of: topBar,
        matching: find.byWidgetPredicate(
          (w) => w is LumaIconButton && w.tooltip == '选择照片',
        ),
      );

      expect(segmented, findsOneWidget);
      expect(sort, findsOneWidget);
      expect(
        tester.getRect(segmented).top,
        greaterThanOrEqualTo(tester.getRect(selectButton).bottom),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('个人视频页独立返回顶栏与响应式筛选条', () {
    for (final (size, expectSegmented) in [
      (const Size(320, 640), false),
      (const Size(390, 844), false),
      (const Size(1280, 800), true),
    ]) {
      testWidgets('个人视频布局与筛选条无溢出 ${size.width}x${size.height}', (tester) async {
        setSurface(tester, size);
        final repo = _RedesignMediaRepository();
        final deps = AppDependencies(
          mediaRepository: repo,
          connectionService: MockConnectionService(),
        );
        addTearDown(deps.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: deps,
            child: MaterialApp(
              theme: size.width > 600 ? LumaTheme.dark() : LumaTheme.light(),
              home: LibraryPage(
                type: MediaType.video,
                fixedLibraryKind: 'personal',
                title: '个人视频',
                onOpenMedia: (_, {heroTag}) {},
                onOpenSearch: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(LumaTopBar), findsOneWidget);
        expect(find.text('个人视频'), findsOneWidget);
        expect(find.byTooltip('搜索'), findsOneWidget);
        expect(
          find.byType(LumaSegmented<WatchStatus?>),
          expectSegmented ? findsOneWidget : findsNothing,
        );
        if (size.width >= 360) {
          // 正常手机与宽屏顶栏只保留单颗搜索按钮，不出现额外溢出菜单。
          expect(
            find.descendant(
              of: find.byType(LumaTopBar),
              matching: find.byType(LumaIconButton),
            ),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('宽屏个人视频页分段左齐返回钮、排序右齐搜索钮且同行居中', (tester) async {
      setSurface(tester, const Size(1280, 800));
      final repo = _RedesignMediaRepository();
      final deps = AppDependencies(
        mediaRepository: repo,
        connectionService: MockConnectionService(),
      );
      addTearDown(deps.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: deps,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: LibraryPage(
              type: MediaType.video,
              fixedLibraryKind: 'personal',
              title: '个人视频',
              onOpenMedia: (_, {heroTag}) {},
              onOpenSearch: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final topBar = find.byType(LumaTopBar);
      final backButton = find.descendant(
        of: topBar,
        matching: find.byWidgetPredicate(
          (w) => w is LumaFocusableSurface && w.label == '返回',
        ),
      );
      final searchButton = find.descendant(
        of: topBar,
        matching: find.byWidgetPredicate(
          (w) => w is LumaIconButton && w.tooltip == '搜索',
        ),
      );
      final segmented = find.byType(LumaSegmented<WatchStatus?>);
      final sort = find.byType(LibrarySortButton);

      expect(backButton, findsOneWidget);
      expect(searchButton, findsOneWidget);
      expect(segmented, findsOneWidget);
      expect(sort, findsOneWidget);

      final backRect = tester.getRect(backButton);
      final searchRect = tester.getRect(searchButton);
      final segmentRect = tester.getRect(segmented);
      final sortRect = tester.getRect(sort);

      expect(
        (segmentRect.left - backRect.left).abs(),
        lessThanOrEqualTo(1.0),
      );
      expect(
        (sortRect.right - searchRect.right).abs(),
        lessThanOrEqualTo(1.0),
      );
      expect(
        (segmentRect.center.dy - sortRect.center.dy).abs(),
        lessThanOrEqualTo(1.0),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('窄屏个人视频页首枚筛选胶囊左齐返回钮且横滚条贴边无硬裁切', (tester) async {
      setSurface(tester, const Size(390, 844));
      final repo = _RedesignMediaRepository();
      final deps = AppDependencies(
        mediaRepository: repo,
        connectionService: MockConnectionService(),
      );
      addTearDown(deps.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: deps,
          child: MaterialApp(
            theme: LumaTheme.light(),
            home: LibraryPage(
              type: MediaType.video,
              fixedLibraryKind: 'personal',
              title: '个人视频',
              onOpenMedia: (_, {heroTag}) {},
              onOpenSearch: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final topBar = find.byType(LumaTopBar);
      final backButton = find.descendant(
        of: topBar,
        matching: find.byWidgetPredicate(
          (w) => w is LumaFocusableSurface && w.label == '返回',
        ),
      );
      final firstPill = find.widgetWithText(LumaPill, '全部');
      final scrollBar = find.ancestor(
        of: firstPill,
        matching: find.byType(SingleChildScrollView),
      );

      expect(backButton, findsOneWidget);
      expect(firstPill, findsOneWidget);
      expect(scrollBar, findsOneWidget);

      final backRect = tester.getRect(backButton);
      final firstPillRect = tester.getRect(firstPill);
      final scrollRect = tester.getRect(scrollBar);

      expect(
        (firstPillRect.left - backRect.left).abs(),
        lessThanOrEqualTo(1.0),
      );
      expect(scrollRect.left, equals(0.0));
      expect(scrollRect.right, equals(390.0));
      expect(tester.takeException(), isNull);
    });
  });

  group('画廊内置信息面板（ImageInfoSheet）', () {
    for (final (size, sheetKey) in [
      (const Size(390, 844), const ValueKey('luma-sheet-bottom')),
      (const Size(1280, 800), const ValueKey('luma-sheet-dialog')),
    ]) {
      testWidgets('点击 ⓘ 就地弹出信息面板、收藏与笔记实时更新，关闭后停留在原照片 $size', (
        tester,
      ) async {
        setSurface(tester, size);
        final repo = _RedesignMediaRepository();
        final deps = AppDependencies(
          mediaRepository: repo,
          connectionService: MockConnectionService(),
        );
        addTearDown(deps.dispose);
        await deps.media.load();
        final photos = repo.photos;
        final gallery = ImageGalleryController(
          items: photos,
          initialId: photos.first.id,
          isRemoved: deps.media.isDeleted,
        );
        addTearDown(gallery.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: deps,
            child: MaterialApp(
              theme: size.width > 600 ? LumaTheme.dark() : LumaTheme.light(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: LumaButton(
                      label: '打开画廊',
                      onPressed: () => showImagePreviewDialog(
                        context,
                        photos.first,
                        gallery: gallery,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('打开画廊'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('详情'));
        await tester.pumpAndSettle();

        expect(find.byKey(sheetKey), findsOneWidget);
        expect(find.byKey(const ValueKey('image-info-sheet')), findsOneWidget);
        expect(find.byType(ImagePreviewDialog), findsOneWidget);
        expect(find.textContaining('4K'), findsWidgets);
        expect(find.byType(LumaKeyValueList), findsOneWidget);

        // 面板内切换收藏应立即更新为「已收藏」。
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('image-info-sheet')),
            matching: find.text('收藏'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('image-info-sheet')),
            matching: find.text('已收藏'),
          ),
          findsOneWidget,
        );

        // 面板内编辑笔记并保存，关闭编辑框后信息面板实时展示新笔记。
        await tester.tap(find.text('添加笔记'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '秋日海岸日落');
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        expect(find.text('秋日海岸日落'), findsOneWidget);

        // Escape 关闭信息面板后，仍停留在同一张照片的预览内。
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('image-info-sheet')), findsNothing);
        expect(find.byType(ImagePreviewDialog), findsOneWidget);
        expect(gallery.currentItem!.id, photos.first.id);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('信息面板内删图自动推进到画廊下一张，点击标签跳转搜索并写入 tagId', (tester) async {
      setSurface(tester, const Size(1280, 800));
      final repo = _RedesignMediaRepository();
      final deps = AppDependencies(
        mediaRepository: repo,
        connectionService: MockConnectionService(),
      );
      addTearDown(deps.dispose);
      await deps.media.load();
      final photos = repo.photos;
      final gallery = ImageGalleryController(
        items: photos,
        initialId: photos.first.id,
        isRemoved: deps.media.isDeleted,
      );
      addTearDown(gallery.dispose);

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: LumaButton(
                label: '打开画廊',
                onPressed: () => showImagePreviewDialog(
                  context,
                  photos.first,
                  gallery: gallery,
                ),
              ),
            ),
          ),
          GoRoute(
            name: AppDestination.search.routeName,
            path: AppDestination.search.path,
            builder: (_, _) => const Scaffold(body: Text('搜索目的地')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: deps,
          child: MaterialApp.router(
            theme: LumaTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开画廊'));
      await tester.pumpAndSettle();

      // 面板内删除第一张图：推进到第二张图并保持画廊打开。
      await tester.tap(find.byTooltip('详情'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('image-info-sheet')),
          matching: find.text('删除'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('永久删除'));
      await tester.pumpAndSettle();

      expect(deps.media.isDeleted('photo-1'), isTrue);
      expect(gallery.currentItem!.id, 'photo-2');
      expect(find.byType(ImagePreviewDialog), findsOneWidget);

      // 再次打开信息面板点击标签胶囊：关闭面板与预览并进入搜索。
      await tester.tap(find.byTooltip('详情'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(LumaPill, '海边'));
      await tester.pumpAndSettle();

      expect(find.byType(ImagePreviewDialog), findsNothing);
      expect(find.text('搜索目的地'), findsOneWidget);
      expect(deps.searchRequest.value?.label, '海边');
      expect(deps.searchRequest.value?.tagId, 'tag-sea');
      expect(tester.takeException(), isNull);
    });
  });

  group('MediaDetailPage 重构：顶栏、信息卡、从头播放与笔记弹层', () {
    for (final (size, dark) in [
      (const Size(390, 844), false),
      (const Size(1280, 800), true),
    ]) {
      testWidgets('视频详情使用 LumaTopBar、统一信息表并按进度显隐「从头播放」 $size', (tester) async {
        setSurface(tester, size);
        final repo = _RedesignMediaRepository();
        final deps = AppDependencies(
          mediaRepository: repo,
          connectionService: MockConnectionService(),
        );
        addTearDown(deps.dispose);

        final inProgressVideo = repo.videoWithProgress;
        await tester.pumpWidget(
          AppScope(
            dependencies: deps,
            child: MaterialApp(
              theme: dark ? LumaTheme.dark() : LumaTheme.light(),
              home: MediaDetailPage(
                mediaId: inProgressVideo.id,
                initialItem: inProgressVideo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(LumaTopBar), findsOneWidget);
        expect(find.text('媒体详情'), findsNothing);
        expect(find.text(inProgressVideo.title), findsWidgets);
        expect(find.text('继续观看'), findsOneWidget);
        expect(find.text('从头播放'), findsOneWidget);
        expect(find.byType(LumaKeyValueList), findsOneWidget);
        expect(find.text('信息'), findsOneWidget);
        expect(find.widgetWithText(LumaPill, '海边'), findsOneWidget);

        // 点击编辑打开 LumaSheet 笔记编辑器，保存后更新页面内容。
        final editButton = find.text('编辑');
        await tester.ensureVisible(editButton);
        await tester.tap(editButton);
        await tester.pumpAndSettle();
        expect(find.byType(LumaTextField), findsOneWidget);
        await tester.enterText(find.byType(TextField), '值得重看的一段纪录片');
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        expect(find.text('值得重看的一段纪录片'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('未观看视频隐藏「从头播放」，刷新失败显示 LumaBanner 且保留旧内容', (tester) async {
      setSurface(tester, const Size(390, 844));
      final repo = _RedesignMediaRepository()..failDetail = true;
      final deps = AppDependencies(
        mediaRepository: repo,
        connectionService: MockConnectionService(),
      );
      addTearDown(deps.dispose);

      final freshVideo = repo.freshVideo;
      await tester.pumpWidget(
        AppScope(
          dependencies: deps,
          child: MaterialApp(
            theme: LumaTheme.light(),
            home: MediaDetailPage(
              mediaId: freshVideo.id,
              initialItem: freshVideo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('播放'), findsOneWidget);
      expect(find.text('从头播放'), findsNothing);
      expect(find.byType(LumaBanner), findsOneWidget);
      expect(find.text('详情刷新失败'), findsOneWidget);
      expect(find.text(freshVideo.title), findsWidgets);
      expect(find.byType(MaterialBanner), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

class _RedesignMediaRepository extends MockMediaRepository {
  bool failDetail = false;

  final List<MediaItem> photos = [
    MediaItem(
      id: 'photo-1',
      title: '黄昏海岸',
      type: MediaType.image,
      duration: Duration.zero,
      resolution: '3840x2160',
      format: 'JPG',
      fileSize: '4.2 MB',
      directory: '/photos/2026',
      filename: 'sunset.jpg',
      sourceName: '家庭相册',
      tags: const ['海边'],
      addedAt: DateTime(2026, 7, 15),
      artSeed: 1,
      aspectRatio: 4 / 3,
    ),
    MediaItem(
      id: 'photo-2',
      title: '清晨松林',
      type: MediaType.image,
      duration: Duration.zero,
      resolution: '1920x1080',
      format: 'PNG',
      fileSize: '2.1 MB',
      directory: '/photos/2026',
      filename: 'forest.png',
      sourceName: '家庭相册',
      tags: const ['海边'],
      addedAt: DateTime(2026, 7, 14),
      artSeed: 2,
      aspectRatio: 3 / 4,
    ),
  ];

  MediaItem videoWithProgress = MediaItem(
    id: 'video-progress',
    title: '山谷航拍纪实',
    type: MediaType.video,
    libraryKind: 'personal',
    duration: const Duration(minutes: 24),
    resolution: '3840x2160',
    format: 'MP4',
    fileSize: '1.8 GB',
    directory: '/videos/personal',
    filename: 'valley_4k.mp4',
    sourceName: '家庭影音',
    tags: const ['海边'],
    addedAt: DateTime(2026, 8, 1),
    artSeed: 3,
    progress: 0.35,
  );

  final MediaItem freshVideo = MediaItem(
    id: 'video-fresh',
    title: '春日露营片段',
    type: MediaType.video,
    libraryKind: 'personal',
    duration: const Duration(minutes: 12),
    resolution: '1920x1080',
    format: 'MP4',
    fileSize: '640 MB',
    directory: '/videos/personal',
    filename: 'camping.mp4',
    sourceName: '家庭影音',
    tags: const [],
    addedAt: DateTime(2026, 8, 2),
    artSeed: 4,
    progress: 0,
  );

  @override
  Future<List<MediaItem>> loadMedia() async => [
    ...photos,
    videoWithProgress,
    freshVideo,
  ];

  @override
  Future<List<Tag>> loadTags() async => [
    Tag(
      id: 'tag-sea',
      name: '海边',
      usageCount: 3,
      revision: 1,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  ];

  @override
  Future<MediaListPage> searchPage(
    MediaFilter filter, {
    String? cursor,
    int? limit,
  }) async {
    final all = [...photos, videoWithProgress, freshVideo];
    return MediaListPage(items: filterMediaItems(all, filter), nextCursor: null);
  }

  @override
  Future<MediaItem> loadDetail(String id) async {
    if (failDetail) throw StateError('网络异常');
    for (final item in [...photos, videoWithProgress, freshVideo]) {
      if (item.id == id) return item;
    }
    return super.loadDetail(id);
  }

  @override
  Future<MediaItem> setFavorite(String id, bool value) async {
    final idx = photos.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      photos[idx] = photos[idx].copyWith(isFavorite: value);
      return photos[idx];
    }
    if (videoWithProgress.id == id) {
      videoWithProgress = videoWithProgress.copyWith(isFavorite: value);
      return videoWithProgress;
    }
    return super.setFavorite(id, value);
  }

  @override
  Future<MediaItem> saveNote(String id, String note) async {
    final idx = photos.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      photos[idx] = photos[idx].copyWith(note: note);
      return photos[idx];
    }
    if (videoWithProgress.id == id) {
      videoWithProgress = videoWithProgress.copyWith(note: note);
      return videoWithProgress;
    }
    return super.saveNote(id, note);
  }

  @override
  Future<void> deleteImage(String id) async {
    photos.removeWhere((e) => e.id == id);
  }
}
