// 详情页主次动作条：以 LumaButton 与 LumaIconButton 呈现播放/查看大图、从头播放、收藏与删除。
// 普通端主按钮与收藏钮同为 44dp L 档圆角控件，播放态点亮暖琥珀三角；TV 端保持 >= 56dp 可聚焦按钮与首焦点衔接。
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_router.dart';
import '../../../core/extensions.dart';
import '../../../core/theme.dart';
import '../../../data/models/media_item.dart';
import '../../../data/models/media_types.dart';
import '../../../features/shell/app_destination.dart';
import '../../../shared/layout/adaptive_action_width.dart';
import '../../../shared/media/image_delete_dialog.dart';
import '../../../shared/ui/luma_ui.dart';
import '../details_controller.dart';
import '../dialogs/image_preview_dialog.dart';

/// 详情主操作与次操作区，服务于普通端详情页与 TV 详情首屏。
class DetailActions extends StatelessWidget {
  const DetailActions({
    super.key,
    required this.controller,
    this.television = false,
    this.autofocusPrimary = false,
    this.connectFocusNode,
  });

  final DetailsController controller;

  /// TV：收藏改为带文字的可见按钮（>= 56dp），主操作在首次有效内容时获焦。
  final bool television;

  /// TV 首次有效内容聚焦主播放；不可播放时由详情页落在收藏。
  final bool autofocusPrimary;

  /// 主播放按钮的焦点节点；TV 详情页用于首帧聚焦。
  final FocusNode? connectFocusNode;

  @override
  Widget build(BuildContext context) {
    final item = controller.item;
    if (item == null) return const SizedBox.shrink();
    final isVideo = item.type == MediaType.video;
    final canPlay = !isVideo || item.status == 'ready';
    final primaryLabel = isVideo
        ? (item.status != 'ready'
              ? '尚未就绪'
              : (item.progress > 0 ? '继续观看' : '播放'))
        : '查看大图';
    final primaryIcon = isVideo
        ? Icons.play_arrow_rounded
        : Icons.fullscreen_rounded;

    if (television) {
      return Wrap(
        spacing: LumaSpacing.md,
        runSpacing: LumaSpacing.sm,
        children: [
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: _revealAction,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: LumaTvLayout.controlMinHeight,
              ),
              child: LumaButton(
                key: const ValueKey('detail-primary-action'),
                label: primaryLabel,
                icon: primaryIcon,
                variant: LumaButtonVariant.primary,
                size: LumaButtonSize.large,
                playAccent: isVideo,
                focusNode: canPlay ? connectFocusNode : null,
                autofocus: autofocusPrimary && canPlay,
                focusBorderWidth: LumaTvLayout.focusStroke,
                onPressed: canPlay ? () => _openPrimary(context, item) : null,
              ),
            ),
          ),
          // TV：带文字的可见收藏按钮，不可播放时由它承接首帧焦点。
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: _revealAction,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: LumaTvLayout.controlMinHeight,
              ),
              child: LumaButton(
                key: const ValueKey('detail-favorite-action'),
                label: item.isFavorite ? '已收藏' : '收藏',
                icon: item.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                variant: LumaButtonVariant.secondary,
                size: LumaButtonSize.large,
                focusNode: canPlay ? null : connectFocusNode,
                autofocus: autofocusPrimary && !canPlay,
                focusBorderWidth: LumaTvLayout.focusStroke,
                onPressed: () => _toggleFavorite(context, item),
              ),
            ),
          ),
        ],
      );
    }

    final favoriteButton = LumaIconButton(
      key: const ValueKey('detail-favorite-action'),
      icon: item.isFavorite
          ? Icons.favorite_rounded
          : Icons.favorite_border_rounded,
      tooltip: item.isFavorite ? '取消收藏' : '收藏',
      variant: LumaIconButtonVariant.surface,
      size: LumaLayout.buttonHeightLarge,
      selected: item.isFavorite,
      onPressed: () => _toggleFavorite(context, item),
    );

    final showRestart = isVideo && canPlay && item.progress > 0;
    final showDeleteImage = !isVideo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveActionWidth(
          maxWidth: 264,
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              Expanded(
                child: LumaButton(
                  key: const ValueKey('detail-primary-action'),
                  label: primaryLabel,
                  icon: primaryIcon,
                  variant: LumaButtonVariant.primary,
                  size: LumaButtonSize.large,
                  playAccent: isVideo,
                  expand: true,
                  onPressed: canPlay ? () => _openPrimary(context, item) : null,
                ),
              ),
              const SizedBox(width: LumaSpacing.sm),
              favoriteButton,
            ],
          ),
        ),
        if (showRestart || showDeleteImage) ...[
          const SizedBox(height: LumaSpacing.sm),
          Wrap(
            spacing: LumaSpacing.xs,
            runSpacing: LumaSpacing.xs,
            children: [
              if (showRestart)
                LumaButton(
                  label: '从头播放',
                  icon: Icons.replay_rounded,
                  variant: LumaButtonVariant.secondary,
                  size: LumaButtonSize.small,
                  onPressed: () => context.openPlayer(
                    item.id,
                    initialItem: item,
                    startFromBeginning: true,
                  ),
                ),
              if (showDeleteImage)
                LumaButton(
                  label: '删除',
                  icon: Icons.delete_outline_rounded,
                  variant: LumaButtonVariant.destructive,
                  size: LumaButtonSize.small,
                  onPressed: () => _deleteImage(context, item),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _revealAction(bool focused) {
    if (!television || !focused) return;
    final node = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = node?.context;
      if (context != null && context.mounted && node!.hasPrimaryFocus) {
        Scrollable.ensureVisible(context, alignment: 0.5);
      }
    });
  }

  Future<void> _openPrimary(BuildContext context, MediaItem item) async {
    if (item.type == MediaType.image) {
      // 预览内删除图片会立即通知 MediaController 并卸载当前 DetailActions，
      // 需在弹窗打开前捕获路由与导航器，保证关闭后仍能自动退出详情页。
      final router = GoRouter.maybeOf(context);
      final navigator = Navigator.of(context);
      await showImagePreviewDialog(context, item);
      if (!navigator.mounted || !controller.media.isDeleted(item.id)) return;
      _exitAfterDelete(router: router, navigator: navigator);
      return;
    }
    context.openPlayer(item.id, initialItem: item);
  }

  Future<void> _deleteImage(BuildContext context, MediaItem item) async {
    final media = controller.media;
    final generation = media.sessionGeneration;
    final router = GoRouter.maybeOf(context);
    final navigator = Navigator.of(context);
    final confirmed = await confirmImageDeletion(context, count: 1);
    if (!navigator.mounted || !confirmed || generation != media.sessionGeneration) {
      return;
    }
    try {
      await media.deleteImage(item.id);
      if (!navigator.mounted || generation != media.sessionGeneration) return;
      _exitAfterDelete(router: router, navigator: navigator);
    } on Object catch (error) {
      if (!context.mounted) return;
      context.showLumaSnack('删除失败：${presentUserError(error)}');
    }
  }

  void _exitAfterDelete({
    required GoRouter? router,
    required NavigatorState navigator,
  }) {
    if (router?.canPop() ?? navigator.canPop()) {
      if (router != null) {
        router.pop();
      } else {
        navigator.pop();
      }
    } else if (router != null) {
      router.go(AppDestination.photos.path);
    }
  }

  Future<void> _toggleFavorite(BuildContext context, MediaItem item) async {
    final nextFavorite = !item.isFavorite;
    try {
      await controller.toggleFavorite();
      if (!context.mounted) return;
      context.showLumaSnack(nextFavorite ? '已加入收藏' : '已取消收藏');
    } on Object catch (error) {
      if (!context.mounted) return;
      context.showLumaSnack('收藏失败：${presentUserError(error)}');
    }
  }
}
