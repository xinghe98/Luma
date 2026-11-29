// 瀑布流与规则媒体网格的消费回归：复用真实卡片、解码组件及布局委托。
// 测试驱动视口与悬停，组件状态随卸载释放，临时视口在用例结束后恢复。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/shared/interaction/luma_focusable_surface.dart';
import 'package:luma/shared/media/authenticated_media_image.dart';
import 'package:luma/shared/media/masonry_media_sliver.dart';
import 'package:luma/shared/media/masonry_media_tile.dart';
import 'package:luma/shared/media/media_artwork.dart';
import 'package:luma/shared/media/media_card.dart';
import 'package:luma/shared/media/responsive_media_grid.dart';

void main() {
  MediaItem item(int index) => MediaItem(
    id: 'image-$index',
    title: '图片 $index',
    type: MediaType.image,
    duration: Duration.zero,
    resolution: '1200×1600',
    format: 'JPG',
    fileSize: '',
    directory: '',
    tags: const [],
    addedAt: DateTime.utc(2026),
    artSeed: index,
    aspectRatio: index.isEven ? 0.75 : 1.5,
    thumbnailUrl: '/api/v1/media/image-$index/thumbnail',
  );

  testWidgets('瀑布流只构建视口附近的图片节点', (tester) async {
    final items = List.generate(200, item);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              MasonryMediaSliver(items: items, onTap: (_, {heroTag}) {}),
            ],
          ),
        ),
      ),
    );

    final builtTiles = find.byType(MasonryMediaTile).evaluate().length;
    expect(builtTiles, greaterThan(0));
    expect(builtTiles, lessThan(items.length));
    expect(find.byType(SliverLayoutBuilder), findsNothing);
  });

  testWidgets('瓷砖按物理边界等比例解码且不创建第二套网络占位图', (tester) async {
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              child: MasonryMediaTile(item: item(0), onTap: () {}),
            ),
          ),
        ),
      ),
    );

    final image = tester.widget<AuthenticatedMediaImage>(
      find.byType(AuthenticatedMediaImage),
    );
    expect(image.cacheWidth, 600);
    expect(image.cacheHeight, 800);
    expect(image.resizePolicy, ResizeImagePolicy.fit);
    final ink = tester.widget<InkWell>(find.byType(InkWell));
    expect(ink.splashFactory, NoSplash.splashFactory);
    expect(ink.overlayColor?.resolve({}), Colors.transparent);
    expect(find.byType(MediaArtwork), findsNothing);
  });

  testWidgets('影音网格不在滚动期间通过 SliverLayoutBuilder 重建', (tester) async {
    final items = List.generate(200, item);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              ResponsiveMediaSliverGrid(items: items, onTap: (_, {heroTag}) {}),
            ],
          ),
        ),
      ),
    );

    final builtCards = find.byType(MediaCard).evaluate().length;
    expect(builtCards, greaterThan(0));
    expect(builtCards, lessThan(items.length));
    expect(find.byType(SliverLayoutBuilder), findsNothing);
  });

  testWidgets('宽屏媒体卡片的双行标题不会溢出', (tester) async {
    const gridWidth = 1213.0;
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final media = item(0).copyWith(title: '这是一段会在桌面媒体卡片中稳定换成两行显示的较长标题');

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: gridWidth,
              child: ResponsiveMediaGrid(
                items: [media],
                onTap: (_, {heroTag}) {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester
          .widget<LumaFocusableSurface>(find.byType(LumaFocusableSurface))
          .contentPadding,
      EdgeInsets.zero,
    );
    expect(tester.takeException(), isNull);
  });

  for (final (name, viewport, gridWidth, theme) in [
    ('手机浅色', const Size(390, 844), 350.0, LumaTheme.light()),
    ('Windows 宽屏深色', const Size(1280, 800), 1213.0, LumaTheme.dark()),
  ]) {
    testWidgets('$name视频卡片 hover 只浮起封面、不画描边且不改布局', (tester) async {
      await tester.binding.setSurfaceSize(viewport);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final media = MediaItem(
        id: 'video-hover',
        title: '视频卡片标题',
        type: MediaType.video,
        duration: const Duration(minutes: 8),
        resolution: '1920×1080',
        format: 'MP4',
        fileSize: '',
        directory: '',
        tags: const [],
        addedAt: DateTime.utc(2026),
        artSeed: 1,
        aspectRatio: 16 / 9,
        thumbnailUrl: '/api/v1/media/video-hover/thumbnail',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: gridWidth,
                child: ResponsiveMediaGrid(
                  items: [media],
                  onTap: (_, {heroTag}) {},
                ),
              ),
            ),
          ),
        ),
      );

      final surface = tester.widget<LumaFocusableSurface>(
        find.byType(LumaFocusableSurface),
      );
      expect(surface.contentPadding, const EdgeInsets.all(LumaSpacing.xs));

      final cardSize = tester.getSize(find.byType(MediaCard));
      final cardRect = tester.getRect(find.byType(MediaCard));
      final titleRect = tester.getRect(find.text('视频卡片标题'));
      expect(titleRect.left - cardRect.left, greaterThanOrEqualTo(8));

      final inkFinder = find.descendant(
        of: find.byType(LumaFocusableSurface),
        matching: find.byType(InkWell),
      );
      final shadowFinder = find.descendant(
        of: find.byType(LumaCoverLift),
        matching: find.byKey(const ValueKey('cover-lift-shadow')),
      );
      Transform liftTransform() => tester.widget<Transform>(
        find
            .descendant(
              of: find.byType(LumaCoverLift),
              matching: find.byType(Transform),
            )
            .first,
      );
      final coverBefore = tester.getSize(find.byType(LumaCoverLift));

      // 初始状态阴影透明且无位移，阴影层本身维持固定半径的静态投影。
      expect(tester.widget<AnimatedOpacity>(shadowFinder).opacity, 0);
      expect(liftTransform().transform.storage[13], 0.0);
      final shadowBox = tester.widget<DecoratedBox>(
        find.descendant(of: shadowFinder, matching: find.byType(DecoratedBox)),
      );
      expect((shadowBox.decoration as BoxDecoration).boxShadow, isNotEmpty);

      // 触控按下不应抬起封面或淡入投影，避免点按切页前先向上弹一下。
      tester.widget<InkWell>(inkFinder).onHighlightChanged!(true);
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedOpacity>(shadowFinder).opacity, 0);
      expect(liftTransform().transform.storage[13], 0.0);
      tester.widget<InkWell>(inkFinder).onHighlightChanged!(false);
      await tester.pumpAndSettle();

      tester.widget<InkWell>(inkFinder).onHover!(true);
      await tester.pumpAndSettle();

      final hovered = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byType(LumaFocusableSurface),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect((hovered.foregroundDecoration as BoxDecoration).border, isNull);
      expect((hovered.decoration as BoxDecoration).color, isNull);
      expect(tester.widget<AnimatedOpacity>(shadowFinder).opacity, 1);
      expect(liftTransform().transform.storage[13], lessThan(0));
      expect(tester.getSize(find.byType(LumaCoverLift)), coverBefore);
      expect(tester.getSize(find.byType(MediaCard)), cardSize);
      _expectSingleClipRRect(tester, find.byType(MediaCard));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name单张卡片与瀑布流瓷砖不嵌套多层 ClipRRect', (tester) async {
      await tester.binding.setSurfaceSize(viewport);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final video = MediaItem(
        id: 'video-clip',
        title: '带进度视频卡片',
        type: MediaType.video,
        duration: const Duration(minutes: 12),
        resolution: '1920×1080',
        format: 'MP4',
        fileSize: '',
        directory: '',
        tags: const [],
        addedAt: DateTime.utc(2026),
        artSeed: 2,
        aspectRatio: 16 / 9,
        progress: 0.45,
        thumbnailUrl: '/api/v1/media/video-clip/thumbnail',
      );
      final photo = item(3);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Wrap(
                spacing: LumaSpacing.sm,
                runSpacing: LumaSpacing.sm,
                children: [
                  SizedBox(
                    width: 160,
                    child: MediaCard(
                      key: const ValueKey('video-card-plain'),
                      item: video,
                      onTap: () {},
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    child: MediaCard(
                      key: const ValueKey('image-card-hero'),
                      item: photo,
                      heroTag: 'image-card-hero-tag',
                      onFavorite: () {},
                      onTap: () {},
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    child: MasonryMediaTile(
                      key: const ValueKey('tile-plain'),
                      item: photo,
                      onFavorite: () {},
                      selectionMode: true,
                      selected: true,
                      onTap: () {},
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    child: MasonryMediaTile(
                      key: const ValueKey('tile-hero'),
                      item: photo,
                      heroTag: 'tile-hero-tag',
                      onFavorite: () {},
                      selectionMode: true,
                      selected: false,
                      onTap: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      _expectSingleClipRRect(
        tester,
        find.byKey(const ValueKey('video-card-plain')),
      );
      _expectSingleClipRRect(
        tester,
        find.byKey(const ValueKey('image-card-hero')),
      );
      _expectSingleClipRRect(tester, find.byKey(const ValueKey('tile-plain')));
      _expectSingleClipRRect(tester, find.byKey(const ValueKey('tile-hero')));
      expect(tester.takeException(), isNull);
    });
  }
}

/// 校验卡片内部仅有一层 ClipRRect 且不存在父子嵌套裁剪。
void _expectSingleClipRRect(WidgetTester tester, Finder root) {
  final rootElement = tester.element(root);
  final clips = find.descendant(of: root, matching: find.byType(ClipRRect));
  expect(clips, findsOneWidget);
  for (final element in clips.evaluate()) {
    var hasClipAncestor = false;
    element.visitAncestorElements((ancestor) {
      if (identical(ancestor, rootElement)) return false;
      if (ancestor.widget is ClipRRect) {
        hasClipAncestor = true;
        return false;
      }
      return true;
    });
    expect(hasClipAncestor, isFalse);
  }
}
