import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_navigation.dart';
import '../../app/app_scope.dart';
import '../../app/route_transition.dart';
import '../../core/theme.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';
import '../../shared/interaction/tv_key_bindings.dart';
import '../../shared/layout/tv_content_frame.dart';
import '../../shared/media/media_artwork.dart';
import '../../shared/layout/scroll_to_top_app_bar_title.dart';
import '../../shared/states/skeleton.dart';
import '../../shared/states/error_state.dart';
import 'details_controller.dart';
import 'widgets/detail_information.dart';
import 'widgets/tv_media_detail_content.dart';

class MediaDetailPage extends StatefulWidget {
  /// 显示媒体详情，优先使用路由携带条目并在真实入场动画后刷新。
  const MediaDetailPage({
    super.key,
    required this.mediaId,
    this.initialItem,
    this.heroTag,
  });

  final String mediaId;
  final MediaItem? initialItem;

  /// 与来源卡片封面一致的 Hero tag，为空则不启用过渡动画。
  final String? heroTag;

  @override
  State<MediaDetailPage> createState() => _MediaDetailPageState();
}

class _MediaDetailPageState extends State<MediaDetailPage> {
  DetailsController? _controller;
  final _scroll = ScrollController();
  final _playFocus = FocusNode(debugLabel: 'media-detail-play');
  bool _loadScheduled = false;
  bool _focusedFirstItem = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final media = AppScope.of(context).media;
    final initialItem = widget.initialItem;
    if (initialItem != null && initialItem.id == widget.mediaId) {
      media.remember(initialItem, notify: false);
    }
    _controller = DetailsController(
      mediaId: widget.mediaId,
      media: media,
      loadImmediately: false,
      showCachedBeforeInitialLoad: initialItem != null,
    );
    if (!_loadScheduled) {
      _loadScheduled = true;
      _refreshAfterTransition();
    }
  }

  /// 路由与 Hero 完全结束后先预热视频，再刷新详情并覆盖深链首帧。
  Future<void> _refreshAfterTransition() async {
    await waitForRouteTransition(context);
    if (!mounted) return;
    final controller = _controller;
    if (controller == null) return;
    unawaited(controller.warmPlayback());
    await controller.reload();
    if (!mounted) return;
    unawaited(controller.warmPlayback());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _playFocus.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
    return DetailBackScope(
      builder: (onBack) => ListenableBuilder(
        listenable: _controller!,
        builder: (context, _) {
          final controller = _controller!;
          final item = controller.item;
          if (item == null) {
            return _tvWrap(
              context,
              isTelevision,
              Scaffold(
                appBar: AppBar(
                  leading: BackButton(onPressed: onBack),
                  title: ScrollToTopAppBarTitle(
                    title: '媒体详情',
                    controller: _scroll,
                  ),
                ),
                body: controller.media.isDeleted(widget.mediaId)
                    ? const SizedBox.shrink()
                    : controller.isLoading
                    ? const DetailPageSkeleton()
                    : controller.detailError != null
                    ? ErrorState(
                        onRetry: controller.reload,
                        title: '无法加载媒体详情',
                        message: '请检查网络后重试。',
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(LumaSpacing.lg),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '找不到该媒体，可能已被移除或尚未加载。',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: LumaSpacing.md),
                              FilledButton(
                                onPressed: controller.reload,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            );
          }
          const coverRadius = LumaRadii.cover;
          final cover = AspectRatio(
            aspectRatio: item.isPortrait ? 3 / 4 : 16 / 10,
            child: MediaArtwork(
              item: item,
              borderRadius: coverRadius,
              useCardThumbnail: item.type == MediaType.video,
              cacheWidth: widget.heroTag == null
                  ? null
                  : MediaArtwork.heroThumbnailCacheWidth,
            ),
          );
          final artwork = widget.heroTag == null
              ? cover
              : Hero(
                  tag: widget.heroTag!,
                  flightShuttleBuilder: MediaArtwork.preserveSourceHeroFlight,
                  child: cover,
                );
          // TV：首次有效内容聚焦主播放；不可播放时 DetailActions 落收藏。
          final autofocusPrimary = isTelevision && !_focusedFirstItem;
          if (autofocusPrimary) {
            _focusedFirstItem = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _playFocus.requestFocus();
            });
          }
          return _tvWrap(
            context,
            isTelevision,
            Scaffold(
              appBar: AppBar(
                leading: BackButton(onPressed: onBack),
                title: ScrollToTopAppBarTitle(
                  title: '媒体详情',
                  controller: _scroll,
                ),
              ),
              body: LayoutBuilder(
                builder: (context, constraints) {
                  final info = DetailInformation(controller: controller);
                  return SingleChildScrollView(
                    controller: _scroll,
                    padding: LumaLayout.pagePadding(top: LumaSpacing.sm),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isTelevision
                              ? LumaTvLayout.contentMaxWidth
                              : LumaLayout.detailMaxWidth,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (controller.isRefreshing)
                              const Padding(
                                padding: EdgeInsets.only(
                                  bottom: LumaSpacing.sm,
                                ),
                                child: LinearProgressIndicator(minHeight: 2),
                              ),
                            if (controller.detailError != null)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: LumaSpacing.sm,
                                ),
                                child: MaterialBanner(
                                  content: Text(controller.detailError!),
                                  actions: [
                                    TextButton(
                                      onPressed: controller.reload,
                                      child: const Text('重试'),
                                    ),
                                  ],
                                ),
                              ),
                            if (isTelevision)
                              TvMediaDetailContent(
                                controller: controller,
                                artwork: artwork,
                                playFocusNode: _playFocus,
                                autofocusPrimary: autofocusPrimary,
                              )
                            else if (constraints.maxWidth >=
                                LumaLayout.detailTwoColumnBreakpoint)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 5, child: artwork),
                                  const SizedBox(
                                    width: LumaSpacing.xl + LumaSpacing.xxs,
                                  ),
                                  Expanded(flex: 6, child: info),
                                ],
                              )
                            else ...[
                              artwork,
                              const SizedBox(height: LumaSpacing.xl),
                              info,
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  /// TV 根层详情页：确认键映射激活并套安全边距；普通端原样返回。
  Widget _tvWrap(BuildContext context, bool isTelevision, Widget child) =>
      isTelevision ? TvKeyBindings(child: TvContentFrame(child: child)) : child;
}
