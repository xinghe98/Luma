// 首页「家庭放映室入口」重构回归测试：覆盖手机/宽屏深浅主题与大字号、
// 继续观看作品去重与手机端不吞项、智能作品路由分流、收藏品类切换以及照片胶片带进全屏画廊。
// 所有测试复用内存仓库与隔离依赖，不触碰真实凭据或原生播放器。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_router.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/settings_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/api_catalog.dart';
import 'package:luma/data/models/api_scan.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/repositories/catalog_repository.dart';
import 'package:luma/data/repositories/scan_repository.dart';
import 'package:luma/features/catalog/catalog_detail_page.dart';
import 'package:luma/features/catalog/widgets/catalog_card.dart';
import 'package:luma/features/details/media_detail_page.dart';
import 'package:luma/features/home/home_controller.dart';
import 'package:luma/features/home/home_page.dart';
import 'package:luma/features/home/widgets/continue_spotlight.dart';
import 'package:luma/features/home/widgets/home_header.dart';
import 'package:luma/features/home/widgets/horizontal_media_section.dart';
import 'package:luma/features/home/widgets/library_status_banner.dart';
import 'package:luma/shared/branding/brand_mark.dart';
import 'package:luma/shared/interaction/luma_focusable_surface.dart';
import 'package:luma/shared/media/cover_progress_bar.dart';
import 'package:luma/shared/media/media_card.dart';
import 'package:luma/shared/ui/luma_ui.dart';

MediaItem _video(
  String id, {
  String? title,
  double progress = 0,
  String? catalogItemId,
  String libraryKind = 'personal',
  String resolution = '1920x1080',
  bool isFavorite = false,
  Duration duration = const Duration(minutes: 40),
}) => MediaItem(
  id: id,
  title: title ?? '视频 $id',
  type: MediaType.video,
  duration: duration,
  resolution: resolution,
  format: 'mp4',
  fileSize: '1.2 GB',
  directory: '/videos',
  tags: const [],
  addedAt: DateTime(2026, 8, 1),
  artSeed: id.hashCode.abs(),
  aspectRatio: 16 / 9,
  progress: progress,
  catalogItemId: catalogItemId,
  libraryKind: libraryKind,
  isFavorite: isFavorite,
);

MediaItem _photo(
  String id, {
  double aspectRatio = 1.5,
  bool isFavorite = false,
}) => MediaItem(
  id: id,
  title: '照片 $id',
  type: MediaType.image,
  duration: Duration.zero,
  resolution: '3840x2160',
  format: 'jpg',
  fileSize: '4 MB',
  directory: '/photos',
  tags: const [],
  addedAt: DateTime(2026, 8, 2),
  artSeed: id.hashCode.abs(),
  aspectRatio: aspectRatio,
  isFavorite: isFavorite,
);

CatalogItem _catalogItem(
  String id, {
  CatalogKind kind = CatalogKind.movie,
  String? title,
  DateTime? updatedAt,
  bool favorite = false,
}) => CatalogItem(
  id: id,
  sourceId: 'source-1',
  kind: kind,
  title: title ?? '${kind == CatalogKind.movie ? '电影' : '剧集'} $id',
  year: 2026,
  mediaCount: 1,
  episodeCount: kind == CatalogKind.series ? 8 : 0,
  completedCount: kind == CatalogKind.series ? 2 : 0,
  playableMediaId: 'media-$id',
  thumbnailUrl: '',
  posterUrl: '',
  durationMs: 5400000,
  resolution: '3840x2160',
  progressMs: 0,
  completed: false,
  updatedAt: updatedAt ?? DateTime(2026, 8, 1),
  favorite: favorite,
);

ServerProfile _serverProfile({String name = '客厅放映室'}) => ServerProfile(
  name: name,
  address: 'http://luma.local:8080',
  token: 'test-token',
  hostName: 'luma.local',
);

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _wrapApp(
  AppDependencies dependencies,
  Widget child, {
  bool dark = false,
  double textScale = 1.0,
}) => AppScope(
  dependencies: dependencies,
  child: MaterialApp(
    theme: dark ? LumaTheme.dark() : LumaTheme.light(),
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: inner!,
    ),
    home: child,
  ),
);

Finder _verticalScrollable() => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .first;

void main() {
  group('HomeController 聚合与去重', () {
    test('继续观看按 catalogItemId 去重并保留个人视频', () async {
      final mediaRepo = _MemoryMediaRepository(
        items: const [],
        continueWatching: [
          _video(
            'ep-3',
            progress: 0.4,
            catalogItemId: 'series-1',
            libraryKind: 'tv',
          ),
          _video(
            'ep-2',
            progress: 0.6,
            catalogItemId: 'series-1',
            libraryKind: 'tv',
          ),
          _video('personal-1', progress: 0.3),
          _video('personal-2', progress: 0.5, catalogItemId: ''),
          _video(
            'movie-1',
            progress: 0.2,
            catalogItemId: 'cat-m1',
            libraryKind: 'movies',
          ),
          _video(
            'ep-1',
            progress: 0.8,
            catalogItemId: 'series-1',
            libraryKind: 'tv',
          ),
        ],
      );
      final dependencies = AppDependencies(
        mediaRepository: mediaRepo,
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      await dependencies.media.load();

      final controller = HomeController(
        dependencies.media,
        catalog: dependencies.catalog,
      );
      addTearDown(controller.dispose);

      expect(controller.continuing.map((e) => e.id).toList(), [
        'ep-3',
        'personal-1',
        'personal-2',
        'movie-1',
      ]);
    });

    test('影视合并排序、个人视频过滤与无影视兜底、收藏状态实时响应', () async {
      final catalogRepo = _MemoryCatalogRepository(
        movies: [
          _catalogItem('m1', updatedAt: DateTime(2026, 8, 10), favorite: false),
          _catalogItem('m2', updatedAt: DateTime(2026, 8, 12), favorite: true),
        ],
        series: [
          _catalogItem(
            's1',
            kind: CatalogKind.series,
            updatedAt: DateTime(2026, 8, 15),
          ),
        ],
      );
      final mediaRepo = _MemoryMediaRepository(
        items: [
          _video('v-cat', catalogItemId: 'm1', libraryKind: 'movies'),
          _video('v-personal', isFavorite: true),
          _photo('p1', isFavorite: true),
          _photo('p2'),
        ],
      );
      final dependencies = AppDependencies(
        mediaRepository: mediaRepo,
        catalogRepository: catalogRepo,
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      await dependencies.media.load();

      final controller = HomeController(
        dependencies.media,
        catalog: dependencies.catalog,
      );
      addTearDown(controller.dispose);

      // 作品尚未拉取前，库内无影视作品，recentPersonalVideos 兜底返回全部视频。
      expect(controller.recentCatalog, isEmpty);
      expect(controller.recentPersonalVideos.map((e) => e.id).toList(), [
        'v-cat',
        'v-personal',
      ]);

      await controller.loadCatalog();
      expect(controller.recentCatalog.map((e) => e.id).toList(), [
        's1',
        'm2',
        'm1',
      ]);
      expect(controller.recentPersonalVideos.map((e) => e.id).toList(), [
        'v-personal',
      ]);
      expect(controller.recentPhotos.map((e) => e.id).toList(), ['p1', 'p2']);
      expect(controller.favoriteCatalog.map((e) => e.id).toList(), ['m2']);
      expect(controller.favoriteVideos.map((e) => e.id).toList(), [
        'v-personal',
      ]);
      expect(controller.favoritePhotos.map((e) => e.id).toList(), ['p1']);

      // 通过共享 CatalogStore 切换收藏，HomeController 立即反映最新收藏集合。
      await dependencies.catalog.setFavorite(
        catalogId: 'm1',
        favorite: true,
        revision: 0,
      );
      expect(controller.favoriteCatalog.map((e) => e.id).toList(), [
        'm2',
        'm1',
      ]);
    });
  });

  group('HomeTopBar 与 LibraryStatusBanner', () {
    test('按四个时段输出对应中文问候语', () {
      expect(HomeTopBar.greetingForHour(5), '早上好');
      expect(HomeTopBar.greetingForHour(10), '早上好');
      expect(HomeTopBar.greetingForHour(11), '中午好');
      expect(HomeTopBar.greetingForHour(13), '中午好');
      expect(HomeTopBar.greetingForHour(14), '下午好');
      expect(HomeTopBar.greetingForHour(17), '下午好');
      expect(HomeTopBar.greetingForHour(18), '晚上好');
      expect(HomeTopBar.greetingForHour(2), '晚上好');
    });

    testWidgets('手机显示 symbol 标志并排问候，宽屏隐藏重复标志；扫描状态内联头部且异常走横幅', (tester) async {
      final scanRepo = _FakeScanRepository();
      final settings = SettingsController(
        scanRepository: scanRepo,
        scanPollInterval: const Duration(milliseconds: 50),
      );
      final dependencies = AppDependencies(
        mediaRepository: _MemoryMediaRepository(items: const []),
        connectionService: MockConnectionService(),
        settingsController: settings,
      );
      addTearDown(dependencies.dispose);
      dependencies.session.connect(_serverProfile(name: '家庭影院'));

      var searchOpened = false;
      var settingsOpened = false;
      var scrolledTop = false;

      Widget buildHarness() => Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeTopBar(
              now: DateTime(2026, 8, 1, 9, 30),
              onOpenSearch: () => searchOpened = true,
              onScrollToTop: () => scrolledTop = true,
              onOpenSettings: () => settingsOpened = true,
            ),
            LibraryStatusBanner(onOpenSettings: () => settingsOpened = true),
          ],
        ),
      );

      // 1) 手机 390×844：symbol Logo 与问候横向并排，搜索按钮 >= 48dp。
      _setViewport(tester, const Size(390, 844));
      await tester.pumpWidget(_wrapApp(dependencies, buildHarness()));
      await tester.pump();

      final mark = tester.widget<BrandMark>(find.byType(BrandMark));
      expect(mark.variant, BrandMarkVariant.symbol);
      expect(find.text('早上好'), findsOneWidget);
      expect(find.text('家庭影院'), findsOneWidget);
      expect(
        tester.getCenter(find.byType(BrandMark)).dx,
        lessThan(tester.getTopLeft(find.text('早上好')).dx),
      );
      expect(
        tester.getSize(find.byType(LumaIconButton)).height,
        greaterThanOrEqualTo(48),
      );

      await tester.tap(find.byTooltip('搜索'));
      expect(searchOpened, isTrue);

      // 双击问候区触发回顶。
      final greetingCenter = tester.getCenter(find.text('早上好'));
      await tester.tapAt(greetingCenter);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(greetingCenter);
      await tester.pump(const Duration(milliseconds: 250));
      expect(scrolledTop, isTrue);

      // 启动扫描：头部副文案直接内联 14dp 琥珀进度环，不再显示重复横幅。
      scanRepo.nextJobs = [
        ScanJob(
          id: 'job-1',
          sourceId: 'source-1',
          status: 'running',
          phase: 'scan',
          discoveredCount: 5,
          processedCount: 3,
          failedCount: 0,
          startedAt: DateTime(2026, 8, 1),
          finishedAt: null,
          errorCode: null,
          errorMessage: null,
          createdAt: DateTime(2026, 8, 1),
          updatedAt: DateTime(2026, 8, 1),
          processing: const ProcessingSummary(
            status: 'running',
            total: 10,
            discovered: 5,
            probing: 2,
            thumbnailing: 0,
            ready: 3,
            failed: 0,
          ),
        ),
      ];
      settings.startScan();
      await tester.pump();
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(HomeTopBar),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.text('正在扫描目录'), findsOneWidget);
      expect(find.byType(LumaBanner), findsNothing);

      await tester.tap(find.text('正在扫描目录'));
      expect(settingsOpened, isTrue);

      // 2) 宽屏 1280×800：头部不再重复渲染 BrandMark。
      _setViewport(tester, const Size(1280, 800));
      await tester.pumpWidget(
        _wrapApp(dependencies, buildHarness(), dark: true),
      );
      await tester.pump();
      expect(find.byType(BrandMark), findsNothing);
      expect(find.text('早上好'), findsOneWidget);

      // 3) 扫描异常时显示 LumaBanner(warning)。
      final failedSettings = SettingsController(
        scanRepository: _FailingScanRepository(),
        scanPollInterval: const Duration(milliseconds: 50),
      );
      final failedDeps = AppDependencies(
        mediaRepository: _MemoryMediaRepository(items: const []),
        connectionService: MockConnectionService(),
        settingsController: failedSettings,
      );
      addTearDown(failedDeps.dispose);
      failedSettings.startScan();
      await tester.pumpWidget(
        _wrapApp(
          failedDeps,
          const Scaffold(body: LibraryStatusBanner()),
          dark: true,
        ),
      );
      await tester.pump();
      final banner = tester.widget<LumaBanner>(find.byType(LumaBanner));
      expect(banner.tone, LumaBannerTone.warning);
      expect(tester.takeException(), isNull);
      // 取消轮询并推进 FakeAsync 时钟，确保测试结束无悬挂定时器。
      settings.resetConnection();
      await tester.pump(const Duration(milliseconds: 60));
    });

    for (final (label, size, dark) in [
      ('手机浅色 390×844', const Size(390, 844), false),
      ('宽屏深色 1280×800', const Size(1280, 800), true),
    ]) {
      testWidgets('HomeTopBar 在$label下顶距与搜索钮几何对齐 LumaTopBar.large', (
        tester,
      ) async {
        _setViewport(tester, size);
        final dependencies = AppDependencies(
          mediaRepository: _MemoryMediaRepository(items: const []),
          connectionService: MockConnectionService(),
        );
        addTearDown(dependencies.dispose);

        final inset = LumaPageMetrics.sideInset(size.width);

        // 1) 无副文案态：顶距为 LumaLayout.pagePaddingTop，搜索钮与问候行垂直中线齐平。
        await tester.pumpWidget(
          _wrapApp(
            dependencies,
            Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HomeTopBar(
                    now: DateTime(2026, 8, 1, 9, 30),
                    onOpenSearch: () {},
                    onScrollToTop: () {},
                  ),
                ],
              ),
            ),
            dark: dark,
          ),
        );
        await tester.pump();

        final topBarPadding = tester.widget<Padding>(
          find
              .descendant(
                of: find.byType(HomeTopBar),
                matching: find.byType(Padding),
              )
              .first,
        );
        expect(
          topBarPadding.padding,
          EdgeInsets.fromLTRB(
            inset,
            LumaLayout.pagePaddingTop,
            inset,
            LumaSpacing.sm,
          ),
        );

        final topBarRect = tester.getRect(find.byType(HomeTopBar));
        final greetingRowRect = tester.getRect(
          find
              .descendant(
                of: find.byType(HomeTopBar),
                matching: find.byType(Row),
              )
              .first,
        );
        final homeSearchRect = tester.getRect(find.byTooltip('搜索'));

        expect(
          greetingRowRect.top - topBarRect.top,
          closeTo(LumaLayout.pagePaddingTop, 0.5),
        );
        expect(
          homeSearchRect.top - topBarRect.top,
          closeTo(LumaLayout.pagePaddingTop, 0.5),
        );
        expect(homeSearchRect.right, closeTo(size.width - inset, 0.5));
        expect(
          (homeSearchRect.center.dy - greetingRowRect.center.dy).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(
          (homeSearchRect.center.dy - tester.getCenter(find.text('早上好')).dy)
              .abs(),
          lessThanOrEqualTo(1.0),
        );

        // 2) 同视口对照 LumaTopBar.large，确认右侧搜索钮顶/右/中线完全一致。
        await tester.pumpWidget(
          _wrapApp(
            dependencies,
            Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LumaTopBar.large(
                    title: '影视',
                    actions: [
                      LumaIconButton(
                        icon: Icons.search_rounded,
                        tooltip: '搜索',
                        variant: LumaIconButtonVariant.surface,
                        onPressed: () {},
                      ),
                    ],
                  ),
                ],
              ),
            ),
            dark: dark,
          ),
        );
        await tester.pump();

        final largeSearchRect = tester.getRect(find.byTooltip('搜索'));
        expect(
          (homeSearchRect.top - largeSearchRect.top).abs(),
          lessThanOrEqualTo(0.5),
        );
        expect(
          (homeSearchRect.right - largeSearchRect.right).abs(),
          lessThanOrEqualTo(0.5),
        );
        expect(
          (homeSearchRect.center.dy - largeSearchRect.center.dy).abs(),
          lessThanOrEqualTo(0.5),
        );

        // 3) 带服务器副文案态：顶距保持 12dp，搜索钮右边界与整行垂直中线仍对齐。
        dependencies.session.connect(_serverProfile(name: '家庭影院'));
        await tester.pumpWidget(
          _wrapApp(
            dependencies,
            Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HomeTopBar(
                    now: DateTime(2026, 8, 1, 9, 30),
                    onOpenSearch: () {},
                    onScrollToTop: () {},
                  ),
                ],
              ),
            ),
            dark: dark,
          ),
        );
        await tester.pump();

        final subtitleBarRect = tester.getRect(find.byType(HomeTopBar));
        final subtitleRowRect = tester.getRect(
          find
              .descendant(
                of: find.byType(HomeTopBar),
                matching: find.byType(Row),
              )
              .first,
        );
        final subtitleSearchRect = tester.getRect(find.byTooltip('搜索'));
        expect(
          subtitleRowRect.top - subtitleBarRect.top,
          closeTo(LumaLayout.pagePaddingTop, 0.5),
        );
        expect(subtitleSearchRect.right, closeTo(size.width - inset, 0.5));
        expect(
          (subtitleSearchRect.center.dy - subtitleRowRect.center.dy).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('继续观看：手机不吞项、宽屏右栏与主打卡操作', () {
    testWidgets('手机 390×844 展示首项主卡 + 其余 4 项完整进入货架（零吞项）', (tester) async {
      _setViewport(tester, const Size(390, 844));
      final continuing = [
        _video('c1', title: '继续一', progress: 0.25, resolution: '3840x2160'),
        _video('c2', title: '继续二', progress: 0.35),
        _video('c3', title: '继续三', progress: 0.45),
        _video('c4', title: '继续四', progress: 0.55),
        _video('c5', title: '继续五', progress: 0.65),
      ];
      final dependencies = AppDependencies(
        mediaRepository: _MemoryMediaRepository(
          items: continuing,
          continueWatching: continuing,
        ),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      await dependencies.media.load();

      String? openedId;
      await tester.pumpWidget(
        _wrapApp(
          dependencies,
          HomePage(
            onOpenMedia: (item, {heroTag}) => openedId = item.id,
            onOpenSearch: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 主打卡为 c1，含 4K 语义分辨率与 4dp 底部进度条，手机端不渲染「接着看」。
      final spotlight = find.byType(ContinueSpotlight);
      expect(spotlight, findsOneWidget);
      expect(find.descendant(of: spotlight, matching: find.text('继续一')), findsOneWidget);
      expect(find.descendant(of: spotlight, matching: find.textContaining('4K')), findsOneWidget);
      expect(find.text('接着看'), findsNothing);
      final progressBar = tester.widget<CoverProgressBar>(
        find.descendant(of: spotlight, matching: find.byType(CoverProgressBar)),
      );
      expect(progressBar.height, 4);

      // 紧随其后的「继续观看」货架必须完整承接 c2..c5，绝不吞掉 c2..c4！
      final continueShelf = tester.widget<HorizontalMediaSection>(
        find.byWidgetPredicate(
          (w) => w is HorizontalMediaSection && w.title == '继续观看',
        ),
      );
      expect(continueShelf.items.map((e) => e.id).toList(), [
        'c2',
        'c3',
        'c4',
        'c5',
      ]);

      // 点击主卡封面主体进入详情。
      await tester.tap(
        find
            .descendant(
              of: spotlight,
              matching: find.byType(LumaFocusableSurface),
            )
            .first,
      );
      expect(openedId, 'c1');
      expect(tester.takeException(), isNull);
    });

    testWidgets('宽屏 1280×800 左主卡 + 右「接着看」LumaSurface(c2..c4) + 货架(c5)', (
      tester,
    ) async {
      _setViewport(tester, const Size(1280, 800));
      final continuing = [
        _video('c1', title: '继续一', progress: 0.25, resolution: '3840x2160'),
        _video('c2', title: '继续二', progress: 0.35),
        _video('c3', title: '继续三', progress: 0.45),
        _video('c4', title: '继续四', progress: 0.55),
        _video('c5', title: '继续五', progress: 0.65),
      ];
      final dependencies = AppDependencies(
        mediaRepository: _MemoryMediaRepository(
          items: continuing,
          continueWatching: continuing,
        ),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      await dependencies.media.load();

      await tester.pumpWidget(
        _wrapApp(
          dependencies,
          HomePage(onOpenMedia: (_, {heroTag}) {}, onOpenSearch: () {}),
          dark: true,
        ),
      );
      await tester.pumpAndSettle();

      final spotlight = find.byType(ContinueSpotlight);
      expect(find.descendant(of: spotlight, matching: find.text('接着看')), findsOneWidget);
      expect(find.descendant(of: spotlight, matching: find.byType(LumaSurface)), findsOneWidget);
      expect(find.descendant(of: spotlight, matching: find.text('继续二')), findsOneWidget);
      expect(find.descendant(of: spotlight, matching: find.text('继续三')), findsOneWidget);
      expect(find.descendant(of: spotlight, matching: find.text('继续四')), findsOneWidget);

      final continueShelf = tester.widget<HorizontalMediaSection>(
        find.byWidgetPredicate(
          (w) => w is HorizontalMediaSection && w.title == '继续观看',
        ),
      );
      expect(continueShelf.items.map((e) => e.id).toList(), ['c5']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ContinueSpotlight 48dp 右下播放主钮独立触发起播回调', (tester) async {
      _setViewport(tester, const Size(390, 844));
      final dependencies = AppDependencies(
        mediaRepository: _MemoryMediaRepository(items: const []),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      var played = false;
      var opened = false;
      await tester.pumpWidget(
        _wrapApp(
          dependencies,
          Scaffold(
            body: ContinueSpotlight(
              item: _video('hero', progress: 0.5, resolution: '3840x2160'),
              upNext: const [],
              onOpen: (_) => opened = true,
              onPlay: () => played = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final playBtn = find.byTooltip('继续播放');
      expect(tester.getSize(playBtn).width, greaterThanOrEqualTo(48));
      await tester.tap(playBtn);
      expect(played, isTrue);
      expect(opened, isFalse);
    });
  });

  group('智能路由分流 openMediaOrCatalog', () {
    testWidgets('电影/剧集关联条目进作品详情并复用缓存首帧，个人视频进单条详情', (tester) async {
      _setViewport(tester, const Size(390, 844));
      final cachedMovie = _catalogItem('cat-m1', title: '沙丘首帧缓存');
      final movieMedia = _video(
        'media-m1',
        title: '沙丘',
        catalogItemId: 'cat-m1',
        libraryKind: 'movies',
      );
      final personalMedia = _video(
        'media-p1',
        title: '海边露营',
        libraryKind: 'personal',
      );
      final dependencies = AppDependencies(
        mediaRepository: _MemoryMediaRepository(
          items: [movieMedia, personalMedia],
        ),
        catalogRepository: _MemoryCatalogRepository(movies: [cachedMovie]),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      dependencies.session.connect(_serverProfile());
      dependencies.catalog.rememberAll([cachedMovie], notify: false);
      await dependencies.media.load();

      final router = createAppRouter(dependencies);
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

      final navContext = tester.element(find.byType(HomePage));
      navContext.openMediaOrCatalog(movieMedia);
      await tester.pumpAndSettle();
      expect(find.byType(CatalogDetailPage), findsOneWidget);
      final detailPage = tester.widget<CatalogDetailPage>(
        find.byType(CatalogDetailPage),
      );
      expect(detailPage.catalogId, 'cat-m1');
      expect(detailPage.initialItem?.id, 'cat-m1');

      router.pop();
      await tester.pumpAndSettle();

      navContext.openMediaOrCatalog(personalMedia);
      await tester.pumpAndSettle();
      expect(find.byType(MediaDetailPage), findsOneWidget);
      expect(
        tester.widget<MediaDetailPage>(find.byType(MediaDetailPage)).mediaId,
        'media-p1',
      );
    });
  });

  group('首页全分区布局：最近影视、最近照片进画廊、收藏切换与多端主题', () {
    for (final config in [
      (name: '320px 窄手机浅色大字号', size: const Size(320, 640), dark: false, scale: 1.5),
      (name: '390px 手机浅色', size: const Size(390, 844), dark: false, scale: 1.0),
      (name: '1280px 宽屏深色', size: const Size(1280, 800), dark: true, scale: 1.0),
    ]) {
      testWidgets('${config.name}: 渲染影视、照片条与收藏品类切换无溢出', (tester) async {
        _setViewport(tester, config.size);
        final movie = _catalogItem(
          'm-fav',
          title: '星际穿越',
          updatedAt: DateTime(2026, 8, 20),
          favorite: true,
        );
        final series = _catalogItem(
          's-1',
          kind: CatalogKind.series,
          title: '漫长的季节',
          updatedAt: DateTime(2026, 8, 18),
        );
        final personalFav = _video('pv-1', title: '毕业典礼', isFavorite: true);
        final photoPortrait = _photo('ph-1', aspectRatio: 0.4, isFavorite: true);
        final photoWide = _photo('ph-2', aspectRatio: 2.6);

        final dependencies = AppDependencies(
          mediaRepository: _MemoryMediaRepository(
            items: [personalFav, photoPortrait, photoWide],
          ),
          catalogRepository: _MemoryCatalogRepository(
            movies: [movie],
            series: [series],
          ),
          connectionService: MockConnectionService(),
        );
        addTearDown(dependencies.dispose);
        dependencies.session.connect(_serverProfile());
        await dependencies.media.load();

        CatalogItem? openedCatalog;
        List<String>? galleryIds;
        String? galleryInitialId;

        await tester.pumpWidget(
          _wrapApp(
            dependencies,
            HomePage(
              onOpenMedia: (_, {heroTag}) {},
              onOpenSearch: () {},
              onOpenCatalog: (item, {heroTag}) => openedCatalog = item,
              onOpenPhotoGallery: (gallery, {heroTag}) async {
                galleryInitialId = gallery.currentItem?.id;
                final ids = <String>[
                  if (gallery.currentItem != null) gallery.currentItem!.id,
                ];
                while (gallery.canNext) {
                  await gallery.next();
                  if (gallery.currentItem != null) {
                    ids.add(gallery.currentItem!.id);
                  }
                }
                galleryIds = ids;
              },
            ),
            dark: config.dark,
            textScale: config.scale,
          ),
        );
        await tester.pumpAndSettle();

        // 1) 最近加入影视：2:3 CatalogCard 货架可点击进入作品详情。
        expect(find.text('最近加入影视'), findsOneWidget);
        final movieCard = find.byKey(const ValueKey('home-recent-m-fav'));
        await tester.ensureVisible(movieCard);
        await tester.pumpAndSettle();
        await tester.tap(movieCard);
        expect(openedCatalog?.id, 'm-fav');

        // 2) 最近照片：156dp 自然比例胶片带（宽按 0.65..1.8 钳制），点击进画廊。
        final photoSection = find.text('最近照片');
        await tester.scrollUntilVisible(
          photoSection,
          200,
          scrollable: _verticalScrollable(),
        );
        await tester.pumpAndSettle();
        final portraitTile = find.byKey(const ValueKey('home-photo-ph-1'));
        final wideTile = find.byKey(const ValueKey('home-photo-ph-2'));
        await tester.ensureVisible(portraitTile);
        await tester.pumpAndSettle();
        expect(tester.getSize(portraitTile).height, 156);
        expect(tester.getSize(portraitTile).width, closeTo(156 * 0.65, 0.5));
        if (wideTile.evaluate().isNotEmpty) {
          expect(tester.getSize(wideTile).width, closeTo(156 * 1.8, 0.5));
        }

        await tester.tap(portraitTile);
        await tester.pumpAndSettle();
        expect(galleryInitialId, 'ph-1');
        expect(galleryIds, ['ph-1', 'ph-2']);

        // 3) 我的收藏：多品类收藏默认选「影视」，可用 LumaPill 切换至「视频」与「照片」。
        final favSection = find.byKey(const ValueKey('home-favorites-section'));
        await tester.scrollUntilVisible(
          favSection,
          240,
          scrollable: _verticalScrollable(),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: favSection, matching: find.byType(CatalogCard)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: favSection, matching: find.byType(MediaCard)),
          findsNothing,
        );

        final videosPill = find.byKey(const ValueKey('home-fav-pill-videos'));
        await tester.ensureVisible(videosPill);
        await tester.pumpAndSettle();
        await tester.tap(videosPill);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: favSection, matching: find.byType(MediaCard)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: favSection, matching: find.byType(CatalogCard)),
          findsNothing,
        );

        final photosPill = find.byKey(const ValueKey('home-fav-pill-photos'));
        await tester.ensureVisible(photosPill);
        await tester.pumpAndSettle();
        await tester.tap(photosPill);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: favSection,
            matching: find.byKey(const ValueKey('home-fav-photo-ph-1')),
          ),
          findsOneWidget,
        );

        expect(tester.takeException(), isNull);
      });
    }
  });

  group('首页去裸 Material 与术语守卫', () {
    test('features/home 普通端源码不含裸 Material 控件与禁用旧术语', () {
      final rawMaterial = RegExp(
        r'\b(FilledButton|OutlinedButton|TextButton|ChoiceChip|FilterChip|ActionChip|ListTile|MaterialBanner|PopupMenuButton|AppBar|LinearProgressIndicator)\b',
      );
      final forbiddenTerms = RegExp(r'(影音库|图片库|加入喜欢|媒体详情)');
      final dir = Directory('lib/features/home');
      expect(dir.existsSync(), isTrue);

      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final rel = entity.path.replaceAll('\\', '/');
        if (rel.contains('/tv_')) continue;
        final content = entity.readAsStringSync();
        expect(
          rawMaterial.hasMatch(content),
          isFalse,
          reason: '$rel 不得使用裸 Material 控件或 LinearProgressIndicator',
        );
        expect(
          forbiddenTerms.hasMatch(content),
          isFalse,
          reason: '$rel 不得出现禁用旧术语',
        );
      }
    });
  });
}

class _MemoryMediaRepository extends MockMediaRepository {
  _MemoryMediaRepository({
    required this.items,
    this.continueWatching = const [],
  });

  List<MediaItem> items;
  List<MediaItem> continueWatching;

  @override
  Future<List<MediaItem>> loadMedia() async => items;

  @override
  Future<List<MediaItem>> refresh() async => items;

  @override
  Future<List<MediaItem>> loadContinueWatching() async => continueWatching;

  @override
  Future<MediaItem> loadDetail(String id) async =>
      items.firstWhere((e) => e.id == id);

  @override
  Future<int> countMedia({MediaType? type}) async => items.length;
}

class _MemoryCatalogRepository implements CatalogRepository {
  _MemoryCatalogRepository({
    this.movies = const [],
    this.series = const [],
  });

  final List<CatalogItem> movies;
  final List<CatalogItem> series;

  @override
  Future<List<CatalogItem>> list({CatalogKind? kind, String? query}) async =>
      switch (kind) {
        CatalogKind.movie => movies,
        CatalogKind.series => series,
        null => [...movies, ...series],
      };

  @override
  Future<CatalogItem> detail(String id) async =>
      [...movies, ...series].firstWhere((e) => e.id == id);

  @override
  Future<CatalogFavorite> setFavorite({
    required String catalogId,
    required bool favorite,
    required int revision,
  }) async => CatalogFavorite(favorite: favorite, revision: revision + 1);
}

class _FakeScanRepository implements ScanRepository {
  List<ScanJob> nextJobs = const [];

  @override
  Future<List<ScanJob>> startAll() async => nextJobs;

  @override
  Future<ScanJob?> latest() async => nextJobs.firstOrNull;

  @override
  Future<List<ScanJob>> latestAll() async => nextJobs;

  @override
  Future<ScanJob> get(String id) async =>
      nextJobs.firstWhere((job) => job.id == id);
}

class _FailingScanRepository implements ScanRepository {
  @override
  Future<List<ScanJob>> startAll() async => throw StateError('磁盘离线');

  @override
  Future<ScanJob?> latest() async => null;

  @override
  Future<List<ScanJob>> latestAll() async => const [];

  @override
  Future<ScanJob> get(String id) async => throw StateError('磁盘离线');
}
