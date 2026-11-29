import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/fixtures/media_fixtures.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/features/details/details_controller.dart';
import 'package:luma/features/details/dialogs/image_preview_dialog.dart';
import 'package:luma/features/details/media_detail_page.dart';
import 'package:luma/features/details/widgets/detail_actions.dart';
import 'package:luma/features/details/widgets/detail_information.dart';
import 'package:luma/features/details/widgets/tv_media_detail_content.dart';
import 'package:luma/features/details/widgets/media_metadata.dart';
import 'package:luma/shared/media/authenticated_media_image.dart';
import 'package:luma/shared/media/media_artwork.dart';
import 'package:luma/shared/media/media_card.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  testWidgets('detail actions prioritize playback and keep favorite compact', (
    tester,
  ) async {
    final item = buildMediaFixtures().firstWhere(
      (item) => item.type == MediaType.video,
    );
    final media = MediaController(MockMediaRepository())..remember(item);
    final controller = DetailsController(mediaId: item.id, media: media);
    addTearDown(() {
      controller.dispose();
      media.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: DetailActions(controller: controller),
          ),
        ),
      ),
    );

    final play = tester.getRect(
      find.byKey(const ValueKey('detail-primary-action')),
    );
    final favorite = tester.getRect(
      find.byKey(const ValueKey('detail-favorite-action')),
    );
    expect(play.center.dy, favorite.center.dy);
    expect(play.right, lessThan(favorite.left));
    expect(favorite.width, LumaLayout.minTapTarget);
    expect(favorite.height, LumaLayout.minTapTarget);
  });

  testWidgets('TV 详情操作：收藏带文字且不小于 56dp，隐藏笔记编辑', (tester) async {
    final item = buildMediaFixtures()
        .firstWhere((item) => item.type == MediaType.video)
        .copyWith(filename: '纪录片_海岸线与远方_完整版_2026_2160p_多语言字幕_最终修订版.mkv');
    final media = MediaController(MockMediaRepository())..remember(item);
    final controller = DetailsController(
      mediaId: item.id,
      media: media,
      loadImmediately: false,
    );
    final playFocus = FocusNode();
    addTearDown(playFocus.dispose);
    addTearDown(() {
      controller.dispose();
      media.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: TvMediaDetailContent(
                controller: controller,
                artwork: const SizedBox.shrink(),
                playFocusNode: playFocus,
                autofocusPrimary: false,
              ),
            ),
          ),
        ),
      ),
    );

    // 收藏是带文字的可见按钮，高度不低于 TV 控件规格。
    final favorite = tester.getRect(
      find.byKey(const ValueKey('detail-favorite-action')),
    );
    expect(favorite.height, greaterThanOrEqualTo(56));
    // 电视专用资料保持只读，文件名仍完整可达。
    expect(find.text('编辑'), findsNothing);
    expect(find.text('文件名'), findsOneWidget);
    expect(find.text(item.filename), findsOneWidget);
  });

  testWidgets('video metadata uses unified LumaKeyValueList under 信息 section', (
    tester,
  ) async {
    final item = buildMediaFixtures().firstWhere(
      (item) => item.type == MediaType.video,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 600, child: MediaMetadata(item: item)),
          ),
        ),
      ),
    );

    expect(find.text('信息'), findsOneWidget);
    expect(find.byType(LumaKeyValueList), findsOneWidget);
    expect(find.text('时长'), findsOneWidget);
    expect(find.text('分辨率'), findsOneWidget);
    expect(find.text('格式'), findsOneWidget);
    expect(find.text('文件大小'), findsOneWidget);
    expect(find.text('添加时间'), findsOneWidget);
  });

  testWidgets('video detail waits for the actual route transition', (
    tester,
  ) async {
    final repository = _CountingDetailRepository();
    final dependencies = AppDependencies(
      mediaRepository: repository,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);
    final item = buildMediaFixtures().firstWhere(
      (entry) => entry.type == MediaType.video,
    );

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => Navigator.of(context).push<void>(
                  PageRouteBuilder<void>(
                    transitionDuration: const Duration(seconds: 1),
                    transitionsBuilder: (_, animation, _, child) =>
                        FadeTransition(opacity: animation, child: child),
                    pageBuilder: (_, _, _) => MediaDetailPage(
                      mediaId: item.id,
                      initialItem: item,
                      heroTag: 'detail-transition',
                    ),
                  ),
                ),
                child: const Text('打开媒体详情'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开媒体详情'));
    await tester.pump();
    expect(repository.detailCalls, 0);
    expect(repository.warmCalls, isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(repository.detailCalls, 0);
    await tester.pumpAndSettle();
    expect(repository.detailCalls, 1);
    expect(repository.warmCalls, [item.id]);
  });
  testWidgets('deep-linked video warms only after detail loading', (
    tester,
  ) async {
    final repository = _CountingDetailRepository()
      ..detailCompleter = Completer<MediaItem>();
    final dependencies = AppDependencies(
      mediaRepository: repository,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);
    final item = buildMediaFixtures().firstWhere(
      (entry) => entry.type == MediaType.video,
    );

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(home: MediaDetailPage(mediaId: item.id)),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(repository.detailCalls, 1);
    expect(repository.warmCalls, isEmpty);

    repository.detailCompleter!.complete(item);
    await tester.pump();
    await tester.pump();
    expect(repository.warmCalls, [item.id]);
    expect(find.byType(LumaBanner), findsNothing);
    expect(find.byType(MaterialBanner), findsNothing);
  });

  testWidgets('media detail keeps narrow stack and wide split layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);
    final item = buildMediaFixtures().firstWhere(
      (entry) => entry.type == MediaType.video,
    );

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          home: MediaDetailPage(mediaId: item.id, initialItem: item),
        ),
      ),
    );
    await tester.pump();
    final narrowArtwork = tester.getRect(find.byType(MediaArtwork));
    final narrowInfo = tester.getRect(find.byType(DetailInformation));
    expect(narrowInfo.top, greaterThan(narrowArtwork.bottom));

    tester.view.physicalSize = const Size(1200, 800);
    await tester.pump();
    final wideArtwork = tester.getRect(find.byType(MediaArtwork));
    final wideInfo = tester.getRect(find.byType(DetailInformation));
    expect(wideInfo.left, greaterThan(wideArtwork.right));
  });

  testWidgets('image hero source and detail reuse the thumbnail cache key', (
    tester,
  ) async {
    final item = buildMediaFixtures()
        .firstWhere((entry) => entry.type == MediaType.image)
        .copyWith(thumbnailUrl: '/thumbnail');
    final repository = _CountingDetailRepository();
    final dependencies = AppDependencies(
      mediaRepository: repository,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              child: MediaCard(
                item: item,
                heroTag: 'recent-${item.id}',
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final source = tester.widget<AuthenticatedMediaImage>(
      find.byType(AuthenticatedMediaImage),
    );
    expect(source.cacheWidth, MediaArtwork.heroThumbnailCacheWidth);
    expect(source.cacheHeight, isNull);

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          home: MediaDetailPage(
            mediaId: item.id,
            initialItem: item,
            heroTag: 'recent-${item.id}',
          ),
        ),
      ),
    );
    await tester.pump();
    final target = tester.widget<AuthenticatedMediaImage>(
      find.byType(AuthenticatedMediaImage),
    );
    expect(target.cacheWidth, MediaArtwork.heroThumbnailCacheWidth);
    expect(target.cacheHeight, isNull);
    await tester.pumpAndSettle();
    expect(repository.warmCalls, isEmpty);
  });

  testWidgets('image preview uses the source Hero without a colored barrier', (
    tester,
  ) async {
    final item = buildMediaFixtures().firstWhere(
      (entry) => entry.type == MediaType.image,
    );
    const heroTag = 'image-preview-route';
    ImagePreviewAction? action;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: Hero(
                tag: heroTag,
                child: Material(
                  child: InkWell(
                    onTap: () async {
                      action = await showImagePreviewDialog(
                        context,
                        item,
                        heroTag: heroTag,
                      );
                    },
                    child: const SizedBox(
                      width: 120,
                      height: 120,
                      child: Text('打开图片'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开图片'));
    await tester.pumpAndSettle();

    expect(find.byType(ImagePreviewDialog), findsOneWidget);
    final barriers = tester.widgetList<ModalBarrier>(find.byType(ModalBarrier));
    expect(
      barriers.every(
        (barrier) => barrier.color == null || barrier.color!.a == 0,
      ),
      isTrue,
    );
    final route = ModalRoute.of(
      tester.element(find.byType(ImagePreviewDialog)),
    );
    expect(route, isA<PageRoute<void>>());
    expect(route?.opaque, isTrue);
    final previewHero = tester.widget<Hero>(
      find.descendant(
        of: find.byType(ImagePreviewDialog),
        matching: find.byType(Hero),
      ),
    );
    expect(previewHero.tag, heroTag);
    expect(previewHero.flightShuttleBuilder, isNotNull);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);

    await tester.tap(find.byTooltip('详情'));
    await tester.pumpAndSettle();
    // 普通端点击详情就地弹出信息面板，不关闭全屏预览。
    expect(find.byKey(const ValueKey('image-info-sheet')), findsOneWidget);
    expect(find.byType(ImagePreviewDialog), findsOneWidget);
    expect(action, isNull);

    await tester.tap(
      find
          .descendant(
            of: find.byKey(const ValueKey('luma-sheet-dialog')),
            matching: find.byTooltip('关闭'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('image-info-sheet')), findsNothing);
    expect(find.byType(ImagePreviewDialog), findsOneWidget);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(ImagePreviewDialog), findsNothing);
    expect(action, isNull);
  });
}

class _CountingDetailRepository extends MockMediaRepository {
  var detailCalls = 0;
  final warmCalls = <String>[];
  Completer<MediaItem>? detailCompleter;

  @override
  Future<MediaItem> loadDetail(String id) {
    detailCalls++;
    final completer = detailCompleter;
    if (completer != null) return completer.future;
    return super.loadDetail(id);
  }

  @override
  Future<void> warmStream(String id) async {
    warmCalls.add(id);
  }
}
