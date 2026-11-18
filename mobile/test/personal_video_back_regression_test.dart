// 个人视频观看一段时间后手势返回的回归测试：覆盖横屏进度写回、延迟竖屏旋转、
// Android goBack + popRoute 同手势派发，以及退场转场期连续边缘滑手势防穿透。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_router.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/media_filter.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/features/catalog/catalog_page.dart';
import 'package:luma/features/details/media_detail_page.dart';
import 'package:luma/features/library/library_page.dart';
import 'package:luma/features/player/player_page.dart';
import 'package:luma/shared/layout/section_header.dart';
import 'package:luma/shared/media/media_card.dart';

void main() {
  testWidgets('个人视频下滑后进入横屏播放观看一段时间，手势返回仍停留在个人视频原滑动位置', (tester) async {
    final orientationCalls = <List<String>>[];
    Timer? pendingPortraitResize;
    addTearDown(() => pendingPortraitResize?.cancel());

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          final args = (call.arguments as List<Object?>)
              .map((entry) => entry.toString())
              .toList(growable: false);
          orientationCalls.add(args);
          if (args.any((entry) => entry.contains('landscape'))) {
            pendingPortraitResize?.cancel();
            tester.view.physicalSize = const Size(844, 390);
          } else if (args.any((entry) => entry.contains('portraitUp'))) {
            // 模拟真机退出播放器时窗口晚于路由出栈约 120ms 才完成竖屏旋转。
            pendingPortraitResize?.cancel();
            pendingPortraitResize = Timer(
              const Duration(milliseconds: 120),
              () => tester.view.physicalSize = const Size(390, 844),
            );
          }
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final harness = await _mountPhoneApp(tester);
    await _openPersonalVideosCollection(tester);
    expect(_location(harness.router), '/videos/personal');

    final libraryScroll = _libraryScroll(tester);
    expect(libraryScroll.position.maxScrollExtent, greaterThan(900));
    libraryScroll.jumpTo(760);
    await tester.pumpAndSettle();
    final savedOffset = libraryScroll.offset;
    expect(savedOffset, closeTo(760, 0.5));

    final card = find.byType(MediaCard).hitTestable().first;
    final item = tester.widget<MediaCard>(card).item;
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(_location(harness.router), '/media/${item.id}');
    expect(find.byType(MediaDetailPage), findsOneWidget);

    final searchCallsBeforePlay = harness.repository.searchPageCalls;

    // 从媒体详情点击播放按钮进入播放器，触发手机横屏与沉浸模式。
    await tester.tap(find.byType(FilledButton).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(_location(harness.router), '/player/${item.id}');
    expect(find.byType(PlayerPage), findsOneWidget);
    expect(tester.view.physicalSize, const Size(844, 390));

    // 模拟观看一段时间：控制栏自动隐藏（>4s），且多次写回观看进度触发底层列表重建。
    await tester.pump(const Duration(seconds: 5));
    await harness.dependencies.media.updateProgress(
      item.id,
      const Duration(minutes: 8).inMilliseconds,
    );
    await tester.pump(const Duration(seconds: 15));
    await harness.dependencies.media.updateProgress(
      item.id,
      const Duration(minutes: 16).inMilliseconds,
    );
    await tester.pump();

    expect(
      harness.repository.searchPageCalls,
      searchCallsBeforePlay,
      reason: '横屏覆盖期间列表高度压缩不应误触发后台分页请求',
    );

    orientationCalls.clear();
    // 第一次手势返回：退出播放器，并应立即请求恢复竖屏（不等 300ms 退场动画结束）。
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(
      orientationCalls.any(
        (args) => args.any((entry) => entry.contains('portraitUp')),
      ),
      isTrue,
      reason: '播放器手势出栈当帧即应请求恢复竖屏',
    );

    // 在窗口尚未完成竖屏旋转（仍为 844x390）时完成播放器退场，再返回个人视频并等待竖屏恢复。
    pendingPortraitResize?.cancel();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(_location(harness.router), '/media/${item.id}');

    // 窗口仍处于 844x390 横屏过渡态时从详情手势返回个人视频，随后系统完成竖屏旋转。
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(_location(harness.router), '/videos/personal');

    // 模拟系统随后完成竖屏旋转（390x844）及 320ms 方向解锁收尾。
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(_location(harness.router), '/videos/personal');
    expect(find.byType(LibraryPage), findsOneWidget);
    expect(libraryScroll.offset, closeTo(savedOffset, 0.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Android 手势返回同手势派发 goBack 键与 popRoute 时只退出详情不退回影视库', (
    tester,
  ) async {
    final harness = await _mountPhoneApp(tester);
    await _openPersonalVideosCollection(tester);

    final libraryScroll = _libraryScroll(tester);
    libraryScroll.jumpTo(680);
    await tester.pumpAndSettle();

    final card = find.byType(MediaCard).hitTestable().first;
    final item = tester.widget<MediaCard>(card).item;
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(_location(harness.router), '/media/${item.id}');

    // 模拟部分 Android ROM 手势返回先后派发 KEYCODE_BACK 与系统 popRoute。
    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.escape,
    );
    await tester.sendKeyUpEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.escape,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(_location(harness.router), '/videos/personal');
    expect(find.byType(LibraryPage), findsOneWidget);
    expect(libraryScroll.offset, closeTo(680, 0.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('播放器与详情退场动画期间的额外手势返回不会穿透把个人视频退回影视库', (tester) async {
    final harness = await _mountPhoneApp(tester);
    await _openPersonalVideosCollection(tester);

    final libraryScroll = _libraryScroll(tester);
    libraryScroll.jumpTo(640);
    await tester.pumpAndSettle();

    final card = find.byType(MediaCard).hitTestable().first;
    final item = tester.widget<MediaCard>(card).item;
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(_location(harness.router), '/player/${item.id}');

    // 播放器开始退场（80ms 时尚在反向过渡中），此时再次触发边缘返回不应连带弹出详情页。
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_location(harness.router), '/media/${item.id}');
    expect(find.byType(MediaDetailPage), findsOneWidget);

    // 详情页开始退场（80ms 时尚在反向过渡中），此时再次触发边缘返回不应把个人视频弹出到影视库。
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(_location(harness.router), '/videos/personal');
    expect(find.byType(LibraryPage), findsOneWidget);
    expect(libraryScroll.offset, closeTo(640, 0.5));

    // 退场完全稳定后，再次手势返回可正常回到影视库总览。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_location(harness.router), '/videos');
    expect(find.byType(CatalogPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

String _location(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

ScrollController _libraryScroll(WidgetTester tester) => tester
    .widget<CustomScrollView>(
      find
          .descendant(
            of: find.byType(LibraryPage),
            matching: find.byType(CustomScrollView),
          )
          .first,
    )
    .controller!;

Future<void> _openPersonalVideosCollection(WidgetTester tester) async {
  final heading = find.byWidgetPredicate(
    (widget) => widget is SectionHeader && widget.title == '个人视频',
  );
  await tester.scrollUntilVisible(
    heading,
    250,
    scrollable: find
        .descendant(
          of: find.byKey(const PageStorageKey('catalog-overview-scroll')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: heading, matching: find.byType(TextButton)),
  );
  await tester.pumpAndSettle();
}

Future<
  ({
    GoRouter router,
    AppDependencies dependencies,
    _PersonalVideoRepository repository,
  })
>
_mountPhoneApp(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final repository = _PersonalVideoRepository();
  final dependencies = AppDependencies(
    mediaRepository: repository,
    connectionService: MockConnectionService(),
  );
  dependencies.session.connect(
    const ServerProfile(
      name: 'phone-personal-back',
      address: 'http://server.local:8080',
      token: 'token',
      hostName: 'server.local',
    ),
  );
  final router = createAppRouter(dependencies)..go('/videos');
  addTearDown(router.dispose);
  addTearDown(dependencies.dispose);

  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp.router(
        theme: LumaTheme.dark().copyWith(platform: TargetPlatform.android),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (router: router, dependencies: dependencies, repository: repository);
}

class _PersonalVideoRepository extends MockMediaRepository {
  int searchPageCalls = 0;

  final List<MediaItem> _items = [
    for (var index = 0; index < 36; index++)
      MediaItem(
        id: 'personal-$index',
        title: '个人视频 $index',
        type: MediaType.video,
        libraryKind: 'personal',
        duration: const Duration(minutes: 45),
        resolution: '1920x1080',
        format: 'MP4',
        fileSize: '1 GB',
        directory: '/personal',
        tags: const [],
        addedAt: DateTime(2026, 10, 5),
        artSeed: index,
      ),
  ];

  @override
  Future<List<MediaItem>> loadMedia() async => _items;

  @override
  Future<List<MediaItem>> loadContinueWatching() async => const [];

  @override
  Future<MediaListPage> searchPage(
    MediaFilter filter, {
    String? cursor,
    int? limit,
  }) async {
    searchPageCalls++;
    final start = int.tryParse(cursor ?? '0') ?? 0;
    final end = (start + (limit ?? _items.length)).clamp(0, _items.length);
    return MediaListPage(
      items: _items.sublist(start, end),
      nextCursor: end == _items.length ? null : '$end',
    );
  }

  @override
  Future<MediaItem> loadDetail(String id) async =>
      _items.firstWhere((item) => item.id == id);

  @override
  Future<MediaItem> updateProgress(String id, int positionMs) async {
    final index = _items.indexWhere((item) => item.id == id);
    final current = _items[index];
    final ratio = (positionMs / current.duration.inMilliseconds).clamp(
      0.0,
      1.0,
    );
    final updated = current.copyWith(progress: ratio);
    _items[index] = updated;
    return updated;
  }
}
