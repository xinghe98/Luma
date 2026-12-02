// 搜索页重构回归测试：覆盖跨端（手机/桌面宽屏、深浅主题）居中胶囊搜索栏、
// 目录与媒体并行搜索分组（2:3 海报 / 16:9 视频 / 1:1 照片）、独立错误隔离与重试、
// 范围分段切换保留最近搜索、超过 12 个标签收纳至全部标签弹层以及标签跳过目录查询。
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
import 'package:luma/data/models/api_catalog.dart';
import 'package:luma/data/models/api_tag.dart';
import 'package:luma/data/models/media_filter.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/repositories/catalog_repository.dart';
import 'package:luma/features/catalog/widgets/catalog_card.dart';
import 'package:luma/features/search/search_controller.dart' as feature;
import 'package:luma/features/search/search_page.dart';
import 'package:luma/features/search/search_request.dart';
import 'package:luma/features/shell/search_return_scope.dart';
import 'package:luma/shared/interaction/tv_key_bindings.dart';
import 'package:luma/shared/media/media_card.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  for (final (label, size, brightness) in [
    ('手机浅色', const Size(390, 844), Brightness.light),
    ('手机深色', const Size(390, 844), Brightness.dark),
    ('桌面宽屏浅色', const Size(1280, 800), Brightness.light),
    ('桌面宽屏深色', const Size(1280, 800), Brightness.dark),
  ]) {
    testWidgets('$label：无 AppBar、宽屏居中限宽 720dp，并行检索并按影视/视频/照片分组', (tester) async {
      final catalogRepo = _FakeCatalogRepository(
        items: [_catalogMovie('cat-dune', '沙丘')],
      );
      final mediaRepo = _FakeSearchMediaRepository(
        items: [
          // 已被影视作品区命中的同一部电影关联视频：在「全部」下应去重。
          _mediaVideo('vid-dup', '沙丘正片', catalogItemId: 'cat-dune'),
          _mediaVideo('vid-home', '沙丘旅行剪辑'),
          _mediaPhoto('img-desert', '沙丘夕阳照片'),
        ],
      );
      final dependencies = AppDependencies(
        mediaRepository: mediaRepo,
        catalogRepository: catalogRepo,
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);

      String? openedCatalogId;
      String? openedMediaId;
      var closedSearch = false;

      await _mountSearch(
        tester,
        dependencies: dependencies,
        size: size,
        brightness: brightness,
        withReturnScope: () => closedSearch = true,
        onOpenCatalog: (item, {heroTag}) => openedCatalogId = item.id,
        onOpenMedia: (item, {heroTag}) => openedMediaId = item.id,
      );

      expect(find.byType(AppBar), findsNothing);
      expect(find.byTooltip('返回'), findsOneWidget);

      final searchFrame = find.byKey(const ValueKey('search-input-frame'));
      final frameRect = tester.getRect(searchFrame);
      final segmentedRect = tester.getRect(
        find.byKey(const ValueKey('search-scope-segmented')),
      );
      final backRect = tester.getRect(find.byTooltip('返回'));
      expect(frameRect.top, closeTo(LumaLayout.pagePaddingTop, 0.5));
      if (size.width >= LumaLayout.navigationRailBreakpoint) {
        expect(frameRect.width, lessThanOrEqualTo(720));
        expect(
          (frameRect.center.dx - size.width / 2).abs(),
          lessThanOrEqualTo(1.5),
        );
        expect(
          (segmentedRect.left - frameRect.left).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(segmentedRect.right, lessThanOrEqualTo(frameRect.right + 1.0));
      } else {
        expect(frameRect.width, greaterThan(220));
        expect(
          (segmentedRect.left - backRect.left).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(
          (segmentedRect.right - frameRect.right).abs(),
          lessThanOrEqualTo(1.0),
        );
      }

      await tester.enterText(find.byType(TextField), '沙丘');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      // 并行触发目录与媒体查询。
      expect(catalogRepo.queries, ['沙丘']);
      expect(mediaRepo.filters, hasLength(1));
      expect(mediaRepo.filters.single.text, '沙丘');

      // 分组标题与三类卡片均存在，且重复关联视频在「全部」范围已省略。
      expect(find.byKey(const ValueKey('search-catalog-section')), findsOneWidget);
      expect(find.byKey(const ValueKey('search-video-section')), findsOneWidget);
      expect(find.byType(CatalogCard), findsOneWidget);
      expect(find.text('沙丘正片'), findsNothing);
      expect(find.text('沙丘旅行剪辑'), findsOneWidget);

      // 校验影视海报为 2:3 竖向比例、视频为 16:9 横向比例。
      final catalogRect = tester.getRect(find.byType(CatalogCard));
      expect(catalogRect.height, greaterThan(catalogRect.width));
      final videoCard = tester.widget<MediaCard>(
        find.byKey(const ValueKey('vid-home')),
      );
      expect(videoCard.aspectRatio, isNull);

      // 点击影视作品回调 onOpenCatalog。
      await tester.tap(find.byType(CatalogCard));
      await tester.pump();
      expect(openedCatalogId, 'cat-dune');

      // 向下滚动展示照片分区并校验 1:1 正方形卡片与点击回调。
      final photoCardFinder = find.byKey(
        const ValueKey('search-photo-img-desert'),
      );
      await tester.scrollUntilVisible(
        photoCardFinder,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('search-photo-section')), findsOneWidget);
      expect(find.text('沙丘夕阳照片'), findsOneWidget);
      final photoCard = tester.widget<MediaCard>(photoCardFinder);
      expect(photoCard.aspectRatio, 1.0);

      await tester.tap(photoCardFinder);
      await tester.pump();
      expect(openedMediaId, 'img-desert');

      // 滚回顶部后点击返回钮关闭搜索。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 800));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回'));
      await tester.pump();
      expect(closedSearch, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (label, size, brightness) in [
    ('手机浅色 390×844', const Size(390, 844), Brightness.light),
    ('桌面最小宽屏浅色 960×640', const Size(960, 640), Brightness.light),
    ('桌面宽屏深色 1280×800', const Size(1280, 800), Brightness.dark),
  ]) {
    testWidgets('$label：搜索栏顶距统一 12dp，筛选分段与最近搜索对齐搜索框', (tester) async {
      final dependencies = AppDependencies(
        mediaRepository: _FakeSearchMediaRepository(items: const []),
        catalogRepository: _FakeCatalogRepository(items: const []),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);

      await _mountSearch(
        tester,
        dependencies: dependencies,
        size: size,
        brightness: brightness,
        withReturnScope: () {},
      );

      final frameRect = tester.getRect(
        find.byKey(const ValueKey('search-input-frame')),
      );
      final segmentedRect = tester.getRect(
        find.byKey(const ValueKey('search-scope-segmented')),
      );
      final backRect = tester.getRect(find.byTooltip('返回'));
      final isWide = size.width >= LumaLayout.navigationRailBreakpoint;

      expect(frameRect.top, closeTo(LumaLayout.pagePaddingTop, 0.5));
      if (isWide) {
        expect(
          (segmentedRect.left - frameRect.left).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(segmentedRect.right, lessThanOrEqualTo(frameRect.right + 1.0));
      } else {
        expect(
          (segmentedRect.left - backRect.left).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(
          (segmentedRect.right - frameRect.right).abs(),
          lessThanOrEqualTo(1.0),
        );
      }

      // 提交一次搜索再清空，校验最近搜索区同样沿同一左基准对齐。
      await tester.enterText(find.byType(TextField), '沙丘');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('清除搜索'));
      await tester.pumpAndSettle();

      final recentTitleRect = tester.getRect(find.text('最近搜索'));
      final expectedLeft = isWide ? frameRect.left : backRect.left;
      expect(
        (recentTitleRect.left - expectedLeft).abs(),
        lessThanOrEqualTo(1.0),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('目录失败时媒体结果照常展示并可独立重试目录', (tester) async {
    final catalogRepo = _FakeCatalogRepository(
      items: [_catalogMovie('cat-1', '星际穿越')],
      shouldFail: true,
    );
    final mediaRepo = _FakeSearchMediaRepository(
      items: [_mediaVideo('vid-1', '星际延时摄影')],
    );
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: catalogRepo,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);

    await _mountSearch(
      tester,
      dependencies: dependencies,
      size: const Size(1280, 800),
      brightness: Brightness.dark,
    );

    await tester.enterText(find.byType(TextField), '星际');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    // 媒体结果不受目录失败影响；目录分区显示行内错误横幅。
    expect(find.text('星际延时摄影'), findsOneWidget);
    final catalogBanner = find.byKey(
      const ValueKey('search-catalog-error-banner'),
    );
    expect(catalogBanner, findsOneWidget);
    expect(catalogRepo.queries, ['星际']);
    expect(mediaRepo.filters, hasLength(1));

    // 修复目录后点击目录重试，仅重拉目录而不重复请求媒体。
    catalogRepo.shouldFail = false;
    await tester.tap(
      find.descendant(of: catalogBanner, matching: find.text('重试')),
    );
    await tester.pumpAndSettle();

    expect(catalogRepo.queries, ['星际', '星际']);
    expect(mediaRepo.filters, hasLength(1));
    expect(find.byType(CatalogCard), findsOneWidget);
    expect(find.text('星际穿越'), findsOneWidget);
    expect(find.text('星际延时摄影'), findsOneWidget);
    expect(catalogBanner, findsNothing);
  });

  testWidgets('媒体失败时影视作品照常展示并可独立重试媒体', (tester) async {
    final catalogRepo = _FakeCatalogRepository(
      items: [_catalogMovie('cat-2', '银翼杀手')],
    );
    final mediaRepo = _FakeSearchMediaRepository(
      items: [_mediaPhoto('img-2', '银翼夜景')],
      shouldFail: true,
    );
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: catalogRepo,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);

    await _mountSearch(
      tester,
      dependencies: dependencies,
      size: const Size(390, 844),
      brightness: Brightness.light,
    );

    await tester.enterText(find.byType(TextField), '银翼');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.byType(CatalogCard), findsOneWidget);
    expect(find.text('银翼杀手'), findsOneWidget);
    final mediaBanner = find.byKey(const ValueKey('search-media-error-banner'));
    expect(mediaBanner, findsOneWidget);
    expect(catalogRepo.queries, ['银翼']);
    expect(mediaRepo.filters, hasLength(1));

    // 修复媒体后点击媒体重试，仅重拉媒体而不重复请求目录。
    mediaRepo.shouldFail = false;
    await tester.ensureVisible(mediaBanner);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: mediaBanner, matching: find.text('重试')),
    );
    await tester.pumpAndSettle();

    expect(catalogRepo.queries, ['银翼']);
    expect(mediaRepo.filters, hasLength(2));
    expect(find.text('银翼杀手'), findsOneWidget);
    expect(find.text('银翼夜景'), findsOneWidget);
    expect(mediaBanner, findsNothing);
  });

  testWidgets('空查询切换范围分段保持最近搜索可见，且影视空查询不发起请求', (tester) async {
    final catalogRepo = _FakeCatalogRepository(items: const []);
    final mediaRepo = _FakeSearchMediaRepository(items: const []);
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: catalogRepo,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);

    await _mountSearch(
      tester,
      dependencies: dependencies,
      size: const Size(390, 844),
      brightness: Brightness.light,
    );

    // 先提交一次关键词写入最近搜索，再清空输入。
    await tester.enterText(find.byType(TextField), '海边');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pumpAndSettle();

    expect(find.text('最近搜索'), findsOneWidget);
    expect(find.widgetWithText(LumaPill, '海边'), findsOneWidget);

    final segmented = find.byKey(const ValueKey('search-scope-segmented'));
    final catalogCallsBefore = catalogRepo.queries.length;
    final mediaCallsBefore = mediaRepo.filters.length;

    // 切至「影视」：不隐藏最近搜索，且不发起空查询请求。
    await tester.tap(find.descendant(of: segmented, matching: find.text('影视')));
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget);
    expect(find.widgetWithText(LumaPill, '海边'), findsOneWidget);
    expect(catalogRepo.queries.length, catalogCallsBefore);
    expect(mediaRepo.filters.length, mediaCallsBefore);

    // 切至「视频」与「照片」：最近搜索仍保持可见。
    await tester.tap(find.descendant(of: segmented, matching: find.text('视频')));
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget);
    expect(mediaRepo.filters.last.type, MediaType.video);

    await tester.tap(find.descendant(of: segmented, matching: find.text('照片')));
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget);
    expect(mediaRepo.filters.last.type, MediaType.image);

    // 清空最近搜索。
    await tester.tap(find.widgetWithText(LumaButton, '清空'));
    await tester.pumpAndSettle();
    expect(find.text('最近搜索'), findsNothing);
  });

  for (final (name, size) in [
    ('手机', const Size(390, 844)),
    ('宽屏', const Size(1280, 800)),
  ]) {
    testWidgets('$name超过 12 个标签时行内截断并经全部标签弹层选择，选中后跳过目录并显示提示', (tester) async {
      final catalogRepo = _FakeCatalogRepository(
        items: [_catalogMovie('cat-skip', '不应命中')],
      );
      final mediaRepo = _FakeSearchMediaRepository(
        tagCount: 18,
        items: [_mediaPhoto('img-tag', '标签命中的照片')],
      );
      final dependencies = AppDependencies(
        mediaRepository: mediaRepo,
        catalogRepository: catalogRepo,
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      await dependencies.media.load();

      await _mountSearch(
        tester,
        dependencies: dependencies,
        size: size,
        brightness: Brightness.light,
      );

      final strip = find.byKey(const ValueKey('search-tag-strip'));
      // 行内仅保留 12 个标签胶囊 + 1 个「全部标签」入口胶囊。
      expect(
        find.descendant(of: strip, matching: find.byType(LumaPill)),
        findsNWidgets(13),
      );
      expect(find.text('标签 15'), findsNothing);

      final allTagsButton = find.byKey(const ValueKey('search-all-tags-button'));
      await tester.ensureVisible(allTagsButton);
      await tester.pumpAndSettle();
      await tester.tap(allTagsButton);
      await tester.pumpAndSettle();

      // 窄屏以底部抽屉、宽屏以居中弹窗展示全部标签。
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
      expect(find.text('标签 15'), findsOneWidget);

      await tester.tap(find.widgetWithText(LumaPill, '标签 15'));
      await tester.pumpAndSettle();

      // 弹层关闭、选中标签置首可见、提示文案出现、且不请求目录接口。
      expect(find.text('标签仅筛选视频与照片'), findsOneWidget);
      expect(
        find.descendant(
          of: strip,
          matching: find.widgetWithText(LumaPill, '标签 15'),
        ),
        findsOneWidget,
      );
      expect(catalogRepo.queries, isEmpty);
      expect(mediaRepo.filters.single.tagId, 'tag-15');
      expect(find.text('标签命中的照片'), findsOneWidget);

      // 叠加文本输入同样跳过目录查询。
      await tester.enterText(find.byType(TextField), '旅行');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(catalogRepo.queries, isEmpty);
      expect(mediaRepo.filters.last.text, '旅行');
      expect(mediaRepo.filters.last.tagId, 'tag-15');
    });
  }

  testWidgets('全部分区空结果时显示统一空态并支持键盘/点击清除条件', (tester) async {
    final catalogRepo = _FakeCatalogRepository(items: const []);
    final mediaRepo = _FakeSearchMediaRepository(items: const []);
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: catalogRepo,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);

    await _mountSearch(
      tester,
      dependencies: dependencies,
      size: const Size(1280, 800),
      brightness: Brightness.dark,
    );

    await tester.enterText(find.byType(TextField), '不存在的关键词');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('没有找到匹配内容'), findsOneWidget);
    final clearBtn = find.widgetWithText(LumaButton, '清除条件');
    expect(clearBtn, findsOneWidget);

    // 验证桌面端键盘聚焦 + Enter 激活路径。
    final focus = Focus.of(
      tester.element(find.descendant(of: clearBtn, matching: find.text('清除条件'))),
    );
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('开始搜索'), findsOneWidget);
    expect(find.text('没有找到匹配内容'), findsNothing);
  });

  test('SearchController 在视频范围下保留全部匹配视频，并在仅影视范围下跳过媒体请求', () async {
    final catalogRepo = _FakeCatalogRepository(
      items: [_catalogMovie('cat-1', '沙丘')],
    );
    final mediaRepo = _FakeSearchMediaRepository(
      items: [_mediaVideo('vid-1', '沙丘正片', catalogItemId: 'cat-1')],
    );
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: catalogRepo,
      connectionService: MockConnectionService(),
    );
    final controller = feature.SearchController(
      dependencies.media,
      catalog: dependencies.catalog,
    );
    addTearDown(() {
      controller.dispose();
      dependencies.dispose();
    });

    controller.setScope(feature.SearchScope.catalog);
    controller.setQuery('沙丘');
    await Future<void>.delayed(const Duration(milliseconds: 350));

    expect(catalogRepo.queries, ['沙丘']);
    expect(mediaRepo.filters, isEmpty);
    expect(controller.catalogResults.map((item) => item.id), ['cat-1']);
    expect(controller.results, isEmpty);

    // 切到「视频」范围：展示所有匹配视频（包含带 catalogItemId 的条目）。
    controller.setScope(feature.SearchScope.video);
    await Future<void>.delayed(Duration.zero);
    expect(mediaRepo.filters, hasLength(1));
    expect(mediaRepo.filters.single.type, MediaType.video);
    expect(controller.results.map((item) => item.id), ['vid-1']);
  });

  testWidgets('跨页标签搜索请求选中对应 LumaPill 并跳过目录检索', (tester) async {
    final catalogRepo = _FakeCatalogRepository(
      items: [_catalogMovie('cat-1', '不应命中')],
    );
    final mediaRepo = _FakeSearchMediaRepository(
      tagCount: 4,
      items: [_mediaVideo('vid-tag', '标签视频')],
    );
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: catalogRepo,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);
    await dependencies.media.load();
    dependencies.searchRequest.value = const SearchRequest(
      label: '标签 1',
      tagId: 'tag-1',
    );

    await _mountSearch(
      tester,
      dependencies: dependencies,
      size: const Size(390, 844),
      brightness: Brightness.light,
    );

    final selectedPill = tester.widget<LumaPill>(
      find.widgetWithText(LumaPill, '标签 1'),
    );
    expect(selectedPill.selected, isTrue);
    expect(dependencies.searchRequest.value, isNull);
    expect(find.text('标签仅筛选视频与照片'), findsOneWidget);
    expect(catalogRepo.queries, isEmpty);
    expect(mediaRepo.filters.single.tagId, 'tag-1');
  });

  testWidgets('320px 窄屏与 1.5x 大字缩放下无布局溢出', (tester) async {
    final mediaRepo = _FakeSearchMediaRepository(
      tagCount: 15,
      items: [_mediaPhoto('img-narrow', '窄屏照片')],
    );
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: _FakeCatalogRepository(items: const []),
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);
    await dependencies.media.load();

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          theme: LumaTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: SearchReturnScope(
            close: () {},
            child: SearchPage(onOpenMedia: (_, {heroTag}) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('返回'), findsOneWidget);
    expect(find.byKey(const ValueKey('search-scope-segmented')), findsOneWidget);
  });

  testWidgets('TV 端使用 LumaMenuButton 遥控选择标签并展开清除最近搜索', (tester) async {
    final mediaRepo = _FakeSearchMediaRepository(
      tagCount: 16,
      items: const [],
    );
    final dependencies = AppDependencies(
      mediaRepository: mediaRepo,
      catalogRepository: _FakeCatalogRepository(items: const []),
      connectionService: MockConnectionService(),
      deviceProfile: AppDeviceProfile.television,
    );
    addTearDown(dependencies.dispose);
    await dependencies.media.load();

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 540);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          theme: applyTvTheme(LumaTheme.dark()),
          builder: (context, child) => TvKeyBindings(child: child!),
          home: SearchPage(onOpenMedia: (_, {heroTag}) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // TV 标签默认收纳在 LumaMenuButton 中，方向键打开并选中第二项。
    final tagTrigger = find.byTooltip('选择标签');
    expect(tagTrigger.hitTestable(), findsOneWidget);
    expect(find.text('标签 0'), findsNothing);
    await tester.tap(tagTrigger);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('luma-menu-popup')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(mediaRepo.filters.single.tagId, 'tag-1');

    // 提交关键词后最近搜索按需展开并支持清除。
    await tester.enterText(find.byType(TextField), '旅行');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final recentTrigger = find.byTooltip('最近搜索');
    expect(recentTrigger, findsOneWidget);
    await tester.tap(recentTrigger);
    await tester.pumpAndSettle();
    expect(find.text('清除搜索记录'), findsOneWidget);
    await tester.tap(find.text('清除搜索记录'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('最近搜索'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _mountSearch(
  WidgetTester tester, {
  required AppDependencies dependencies,
  required Size size,
  required Brightness brightness,
  VoidCallback? withReturnScope,
  void Function(CatalogItem, {String? heroTag})? onOpenCatalog,
  void Function(MediaItem, {String? heroTag})? onOpenMedia,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  Widget page = SearchPage(
    onOpenMedia: onOpenMedia ?? (_, {heroTag}) {},
    onOpenCatalog: onOpenCatalog,
  );
  if (withReturnScope != null) {
    page = SearchReturnScope(close: withReturnScope, child: page);
  }

  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp(
        theme: brightness == Brightness.dark
            ? LumaTheme.dark()
            : LumaTheme.light(),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

CatalogItem _catalogMovie(String id, String title) => CatalogItem(
  id: id,
  sourceId: 'src-1',
  kind: CatalogKind.movie,
  title: title,
  year: 2026,
  mediaCount: 1,
  episodeCount: 0,
  completedCount: 0,
  playableMediaId: 'vid-dup',
  thumbnailUrl: '',
  posterUrl: '',
  durationMs: 7200000,
  resolution: '2160p',
  progressMs: 0,
  completed: false,
  updatedAt: DateTime(2026, 6, 1),
);

MediaItem _mediaVideo(
  String id,
  String title, {
  String? catalogItemId,
}) => MediaItem(
  id: id,
  title: title,
  type: MediaType.video,
  duration: const Duration(minutes: 12),
  resolution: '1920x1080',
  format: 'mp4',
  fileSize: '320 MB',
  directory: '/videos',
  tags: const [],
  addedAt: DateTime(2026, 5, 10),
  artSeed: 2,
  catalogItemId: catalogItemId,
);

MediaItem _mediaPhoto(String id, String title) => MediaItem(
  id: id,
  title: title,
  type: MediaType.image,
  duration: Duration.zero,
  resolution: '4000x3000',
  format: 'jpg',
  fileSize: '4.2 MB',
  directory: '/photos',
  tags: const [],
  addedAt: DateTime(2026, 5, 11),
  artSeed: 3,
);

final class _FakeCatalogRepository implements CatalogRepository {
  _FakeCatalogRepository({required this.items, this.shouldFail = false});

  final List<CatalogItem> items;
  bool shouldFail;
  final queries = <String?>[];

  @override
  Future<List<CatalogItem>> list({CatalogKind? kind, String? query}) async {
    queries.add(query);
    if (shouldFail) {
      throw StateError('目录检索失败');
    }
    return items;
  }

  @override
  Future<CatalogItem> detail(String id) async =>
      items.firstWhere((item) => item.id == id);

  @override
  Future<CatalogFavorite> setFavorite({
    required String catalogId,
    required bool favorite,
    required int revision,
  }) async => CatalogFavorite(favorite: favorite, revision: revision + 1);
}

final class _FakeSearchMediaRepository extends MockMediaRepository {
  _FakeSearchMediaRepository({
    required this.items,
    this.tagCount = 0,
    this.shouldFail = false,
  });

  final List<MediaItem> items;
  final int tagCount;
  bool shouldFail;
  final filters = <MediaFilter>[];

  @override
  Future<List<MediaItem>> loadMedia() async => const [];

  @override
  Future<List<MediaItem>> loadContinueWatching() async => const [];

  @override
  Future<int> countMedia({MediaType? type}) async => 0;

  @override
  Future<List<Tag>> loadTags() async => List.generate(
    tagCount,
    (index) => Tag(
      id: 'tag-$index',
      name: '标签 $index',
      usageCount: index + 1,
      revision: 1,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  );

  @override
  Future<MediaListPage> searchPage(
    MediaFilter filter, {
    String? cursor,
    int? limit,
  }) async {
    filters.add(filter);
    if (shouldFail) {
      throw StateError('媒体检索失败');
    }
    final filtered = items
        .where((item) => filter.type == null || item.type == filter.type)
        .toList(growable: false);
    return MediaListPage(items: filtered, nextCursor: null);
  }
}
