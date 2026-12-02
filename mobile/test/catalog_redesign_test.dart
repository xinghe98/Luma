// 影视页与作品详情页重构验收测试：覆盖手机/宽屏/超宽屏、深浅主题、顶栏分段与搜索钮对齐、
// 分段切换与返回、1280 限宽、单收藏浮钮、智能播放 CTA、多版本折叠、分季切换与简介展开。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/api_catalog.dart';
import 'package:luma/data/models/media_filter.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/repositories/catalog_repository.dart';
import 'package:luma/features/catalog/catalog_detail_page.dart';
import 'package:luma/features/catalog/catalog_page.dart';
import 'package:luma/features/catalog/widgets/catalog_card.dart';
import 'package:luma/shared/media/authenticated_media_image.dart';
import 'package:luma/shared/media/cover_progress_bar.dart';
import 'package:luma/shared/media/media_card.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  group('CatalogPage 分段切换、横滑货架与限宽布局', () {
    for (final config in const [
      (name: 'phone light', size: Size(390, 844), dark: false),
      (name: 'wide dark', size: Size(1280, 800), dark: true),
    ]) {
      testWidgets('${config.name}: 分段切换、全部入口页内跳转与系统返回回到全部', (
        tester,
      ) async {
        _setViewport(tester, config.size);
        final catalogRepo = _RedesignCatalogRepository();
        final mediaRepo = _RedesignMediaRepository();
        final dependencies = AppDependencies(
          mediaRepository: mediaRepo,
          catalogRepository: catalogRepo,
          connectionService: MockConnectionService(),
        );
        addTearDown(dependencies.dispose);

        var legacyMoviesPushed = 0;
        var legacySeriesPushed = 0;
        var legacyPersonalPushed = 0;

        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(
              theme: config.dark ? LumaTheme.dark() : LumaTheme.light(),
              home: CatalogPage(
                onOpenCatalog: (_, {heroTag}) {},
                onOpenPersonalMedia: (_, {heroTag}) {},
                onOpenSearch: () {},
                onOpenMovies: (_) => legacyMoviesPushed++,
                onOpenSeries: (_) => legacySeriesPushed++,
                onOpenPersonalVideos: (_) => legacyPersonalPushed++,
              ),
            ),
          ),
        );
        await tester.pump(LumaMotion.navigation);
        await tester.pumpAndSettle();

        // 顶栏使用 LumaTopBar（无 AppBar）与 4 项分段控件。
        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(LumaTopBar), findsOneWidget);
        expect(
          find.byKey(const ValueKey('catalog-segment-control')),
          findsOneWidget,
        );

        // 总览展示电影、电视剧 2:3 货架，滚动后展示个人视频 16:9 横滑货架。
        final moviesShelf = find.byKey(const ValueKey('catalog-shelf-movies'));
        final seriesShelf = find.byKey(const ValueKey('catalog-shelf-series'));
        final personalShelf = find.byKey(
          const ValueKey('catalog-shelf-personal'),
        );
        expect(moviesShelf, findsOneWidget);
        expect(seriesShelf, findsOneWidget);

        await tester.scrollUntilVisible(
          personalShelf,
          240,
          scrollable: find
              .descendant(
                of: find.byKey(const PageStorageKey('catalog-overview-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: personalShelf, matching: find.byType(MediaCard)),
          findsWidgets,
        );
        expect(
          find.descendant(
            of: personalShelf,
            matching: find.byWidgetPredicate(
              (w) => w is ListView && w.scrollDirection == Axis.horizontal,
            ),
          ),
          findsOneWidget,
        );

        // 点击个人视频货架的「全部」在页内切到个人视频分段，不触发旧路由 push。
        final personalSeeAll = find.descendant(
          of: personalShelf,
          matching: find.text('全部'),
        );
        await tester.tap(personalSeeAll);
        await tester.pumpAndSettle();
        expect(legacyPersonalPushed, 0);
        expect(
          find.byKey(const PageStorageKey('catalog-segment-personal')),
          findsOneWidget,
        );
        expect(find.text('未看'), findsOneWidget);
        expect(find.text('观看中'), findsOneWidget);
        expect(find.text('已看'), findsOneWidget);

        // 系统返回先切回「全部」分段，不离开页面。
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const PageStorageKey('catalog-overview-scroll')),
          findsOneWidget,
        );

        // 通过分段控件切到「电影」，测试评分排序与仅看收藏筛选。
        final segmentMovies = find.descendant(
          of: find.byKey(const ValueKey('catalog-segment-control')),
          matching: find.text('电影'),
        );
        await tester.tap(segmentMovies);
        await tester.pumpAndSettle();
        expect(legacyMoviesPushed, 0);
        expect(
          find.byKey(const PageStorageKey('catalog-segment-movies')),
          findsOneWidget,
        );

        // 切到「评分最高」：高分电影排在首位。
        await tester.tap(find.text('评分最高'));
        await tester.pumpAndSettle();
        final cardsByRating = tester
            .widgetList<CatalogCard>(find.byType(CatalogCard))
            .toList();
        expect(cardsByRating.first.item.id, 'movie-top-rated');

        // 勾选「仅看收藏」：只显示收藏作品。
        await tester.tap(find.text('仅看收藏'));
        await tester.pumpAndSettle();
        final favoriteCards = tester
            .widgetList<CatalogCard>(find.byType(CatalogCard))
            .toList();
        expect(favoriteCards, hasLength(1));
        expect(favoriteCards.first.item.id, 'movie-fav');

        // 再次系统返回回到总览。
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const PageStorageKey('catalog-overview-scroll')),
          findsOneWidget,
        );

        // 点击电视剧货架「全部」在页内切到电视剧分段。
        final seriesSeeAll = find.descendant(
          of: seriesShelf,
          matching: find.text('全部'),
        );
        await tester.ensureVisible(seriesSeeAll);
        await tester.pumpAndSettle();
        await tester.tap(seriesSeeAll);
        await tester.pumpAndSettle();
        expect(legacySeriesPushed, 0);
        expect(
          find.byKey(const PageStorageKey('catalog-segment-series')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('1440px 超宽屏下影视页内容严格居中并受 1280px 最大宽度约束', (
      tester,
    ) async {
      _setViewport(tester, const Size(1440, 900));
      final dependencies = AppDependencies(
        mediaRepository: _RedesignMediaRepository(),
        catalogRepository: _RedesignCatalogRepository(),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.light(),
            home: CatalogPage(
              onOpenCatalog: (_, {heroTag}) {},
              onOpenPersonalMedia: (_, {heroTag}) {},
              onOpenSearch: () {},
              onOpenMovies: (_) {},
              onOpenSeries: (_) {},
              onOpenPersonalVideos: (_) {},
            ),
          ),
        ),
      );
      await tester.pump(LumaMotion.navigation);
      await tester.pumpAndSettle();

      // 1440px 下 sideInset = (1440 - 1280) / 2 = 80px。
      final expectedInset = LumaPageMetrics.sideInset(
        1440,
        maxWidth: LumaLayout.contentMaxWidth,
      );
      expect(expectedInset, closeTo(80, 0.1));

      final moviesHeader = find.descendant(
        of: find.byKey(const ValueKey('catalog-shelf-movies')),
        matching: find.byType(LumaSection),
      );
      final headerRect = tester.getRect(moviesHeader);
      expect(headerRect.left, closeTo(expectedInset, 0.5));
      expect(headerRect.width, lessThanOrEqualTo(LumaLayout.contentMaxWidth));
      expect(headerRect.right, closeTo(1440 - expectedInset, 0.5));
    });

    testWidgets('CatalogCollectionPage 深链路由在浅深主题与宽屏均遵循 1280 限宽', (
      tester,
    ) async {
      _setViewport(tester, const Size(1440, 900));
      final catalogRepo = _RedesignCatalogRepository();
      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        catalogRepository: catalogRepo,
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: CatalogCollectionPage(
              kind: CatalogKind.movie,
              initialItems: catalogRepo.movies,
              onOpenCatalog: (_, {heroTag}) {},
              onOpenSearch: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(LumaTopBar), findsOneWidget);
      final firstCard = tester.getRect(find.byType(CatalogCard).first);
      expect(firstCard.left, closeTo(80, 0.5));
      expect(tester.takeException(), isNull);
    });
  });

  group('CatalogPage 顶栏分段与搜索钮响应式对齐', () {
    for (final config in const [
      (name: '390×844 手机浅色', size: Size(390, 844), expectedWidth: 350.0),
      (name: '320×640 窄屏浅色', size: Size(320, 640), expectedWidth: 280.0),
    ]) {
      testWidgets('${config.name}: 分段折行后等宽铺满并与标题及搜索钮左右齐边', (
        tester,
      ) async {
        await _pumpCatalogPage(tester, size: config.size);

        final topBarFinder = find.byType(LumaTopBar);
        final titleFinder = find.descendant(
          of: topBarFinder,
          matching: find.text('影视'),
        );
        final segmentFinder = find.byKey(
          const ValueKey('catalog-segment-control'),
        );
        final searchFinder = find.descendant(
          of: topBarFinder,
          matching: find.byType(LumaIconButton),
        );

        final titleRect = tester.getRect(titleFinder);
        final segmentRect = tester.getRect(segmentFinder);
        final searchRect = tester.getRect(searchFinder);

        expect(segmentRect.top, greaterThanOrEqualTo(searchRect.bottom));
        expect(segmentRect.left, closeTo(titleRect.left, 1.0));
        expect(segmentRect.right, closeTo(searchRect.right, 1.0));
        expect(segmentRect.width, closeTo(config.expectedWidth, 0.5));
        expect(
          tester.widget<LumaSegmented<Object?>>(segmentFinder).expanded,
          isTrue,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('320×640 大字体（1.5x）下分段回退为横向滚动且零溢出', (
      tester,
    ) async {
      await _pumpCatalogPage(
        tester,
        size: const Size(320, 640),
        textScale: 1.5,
      );

      final topBarFinder = find.byType(LumaTopBar);
      final titleFinder = find.descendant(
        of: topBarFinder,
        matching: find.text('影视'),
      );
      final segmentFinder = find.byKey(
        const ValueKey('catalog-segment-control'),
      );
      final searchFinder = find.descendant(
        of: topBarFinder,
        matching: find.byType(LumaIconButton),
      );

      final titleRect = tester.getRect(titleFinder);
      final segmentRect = tester.getRect(segmentFinder);
      final searchRect = tester.getRect(searchFinder);

      expect(segmentRect.top, greaterThanOrEqualTo(searchRect.bottom));
      expect(segmentRect.left, closeTo(titleRect.left, 1.0));
      expect(
        tester.widget<LumaSegmented<Object?>>(segmentFinder).expanded,
        isFalse,
      );
      expect(
        find.descendant(
          of: segmentFinder,
          matching: find.byWidgetPredicate(
            (w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.horizontal,
          ),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    for (final config in const [
      (name: '960×640 light', size: Size(960, 640), dark: false),
      (name: '960×640 dark', size: Size(960, 640), dark: true),
      (name: '1280×800 light', size: Size(1280, 800), dark: false),
      (name: '1280×800 dark', size: Size(1280, 800), dark: true),
      (name: '1440×900 light', size: Size(1440, 900), dark: false),
      (name: '1440×900 dark', size: Size(1440, 900), dark: true),
    ]) {
      testWidgets('${config.name}: 标题、内联分段与搜索钮同行居中且 44dp 视觉高度齐平', (
        tester,
      ) async {
        await _pumpCatalogPage(tester, size: config.size, dark: config.dark);

        final topBarFinder = find.byType(LumaTopBar);
        final titleFinder = find.descendant(
          of: topBarFinder,
          matching: find.text('影视'),
        );
        final segmentFinder = find.byKey(
          const ValueKey('catalog-segment-control'),
        );
        final searchFinder = find.descendant(
          of: topBarFinder,
          matching: find.byType(LumaIconButton),
        );
        final trackFinder = find.descendant(
          of: segmentFinder,
          matching: find.byKey(const ValueKey('luma-segmented-track')),
        );
        final searchCircleFinder = find.descendant(
          of: searchFinder,
          matching: find.byType(AnimatedContainer),
        );

        final titleRect = tester.getRect(titleFinder);
        final segmentRect = tester.getRect(segmentFinder);
        final searchRect = tester.getRect(searchFinder);
        final trackRect = tester.getRect(trackFinder);
        final searchCircleRect = tester.getRect(searchCircleFinder);

        // 标题、紧凑分段与搜索钮处于同一水平行并垂直居中对齐。
        expect(
          tester.widget<LumaSegmented<Object?>>(segmentFinder).expanded,
          isFalse,
        );
        expect(segmentRect.left, greaterThan(titleRect.right));
        expect(segmentRect.right, lessThan(searchRect.left));
        expect(
          (titleRect.center.dy - segmentRect.center.dy).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(
          (searchRect.center.dy - segmentRect.center.dy).abs(),
          lessThanOrEqualTo(1.0),
        );

        // 44dp 凹槽轨道与搜索按钮 44dp 视觉圆顶底严格齐平。
        expect(trackRect.height, closeTo(LumaLayout.iconButtonSize, 0.5));
        expect(trackRect.top, closeTo(searchCircleRect.top, 0.5));
        expect(trackRect.bottom, closeTo(searchCircleRect.bottom, 0.5));
        expect(trackRect.height, closeTo(searchCircleRect.height, 0.5));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('宽屏内联分段支持键盘 Tab 移动焦点及 Enter/Space 切换视图', (
      tester,
    ) async {
      await _pumpCatalogPage(tester, size: const Size(1280, 800));

      final segmentFinder = find.byKey(
        const ValueKey('catalog-segment-control'),
      );
      bool isSegmentFocused(String label) {
        final focusElement = tester.element(
          find
              .ancestor(
                of: find.descendant(
                  of: segmentFinder,
                  matching: find.text(label),
                ),
                matching: find.byType(Focus),
              )
              .first,
        );
        return FocusManager.instance.primaryFocus?.context == focusElement;
      }

      // 依次按 Tab 从页头标题经过「全部」移至「电影」，按 Enter 切入电影分段。
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(isSegmentFocused('全部'), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(isSegmentFocused('电影'), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const PageStorageKey('catalog-segment-movies')),
        findsOneWidget,
      );

      // 继续按 Tab 移至「电视剧」，按 Space 切入电视剧分段。
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(isSegmentFocused('电视剧'), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const PageStorageKey('catalog-segment-series')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('CatalogDetailPage 视觉与交互重构验收', () {
    testWidgets('深色主题近白悬浮返回钮、单收藏入口、未看电影隐藏从头播放且单版本隐藏版本区', (
      tester,
    ) async {
      _setViewport(tester, const Size(390, 844));
      final movie = CatalogItem(
        id: 'movie-unwatched',
        sourceId: 'src',
        kind: CatalogKind.movie,
        title: '星际穿越',
        year: 2014,
        mediaCount: 1,
        episodeCount: 0,
        completedCount: 0,
        playableMediaId: 'media-1',
        thumbnailUrl: '',
        posterUrl: '/poster',
        durationMs: 10140000, // 2小时49分
        resolution: '3840x2160',
        progressMs: 0,
        completed: false,
        updatedAt: DateTime(2026, 8, 1),
        communityRating: 9.4,
        genres: const [
          CatalogNamedValue(id: 'scifi', name: '科幻'),
          CatalogNamedValue(id: 'drama', name: '剧情'),
        ],
        countries: const [
          CatalogNamedValue(id: 'us', name: '美国'),
          CatalogNamedValue(id: 'us-dup', name: '美国'),
        ],
        certification: '美国',
        overview: List.filled(14, '这是一段很长的电影简介，用于测试超过四行后的折叠与展开能力。').join(),
        versions: const [
          CatalogVersion(
            mediaId: 'media-1',
            label: '4K REMUX',
            fileSize: 40000000000,
            durationMs: 10140000,
            resolution: '3840x2160',
            videoCodec: 'hevc',
            audioCodec: 'truehd',
            audioTrackCount: 2,
            progressMs: 0,
            completed: false,
            selected: true,
          ),
        ],
      );

      final repo = _SingleDetailRepository(movie);
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark(),
          home: CatalogDetailPage(
            catalogId: movie.id,
            initialItem: movie,
            repository: repo,
            onOpenMedia: (_) {},
            onOpenMediaFromStart: (_) {},
            onWarmStream: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 深色模式下左上角返回钮仍为 48x48 近白圆底 + 深色图标。
      final backFinder = find.byKey(const ValueKey('catalog-detail-back'));
      expect(tester.getSize(backFinder), const Size.square(48));
      final backCircle = tester.widget<AnimatedContainer>(
        find.descendant(of: backFinder, matching: find.byType(AnimatedContainer)),
      );
      expect(
        (backCircle.decoration! as BoxDecoration).color,
        LumaColors.brandPaper,
      );
      final backIcon = tester.widget<Icon>(
        find.descendant(of: backFinder, matching: find.byType(Icon)),
      );
      expect(backIcon.color, LumaColors.brandGraphite);

      // 仅顶部一个收藏按钮，无重复「加入喜欢」。
      expect(
        find.byKey(const ValueKey('catalog-detail-favorite')),
        findsOneWidget,
      );
      expect(find.text('加入喜欢'), findsNothing);
      expect(find.byTooltip('收藏'), findsOneWidget);

      // 语义清晰度 4K，无裸像素 3840x2160。
      expect(find.textContaining('4K'), findsOneWidget);
      expect(find.textContaining('3840x2160'), findsNothing);

      // 未看电影主按钮为「播放」，无「从头播放」。
      expect(find.text('播放'), findsOneWidget);
      expect(find.text('从头播放'), findsNothing);

      // 滚到内容区：单版本隐藏「版本」分区；国家与分级已去重为单一「美国」；长简介可展开/收起。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -420));
      await tester.pumpAndSettle();
      expect(find.text('版本'), findsNothing);
      expect(find.text('美国'), findsOneWidget);
      expect(find.text('美国 · 美国'), findsNothing);

      final toggle = find.byKey(const ValueKey('catalog-overview-toggle'));
      expect(toggle, findsOneWidget);
      expect(find.text('展开全部'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('收起'), findsOneWidget);
    });

    testWidgets('宽屏 1280×800 续看电影严格左对齐并显示继续观看与从头播放', (tester) async {
      _setViewport(tester, const Size(1280, 800));
      final watched = CatalogItem(
        id: 'movie-watched',
        sourceId: 'src',
        kind: CatalogKind.movie,
        title: '沙丘 2',
        year: 2024,
        mediaCount: 1,
        episodeCount: 0,
        completedCount: 0,
        playableMediaId: 'media-dune',
        thumbnailUrl: '',
        posterUrl: '/dune-poster',
        durationMs: 9960000, // 166 min
        resolution: '3840×2160',
        progressMs: 3960000, // 66 min watched -> 100 min remaining
        completed: false,
        updatedAt: DateTime(2026, 8, 1),
        communityRating: 8.6,
      );

      final played = <String>[];
      final replayed = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: CatalogDetailPage(
            catalogId: watched.id,
            initialItem: watched,
            repository: _SingleDetailRepository(watched),
            onOpenMedia: played.add,
            onOpenMediaFromStart: replayed.add,
            onWarmStream: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final playButton = find.byKey(const ValueKey('catalog-detail-play'));
      final replayButton = find.byKey(const ValueKey('catalog-detail-replay'));
      expect(
        find.descendant(
          of: playButton,
          matching: find.text('继续观看 · 剩 100 分钟'),
        ),
        findsOneWidget,
      );
      expect(replayButton, findsOneWidget);

      // 宽屏 240dp 海报位于左侧，标题与播放按钮在右侧严格左对齐。
      final posterRect = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is AuthenticatedMediaImage && w.path == '/dune-poster',
        ),
      );
      final titleRect = tester.getRect(find.text('沙丘 2'));
      final playRect = tester.getRect(playButton);
      expect(posterRect.width, closeTo(240, 0.5));
      expect(titleRect.left, greaterThan(posterRect.right));
      expect(playRect.left, closeTo(titleRect.left, 1.0));

      await tester.tap(playButton);
      await tester.tap(replayButton);
      expect(played, ['media-dune']);
      expect(replayed, ['media-dune']);
    });

    testWidgets('多季剧集默认定位当前季、展示分季切换器、不重复集号前缀并区分已看与进行中样式', (
      tester,
    ) async {
      _setViewport(tester, const Size(390, 844));
      final series = CatalogItem(
        id: 'series-multi',
        sourceId: 'src',
        kind: CatalogKind.series,
        title: '漫长的季节',
        year: 2023,
        mediaCount: 4,
        episodeCount: 4,
        completedCount: 1,
        playableMediaId: 'ep-s2-2',
        thumbnailUrl: '',
        posterUrl: '',
        durationMs: null,
        resolution: '1920x1080',
        progressMs: 1200000,
        completed: false,
        updatedAt: DateTime(2026, 8, 1),
        episodes: const [
          CatalogEpisode(
            id: 's1-1',
            seasonNumber: 1,
            episodeNumber: 1,
            title: '第 1 集 · 初秋',
            mediaId: 'ep-s1-1',
            durationMs: 3600000,
            resolution: '1920x1080',
            progressMs: 3600000,
            completed: true,
            thumbnailUrl: '',
          ),
          CatalogEpisode(
            id: 's1-2',
            seasonNumber: 1,
            episodeNumber: 2,
            title: '漫步',
            mediaId: 'ep-s1-2',
            durationMs: 3600000,
            resolution: '1920x1080',
            progressMs: 0,
            completed: false,
            thumbnailUrl: '',
          ),
          CatalogEpisode(
            id: 's2-1',
            seasonNumber: 2,
            episodeNumber: 1,
            title: '重逢',
            mediaId: 'ep-s2-1',
            durationMs: 3600000,
            resolution: '3840x2160',
            progressMs: 3600000,
            completed: true,
            thumbnailUrl: '',
          ),
          CatalogEpisode(
            id: 's2-2',
            seasonNumber: 2,
            episodeNumber: 2,
            title: '第 2 集 · 谜底',
            mediaId: 'ep-s2-2',
            durationMs: 3600000,
            resolution: '3840x2160',
            progressMs: 1200000,
            completed: false,
            thumbnailUrl: '',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark(),
          home: CatalogDetailPage(
            catalogId: series.id,
            initialItem: series,
            repository: _SingleDetailRepository(series),
            onOpenMedia: (_) {},
            onOpenMediaFromStart: (_) {},
            onWarmStream: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 滚到剧集区。
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('catalog-season-segmented')),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // 2 季使用 LumaSegmented，且默认落在正在看的第 2 季。
      expect(
        find.byKey(const ValueKey('catalog-season-segmented')),
        findsOneWidget,
      );
      expect(find.byType(LumaGroup), findsOneWidget);
      expect(find.text('第 1 集 · 重逢'), findsOneWidget);
      // 标题已含「第 2 集」前缀时不重复拼接。
      expect(find.text('第 2 集 · 谜底'), findsOneWidget);
      expect(find.textContaining('第 2 集 · 第 2 集'), findsNothing);
      // 进行中剧集展示琥珀圆点与封面底部进度条；已看完剧集展示完成图标。
      expect(find.byKey(const ValueKey('episode-active-dot-s2-2')), findsOneWidget);
      expect(find.byType(CoverProgressBar), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      // 切换到第 1 季。
      await tester.tap(find.text('第 1 季'));
      await tester.pumpAndSettle();
      expect(find.text('第 1 集 · 初秋'), findsOneWidget);
      expect(find.text('第 2 集 · 漫步'), findsOneWidget);
      expect(find.text('第 2 集 · 谜底'), findsNothing);
    });

    testWidgets('超过 4 季的剧集使用横滑胶囊分季条', (tester) async {
      _setViewport(tester, const Size(390, 844));
      final episodes = [
        for (var season = 1; season <= 6; season++)
          CatalogEpisode(
            id: 's$season-1',
            seasonNumber: season,
            episodeNumber: 1,
            title: '开篇',
            mediaId: 'ep-s$season-1',
            durationMs: 2700000,
            resolution: '1080p',
            progressMs: 0,
            completed: false,
            thumbnailUrl: '',
          ),
      ];
      final series = CatalogItem(
        id: 'series-six-seasons',
        sourceId: 'src',
        kind: CatalogKind.series,
        title: '六季长剧',
        year: 2020,
        mediaCount: episodes.length,
        episodeCount: episodes.length,
        completedCount: 0,
        playableMediaId: episodes.first.mediaId,
        thumbnailUrl: '',
        posterUrl: '',
        durationMs: null,
        resolution: '1080p',
        progressMs: 0,
        completed: false,
        updatedAt: DateTime(2026, 8, 1),
        episodes: episodes,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: CatalogDetailPage(
            catalogId: series.id,
            initialItem: series,
            repository: _SingleDetailRepository(series),
            onOpenMedia: (_) {},
            onOpenMediaFromStart: (_) {},
            onWarmStream: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('catalog-season-pills')),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('catalog-season-pills')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalog-season-segmented')),
        findsNothing,
      );
    });
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpCatalogPage(
  WidgetTester tester, {
  required Size size,
  bool dark = false,
  double textScale = 1.0,
}) async {
  _setViewport(tester, size);
  final dependencies = AppDependencies(
    mediaRepository: _RedesignMediaRepository(),
    catalogRepository: _RedesignCatalogRepository(),
    connectionService: MockConnectionService(),
  );
  addTearDown(dependencies.dispose);

  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp(
        theme: dark ? LumaTheme.dark() : LumaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: CatalogPage(
          onOpenCatalog: (_, {heroTag}) {},
          onOpenPersonalMedia: (_, {heroTag}) {},
          onOpenSearch: () {},
          onOpenMovies: (_) {},
          onOpenSeries: (_) {},
          onOpenPersonalVideos: (_) {},
        ),
      ),
    ),
  );
  await tester.pump(LumaMotion.navigation);
  await tester.pumpAndSettle();
}

class _RedesignCatalogRepository implements CatalogRepository {
  final movies = [
    CatalogItem(
      id: 'movie-recent',
      sourceId: 'src',
      kind: CatalogKind.movie,
      title: '最新电影',
      year: 2025,
      mediaCount: 1,
      episodeCount: 0,
      completedCount: 0,
      playableMediaId: 'm-1',
      thumbnailUrl: '',
      posterUrl: '',
      durationMs: 7200000,
      resolution: '1080p',
      progressMs: 0,
      completed: false,
      updatedAt: DateTime(2026, 8, 20),
      communityRating: 7.2,
    ),
    CatalogItem(
      id: 'movie-top-rated',
      sourceId: 'src',
      kind: CatalogKind.movie,
      title: '高分神作',
      year: 2019,
      mediaCount: 1,
      episodeCount: 0,
      completedCount: 0,
      playableMediaId: 'm-2',
      thumbnailUrl: '',
      posterUrl: '',
      durationMs: 7200000,
      resolution: '4K',
      progressMs: 0,
      completed: false,
      updatedAt: DateTime(2026, 8, 10),
      communityRating: 9.5,
    ),
    CatalogItem(
      id: 'movie-fav',
      sourceId: 'src',
      kind: CatalogKind.movie,
      title: '我的最爱',
      year: 2022,
      mediaCount: 1,
      episodeCount: 0,
      completedCount: 0,
      playableMediaId: 'm-3',
      thumbnailUrl: '',
      posterUrl: '',
      durationMs: 7200000,
      resolution: '1080p',
      progressMs: 0,
      completed: false,
      updatedAt: DateTime(2026, 8, 15),
      communityRating: 8.1,
      favorite: true,
    ),
  ];

  final series = [
    CatalogItem(
      id: 'series-1',
      sourceId: 'src',
      kind: CatalogKind.series,
      title: '热播剧集',
      year: 2024,
      mediaCount: 12,
      episodeCount: 12,
      completedCount: 0,
      playableMediaId: 's-1',
      thumbnailUrl: '',
      posterUrl: '',
      durationMs: null,
      resolution: '1080p',
      progressMs: 0,
      completed: false,
      updatedAt: DateTime(2026, 8, 18),
    ),
  ];

  @override
  Future<List<CatalogItem>> list({CatalogKind? kind, String? query}) async =>
      kind == CatalogKind.series ? series : movies;

  @override
  Future<CatalogItem> detail(String id) async =>
      [...movies, ...series].firstWhere((item) => item.id == id);

  @override
  Future<CatalogFavorite> setFavorite({
    required String catalogId,
    required bool favorite,
    required int revision,
  }) async => CatalogFavorite(favorite: favorite, revision: revision + 1);
}

class _RedesignMediaRepository extends MockMediaRepository {
  final personalVideos = List.generate(
    8,
    (index) => MediaItem(
      id: 'pv-$index',
      title: '个人视频 $index',
      type: MediaType.video,
      libraryKind: 'personal',
      duration: Duration(minutes: 10 + index),
      resolution: '1920x1080',
      format: 'MP4',
      fileSize: '500 MB',
      directory: '/personal',
      tags: const [],
      addedAt: DateTime(2026, 8, 10 - index),
      artSeed: index,
      isFavorite: index == 0,
    ),
  );

  @override
  Future<MediaListPage> searchPage(
    MediaFilter filter, {
    String? cursor,
    int? limit,
  }) async {
    final filtered = filterMediaItems(personalVideos, filter);
    return MediaListPage(items: filtered, nextCursor: null);
  }
}

class _SingleDetailRepository implements CatalogRepository {
  _SingleDetailRepository(this.item);

  final CatalogItem item;

  @override
  Future<CatalogItem> detail(String id) async => item;

  @override
  Future<CatalogFavorite> setFavorite({
    required String catalogId,
    required bool favorite,
    required int revision,
  }) async => CatalogFavorite(favorite: favorite, revision: revision + 1);

  @override
  Future<List<CatalogItem>> list({CatalogKind? kind, String? query}) async =>
      [item];
}
