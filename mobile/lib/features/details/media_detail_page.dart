// 单条内容详情页：负责路由参数、控制器生命周期、Hero/淡入过渡后刷新与深链状态承接。
// 普通端使用 LumaTopBar.detail + 宽屏双栏/窄屏单栏与 LumaBanner 刷新提示，
// TV 端继续使用 TvMediaDetailContent、焦点集合与首帧主操作聚焦。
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
import '../../shared/states/error_state.dart';
import '../../shared/states/skeleton.dart';
import '../../shared/ui/luma_ui.dart';
import 'details_controller.dart';
import 'widgets/detail_information.dart';
import 'widgets/tv_media_detail_content.dart';

/// 单条视频或照片的详情页，优先渲染路由传入首帧模型并在入场动画结束后刷新。
class MediaDetailPage extends StatefulWidget {
  /// 构造单条详情页；[heroTag] 为空时退化为无共享元素过渡。
  const MediaDetailPage({
    super.key,
    required this.mediaId,
    this.initialItem,
    this.heroTag,
  });

  final String mediaId;
  final MediaItem? initialItem;

  /// 与来源卡片封面一致的 Hero tag，为空则不启用共享元素过渡。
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
    final surfaces = context.lumaSurfaces;
    final pageMaxWidth = isTelevision
        ? LumaTvLayout.contentMaxWidth
        : LumaLayout.detailMaxWidth;

    return DetailBackScope(
      builder: (onBack) => ListenableBuilder(
        listenable: _controller!,
        builder: (context, _) {
          final controller = _controller!;
          final item = controller.item;
          final topBar = LumaTopBar.detail(
            title: item?.title ?? '详情',
            onBack: onBack,
            focusBorderWidth: isTelevision ? LumaTvLayout.focusStroke : 2,
          );

          if (item == null) {
            return _tvWrap(
              context,
              isTelevision,
              Scaffold(
                backgroundColor: isTelevision ? null : surfaces.canvas,
                body: LumaPageScope(
                  maxWidth: pageMaxWidth,
                  child: SafeArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        topBar,
                        Expanded(
                          child: controller.media.isDeleted(widget.mediaId)
                              ? const SizedBox.shrink()
                              : controller.isLoading
                              ? const DetailPageSkeleton()
                              : controller.detailError != null
                              ? ErrorState(
                                  onRetry: controller.reload,
                                  title: '无法加载详情',
                                  message: '请检查网络后重试。',
                                )
                              : Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(
                                      LumaSpacing.lg,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '找不到该媒体，可能已被移除或尚未加载。',
                                          textAlign: TextAlign.center,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyLarge
                                              ?.copyWith(color: surfaces.muted),
                                        ),
                                        const SizedBox(height: LumaSpacing.md),
                                        LumaButton(
                                          label: '重试',
                                          onPressed: controller.reload,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          const coverRadius = LumaRadii.cover;
          final isVideo = item.type == MediaType.video;
          final canPlayVideo = isVideo && item.status == 'ready';
          final mediaCover = AspectRatio(
            aspectRatio: item.isPortrait ? 3 / 4 : (isVideo ? 16 / 9 : 16 / 10),
            child: MediaArtwork(
              item: item,
              borderRadius: coverRadius,
              useCardThumbnail: isVideo,
              cacheWidth: widget.heroTag == null
                  ? null
                  : MediaArtwork.heroThumbnailCacheWidth,
            ),
          );
          final cover = !isTelevision && canPlayVideo
              ? Stack(
                  alignment: Alignment.center,
                  children: [
                    mediaCover,
                    LumaIconButton(
                      icon: Icons.play_arrow_rounded,
                      tooltip: item.progress > 0 ? '继续观看' : '播放',
                      variant: LumaIconButtonVariant.accent,
                      playAccent: true,
                      size: 56,
                      iconSize: 28,
                      onPressed: () =>
                          context.openPlayer(item.id, initialItem: item),
                    ),
                  ],
                )
              : mediaCover;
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
              backgroundColor: isTelevision ? null : surfaces.canvas,
              body: LumaPageScope(
                maxWidth: pageMaxWidth,
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      topBar,
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final sideInset = isTelevision
                                ? LumaLayout.pagePaddingH
                                : LumaPageMetrics.sideInset(
                                    constraints.maxWidth,
                                    maxWidth: pageMaxWidth,
                                  );
                            final info = DetailInformation(
                              controller: controller,
                            );
                            final bodyContent = Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (controller.isRefreshing)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: LumaSpacing.sm,
                                    ),
                                    child: LinearProgressIndicator(
                                      minHeight: 2,
                                      color: surfaces.accent,
                                      backgroundColor: surfaces.sunken,
                                    ),
                                  ),
                                if (controller.detailError != null)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: LumaSpacing.sm,
                                    ),
                                    child: LumaBanner(
                                      tone: LumaBannerTone.error,
                                      title: '详情刷新失败',
                                      message: '当前仍显示上次内容。',
                                      actionLabel: '重试',
                                      onAction: controller.reload,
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(flex: 5, child: artwork),
                                      const SizedBox(
                                        width:
                                            LumaSpacing.xl + LumaSpacing.xxs,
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
                            );

                            return SingleChildScrollView(
                              controller: _scroll,
                              padding: EdgeInsets.fromLTRB(
                                sideInset,
                                LumaSpacing.sm,
                                sideInset,
                                LumaLayout.pagePaddingBottom,
                              ),
                              child: isTelevision
                                  ? Center(
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: pageMaxWidth,
                                        ),
                                        child: bodyContent,
                                      ),
                                    )
                                  : bodyContent,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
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
