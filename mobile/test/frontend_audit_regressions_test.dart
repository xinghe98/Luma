// 前端全面审查回归测试：覆盖异常文案脱敏、影视目录失效与错误收敛、详情路由隔离与删图回退、
// 媒体库筛选/空态/窄屏工具栏溢出菜单、图片预览缩放与单图 TV 落焦，以及登录与 TV 首屏大字布局。
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_device_profile.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/core/extensions.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/core/theme/tv_theme.dart';
import 'package:luma/data/api/api_exception.dart';
import 'package:luma/data/api/api_session.dart';
import 'package:luma/data/fixtures/media_fixtures.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/api_catalog.dart';
import 'package:luma/data/models/media_filter.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/repositories/catalog_repository.dart';
import 'package:luma/features/catalog/catalog_collection_page.dart';
import 'package:luma/features/catalog/catalog_controller.dart';
import 'package:luma/features/catalog/catalog_store.dart';
import 'package:luma/features/catalog/widgets/catalog_card.dart';
import 'package:luma/features/connection/connection_page.dart';
import 'package:luma/features/details/details_controller.dart';
import 'package:luma/features/details/dialogs/image_preview_dialog.dart';
import 'package:luma/features/details/media_detail_page.dart';
import 'package:luma/features/home/widgets/tv_home_feature.dart';
import 'package:luma/features/library/library_controller.dart';
import 'package:luma/features/library/library_page.dart';
import 'package:luma/features/player/player_session_controller.dart';
import 'package:luma/shared/media/image_gallery_controller.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  group('presentUserError 异常文案收敛', () {
    test('将 ApiException、DioException 与运行时错误转换为清晰中文提示', () {
      expect(
        presentUserError(
          const ApiException(message: '目标目录不可写', code: 'forbidden'),
        ),
        '目标目录不可写',
      );
      expect(
        presentUserError(const ApiException(message: 'Request failed')),
        '操作失败，请稍后重试',
      );
      final req = RequestOptions(path: '/api/v1/media');
      expect(
        presentUserError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.connectionTimeout,
          ),
        ),
        '请求超时，请检查网络连接',
      );
      expect(
        presentUserError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.connectionError,
          ),
        ),
        '无法连接服务器，请检查网络状态',
      );
      expect(
        presentUserError(
          DioException(requestOptions: req, type: DioExceptionType.cancel),
        ),
        '请求已取消',
      );
      expect(presentUserError(StateError('没有可用的媒体源')), '没有可用的媒体源');
      expect(presentUserError(const FormatException('bad json')), '操作失败，请稍后重试');
      expect(presentUserError(const FormatException('服务返回了无效格式')), '服务返回了无效格式');
    });
  });

  group('CatalogStore 与 CatalogController 稳定性', () {
    test('invalidateAll 失效快照后，拉取失败仅请求一次且不触发死循环', () async {
      final repo = _SwitchableCatalogRepository();
      final store = CatalogStore(repo);
      final controller = CatalogController(store, kind: CatalogKind.movie);
      addTearDown(() {
        controller.dispose();
        store.dispose();
      });

      await controller.load();
      expect(controller.state, CatalogLoadState.ready);
      expect(controller.items, hasLength(1));
      expect(repo.listCalls, 1);

      repo.shouldFail = true;
      // invalidateAll 会主动通知已启动的 CatalogController 发起一次重拉；
      // 失败后必须收敛在 error 状态，不得因仍处于 invalidated 而无限递归重拉。
      store.invalidateAll();
      expect(store.isKindInvalidated(CatalogKind.movie), isTrue);

      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state, CatalogLoadState.error);
      expect(controller.items, hasLength(1));
      expect(repo.listCalls, 2);
    });

    test('完整分类列表与总览货架使用不同 Hero 作用域避免路由栈冲突', () {
      final movie = _sampleCatalogItem('movie-hero-1');
      final overviewTag = CatalogCard.heroTagFor(movie);
      final collectionTag = CatalogCard.heroTagFor(movie, scope: 'collection');
      expect(overviewTag, isNot(equals(collectionTag)));
      expect(collectionTag, contains('collection'));
    });

    testWidgets('非 TV 完整分类列表刷新失败时展示内联重试提示', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = _SwitchableCatalogRepository()..shouldFail = true;
      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        catalogRepository: repo,
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.light(),
            home: CatalogCollectionPage(
              kind: CatalogKind.movie,
              initialItems: [_sampleCatalogItem('movie-keep')],
              onOpenCatalog: (_, {heroTag}) {},
              onOpenSearch: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('保留电影'), findsOneWidget);
      expect(find.text('刷新失败'), findsOneWidget);
      expect(find.text('仍可浏览已加载的作品。'), findsOneWidget);
      expect(find.text('重新刷新'), findsOneWidget);
    });
  });

  group('MediaController、DetailsController 与详情页行为', () {
    test('MediaController.refresh 保留首页前 50 条之外已缓存的详情条目', () async {
      final repo = _DeepItemMediaRepository();
      final media = MediaController(repo);
      addTearDown(media.dispose);

      await media.refresh();
      final deepItem = await media.fetchDetail('deep-item-999');
      expect(deepItem?.title, '深层媒体条目');
      expect(media.findById('deep-item-999'), isNotNull);

      await media.refresh();
      expect(media.findById('deep-item-999')?.title, '深层媒体条目');
    });

    test('DetailsController 路由级加载与错误状态彼此隔离', () async {
      final repo = _SelectiveFailDetailRepository(failId: 'missing-id');
      final media = MediaController(repo);
      final okController = DetailsController(
        mediaId: 'ok-id',
        media: media,
        loadImmediately: false,
      );
      final failController = DetailsController(
        mediaId: 'missing-id',
        media: media,
        loadImmediately: false,
      );
      addTearDown(() {
        okController.dispose();
        failController.dispose();
        media.dispose();
      });

      await Future.wait([okController.reload(), failController.reload()]);

      expect(okController.item?.id, 'ok-id');
      expect(okController.detailError, isNull);
      expect(failController.item, isNull);
      expect(failController.detailError, isNotNull);
    });

    testWidgets('媒体详情在无标签时隐藏空标签区块，且预览内删图后自动返回上一页', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final imageNoTags = buildMediaFixtures()
          .firstWhere((entry) => entry.type == MediaType.image)
          .copyWith(tags: const []);
      final repo = _MutableSingleImageRepository(imageNoTags);
      final dependencies = AppDependencies(
        mediaRepository: repo,
        catalogRepository: const EmptyCatalogRepository(),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      dependencies.media.remember(imageNoTags, notify: false);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MediaDetailPage(
                          mediaId: imageNoTags.id,
                          initialItem: imageNoTags,
                        ),
                      ),
                    ),
                    child: const Text('打开图片详情'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开图片详情'));
      await tester.pumpAndSettle();

      expect(find.text(imageNoTags.title), findsWidgets);
      expect(find.text('标签'), findsNothing);

      await tester.tap(find.text('查看大图'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('删除图片'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('永久删除'));
      await tester.pumpAndSettle();

      expect(find.text('打开图片详情'), findsOneWidget);
      expect(find.text('找不到该媒体，可能已被移除或尚未加载。'), findsNothing);
    });
  });

  group('LibraryController 与 LibraryPage 筛选及窄屏交互', () {
    test('LibraryController 过滤不匹配的 initialItems，且刷新失败保留分页游标', () async {
      final mixed = buildMediaFixtures();
      final repo = _PagedFailOnRefreshRepository();
      final media = MediaController(repo);
      final controller = LibraryController(
        fixedType: MediaType.video,
        fixedLibraryKind: 'personal',
        media: media,
        initialItems: mixed,
        pageSize: 2,
      );
      addTearDown(() {
        controller.dispose();
        media.dispose();
      });

      expect(
        controller.visibleItems().every(
          (item) =>
              item.type == MediaType.video && item.libraryKind == 'personal',
        ),
        isTrue,
      );

      await controller.refresh();
      expect(controller.hasMore, isTrue);

      repo.failNextSearch = true;
      await controller.refresh();
      expect(controller.loadState, LoadState.error);
      expect(controller.hasMore, isTrue);
    });

    testWidgets('个人视频库区分无内容空态与筛选无结果空态，并在 320px 溢出菜单提供筛选排序', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final emptyDeps = AppDependencies(
        mediaRepository: _EmptyPersonalVideoRepository(),
        catalogRepository: const EmptyCatalogRepository(),
        connectionService: MockConnectionService(),
      );
      addTearDown(emptyDeps.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: emptyDeps,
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

      expect(find.text('还没有个人视频'), findsOneWidget);
      expect(find.text('清除筛选条件'), findsNothing);

      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('筛选'), findsOneWidget);
      expect(find.text('最新添加'), findsOneWidget);

      await tester.tap(find.text('筛选'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('仅显示收藏'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('应用筛选'));
      await tester.pumpAndSettle();

      expect(find.text('没有匹配的视频'), findsOneWidget);
      expect(find.text('清除筛选条件'), findsOneWidget);
    });
  });

  group('图片预览缩放、TV 焦点与布局回归', () {
    testWidgets('图片预览支持双击与键盘 = / 0 缩放及还原', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final items = buildMediaFixtures()
          .where((entry) => entry.type == MediaType.image)
          .take(2)
          .toList();
      final gallery = ImageGalleryController(
        items: items,
        initialId: items.first.id,
      );
      addTearDown(gallery.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => showImagePreviewDialog(
                  context,
                  items.first,
                  gallery: gallery,
                ),
                child: const Text('打开预览'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开预览'));
      await tester.pumpAndSettle();

      TransformationController currentTransform() => tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
          .transformationController!;

      expect(currentTransform().value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));

      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.pump();
      expect(currentTransform().value.getMaxScaleOnAxis(), closeTo(1.25, 0.01));

      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      await tester.pump();
      expect(currentTransform().value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));

      // 双击切换 2.5x 放大与 1.0x 还原。
      final center = tester.getCenter(find.byType(InteractiveViewer).first);
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(currentTransform().value.getMaxScaleOnAxis(), closeTo(2.5, 0.01));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
    });

    testWidgets('TV 单张图片预览按方向键下直接跨过禁用导航落焦工具栏，Back 先还原缩放再退出', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final singleImage = buildMediaFixtures()
          .where((entry) => entry.type == MediaType.image)
          .take(1)
          .toList();
      final gallery = ImageGalleryController(
        items: singleImage,
        initialId: singleImage.first.id,
      );
      addTearDown(gallery.dispose);
      final dependencies = AppDependencies(
        deviceProfile: AppDeviceProfile.television,
        mediaRepository: MockMediaRepository(),
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: applyTvTheme(LumaTheme.dark()),
            home: Builder(
              builder: (context) => Scaffold(
                body: FilledButton(
                  onPressed: () => showImagePreviewDialog(
                    context,
                    singleImage.first,
                    gallery: gallery,
                  ),
                  child: const Text('打开单图预览'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开单图预览'));
      await tester.pumpAndSettle();

      TransformationController currentTransform() => tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
          .transformationController!;

      // 单图无可用上一张/下一张：按下键直接进入工具栏首按钮（放大），按 Enter 放大到 1.25x。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(currentTransform().value.getMaxScaleOnAxis(), closeTo(1.25, 0.01));

      // TV Back（Escape）第一次先还原缩放，第二次关闭预览。
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(currentTransform().value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('打开单图预览'), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      testWidgets('320px 1.6x 大字下连接页主机与端口纵向堆叠且无溢出 (${brightness.name})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final dependencies = AppDependencies(
          mediaRepository: MockMediaRepository(),
          connectionService: MockConnectionService(),
        );
        addTearDown(dependencies.dispose);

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
                ).copyWith(textScaler: const TextScaler.linear(1.6)),
                child: child!,
              ),
              home: const ConnectionPage(),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        final hostRect = tester.getRect(
          find.byWidgetPredicate(
            (widget) => widget is LumaTextField && widget.label == '服务器地址',
          ),
        );
        final portRect = tester.getRect(
          find.byWidgetPredicate(
            (widget) => widget is LumaTextField && widget.label == '端口',
          ),
        );
        expect(portRect.top, greaterThanOrEqualTo(hostRect.bottom));
      });
    }

    testWidgets('TV 首屏卡片在 960x540 与 1.5x 字体缩放下无溢出', (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final longItem = buildMediaFixtures().first.copyWith(
        title: '非常长的家庭放映室纪录片标题：跨越四季的山海与城市光影纪实特别剪辑版',
        resolution: '3840x2160 HDR10',
        progress: 0.42,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: applyTvTheme(LumaTheme.dark()),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: TvHomeFeature(
                item: longItem,
                onOpen: () {},
                onRefresh: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('继续播放'), findsOneWidget);
    });

    test('PlayerSessionController 记录迷你窗纹理挂载状态并在卸载时通知全屏页接管', () async {
      final media = MediaController(MockMediaRepository());
      final apiSession = ApiSession();
      final session = PlayerSessionController(
        media: media,
        apiSession: apiSession,
      );
      addTearDown(() async {
        await session.close();
        media.dispose();
      });

      var notifications = 0;
      session.addListener(() => notifications++);
      expect(session.miniSurfaceMounted, isFalse);

      // initState 挂载期静默记录，避免构建期间触发重排。
      session.setMiniSurfaceMounted(true);
      expect(session.miniSurfaceMounted, isTrue);
      expect(notifications, 0);

      // dispose 卸载时立即或帧末通知等待挂载纹理的全屏播放页。
      session.setMiniSurfaceMounted(false);
      expect(session.miniSurfaceMounted, isFalse);
      expect(notifications, 1);
    });

    testWidgets('图片预览支持鼠标滚轮缩放', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final items = buildMediaFixtures()
          .where((entry) => entry.type == MediaType.image)
          .take(1)
          .toList();
      final gallery = ImageGalleryController(
        items: items,
        initialId: items.first.id,
      );
      addTearDown(gallery.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => showImagePreviewDialog(
                  context,
                  items.first,
                  gallery: gallery,
                ),
                child: const Text('打开滚轮预览'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开滚轮预览'));
      await tester.pumpAndSettle();

      final viewer = find.byType(InteractiveViewer).first;
      final center = tester.getCenter(viewer);
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: center,
          scrollDelta: const Offset(0, -120),
        ),
      );
      await tester.pump();

      final scale = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      expect(scale, greaterThan(1.0));
    });
  });
}

CatalogItem _sampleCatalogItem(String id) => CatalogItem(
  id: id,
  sourceId: 'src-1',
  kind: CatalogKind.movie,
  title: '保留电影',
  year: 2026,
  mediaCount: 1,
  episodeCount: 0,
  completedCount: 0,
  playableMediaId: 'media-1',
  thumbnailUrl: '',
  posterUrl: '',
  durationMs: 5400000,
  resolution: '1080p',
  progressMs: 0,
  completed: false,
  updatedAt: DateTime(2026, 8, 1),
);

class _SwitchableCatalogRepository implements CatalogRepository {
  bool shouldFail = false;
  int listCalls = 0;

  @override
  Future<List<CatalogItem>> list({CatalogKind? kind, String? query}) async {
    listCalls++;
    if (shouldFail) {
      throw const ApiException(message: '目录服务暂时不可用');
    }
    return [_sampleCatalogItem('movie-1')];
  }

  @override
  Future<CatalogItem> detail(String id) async => _sampleCatalogItem(id);

  @override
  Future<CatalogFavorite> setFavorite({
    required String catalogId,
    required bool favorite,
    required int revision,
  }) async => CatalogFavorite(favorite: favorite, revision: revision + 1);
}

class _DeepItemMediaRepository extends MockMediaRepository {
  @override
  Future<MediaItem> loadDetail(String id) async {
    if (id == 'deep-item-999') {
      return MediaItem(
        id: id,
        title: '深层媒体条目',
        type: MediaType.video,
        duration: const Duration(minutes: 15),
        resolution: '1080p',
        format: 'MP4',
        fileSize: '500 MB',
        directory: '/archive',
        tags: const ['归档'],
        addedAt: DateTime(2025, 1, 1),
        artSeed: 42,
      );
    }
    return super.loadDetail(id);
  }
}

class _SelectiveFailDetailRepository extends MockMediaRepository {
  _SelectiveFailDetailRepository({required this.failId});

  final String failId;

  @override
  Future<MediaItem> loadDetail(String id) async {
    if (id == failId) {
      throw const ApiException(message: '获取媒体详情失败');
    }
    return MediaItem(
      id: id,
      title: '正常媒体',
      type: MediaType.video,
      duration: const Duration(minutes: 10),
      resolution: '1080p',
      format: 'MP4',
      fileSize: '200 MB',
      directory: '/videos',
      tags: const [],
      addedAt: DateTime(2026, 1, 1),
      artSeed: 7,
    );
  }
}

class _MutableSingleImageRepository extends MockMediaRepository {
  _MutableSingleImageRepository(this._image);

  MediaItem? _image;

  @override
  Future<MediaItem> loadDetail(String id) async {
    final current = _image;
    if (current != null && current.id == id) return current;
    throw const ApiException(message: '媒体不存在', statusCode: 404);
  }

  @override
  Future<void> deleteImage(String id) async {
    if (_image?.id == id) {
      _image = null;
    }
  }
}

class _PagedFailOnRefreshRepository extends MockMediaRepository {
  bool failNextSearch = false;

  @override
  Future<MediaListPage> searchPage(
    MediaFilter filter, {
    String? cursor,
    int? limit,
  }) async {
    if (failNextSearch) {
      failNextSearch = false;
      throw const ApiException(message: '分页刷新失败');
    }
    final item = MediaItem(
      id: 'pv-${cursor ?? '0'}',
      title: '个人视频 ${cursor ?? '0'}',
      type: MediaType.video,
      libraryKind: 'personal',
      duration: const Duration(minutes: 8),
      resolution: '1080p',
      format: 'MP4',
      fileSize: '300 MB',
      directory: '/personal',
      tags: const [],
      addedAt: DateTime(2026, 5, 1),
      artSeed: 3,
    );
    return MediaListPage(
      items: [item],
      nextCursor: cursor == null ? 'next-2' : null,
    );
  }
}

class _EmptyPersonalVideoRepository extends MockMediaRepository {
  @override
  Future<MediaListPage> searchPage(
    MediaFilter filter, {
    String? cursor,
    int? limit,
  }) async => const MediaListPage(items: [], nextCursor: null);
}
