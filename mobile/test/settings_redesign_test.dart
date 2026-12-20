// 设置与管理子页改版回归测试：覆盖手机（390×844）与宽屏（1280×800）、浅色与深色主题下的
// 720dp 限宽、服务器身份摘要与「关于此服务器」弹层、行内分段外观切换、底部左对齐断开组及管理子页交互。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/settings_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/api_access.dart';
import 'package:luma/data/models/api_managed_source.dart';
import 'package:luma/data/models/api_scan.dart';
import 'package:luma/data/models/api_source.dart';
import 'package:luma/data/models/api_tag.dart';
import 'package:luma/data/models/media_item.dart';
import 'package:luma/data/models/media_types.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/proxy/proxy_profile_store.dart';
import 'package:luma/data/proxy/proxy_route.dart';
import 'package:luma/data/proxy/vmess_proxy_controller.dart';
import 'package:luma/data/proxy/vmess_proxy_profile.dart';
import 'package:luma/data/proxy/xray_bridge.dart';
import 'package:luma/data/repositories/access_repository.dart';
import 'package:luma/data/repositories/scan_repository.dart';
import 'package:luma/data/repositories/source_repository.dart';
import 'package:luma/data/storage/theme_preference_store.dart';
import 'package:luma/features/settings/access/access_management_page.dart';
import 'package:luma/features/settings/access/member_detail_page.dart';
import 'package:luma/features/settings/access/new_member_page.dart';
import 'package:luma/features/settings/library_sources_page.dart';
import 'package:luma/features/settings/new_library_source_page.dart';
import 'package:luma/features/settings/settings_page.dart';
import 'package:luma/features/settings/widgets/server_settings_card.dart';
import 'package:luma/features/settings/widgets/settings_group.dart';
import 'package:luma/features/settings/widgets/theme_mode_button.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  group('SettingsPage 重设计（手机/宽屏 × 浅色/深色）', () {
    for (final (label, size, theme) in [
      ('手机浅色', const Size(390, 844), LumaTheme.light()),
      ('手机深色', const Size(390, 844), LumaTheme.dark()),
      ('宽屏浅色', const Size(1280, 800), LumaTheme.light()),
      ('宽屏深色', const Size(1280, 800), LumaTheme.dark()),
    ]) {
      testWidgets('$label 呈现身份摘要、行内外观分段、关于此服务器弹层与底部左对齐断开组', (
        tester,
      ) async {
        _setViewport(tester, size);
        final themeStore = _MemoryThemeStore();
        final proxy = _createProxyController();
        addTearDown(() => proxy.disposeProxy());
        final dependencies = _createDependencies(
          themeStore: themeStore,
          proxy: proxy,
          sources: _FakeMutableSourceRepository([_sampleSource()]),
        );
        addTearDown(dependencies.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(theme: theme, home: const SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        // 顶栏使用 LumaTopBar 且已移除旧版顶栏 ThemeModeButton。
        expect(find.byType(LumaTopBar), findsOneWidget);
        expect(find.byType(ThemeModeButton), findsNothing);
        expect(find.byType(AppBar), findsNothing);

        // 服务器身份摘要：名称、在线语义、地址、重命名按钮、克制一行摘要，技术参数不在主卡片上。
        expect(find.byType(ServerSettingsCard), findsOneWidget);
        expect(find.text('家庭媒体库'), findsOneWidget);
        expect(find.text('http://192.168.1.10:8080'), findsOneWidget);
        expect(find.text('3 个媒体源 · 0 项'), findsOneWidget);
        expect(find.byTooltip('重命名'), findsOneWidget);
        expect(find.bySemanticsLabel('已连接'), findsOneWidget);
        expect(find.textContaining('windows amd64'), findsNothing);
        expect(find.textContaining('Database: ok'), findsNothing);
        expect(find.textContaining('Version: 0.9.0'), findsNothing);

        // 宽屏内容区严守 720dp 限宽。
        if (size.width >= 1200) {
          final firstGroupRect = tester.getRect(find.byType(LumaGroup).first);
          expect(firstGroupRect.width, lessThanOrEqualTo(720.01));
          expect(firstGroupRect.left, greaterThan(200));
        }

        // 点击「关于此服务器」展示完整键值表。
        await tester.tap(find.text('关于此服务器'));
        await tester.pumpAndSettle();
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
        expect(find.byType(LumaKeyValueList), findsOneWidget);
        expect(find.text('windows amd64'), findsOneWidget);
        expect(find.text('Database: ok'), findsOneWidget);
        expect(find.text('Version: 0.9.0'), findsOneWidget);
        expect(find.text('3 个'), findsOneWidget);
        expect(find.text('0 项'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(LumaKeyValueList), findsNothing);

        // 行内「外观」分段切换三态主题并写入持久化存储。
        expect(find.text('外观'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settings-theme-segmented')),
          findsOneWidget,
        );
        await tester.tap(find.text('深色'));
        await tester.pumpAndSettle();
        expect(dependencies.settings.themeMode, ThemeMode.dark);
        expect(themeStore.writes, [ThemeMode.dark]);

        await tester.tap(find.text('浅色'));
        await tester.pumpAndSettle();
        expect(dependencies.settings.themeMode, ThemeMode.light);
        expect(themeStore.writes, [ThemeMode.dark, ThemeMode.light]);

        // 网络代理状态入口可正常打开说明弹层。
        await tester.scrollUntilVisible(
          find.text('代理设置'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('代理设置'));
        await tester.pumpAndSettle();
        expect(find.text('会话连接中不可切换代理'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        // 底部独立破坏性分组包含左对齐「断开服务器」LumaTile，不使用居中 OutlinedButton。
        await tester.scrollUntilVisible(
          find.text('断开服务器'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final disconnectTile = tester.widget<LumaTile>(
          find.widgetWithText(LumaTile, '断开服务器'),
        );
        expect(disconnectTile.destructive, isTrue);
        expect(find.byType(OutlinedButton), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('320px 极窄手机与大字号下无溢出', (tester) async {
      _setViewport(tester, const Size(320, 720));
      final dependencies = _createDependencies();
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ServerSettingsCard), findsOneWidget);
      expect(find.text('外观'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (label, size, theme) in [
      ('手机浅色', const Size(390, 844), LumaTheme.light()),
      ('宽屏深色', const Size(1280, 800), LumaTheme.dark()),
    ]) {
      testWidgets('$label 部分媒体源离线时设置页展示「部分完成」、源名并刷新媒体库', (tester) async {
        _setViewport(tester, size);
        final mediaRepo = _CountingRefreshMediaRepository();
        final sources = _FakeMutableSourceRepository([
          _sampleSource(id: 'source-ok', name: '家庭影片'),
          _sampleSource(id: 'source-offline', name: '旧硬盘', status: 'offline'),
        ]);
        final settings = SettingsController(
          scanRepository: _PartialScanRepository(),
          sourceRepository: sources,
          scanPollInterval: const Duration(milliseconds: 10),
        );
        final dependencies = _createDependencies(
          mediaRepository: mediaRepo,
          sources: sources,
          settingsController: settings,
        );
        addTearDown(dependencies.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(theme: theme, home: const SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('手动扫描'));
        await tester.pump(const Duration(milliseconds: 30));
        await tester.pumpAndSettle();

        expect(find.text('部分完成'), findsOneWidget);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.text('已完成 1/2 个媒体源；旧硬盘：媒体源当前不可访问'),
          findsNWidgets(2),
        );
        expect(mediaRepo.refreshCalls, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('兼容组件 SettingsGroup 与 ThemeModeButton', () {
    testWidgets('SettingsGroup 委托 LumaGroup 渲染', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: const Scaffold(
            body: SettingsGroup(
              title: '常规',
              children: [LumaTile(icon: Icons.tune_rounded, title: '选项一')],
            ),
          ),
        ),
      );

      expect(find.byType(LumaGroup), findsOneWidget);
      expect(find.text('常规'), findsOneWidget);
      expect(find.text('选项一'), findsOneWidget);
    });

    testWidgets('ThemeModeButton 使用 LumaMenuButton 切换模式', (tester) async {
      ThemeMode? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: Scaffold(
            body: Center(
              child: ThemeModeButton(
                value: ThemeMode.system,
                onChanged: (mode) => picked = mode,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byTooltip('主题：跟随系统'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('深色'));
      await tester.pumpAndSettle();

      expect(picked, ThemeMode.dark);
    });
  });

  group('管理子页 720dp 限宽与核心交互', () {
    for (final (label, size, theme) in [
      ('手机浅色', const Size(390, 844), LumaTheme.light()),
      ('宽屏深色', const Size(1280, 800), LumaTheme.dark()),
    ]) {
      testWidgets('$label AccessManagementPage 展示成员组、在线胶囊与刷新失败横幅', (
        tester,
      ) async {
        _setViewport(tester, size);
        final access = _FakeAccessRepository(
          users: [
            AccessUser(
              id: 'admin-1',
              name: '管理员',
              username: 'admin',
              role: 'admin',
              enabled: true,
              online: true,
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
            AccessUser(
              id: 'member-1',
              name: '小明',
              username: 'ming',
              role: 'member',
              enabled: true,
              online: false,
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: AccessManagementPage(
              access: access,
              sources: _FakeMutableSourceRepository([_sampleSource()]),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LumaTopBar), findsOneWidget);
        expect(find.byTooltip('添加成员'), findsOneWidget);
        expect(find.byTooltip('刷新'), findsOneWidget);
        expect(find.byType(LumaGroup), findsOneWidget);
        expect(find.text('管理员'), findsOneWidget);
        expect(find.text('小明'), findsOneWidget);
        expect(find.text('在线'), findsOneWidget);
        expect(find.text('离线'), findsOneWidget);

        if (size.width >= 1200) {
          final groupRect = tester.getRect(find.byType(LumaGroup).first);
          expect(groupRect.width, lessThanOrEqualTo(720.01));
        }

        // 触发刷新失败，保留已有成员并展示 LumaBanner 警告。
        access.failListUsers = true;
        await tester.tap(find.byTooltip('刷新'));
        await tester.pumpAndSettle();
        expect(find.byType(LumaBanner), findsOneWidget);
        expect(find.text('成员列表刷新失败'), findsOneWidget);
        expect(find.text('小明'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('MemberDetailPage 支持授权开关、重置密码弹层与底部停用确认', (tester) async {
      _setViewport(tester, const Size(1280, 800));
      final access = _FakeAccessRepository(
        sessions: [
          LoginSession(
            id: 'sess-1',
            userId: 'member-1',
            name: '客厅平板',
            expiresAt: null,
            revokedAt: null,
            createdAt: DateTime.utc(2026),
          ),
        ],
      );
      final user = AccessUser(
        id: 'member-1',
        name: '小明',
        username: 'ming',
        role: 'member',
        enabled: true,
        online: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light(),
          home: MemberDetailPage(
            access: access,
            sources: _FakeMutableSourceRepository([_sampleSource()]),
            user: user,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 宽屏 720dp 限宽。
      final firstGroupRect = tester.getRect(find.byType(LumaGroup).first);
      expect(firstGroupRect.width, lessThanOrEqualTo(720.01));

      // 点击媒体源行文案切换授权，且点击 LumaSwitch 同样生效。
      await tester.tap(find.text('家庭影片'));
      await tester.pumpAndSettle();
      expect(access.grantedSourceIds, ['source-1']);

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(LumaTile, '家庭影片'),
          matching: find.byType(LumaSwitch),
        ),
      );
      await tester.pumpAndSettle();
      expect(access.revokedSourceIds, ['source-1']);

      // 打开重置密码弹层并验证短密码校验与提交。
      await tester.tap(find.text('重置密码'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsOneWidget);
      await tester.tap(find.widgetWithText(LumaButton, '确认'));
      await tester.pumpAndSettle();
      expect(find.text('密码须为 10 至 128 个字符'), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(LumaTextField, '新密码'),
          matching: find.byType(TextField),
        ),
        'new-password-123',
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(LumaTextField, '确认密码'),
          matching: find.byType(TextField),
        ),
        'new-password-123',
      );
      await tester.tap(find.widgetWithText(LumaButton, '确认'));
      await tester.pumpAndSettle();
      expect(access.lastResetPassword, 'new-password-123');

      // 底部破坏性「停用此成员」行触发确认对话框。
      await tester.scrollUntilVisible(
        find.text('停用此成员'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final disableTile = tester.widget<LumaTile>(
        find.widgetWithText(LumaTile, '停用此成员'),
      );
      expect(disableTile.destructive, isTrue);
      await tester.tap(find.text('停用此成员'));
      await tester.pumpAndSettle();
      expect(find.text('禁用成员登录？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('宽屏下 LibrarySourcesPage、NewLibrarySourcePage 与 NewMemberPage 保持 720dp 限宽', (
      tester,
    ) async {
      _setViewport(tester, const Size(1280, 800));
      final sources = _FakeMutableSourceRepository(
        [_sampleSource()],
        roots: const ['/media/family'],
      );
      final access = _FakeAccessRepository();

      for (final page in [
        LibrarySourcesPage(repository: sources, access: access),
        NewLibrarySourcePage(sources: sources, access: access),
        NewMemberPage(access: access, sources: sources),
      ]) {
        await tester.pumpWidget(
          MaterialApp(theme: LumaTheme.dark(), home: page),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LumaTopBar), findsOneWidget);
        final groupRect = tester.getRect(find.byType(LumaGroup).first);
        expect(groupRect.width, lessThanOrEqualTo(720.01));
        expect(tester.takeException(), isNull);
      }
    });
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

AppDependencies _createDependencies({
  MockMediaRepository? mediaRepository,
  ThemePreferenceStore? themeStore,
  VmessProxyController? proxy,
  SourceRepository? sources,
  SettingsController? settingsController,
}) {
  final dependencies = AppDependencies(
    mediaRepository: mediaRepository ?? MockMediaRepository(),
    connectionService: MockConnectionService(),
    themeStore: themeStore,
    proxyController: proxy,
    sourceRepository: sources,
    settingsController: settingsController,
  );
  dependencies.session.connect(
    const ServerProfile(
      name: '家庭媒体库',
      address: 'http://192.168.1.10:8080',
      token: 'token',
      hostName: 'home.local',
      sourceCount: 3,
      version: '0.9.0',
      platform: 'windows',
      architecture: 'amd64',
      database: 'ok',
      userRole: 'admin',
      capabilities: ['scans.manage', 'sources.manage', 'users.manage'],
    ),
  );
  return dependencies;
}

VmessProxyController _createProxyController() {
  final bridge = XrayBridge(rawInvoker: (_) async => '{"success":true}');
  return VmessProxyController(
    store: _MemoryProxyStore(),
    parser: VmessProfileParser(bridge),
    bridge: bridge,
    route: ProxyRoute(),
  );
}

Source _sampleSource({
  String id = 'source-1',
  String name = '家庭影片',
  String status = 'online',
}) => Source(
  id: id,
  name: name,
  type: 'local',
  libraryKind: 'personal',
  enabled: true,
  status: status,
  lastScanId: null,
  lastSeenAt: null,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

class _CountingRefreshMediaRepository extends MockMediaRepository {
  int refreshCalls = 0;

  @override
  Future<List<MediaItem>> refresh() async {
    refreshCalls++;
    return const [];
  }

  @override
  Future<List<MediaItem>> loadContinueWatching() async => const [];

  @override
  Future<List<Tag>> loadTags() async => const [];

  @override
  Future<int> countMedia({MediaType? type}) async => 0;
}

class _PartialScanRepository implements ScanRepository {
  ScanJob _job(String id, String sourceId, String status, {String? error}) =>
      ScanJob(
        id: id,
        sourceId: sourceId,
        status: status,
        phase: status == 'completed' ? 'completed' : 'finished',
        discoveredCount: status == 'completed' ? 2 : 0,
        processedCount: status == 'completed' ? 2 : 0,
        failedCount: status == 'failed' ? 1 : 0,
        startedAt: DateTime(2026),
        finishedAt: status == 'pending' ? null : DateTime(2026),
        errorCode: status == 'failed' ? 'SOURCE_OFFLINE' : null,
        errorMessage: error,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        processing: const ProcessingSummary(
          status: 'completed',
          total: 2,
          discovered: 0,
          probing: 0,
          thumbnailing: 0,
          ready: 2,
          failed: 0,
        ),
      );

  @override
  Future<ScanJob> get(String id) async => id == 'job-ok'
      ? _job('job-ok', 'source-ok', 'completed')
      : _job('job-offline', 'source-offline', 'failed', error: '媒体源当前不可访问');

  @override
  Future<ScanJob?> latest() async => null;

  @override
  Future<List<ScanJob>> latestAll() async => const [];

  @override
  Future<List<ScanJob>> startAll() async => [
    _job('job-ok', 'source-ok', 'pending'),
    _job('job-offline', 'source-offline', 'pending'),
  ];
}

class _MemoryThemeStore implements ThemePreferenceStore {
  final writes = <ThemeMode>[];

  @override
  Future<ThemeMode?> read() async => writes.isEmpty ? null : writes.last;

  @override
  Future<void> write(ThemeMode mode) async => writes.add(mode);
}

class _MemoryProxyStore implements ProxyProfileStore {
  VmessProxyProfile? _profile;

  @override
  Future<void> clear() async => _profile = null;

  @override
  Future<VmessProxyProfile?> read() async => _profile;

  @override
  Future<void> write(VmessProxyProfile profile) async => _profile = profile;
}

class _FakeMutableSourceRepository implements MutableSourceRepository {
  _FakeMutableSourceRepository(this._sources, {this.roots = const []});

  final List<Source> _sources;
  final List<String> roots;

  @override
  Future<ManagedSourceCreation> createManagedSource({
    required String name,
    required String rootPath,
    required String libraryKind,
    required List<String> userIds,
  }) => throw UnimplementedError();

  @override
  Future<Source?> find(String id) async =>
      _sources.where((item) => item.id == id).firstOrNull;

  @override
  Future<List<String>> listAvailableRoots() async => roots;

  @override
  Future<List<Source>> list({bool refresh = false}) async => _sources;

  @override
  Future<Source> updateLibraryKind(String id, String libraryKind) async =>
      _sources.first;
}

class _FakeAccessRepository implements AccessRepository {
  _FakeAccessRepository({
    this.users = const [],
    this.sessions = const [],
  });

  final List<AccessUser> users;
  final List<LoginSession> sessions;
  final List<String> grantedSourceIds = [];
  final List<String> revokedSourceIds = [];
  bool failListUsers = false;
  String? lastResetPassword;

  @override
  Future<AccessUser> createUser(
    String name, {
    required String username,
    required String password,
    String? requestId,
  }) => throw UnimplementedError();

  @override
  Future<void> grantSource(String userId, String sourceId) async {
    grantedSourceIds.add(sourceId);
  }

  @override
  Future<List<String>> listGrants(String userId) async => const [];

  @override
  Future<List<LoginSession>> listSessions(String userId) async => sessions;

  @override
  Future<List<AccessUser>> listUsers() async {
    if (failListUsers) throw StateError('offline');
    return List<AccessUser>.of(users);
  }

  @override
  Future<void> resetPassword(String userId, String password) async {
    lastResetPassword = password;
  }

  @override
  Future<void> revokeSession(String sessionId) async {}

  @override
  Future<void> revokeSource(String userId, String sourceId) async {
    revokedSourceIds.add(sourceId);
  }

  @override
  Future<AccessUser> updateUser(String id, {String? name, bool? enabled}) async {
    final base = users.isNotEmpty
        ? users.first
        : AccessUser(
            id: id,
            name: name ?? '小明',
            username: 'ming',
            role: 'member',
            enabled: enabled ?? true,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          );
    return AccessUser(
      id: base.id,
      name: name ?? base.name,
      username: base.username,
      role: base.role,
      enabled: enabled ?? base.enabled,
      online: base.online,
      createdAt: base.createdAt,
      updatedAt: DateTime.utc(2026),
    );
  }
}
