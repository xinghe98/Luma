// 搜索状态控制器：并行协调影视作品目录与媒体库检索，维护范围、标签、最近搜索与游标分页。
// 与 MediaController、CatalogRepository 协作；通过独立版本号隔离过期回包与分区重试，
// 销毁时取消防抖定时器并解绑媒体仓库监听。
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/controllers/media_controller.dart';
import '../../data/models/api_catalog.dart';
import '../../data/models/api_tag.dart';
import '../../data/models/media_filter.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';
import '../../data/repositories/catalog_repository.dart';

/// 搜索内容范围：全部、影视作品、视频或照片。
enum SearchScope { all, catalog, video, photo }

/// 统一管理跨品类搜索条件、并行请求、独立错误状态与媒体分页。
class SearchController extends ChangeNotifier {
  /// 创建搜索控制器；未传入 [catalog] 时（如 TV 端或纯媒体场景）仅检索媒体库。
  SearchController(this._media, {CatalogRepository? catalog})
    : _catalog = catalog {
    _tags = _media.tags;
    _media.addListener(_onMediaChanged);
  }

  /// 单次影视作品检索最多展示的作品数量上限。
  static const int maxCatalogResults = 24;

  final MediaController _media;
  final CatalogRepository? _catalog;
  final List<String> _recent = [];
  String _query = '';
  SearchScope _scope = SearchScope.all;
  String? _tag;
  String? _tagId;
  List<MediaItem> _results = const [];
  List<CatalogItem> _catalogResults = const [];
  String? _lastCatalogQuery;
  List<Tag> _tags = const [];
  Timer? _debounce;
  int _mediaVersion = 0;
  int _catalogVersion = 0;
  LoadState _loadState = LoadState.ready;
  LoadState _catalogLoadState = LoadState.ready;
  bool _disposed = false;
  String? _nextCursor;
  bool _loadingMore = false;
  bool _loadMoreError = false;

  /// 最近提交过的搜索关键词列表（最多保留 5 条，按最近优先排序）。
  List<String> get recent => List.unmodifiable(_recent);

  /// 当前搜索输入文本。
  String get query => _query;

  /// 当前激活的搜索范围。
  SearchScope get scope => _scope;

  /// 与 [scope] 同步的媒体类型筛选；「全部」与「影视」下返回 null。
  MediaType? get type => switch (_scope) {
    SearchScope.video => MediaType.video,
    SearchScope.photo => MediaType.image,
    SearchScope.all || SearchScope.catalog => null,
  };

  /// 当前选中的标签名称。
  String? get tag => _tag;

  /// 当前选中的标签标识。
  String? get tagId => _tagId;

  /// 可用于筛选的全部标签列表。
  List<Tag> get tags => _tags;

  /// 媒体检索的加载状态，与 [catalogLoadState] 彼此独立。
  LoadState get loadState => _loadState;

  /// 影视作品检索的加载状态，与 [loadState] 彼此独立。
  LoadState get catalogLoadState => _catalogLoadState;

  /// 当前是否应当激活影视作品分区（需要目录仓库、文本关键词且未选标签）。
  bool get showsCatalogSection =>
      _catalog != null &&
      _tagId == null &&
      _query.trim().isNotEmpty &&
      (_scope == SearchScope.all || _scope == SearchScope.catalog);

  /// 当前是否应当激活视频与照片媒体分区。
  bool get showsMediaSection =>
      _scope != SearchScope.catalog &&
      (_query.trim().isNotEmpty ||
          _tagId != null ||
          _scope == SearchScope.video ||
          _scope == SearchScope.photo);

  /// 标签处于激活状态且范围覆盖影视时为 true，供界面提示「标签仅筛选视频与照片」。
  bool get isTagSuppressingCatalog =>
      _tagId != null &&
      (_scope == SearchScope.all || _scope == SearchScope.catalog);

  /// 仅当关键词与标签均为空时展示最近搜索；单独切换搜索范围不隐藏历史记录。
  bool get showRecentSearches => _query.trim().isEmpty && _tagId == null;

  /// 当前媒体检索是否还有服务端游标可继续加载。
  bool get hasMore => showsMediaSection && _nextCursor != null;

  /// 是否正在追加媒体搜索结果下一页。
  bool get isLoadingMore => _loadingMore;

  /// 最近一次追加是否失败；已有搜索结果会继续保留。
  bool get hasLoadMoreError => _loadMoreError;

  /// 是否具备有效搜索条件；空关键词切换至「影视」不触发无条件拉取。
  bool get hasCriteria =>
      _query.trim().isNotEmpty ||
      _tagId != null ||
      _scope == SearchScope.video ||
      _scope == SearchScope.photo;

  /// 当前命中的影视作品列表；分区未激活时为空。
  List<CatalogItem> get catalogResults =>
      showsCatalogSection ? _catalogResults : const [];

  /// 仅在媒体分区激活时返回结果；在「全部」范围下省略已被影视作品区命中的同一作品条目，避免重复卡片。
  List<MediaItem> get results {
    if (!showsMediaSection) return const [];
    if (_scope == SearchScope.all &&
        showsCatalogSection &&
        _catalogResults.isNotEmpty) {
      final catalogIds = {for (final item in _catalogResults) item.id};
      return _results
          .where(
            (item) =>
                item.catalogItemId == null ||
                !catalogIds.contains(item.catalogItemId),
          )
          .toList(growable: false);
    }
    return _results;
  }

  /// 更新搜索关键词，并在 300ms 防抖后并行触发活跃分区检索。
  void setQuery(String value) {
    _query = value;
    notifyListeners();
    _scheduleSearch();
  }

  /// 切换搜索范围，同步 [type] 并立即刷新活跃分区。
  void setScope(SearchScope value) {
    if (_scope == value) return;
    _scope = value;
    notifyListeners();
    _scheduleSearch(immediate: true);
  }

  /// 按媒体类型切换范围（兼容既有调用与 TV 单行筛选），并立即刷新检索。
  void setType(MediaType? value) {
    _scope = switch (value) {
      MediaType.video => SearchScope.video,
      MediaType.image => SearchScope.photo,
      null => SearchScope.all,
    };
    notifyListeners();
    _scheduleSearch(immediate: true);
  }

  /// 切换指定标签的选中状态，并立即刷新检索；激活标签时会跳过影视作品检索。
  void toggleTag(String id, String name) {
    final selected = _tagId == id;
    _tagId = selected ? null : id;
    _tag = selected ? null : name;
    notifyListeners();
    _scheduleSearch(immediate: true);
  }

  /// 将有效搜索词记入最近搜索（去重并置顶，最多保留 5 条）。
  void remember(String value) {
    final term = value.trim();
    if (term.isEmpty) return;
    _recent.remove(term);
    _recent.insert(0, term);
    if (_recent.length > 5) _recent.removeLast();
    notifyListeners();
  }

  /// 清空全部最近搜索历史。
  void clearRecent() {
    _recent.clear();
    notifyListeners();
  }

  /// 重置关键词、范围、标签与全部结果，并取消在途防抖与过期回包。
  void clearCriteria() {
    _debounce?.cancel();
    _query = '';
    _scope = SearchScope.all;
    _tag = null;
    _tagId = null;
    _results = const [];
    _catalogResults = const [];
    _lastCatalogQuery = null;
    _nextCursor = null;
    _loadingMore = false;
    _loadMoreError = false;
    _mediaVersion++;
    _catalogVersion++;
    _loadState = LoadState.ready;
    _catalogLoadState = LoadState.ready;
    notifyListeners();
  }

  void _scheduleSearch({bool immediate = false}) {
    _debounce?.cancel();
    final mediaVersion = ++_mediaVersion;
    final catalogVersion = ++_catalogVersion;
    final runMedia = showsMediaSection;
    final runCatalog = showsCatalogSection;

    if (!runMedia) {
      if (!hasCriteria) {
        _results = const [];
      }
      _nextCursor = null;
      _loadingMore = false;
      _loadMoreError = false;
      _loadState = LoadState.ready;
    } else {
      _loadState = LoadState.loading;
      _nextCursor = null;
      _loadingMore = false;
      _loadMoreError = false;
    }

    if (!runCatalog) {
      _catalogResults = const [];
      _lastCatalogQuery = null;
      _catalogLoadState = LoadState.ready;
    } else {
      final trimmed = _query.trim();
      if (_lastCatalogQuery != trimmed) {
        _catalogResults = const [];
      }
      _catalogLoadState = LoadState.loading;
    }

    notifyListeners();
    if (!runMedia && !runCatalog) return;

    // 快照筛选条件，避免旧 timer 在清空后意外发起无条件全库搜索。
    final filter = MediaFilter(
      text: _query,
      type: type,
      tag: _tag,
      tagId: _tagId,
    );
    final catalogQuery = _query.trim();
    _debounce = Timer(
      immediate ? Duration.zero : const Duration(milliseconds: 300),
      () {
        if (runCatalog) {
          unawaited(_searchCatalog(catalogVersion, catalogQuery));
        }
        if (runMedia) {
          unawaited(_searchMedia(mediaVersion, filter));
        }
      },
    );
  }

  Future<void> _searchCatalog(int version, String query) async {
    final catalog = _catalog;
    if (catalog == null) return;
    try {
      final items = await catalog.list(query: query);
      if (_disposed || version != _catalogVersion) return;
      _catalogResults = items.take(maxCatalogResults).toList(growable: false);
      _lastCatalogQuery = query;
      _catalogLoadState = LoadState.ready;
    } on Object {
      if (_disposed || version != _catalogVersion) return;
      _catalogLoadState = LoadState.error;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _searchMedia(int version, MediaFilter filter) async {
    try {
      // 与媒体库共用分页 API，搜索首屏只取一页，避免输入一次就拉完整个库。
      final results = await _media.searchPage(filter);
      if (_disposed || version != _mediaVersion) return;
      _results = results.items;
      _nextCursor = results.nextCursor;
      _loadState = LoadState.ready;
    } on Object {
      if (_disposed || version != _mediaVersion) return;
      _loadState = LoadState.error;
    }
    if (!_disposed) notifyListeners();
  }

  /// 立即重试当前所有活跃分区的检索。
  void retry() => _scheduleSearch(immediate: true);

  /// 仅重试影视作品检索，不干扰已加载的视频与照片结果。
  void retryCatalog() {
    if (!showsCatalogSection) return;
    final version = ++_catalogVersion;
    final catalogQuery = _query.trim();
    _catalogLoadState = LoadState.loading;
    notifyListeners();
    unawaited(_searchCatalog(version, catalogQuery));
  }

  /// 仅重试视频与照片媒体检索，不干扰已加载的影视作品结果。
  void retryMedia() {
    if (!showsMediaSection) return;
    final version = ++_mediaVersion;
    _loadState = LoadState.loading;
    _nextCursor = null;
    _loadingMore = false;
    _loadMoreError = false;
    notifyListeners();
    final filter = MediaFilter(
      text: _query,
      type: type,
      tag: _tag,
      tagId: _tagId,
    );
    unawaited(_searchMedia(version, filter));
  }

  /// 使用当前条件和服务端游标追加媒体结果下一页；失败时保留已有结果供用户重试。
  Future<void> loadMore() async {
    final cursor = _nextCursor;
    if (!showsMediaSection ||
        cursor == null ||
        _loadingMore ||
        _loadState == LoadState.loading) {
      return;
    }
    final version = _mediaVersion;
    _loadingMore = true;
    _loadMoreError = false;
    notifyListeners();
    try {
      final page = await _media.searchPage(
        MediaFilter(text: _query, type: type, tag: _tag, tagId: _tagId),
        cursor: cursor,
      );
      if (_disposed || version != _mediaVersion) return;
      final ids = _results.map((item) => item.id).toSet();
      _results = [..._results, ...page.items.where((item) => ids.add(item.id))];
      _nextCursor = page.nextCursor;
      _loadingMore = false;
      notifyListeners();
    } on Object {
      if (_disposed || version != _mediaVersion) return;
      _loadingMore = false;
      _loadMoreError = true;
      notifyListeners();
    }
  }

  void _onMediaChanged() {
    if (_disposed) return;
    var changed = false;
    final nextTags = _media.tags;
    if (!identical(nextTags, _tags)) {
      _tags = nextTags;
      changed = true;
    }
    final nextResults = [
      for (final item in _results)
        if (!_media.isDeleted(item.id)) _media.findById(item.id) ?? item,
    ];
    if (!_sameItems(_results, nextResults)) {
      _results = nextResults;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  static bool _sameItems(List<MediaItem> left, List<MediaItem> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (!identical(left[index], right[index])) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _mediaVersion++;
    _catalogVersion++;
    _debounce?.cancel();
    _media.removeListener(_onMediaChanged);
    super.dispose();
  }
}
