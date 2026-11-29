// 照片筛选与排序测试：覆盖本地全源图片聚合与照片页分段筛选/排序切换。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/media_filter.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/features/library/library_page.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  test('image library includes images from every video source type', () {
    final images = filterMediaItems([
      _media('personal-image', MediaType.image, 'personal'),
      _media('movie-image', MediaType.image, 'movies'),
      _media('tv-image', MediaType.image, 'tv'),
      _media('movie-video', MediaType.video, 'movies'),
    ], const MediaFilter(type: MediaType.image));

    expect(images.map((item) => item.id), [
      'personal-image',
      'movie-image',
      'tv-image',
    ]);
  });

  testWidgets('照片页通过 LumaSegmented 切换「全部 / 收藏」并支持胶囊排序', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = _FilterableImageRepository([
      _media('img-a', MediaType.image, 'personal', favorite: true, title: 'Z 晚霞'),
      _media('img-b', MediaType.image, 'personal', favorite: false, title: 'A 日出'),
    ]);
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
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LumaSegmented<bool>), findsOneWidget);
    expect(find.byKey(const ValueKey('img-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('img-b')), findsOneWidget);

    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('img-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('img-b')), findsNothing);

    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('img-b')), findsOneWidget);

    await tester.tap(find.text('最新'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标题名称'));
    await tester.pumpAndSettle();
    expect(repo.lastSort, MediaSort.title);
    expect(find.text('标题'), findsOneWidget);
  });
}

class _FilterableImageRepository extends MockMediaRepository {
  _FilterableImageRepository(this._items);

  final List<MediaItem> _items;
  MediaSort? lastSort;

  @override
  Future<MediaListPage> searchPage(
    MediaFilter filter, {
    String? cursor,
    int? limit,
  }) async {
    lastSort = filter.sort;
    return MediaListPage(items: filterMediaItems(_items, filter), nextCursor: null);
  }
}

MediaItem _media(
  String id,
  MediaType type,
  String libraryKind, {
  bool favorite = false,
  String? title,
}) => MediaItem(
  id: id,
  title: title ?? id,
  type: type,
  duration: Duration.zero,
  resolution: '3840x2160',
  format: 'JPG',
  fileSize: '2.4 MB',
  directory: '/photos',
  tags: const [],
  addedAt: DateTime.utc(2026, 6, 1),
  artSeed: 1,
  libraryKind: libraryKind,
  isFavorite: favorite,
);
