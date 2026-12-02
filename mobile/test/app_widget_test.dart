import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_router.dart';
import 'package:luma/data/models/api_tag.dart';
import 'package:luma/features/shell/app_destination.dart';
import 'package:luma/features/shell/widgets/app_navigation_rail.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/models/api_catalog.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/repositories/catalog_repository.dart';
import 'package:luma/data/services/connection_service.dart';
import 'package:luma/data/storage/credential_store.dart';
import 'package:luma/data/storage/server_alias_store.dart';
import 'package:luma/features/catalog/catalog_page.dart';
import 'package:luma/features/catalog/widgets/catalog_card.dart';
import 'package:luma/features/connection/connection_page.dart';
import 'package:luma/features/connection/widgets/connection_brand_header.dart';
import 'package:luma/features/home/widgets/home_header.dart';
import 'package:luma/features/search/widgets/search_results.dart';
import 'package:luma/features/settings/settings_page.dart';
import 'package:luma/main.dart';
import 'package:luma/shared/branding/brand_mark.dart';
import 'package:luma/shared/media/masonry_media_tile.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  AppDependencies createDependencies() => AppDependencies(
    mediaRepository: MockMediaRepository(),
    connectionService: MockConnectionService(),
  );

  Future<void> dismissLaunchOverlay(WidgetTester tester) async {
    // 推进最短展示时间（约 2.6s 覆盖 MG 片头）与整屏淡出，确保 AbsorbPointer 卸下。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2700));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('production app disposes the dependencies it creates', (
    tester,
  ) async {
    final app = LumaApp.production();
    await tester.pumpWidget(app);
    await tester.pumpWidget(const SizedBox.shrink());

    expect(app.dependencies.isDisposed, isTrue);
    expect(await app.dependencies.restoreSession(), isFalse);
  });

  testWidgets('应用使用中文 Material 默认语义', (tester) async {
    final dependencies = createDependencies();
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(LumaApp(dependencies: dependencies));

    final context = tester.element(find.byType(ConnectionPage));
    final localizations = MaterialLocalizations.of(context);
    expect(localizations.backButtonTooltip, '返回');
    expect(localizations.refreshIndicatorSemanticLabel, '刷新');
  });

  for (final (name, size, asset) in [
    ('320px 手机', const Size(320, 640), 'assets/mg/luma-splash.webp'),
    ('手机竖屏', const Size(390, 844), 'assets/mg/luma-splash.webp'),
    ('Windows 宽屏', const Size(1200, 800), 'assets/mg/luma-splash-wide.webp'),
    ('TV 横屏', const Size(1280, 720), 'assets/mg/luma-splash-wide.webp'),
  ]) {
    testWidgets('$name开屏播放品牌 MG 片头', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final dependencies = createDependencies();
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(LumaApp(dependencies: dependencies));
      await tester.pump();

      final animation = find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == asset,
      );
      expect(animation, findsOneWidget);
      final imageSize = tester.getSize(animation);
      expect(imageSize.width, greaterThan(100));
      expect(imageSize.height, greaterThan(100));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('开屏底色固定画框白，不随设备亮度变化', (tester) async {
    // MG 片头为深色笔画版本，画框白底下保持可读，亮暗设备统一。
    final platform = tester.binding.platformDispatcher;
    platform.platformBrightnessTestValue = Brightness.light;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    final dependencies = createDependencies();
    dependencies.settings.setThemeMode(ThemeMode.dark);
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(LumaApp(dependencies: dependencies));
    await tester.pump();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox && widget.color == LumaColors.brandPaper,
      ),
      findsOneWidget,
    );
  });

  testWidgets('开屏播放 MG 片头，最短展示后整屏淡出移除', (tester) async {
    final dependencies = createDependencies();
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(LumaApp(dependencies: dependencies));
    await tester.pump();

    final splash = find.bySemanticsLabel('轻影正在启动');
    final exitFade = find.descendant(
      of: splash,
      matching: find.byWidgetPredicate(
        (widget) => widget is FadeTransition && widget.child is ColoredBox,
      ),
    );
    // 片头动画播放期间遮罩在场且完全不透明。
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/mg/luma-splash.webp',
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 1200));
    expect(tester.widget<FadeTransition>(exitFade).opacity.value, 1);

    // 最短展示结束时遮罩仍在场，整屏淡出完成后才移除。
    await tester.pump(const Duration(milliseconds: 1500));
    expect(splash, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(splash, findsNothing);
  });

  testWidgets('connection page shows brand and validation feedback', (
    tester,
  ) async {
    await tester.pumpWidget(LumaApp(dependencies: createDependencies()));
    await dismissLaunchOverlay(tester);
    expect(find.text('连接你的轻影服务器'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('连接你的轻影服务器')).textAlign,
      TextAlign.left,
    );
    expect(
      tester
          .widget<BrandMark>(
            find.byWidgetPredicate(
              (widget) => widget is BrandMark && widget.height == 56,
            ),
          )
          .height,
      56,
    );
    expect(find.text('连接家庭服务器后，你的影像仍然只属于自己的网络。'), findsNothing);

    // IP 为空时在字段内提示，不发起连接。
    await tester.enterText(find.byType(TextField).at(0), '');
    await tester.ensureVisible(find.text('立即连接'));
    await tester.pump();
    await tester.tap(find.text('立即连接'));
    await tester.pump();
    expect(find.text('正在连接'), findsNothing);
    expect(find.text('请输入服务器地址'), findsOneWidget);
  });

  for (final (name, size, theme) in [
    ('手机浅色', const Size(390, 844), LumaTheme.light()),
    ('Windows 宽屏深色', const Size(1200, 800), LumaTheme.dark()),
  ]) {
    testWidgets('$name连接页横版 Logo 使用可见尺寸布局', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: ConnectionBrandHeader()),
        ),
      );

      final logoRect = tester.getRect(find.byType(BrandMark));
      expect(logoRect.height, 56);
      expect(logoRect.width, inInclusiveRange(160, 170));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('connection page uses HTTP without a protocol choice', (
    tester,
  ) async {
    final service = _RecordingConnectionService();
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: service,
    );
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(LumaApp(dependencies: dependencies));
    await dismissLaunchOverlay(tester);

    expect(find.text('连接协议'), findsNothing);
    await tester.enterText(find.byType(TextField).at(0), '192.168.1.10');
    await tester.enterText(find.byType(TextField).at(1), '8080');
    await tester.enterText(find.byType(TextField).at(2), 'test-token');
    await tester.ensureVisible(find.text('立即连接'));
    await tester.pump();
    await tester.tap(find.text('立即连接'));
    await tester.pump();

    expect(service.lastAddress, 'http://192.168.1.10:8080');
  });

  testWidgets('connection page unlocks after saved-session recovery ends', (
    tester,
  ) async {
    final dependencies = createDependencies();
    addTearDown(dependencies.dispose);
    dependencies.restoring.value = true;
    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: const MaterialApp(home: ConnectionPage()),
      ),
    );

    expect(find.text('正在恢复已保存的服务器连接…'), findsOneWidget);
    expect(
      tester
          .widget<LumaButton>(find.widgetWithText(LumaButton, '立即连接'))
          .onPressed,
      isNull,
    );

    dependencies.restoring.value = false;
    await tester.pump();

    expect(find.text('正在恢复已保存的服务器连接…'), findsNothing);
    expect(
      tester
          .widget<LumaButton>(find.widgetWithText(LumaButton, '立即连接'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('successful connection opens the four destination shell', (
    tester,
  ) async {
    await tester.pumpWidget(LumaApp(dependencies: createDependencies()));
    await dismissLaunchOverlay(tester);
    await tester.enterText(find.byType(TextField).at(0), '192.168.1.10');
    await tester.enterText(find.byType(TextField).at(1), '8080');
    await tester.enterText(find.byType(TextField).at(2), 'test-user');
    await tester.enterText(find.byType(TextField).at(3), 'test-password');
    await tester.ensureVisible(find.text('立即连接'));
    await tester.pump();
    await tester.tap(find.text('立即连接'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byType(NavigationBar), findsNothing);
    for (final routeName in ['home', 'videos', 'photos', 'settings']) {
      expect(find.byKey(ValueKey('bottom-nav-$routeName')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('bottom-nav-search')), findsNothing);
    expect(
      find.byKey(const ValueKey('bottom-navigation-surface')),
      findsOneWidget,
    );
    final selectedHomeIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey('bottom-nav-home')),
        matching: find.byType(Icon),
      ),
    );
    expect(
      selectedHomeIcon.color,
      tester
          .element(find.byKey(const ValueKey('bottom-nav-home')))
          .lumaSurfaces
          .ink,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('bottom-nav-home')),
        matching: find.text('首页'),
      ),
      findsOneWidget,
    );

    final initialIndicatorLeft = _indicatorPaintLeft(tester);
    await tester.tap(find.byKey(const ValueKey('bottom-nav-photos')));
    await tester.pump();
    final photoScroll = find.byKey(
      const PageStorageKey('library-scroll-image-all'),
    );
    expect(tester.widget<CustomScrollView>(photoScroll).cacheExtent, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    final movingIndicatorLeft = _indicatorPaintLeft(tester);
    expect(movingIndicatorLeft, greaterThan(initialIndicatorLeft));
    await tester.pump(const Duration(milliseconds: 110));
    final settledIndicatorLeft = _indicatorPaintLeft(tester);
    expect(settledIndicatorLeft, greaterThan(movingIndicatorLeft));
    // 库页 ensureLoaded → mock search 有短延迟。
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(
      tester.widget<CustomScrollView>(photoScroll).cacheExtent,
      LumaLayout.scrollCacheExtent,
    );
    expect(
      find.descendant(of: find.byType(LumaTopBar), matching: find.text('照片')),
      findsOneWidget,
    );
    final imageTiles = tester.widgetList<MasonryMediaTile>(
      find.byType(MasonryMediaTile),
    );
    expect(imageTiles, isNotEmpty);
    expect(find.textContaining('个项目'), findsNothing);
    expect(
      imageTiles.every((tile) => tile.item.type == MediaType.image),
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('bottom-nav-videos')));
    await tester.pump();
    await tester.pump(LumaMotion.navigation);
    await tester.pump();
    await tester.pump();
    expect(
      find.descendant(of: find.byType(LumaTopBar), matching: find.text('影视')),
      findsOneWidget,
    );
    expect(find.byType(TabBar), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(LumaTopBar),
        matching: find.byIcon(Icons.search_rounded),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('返回'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-settings')));
    await tester.pump();
    await tester.pump(LumaMotion.navigation);
    await tester.tap(find.text('关于此服务器'));
    await tester.pumpAndSettle();
    expect(find.textContaining('windows amd64'), findsOneWidget);
    expect(find.textContaining('Database: ok'), findsOneWidget);
  });

  testWidgets('home top bar keeps search usable on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var searchOpened = false;
    final dependencies = createDependencies();
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          theme: LumaTheme.light(),
          home: Scaffold(
            body: SafeArea(
              child: HomeTopBar(
                onOpenSearch: () => searchOpened = true,
                onScrollToTop: () {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(BrandMark), findsOneWidget);
    expect(find.textContaining('欢迎回来'), findsNothing);
    final search = find.byTooltip('搜索');
    expect(tester.getSize(search).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
    await tester.tap(search);
    await tester.pump();
    expect(searchOpened, isTrue);
  });

  testWidgets('search idle state prompts for criteria', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchResults(
            items: const [],
            hasCriteria: false,
            searchState: LoadState.ready,
            onOpenMedia: (item, {heroTag}) {},
            onFavorite: (_) {},
            onClear: () {},
            onSearchRetry: () {},
          ),
        ),
      ),
    );

    expect(find.text('开始搜索'), findsOneWidget);
    expect(find.text('没有找到相关内容'), findsNothing);
  });

  testWidgets(
    'catalog overview loads television shelf when it is visible initially',
    (tester) async {
      final catalog = _CountingCatalogRepository();
      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        catalogRepository: catalog,
        connectionService: MockConnectionService(),
      );
      addTearDown(dependencies.dispose);
      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            home: CatalogPage(
              onOpenCatalog: (_, {heroTag}) {},
              onOpenPersonalMedia: (item, {heroTag}) {},
              onOpenSearch: () {},
              onOpenMovies: (_) {},
              onOpenSeries: (_) {},
              onOpenPersonalVideos: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      final catalogScroll = find.byKey(
        const PageStorageKey('catalog-overview-scroll'),
      );
      expect(tester.widget<CustomScrollView>(catalogScroll).cacheExtent, 0);
      expect(catalog.calls, isEmpty);
      await tester.pump(LumaMotion.navigation);
      await tester.pump();
      expect(
        tester.widget<CustomScrollView>(catalogScroll).cacheExtent,
        LumaLayout.scrollCacheExtent,
      );
      expect(catalog.calls[CatalogKind.movie], 1);
      expect(catalog.calls[CatalogKind.series], 1);
      expect(dependencies.media.loadState, LoadState.idle);
    },
  );

  testWidgets('catalog shelf retains cards during refresh and refresh errors', (
    tester,
  ) async {
    final catalog = _ShelfRefreshCatalogRepository();
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      catalogRepository: catalog,
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          home: CatalogPage(
            onOpenCatalog: (_, {heroTag}) {},
            onOpenPersonalMedia: (item, {heroTag}) {},
            onOpenSearch: () {},
            onOpenMovies: (_) {},
            onOpenSeries: (_) {},
            onOpenPersonalVideos: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(LumaMotion.navigation);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CatalogCard), findsOneWidget);

    final refresh = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    final refreshing = refresh.onRefresh();
    await tester.pump();
    expect(find.byType(CatalogCard), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsWidgets);

    catalog.failMovieRefresh();
    await refreshing;
    await tester.pump();
    expect(find.byType(CatalogCard), findsOneWidget);
    expect(find.text('刷新失败，当前保留上次内容'), findsOneWidget);
  });

  testWidgets('search reports search errors instead of empty results', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchResults(
            items: const [],
            hasCriteria: true,
            searchState: LoadState.error,
            onOpenMedia: (item, {heroTag}) {},
            onFavorite: (_) {},
            onClear: () {},
            onSearchRetry: () {},
          ),
        ),
      ),
    );

    expect(find.text('媒体库暂时不可用'), findsOneWidget);
    expect(find.text('没有找到相关内容'), findsNothing);
  });

  testWidgets('settings reflects a saved server alias immediately', (
    tester,
  ) async {
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: MockConnectionService(),
      aliasStore: _WidgetAliasStore(),
    );
    addTearDown(dependencies.dispose);
    dependencies.session.connect(
      const ServerProfile(
        name: 'server.local',
        address: 'http://server.local:8080',
        token: 'token',
        hostName: 'server.local',
      ),
    );
    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    expect(find.text('server.local'), findsOneWidget);
    expect(find.text('待整理文件'), findsNothing);

    await dependencies.updateServerAlias('家庭服务器');
    await tester.pump();
    expect(find.text('家庭服务器'), findsOneWidget);
  });

  testWidgets('settings remains safe while a disconnect clears the server', (
    tester,
  ) async {
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: MockConnectionService(),
      aliasStore: _WidgetAliasStore(),
    );
    addTearDown(dependencies.dispose);
    dependencies.session.connect(
      const ServerProfile(
        name: 'server.local',
        address: 'http://server.local:8080',
        token: 'token',
        hostName: 'server.local',
      ),
    );
    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );

    dependencies.session.disconnect();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('设置'), findsOneWidget);
  });

  testWidgets('failed credential cleanup remains retryable after disconnect', (
    tester,
  ) async {
    final credentials = _FailOnceCredentialStore();
    final service = _CredentialDisconnectService(credentials);
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: service,
      credentialStore: credentials,
    );
    addTearDown(dependencies.dispose);
    dependencies.session.connect(
      const ServerProfile(
        name: 'server.local',
        address: 'http://server.local:8080',
        token: 'token',
        hostName: 'server.local',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          dependencies: dependencies,
          child: ListenableBuilder(
            listenable: dependencies.session,
            builder: (context, _) => dependencies.session.isConnected
                ? const SettingsPage()
                : const ConnectionPage(),
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('断开服务器'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('断开服务器'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('断开'));
    await tester.pumpAndSettle();

    expect(find.byType(ConnectionPage), findsOneWidget);
    expect(find.text('已断开服务器，但本机凭据未清除'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(credentials.clearCalls, 1);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('本机凭据已清除'), findsOneWidget);
    expect(credentials.clearCalls, 2);
  });

  testWidgets('cancelling the server alias dialog does not throw', (
    tester,
  ) async {
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: MockConnectionService(),
      aliasStore: _WidgetAliasStore(),
    );
    addTearDown(dependencies.dispose);
    dependencies.session.connect(
      const ServerProfile(
        name: 'server.local',
        address: 'http://server.local:8080',
        token: 'token',
        hostName: 'server.local',
      ),
    );

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            dependencies.session,
            dependencies.settings,
            dependencies.restoring,
          ]),
          builder: (context, _) => const MaterialApp(home: SettingsPage()),
        ),
      ),
    );
    await tester.tap(find.byTooltip('重命名'));
    await tester.pumpAndSettle();
    expect(find.text('服务器别名'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(dependencies.session.server!.name, 'server.local');
  });

  testWidgets('server alias dialog keeps all actions reachable at 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: MockConnectionService(),
      aliasStore: _WidgetAliasStore(),
    );
    addTearDown(dependencies.dispose);
    dependencies.session.connect(
      const ServerProfile(
        name: 'server.local',
        address: 'http://server.local:8080',
        token: 'token',
        hostName: 'server.local',
      ),
    );

    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.tap(find.byTooltip('重命名'));
    await tester.pumpAndSettle();

    for (final label in ['恢复默认', '取消', '保存']) {
      final button = find.text(label).hitTestable();
      expect(button, findsOneWidget);
      expect(
        tester
            .getSize(
              find
                  .ancestor(of: button, matching: find.byType(LumaButton))
                  .first,
            )
            .height,
        greaterThanOrEqualTo(48),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide layout uses a navigation rail', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dependencies = createDependencies();
    await tester.pumpWidget(LumaApp(dependencies: dependencies));
    unawaited(
      dependencies.connection.connect(
        'http://192.168.1.10:8096',
        const LoginCredentials(username: 'test', password: 'test-password'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(AppNavigationRail), findsOneWidget);
  });

  testWidgets('连接表单字段级校验，粘贴完整地址自动拆分', (tester) async {
    final service = _RecordingConnectionService();
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: service,
    );
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(LumaApp(dependencies: dependencies));
    await dismissLaunchOverlay(tester);

    await tester.enterText(find.byType(TextField).at(0), '');
    await tester.ensureVisible(find.text('立即连接'));
    await tester.tap(find.text('立即连接'));
    await tester.pump();
    expect(find.text('请输入服务器地址'), findsOneWidget);
    expect(service.lastAddress, isNull);

    await tester.enterText(
      find.byType(TextField).at(0),
      'http://192.168.1.10:9000',
    );
    await tester.enterText(find.byType(TextField).at(2), 'test-user');
    await tester.enterText(find.byType(TextField).at(3), 'test-password');
    await tester.ensureVisible(find.text('立即连接'));
    await tester.tap(find.text('立即连接'));
    await tester.pump();
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].controller!.text, '192.168.1.10');
    expect(fields[1].controller!.text, '9000');
    expect(service.lastAddress, 'http://192.168.1.10:9000');
  });

  testWidgets('媒体详情点标签进入搜索分支并按标签 id 过滤', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dependencies = AppDependencies(
      mediaRepository: _TaggedMediaRepository(),
      connectionService: MockConnectionService(),
    );
    addTearDown(dependencies.dispose);
    dependencies.session.connect(
      const ServerProfile(
        name: 'server.local',
        address: 'http://server.local:8080',
        token: 'token',
        hostName: 'server.local',
      ),
    );
    final loading = dependencies.media.load();
    final router = createAppRouter(dependencies)..go('/media/video-0');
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
    await tester.pump(const Duration(seconds: 2));
    await loading;
    await tester.pumpAndSettle();

    final chip = find.widgetWithText(LumaPill, '旅行');
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppDestination.search.path,
    );
    final filter = tester.widget<LumaPill>(
      find.widgetWithText(LumaPill, '旅行'),
    );
    expect(filter.selected, isTrue);
    expect(dependencies.searchRequest.value, isNull);
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      '确认弹层推入根路由并覆盖导航，点击导航不会在弹层打开时切走分支 (${size.width.round()}px)',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final dependencies = createDependencies();
        dependencies.session.connect(
          const ServerProfile(
            name: '客厅影库',
            address: 'http://server.local:8080',
            token: 'token',
            hostName: 'server.local',
          ),
        );
        final router = createAppRouter(dependencies)
          ..go(AppDestination.settings.path);
        addTearDown(router.dispose);
        addTearDown(dependencies.dispose);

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

        await tester.scrollUntilVisible(find.text('断开服务器'), 240);
        await tester.pumpAndSettle();
        await tester.tap(find.text('断开服务器'));
        await tester.pumpAndSettle();

        final sheetKey = size.width < LumaLayout.actionWidthBreakpoint
            ? const ValueKey('luma-sheet-bottom')
            : const ValueKey('luma-sheet-dialog');
        expect(find.byKey(sheetKey), findsOneWidget);
        expect(find.text('断开服务器？'), findsOneWidget);

        // 遮罩覆盖整个壳层，直接点击首页导航坐标只会关闭遮罩而不会切换分支。
        final homeNavTarget = size.width < LumaLayout.navigationRailBreakpoint
            ? find.byKey(const ValueKey('bottom-nav-home'))
            : find.descendant(
                of: find.byType(AppNavigationRail),
                matching: find.text('首页'),
              );
        expect(homeNavTarget, findsOneWidget);
        await tester.tapAt(tester.getCenter(homeNavTarget));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppDestination.settings.path,
        );
        expect(find.byKey(sheetKey), findsNothing);
        expect(find.text('断开服务器？'), findsNothing);
      },
    );
  }
}

class _WidgetAliasStore implements ServerAliasStore {
  final _values = <String, String>{};

  @override
  Future<void> clear(String origin) async {
    _values.remove(origin);
  }

  @override
  Future<String?> read(String origin) async => _values[origin];

  @override
  Future<void> write(String origin, String alias) async {
    _values[origin] = alias;
  }
}

/// 带标签目录的 mock 仓库：让标签名能解析到 id。
class _TaggedMediaRepository extends MockMediaRepository {
  @override
  Future<List<Tag>> loadTags() async => [
    Tag(
      id: 't1',
      name: '旅行',
      usageCount: 6,
      revision: 1,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  ];
}

double _indicatorPaintLeft(WidgetTester tester) => tester
    .getRect(find.byKey(const ValueKey('bottom-navigation-indicator')))
    .left;

class _RecordingConnectionService implements ConnectionService {
  @override
  ServerProfile? connectedProfile;
  String? lastAddress;

  @override
  Future<void> disconnect() async {}

  @override
  Future<ConnectionResult> login(
    String address,
    LoginCredentials credentials,
  ) async {
    lastAddress = address;
    return ConnectionResult.invalidAddress;
  }

  @override
  Future<ConnectionResult> restore(String address, String sessionToken) =>
      login(
        address,
        const LoginCredentials(username: 'test', password: 'test-password'),
      );
}

final class _FailOnceCredentialStore implements CredentialStore {
  StoredCredentials? current = const StoredCredentials(
    origin: 'http://server.local:8080',
    sessionToken: 'token',
  );
  int clearCalls = 0;

  @override
  Future<void> clear() async {
    clearCalls++;
    if (clearCalls == 1) {
      throw StateError('secure storage clear failed');
    }
    current = null;
  }

  @override
  Future<StoredCredentials?> read() async => current;

  @override
  Future<void> write(StoredCredentials credentials) async {
    current = credentials;
  }
}

final class _CredentialDisconnectService implements ConnectionService {
  _CredentialDisconnectService(this.credentials);

  final CredentialStore credentials;

  @override
  ServerProfile? connectedProfile = const ServerProfile(
    name: 'server.local',
    address: 'http://server.local:8080',
    token: 'token',
    hostName: 'server.local',
  );

  @override
  Future<void> disconnect() async {
    connectedProfile = null;
    await credentials.clear();
  }

  @override
  Future<ConnectionResult> login(
    String address,
    LoginCredentials credentials,
  ) async => ConnectionResult.unreachable;

  @override
  Future<ConnectionResult> restore(String address, String sessionToken) async =>
      ConnectionResult.unauthorized;
}

class _CountingCatalogRepository implements CatalogRepository {
  final calls = <CatalogKind, int>{};

  @override
  Future<List<CatalogItem>> list({CatalogKind? kind, String? query}) async {
    if (kind != null) calls[kind] = (calls[kind] ?? 0) + 1;
    return const [];
  }

  @override
  Future<CatalogItem> detail(String id) => throw UnimplementedError();

  @override
  Future<CatalogFavorite> setFavorite({
    required String catalogId,
    required bool favorite,
    required int revision,
  }) => throw UnimplementedError();
}

class _ShelfRefreshCatalogRepository implements CatalogRepository {
  final _movieRefresh = Completer<List<CatalogItem>>();
  var movieCalls = 0;

  void failMovieRefresh() =>
      _movieRefresh.completeError(StateError('refresh failed'));

  @override
  Future<List<CatalogItem>> list({CatalogKind? kind, String? query}) async {
    if (kind != CatalogKind.movie) return [];
    movieCalls++;
    if (movieCalls > 1) return _movieRefresh.future;
    return [
      CatalogItem(
        id: 'movie-1',
        sourceId: 'source-1',
        kind: CatalogKind.movie,
        title: '保留的电影',
        year: 2026,
        mediaCount: 1,
        episodeCount: 0,
        completedCount: 0,
        playableMediaId: 'media-1',
        thumbnailUrl: '',
        posterUrl: '',
        durationMs: 3600000,
        resolution: '1080p',
        progressMs: 0,
        completed: false,
        updatedAt: DateTime(2026, 7, 26),
      ),
    ];
  }

  @override
  Future<CatalogItem> detail(String id) => throw UnimplementedError();

  @override
  Future<CatalogFavorite> setFavorite({
    required String catalogId,
    required bool favorite,
    required int revision,
  }) => throw UnimplementedError();
}
