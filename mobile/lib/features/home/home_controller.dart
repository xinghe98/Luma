// 首页内容聚合控制器：汇总继续观看去重、影视作品、个人视频、照片与分类收藏，
// 协同 MediaController、可选 CatalogStore 与 MediaBranchPrewarmer，随页面销毁解除订阅。
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/controllers/media_controller.dart';
import '../../data/models/api_catalog.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';
import '../catalog/catalog_store.dart';
import '../shell/media_branch_prewarmer.dart';

/// 首页数据视图模型，负责为普通端分品类货架和 TV 端既有货架提供稳定派生列表。
class HomeController extends ChangeNotifier {
  /// 绑定 [media] 及可选的 [catalog] 与 [prewarmer]，缺失后两者时仅基于 [media] 派生。
  HomeController(this.media, {this.catalog, this.prewarmer}) {
    media.addListener(_notifyIfAlive);
    catalog?.addListener(_onCatalogChanged);
  }

  final MediaController media;
  final CatalogStore? catalog;
  final MediaBranchPrewarmer? prewarmer;

  final Map<CatalogKind, List<CatalogItem>> _loadedByKind = {};
  Future<void>? _catalogLoadInflight;
  bool _catalogLoaded = false;
  bool _disposed = false;

  /// 继续观看列表：同一作品的多集仅保留列表中最靠前（最近观看）的一集，
  /// 无作品归属的个人视频按条目本身保留，最多取 20 项。
  List<MediaItem> get continuing {
    final seenCatalogIds = <String>{};
    final seenMediaIds = <String>{};
    final result = <MediaItem>[];
    for (final item in media.continueWatching) {
      if (!seenMediaIds.add(item.id)) continue;
      final catalogId = item.catalogItemId;
      if (catalogId != null && catalogId.isNotEmpty) {
        if (!seenCatalogIds.add(catalogId)) continue;
      }
      result.add(item);
      if (result.length >= 20) break;
    }
    return result;
  }

  /// 首页最近媒体摘要（保留给 TV 分支沿用既有货架结构）。
  List<MediaItem> get recent => media.items.take(8).toList(growable: false);

  /// 最近加入的影视作品：合并电影与电视剧缓存，按更新时间降序取前 12 部。
  List<CatalogItem> get recentCatalog {
    final items = _cachedCatalogItems;
    if (items.isEmpty) return const [];
    final sorted = [...items]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sorted.take(12).toList(growable: false);
  }

  /// 最近加入的个人视频；若整个媒体库尚无影视作品则兜底展示全部视频，最多取 8 条。
  List<MediaItem> get recentPersonalVideos {
    final hasCatalog = recentCatalog.isNotEmpty;
    final result = <MediaItem>[];
    for (final item in media.items) {
      if (item.type != MediaType.video) continue;
      if (hasCatalog &&
          item.catalogItemId != null &&
          item.catalogItemId!.isNotEmpty) {
        continue;
      }
      result.add(item);
      if (result.length >= 8) break;
    }
    return result;
  }

  /// 最近加入的照片，最多取 12 张。
  List<MediaItem> get recentPhotos {
    final result = <MediaItem>[];
    for (final item in media.items) {
      if (item.type != MediaType.image) continue;
      result.add(item);
      if (result.length >= 12) break;
    }
    return result;
  }

  /// 已收藏的影视作品，按更新时间降序取前 12 部。
  List<CatalogItem> get favoriteCatalog {
    final store = catalog;
    final items = _cachedCatalogItems
        .where(
          (item) =>
              store != null ? store.favoriteFor(item).favorite : item.favorite,
        )
        .toList();
    if (items.isEmpty) return const [];
    items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return items.take(12).toList(growable: false);
  }

  /// 已收藏的视频，最多取 12 条。
  List<MediaItem> get favoriteVideos {
    final result = <MediaItem>[];
    for (final item in media.items) {
      if (item.type != MediaType.video || !item.isFavorite) continue;
      result.add(item);
      if (result.length >= 12) break;
    }
    return result;
  }

  /// 已收藏的照片，最多取 12 张。
  List<MediaItem> get favoritePhotos {
    final result = <MediaItem>[];
    for (final item in media.items) {
      if (item.type != MediaType.image || !item.isFavorite) continue;
      result.add(item);
      if (result.length >= 12) break;
    }
    return result;
  }

  /// 全部已收藏媒体（兼容 TV 分支继续沿用单排收藏货架）。
  List<MediaItem> get favorites {
    final result = <MediaItem>[];
    for (final item in media.items) {
      if (!item.isFavorite) continue;
      result.add(item);
      if (result.length >= 10) break;
    }
    return result;
  }

  /// 首次进入普通端首页时按需预加载电影与电视剧摘要；重复调用安全跳过。
  void ensureCatalogLoaded() {
    if (_disposed ||
        catalog == null ||
        _catalogLoaded ||
        _catalogLoadInflight != null) {
      return;
    }
    unawaited(loadCatalog());
  }

  /// 从共享 [CatalogStore] 刷新电影与电视剧摘要；单个品类失败时保留已有缓存。
  Future<void> loadCatalog({Iterable<CatalogKind>? kinds}) async {
    final store = catalog;
    if (store == null || _disposed) return;
    final inflight = _catalogLoadInflight;
    if (inflight != null) return inflight;
    final targetKinds = (kinds ?? CatalogKind.values).toList(growable: false);
    final future = _fetchCatalog(store, targetKinds);
    _catalogLoadInflight = future;
    try {
      await future;
    } finally {
      if (identical(_catalogLoadInflight, future)) {
        _catalogLoadInflight = null;
      }
    }
  }

  /// 同时刷新首页媒体列表与影视作品缓存；不抛出单个影视品类异常。
  Future<void> refresh() => Future.wait<void>([
    media.refresh(),
    if (catalog != null) loadCatalog(),
  ]);

  Future<void> _fetchCatalog(
    CatalogStore store,
    List<CatalogKind> kinds,
  ) async {
    for (final kind in kinds) {
      try {
        final items = await store.list(kind: kind);
        if (_disposed) return;
        _loadedByKind[kind] = items;
      } on Object {
        // 单个影视品类加载失败不阻塞其余首页内容。
      }
    }
    if (_disposed) return;
    _catalogLoaded = true;
    notifyListeners();
  }

  List<CatalogItem> get _cachedCatalogItems {
    final store = catalog;
    final byId = <String, CatalogItem>{};

    void addIfKnown(CatalogItem item) {
      if (store != null) {
        final latest = store.findListItemById(item.id);
        if (latest == null) return;
        byId[latest.id] = latest;
      } else {
        byId[item.id] = item;
      }
    }

    if (prewarmer != null) {
      for (final kind in CatalogKind.values) {
        for (final item in prewarmer!.catalogItems(kind)) {
          addIfKnown(item);
        }
      }
    }
    for (final list in _loadedByKind.values) {
      for (final item in list) {
        addIfKnown(item);
      }
    }
    if (store != null) {
      for (final item in media.items) {
        final catalogId = item.catalogItemId;
        if (catalogId == null || catalogId.isEmpty) continue;
        final cached = store.findListItemById(catalogId);
        if (cached != null) byId[cached.id] = cached;
      }
      for (final item in media.continueWatching) {
        final catalogId = item.catalogItemId;
        if (catalogId == null || catalogId.isEmpty) continue;
        final cached = store.findListItemById(catalogId);
        if (cached != null) byId[cached.id] = cached;
      }
    }
    return byId.values.toList(growable: false);
  }

  void _onCatalogChanged() {
    if (_disposed) return;
    final store = catalog;
    if (store != null && _catalogLoaded && _catalogLoadInflight == null) {
      final invalidated = [
        for (final kind in CatalogKind.values)
          if (store.isKindInvalidated(kind)) kind,
      ];
      if (invalidated.isNotEmpty) {
        unawaited(loadCatalog(kinds: invalidated));
      }
    }
    notifyListeners();
  }

  void _notifyIfAlive() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    media.removeListener(_notifyIfAlive);
    catalog?.removeListener(_onCatalogChanged);
    super.dispose();
  }
}
