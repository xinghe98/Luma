import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/controllers/media_controller.dart';
import '../../core/extensions.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';

class DetailsController extends ChangeNotifier {
  /// 绑定媒体详情状态；页面可关闭自动加载，并在路由过渡完成后主动刷新。
  DetailsController({
    required this.mediaId,
    required this.media,
    this.loadImmediately = true,
    this.showCachedBeforeInitialLoad = true,
  }) {
    media.addListener(notifyListeners);
    if (loadImmediately) unawaited(reload());
  }

  final String mediaId;
  final MediaController media;
  final bool loadImmediately;

  /// 为 false 时，即使全局缓存有摘要，也要等首次详情请求结束后再展示。
  final bool showCachedBeforeInitialLoad;
  bool _disposed = false;
  bool _initialLoadFinished = false;
  bool _loading = false;
  String? _detailError;
  int _loadGeneration = 0;

  MediaItem? get item => !_initialLoadFinished && !showCachedBeforeInitialLoad
      ? null
      : media.findById(mediaId);
  String? get detailError => _detailError;
  bool get isRefreshing => _loading;
  bool get isLoading => item == null && (!_initialLoadFinished || _loading);
  bool get isMissing => item == null && _initialLoadFinished && !_loading;

  /// 独立读取当前媒体详情；失败信息只作用于当前详情页，已有条目不会被清除。
  Future<void> reload() async {
    if (_disposed) return;
    final generation = ++_loadGeneration;
    _detailError = null;
    _loading = true;
    notifyListeners();
    try {
      await media.fetchDetail(mediaId);
      if (_disposed || generation != _loadGeneration) return;
      _detailError = null;
    } on Object catch (error) {
      if (_disposed || generation != _loadGeneration) return;
      _detailError = presentUserError(error, fallback: '媒体详情加载失败，请稍后重试');
    } finally {
      if (!_disposed && generation == _loadGeneration) {
        _loading = false;
        _initialLoadFinished = true;
        notifyListeners();
      }
    }
  }

  /// 当前详情是视频时触发流预热；失败由媒体控制器吞掉且不改变详情状态。
  Future<void> warmPlayback() async {
    if (_disposed || item?.type != MediaType.video) return;
    await media.warmStream(mediaId);
  }

  Future<void> toggleFavorite() => media.toggleFavorite(mediaId);
  Future<void> saveNote(String note) => media.saveNote(mediaId, note);

  @override
  void dispose() {
    _disposed = true;
    media.removeListener(notifyListeners);
    super.dispose();
  }
}
