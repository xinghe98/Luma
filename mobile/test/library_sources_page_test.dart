import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/models/api_managed_source.dart';
import 'package:luma/data/models/api_source.dart';
import 'package:luma/data/repositories/access_repository.dart';
import 'package:luma/data/repositories/source_repository.dart';
import 'package:luma/features/settings/library_sources_page.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  testWidgets('empty media sources use the page action instead of top bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: LibrarySourcesPage(
          repository: _FakeSourceRepository(const []),
          access: const UnavailableAccessRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有媒体源'), findsOneWidget);
    expect(find.widgetWithText(LumaButton, '新增媒体源'), findsOneWidget);
    expect(find.byTooltip('新增媒体源'), findsNothing);
  });

  testWidgets('existing media sources keep the top-bar create action', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: LibrarySourcesPage(
          repository: _FakeSourceRepository([_source()]),
          access: const UnavailableAccessRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('家庭影片'), findsOneWidget);
    expect(find.byTooltip('新增媒体源'), findsOneWidget);
    expect(find.textContaining('图片库'), findsNothing);
    expect(find.textContaining('照片'), findsOneWidget);
  });

  testWidgets('changing library kind updates source via LumaMenuButton', (
    tester,
  ) async {
    final repository = _FakeSourceRepository([_source()]);
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: LibrarySourcesPage(
          repository: repository,
          access: const UnavailableAccessRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('用途：个人视频'), findsOneWidget);
    await tester.tap(find.byTooltip('修改视频用途'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('电影').last);
    await tester.pumpAndSettle();

    expect(repository.updatedKind, 'movies');
    expect(find.text('用途：电影'), findsOneWidget);
  });

  testWidgets('refresh failure keeps previously loaded media sources', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: LibrarySourcesPage(
          repository: _RefreshFailingSourceRepository(),
          access: const UnavailableAccessRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('刷新媒体源'));
    await tester.pumpAndSettle();

    expect(find.text('家庭影片'), findsOneWidget);
    expect(find.text('媒体源刷新失败'), findsOneWidget);
    expect(find.byType(LumaBanner), findsOneWidget);
  });

  for (final viewport in const [
    (label: 'phone', size: Size(390, 844)),
    (label: 'wide', size: Size(1280, 800)),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'renders media source status cues on ${viewport.label} in ${brightness.name} theme',
        (tester) async {
          tester.view.physicalSize = viewport.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final sources = [
            _source(
              id: 'offline_movie',
              name: '离线电影',
              libraryKind: 'movies',
              enabled: true,
              status: 'offline',
            ),
            _source(
              id: 'degraded_tv',
              name: '异常剧集',
              libraryKind: 'tv',
              enabled: true,
              status: 'degraded',
            ),
            _source(
              id: 'disabled_offline',
              name: '已禁用离线目录',
              libraryKind: 'personal',
              enabled: false,
              status: 'offline',
            ),
            _source(
              id: 'disabled_online',
              name: '已禁用在线目录',
              libraryKind: 'personal',
              enabled: false,
              status: 'online',
            ),
            _source(
              id: 'online_personal',
              name: '正常视频',
              libraryKind: 'personal',
              enabled: true,
              status: 'online',
            ),
          ];

          await tester.pumpWidget(
            MaterialApp(
              theme: brightness == Brightness.dark
                  ? LumaTheme.dark()
                  : LumaTheme.light(),
              home: LibrarySourcesPage(
                repository: _FakeSourceRepository(sources),
                access: const UnavailableAccessRepository(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final pageContext = tester.element(find.byType(LibrarySourcesPage));
          final errorColor = Theme.of(pageContext).colorScheme.error;
          final warningColor = pageContext.luma.warning;
          final faintColor = pageContext.lumaSurfaces.faint;

          final offlineFinder = find.ancestor(
            of: find.text('离线电影'),
            matching: find.byType(LumaTile),
          );
          expect(
            tester.widget<LumaTile>(offlineFinder).iconColor,
            errorColor,
          );
          expect(
            find.descendant(
              of: offlineFinder,
              matching: find.text('用途：电影 · 离线不可访问'),
            ),
            findsOneWidget,
          );

          final degradedFinder = find.ancestor(
            of: find.text('异常剧集'),
            matching: find.byType(LumaTile),
          );
          expect(
            tester.widget<LumaTile>(degradedFinder).iconColor,
            warningColor,
          );
          expect(
            find.descendant(
              of: degradedFinder,
              matching: find.text('用途：电视剧 · 部分文件异常'),
            ),
            findsOneWidget,
          );

          for (final disabledTitle in const ['已禁用离线目录', '已禁用在线目录']) {
            final disabledFinder = find.ancestor(
              of: find.text(disabledTitle),
              matching: find.byType(LumaTile),
            );
            expect(
              tester.widget<LumaTile>(disabledFinder).iconColor,
              faintColor,
            );
            expect(
              find.descendant(
                of: disabledFinder,
                matching: find.text('用途：个人视频 · 已禁用'),
              ),
              findsOneWidget,
            );
          }

          final onlineFinder = find.ancestor(
            of: find.text('正常视频'),
            matching: find.byType(LumaTile),
          );
          expect(tester.widget<LumaTile>(onlineFinder).iconColor, isNull);
          expect(
            find.descendant(
              of: onlineFinder,
              matching: find.text('用途：个人视频'),
            ),
            findsOneWidget,
          );

          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

class _FakeSourceRepository implements MutableSourceRepository {
  _FakeSourceRepository(this._sources);

  final List<Source> _sources;
  String? updatedKind;

  @override
  Future<ManagedSourceCreation> createManagedSource({
    required String name,
    required String rootPath,
    required String libraryKind,
    required List<String> userIds,
  }) => throw UnimplementedError();

  @override
  Future<Source?> find(String id) async {
    for (final source in _sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  @override
  Future<List<String>> listAvailableRoots() async => const [];

  @override
  Future<List<Source>> list({bool refresh = false}) async => _sources;

  @override
  Future<Source> updateLibraryKind(String id, String libraryKind) async {
    updatedKind = libraryKind;
    return Source(
      id: id,
      name: '家庭影片',
      type: 'local',
      libraryKind: libraryKind,
      enabled: true,
      status: 'online',
      lastScanId: null,
      lastSeenAt: null,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
  }
}

class _RefreshFailingSourceRepository implements MutableSourceRepository {
  var _calls = 0;

  @override
  Future<List<Source>> list({bool refresh = false}) async {
    _calls++;
    if (_calls > 1) throw StateError('network unavailable');
    return [_source()];
  }

  @override
  Future<ManagedSourceCreation> createManagedSource({
    required String name,
    required String rootPath,
    required String libraryKind,
    required List<String> userIds,
  }) => throw UnimplementedError();

  @override
  Future<Source?> find(String id) async => null;

  @override
  Future<List<String>> listAvailableRoots() async => const [];

  @override
  Future<Source> updateLibraryKind(String id, String libraryKind) =>
      throw UnimplementedError();
}

Source _source({
  String id = 'source_test',
  String name = '家庭影片',
  String libraryKind = 'personal',
  bool enabled = true,
  String status = 'online',
}) => Source(
  id: id,
  name: name,
  type: 'local',
  libraryKind: libraryKind,
  enabled: enabled,
  status: status,
  lastScanId: null,
  lastSeenAt: null,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);
