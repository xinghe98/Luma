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

Source _source() => Source(
  id: 'source_test',
  name: '家庭影片',
  type: 'local',
  libraryKind: 'personal',
  enabled: true,
  status: 'online',
  lastScanId: null,
  lastSeenAt: null,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);
