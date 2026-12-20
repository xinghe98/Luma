// 图片预览顶栏控制层：承载详情、收藏、缩放、删除与关闭动作，区分普通端与 TV 两种形态。
// 由 ImagePreviewDialog 组合；统一采用 LumaIconButton、LumaButton 与 LumaBanner，
// 在暗色放映底布上保持清晰对比与不小于 48dp 的触控热区。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';

/// 预览控制条：普通端为顶部暗色圆形按钮排，TV 为底部圆角遥控工具条。
/// [onDelete] 为 null 时删除按钮禁用；[deleteInProgress] 以进度环占位保持宽度稳定。
class ImagePreviewChrome extends StatelessWidget {
  const ImagePreviewChrome({
    super.key,
    required this.onDetails,
    required this.onClose,
    this.isFavorite = false,
    this.onFavorite,
    this.onDelete,
    this.deleteInProgress = false,
    this.deleteError,
    this.television = false,
    this.zoomIn,
    this.zoomOut,
    this.onReset,
    this.toolbarFocusNode,
  });

  final VoidCallback? onDetails;
  final VoidCallback? onClose;

  /// 当前照片是否已收藏；仅在 [onFavorite] 非空时用于切换图标与提示文案。
  final bool isFavorite;

  /// 可选快捷收藏回调；空间足够（>= 360dp）时在顶栏展示收藏圆钮。
  final VoidCallback? onFavorite;

  /// 删除入口；null 表示当前不可用（删除进行中或单图降级）。
  final VoidCallback? onDelete;

  /// 删除请求进行中：替换图标为进度指示，保持按钮宽度稳定。
  final bool deleteInProgress;

  /// 当前照片删除失败的原因，保留在预览内直到再次尝试。
  final String? deleteError;

  /// TV：放大/缩小/还原与详情、关闭均为带文字的可聚焦大按钮，首按钮持焦点。
  final bool television;
  final VoidCallback? zoomIn;
  final VoidCallback? zoomOut;
  final VoidCallback? onReset;
  final FocusNode? toolbarFocusNode;

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    // 预览画布恒为暗色 playerInk，强制在暗色表面令牌下渲染控制条以保证跨主题高对比度。
    final viewerTheme = baseTheme.brightness == Brightness.dark
        ? baseTheme
        : LumaTheme.dark().copyWith(
            textTheme: baseTheme.textTheme,
            platform: baseTheme.platform,
          );
    return Theme(
      data: viewerTheme,
      child: Builder(
        builder: (viewerContext) {
          final error = deleteError;
          final controls = _controls(viewerContext);
          if (error == null) return controls;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              controls,
              LumaBanner(
                tone: LumaBannerTone.error,
                title: error,
                message: '可再次点击删除重试。',
                margin: const EdgeInsets.symmetric(
                  horizontal: LumaSpacing.md,
                  vertical: LumaSpacing.xs,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final extras = context.luma;
    final theme = Theme.of(context);

    if (!television) {
      // 普通端顶栏：暗色渐变托底，圆形半透明按钮按宽度自适配，保证每颗热区 >= 48dp。
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: LumaGradients.bottomScrim(extras.playerInk).colors,
            stops: LumaGradients.bottomScrim(extras.playerInk).stops,
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final available = constraints.maxWidth;
              final horizontalInset = available >= 320 ? LumaSpacing.xs : 0.0;
              final showFavorite = onFavorite != null && available >= 360;
              final gap = available - horizontalInset * 2 >=
                      (showFavorite ? 360 : 304)
                  ? LumaSpacing.xs
                  : 0.0;

              final row = Row(
                mainAxisAlignment: available < 288
                    ? MainAxisAlignment.spaceBetween
                    : MainAxisAlignment.start,
                children: [
                  _viewerIconButton(
                    icon: Icons.info_outline_rounded,
                    tooltip: '详情',
                    extras: extras,
                    onPressed: onDetails,
                  ),
                  if (showFavorite) ...[
                    if (gap > 0) SizedBox(width: gap),
                    _viewerIconButton(
                      icon: isFavorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      tooltip: isFavorite ? '取消收藏' : '收藏',
                      extras: extras,
                      selected: isFavorite,
                      iconColor: isFavorite
                          ? context.lumaSurfaces.accent
                          : extras.onPlayerInk,
                      onPressed: onFavorite,
                    ),
                  ],
                  if (available >= 288) const Spacer(),
                  _viewerIconButton(
                    icon: Icons.zoom_in_rounded,
                    tooltip: '放大',
                    extras: extras,
                    onPressed: zoomIn,
                  ),
                  _viewerIconButton(
                    icon: Icons.zoom_out_rounded,
                    tooltip: '缩小',
                    extras: extras,
                    onPressed: zoomOut,
                  ),
                  _viewerIconButton(
                    icon: Icons.fit_screen_rounded,
                    tooltip: '还原',
                    extras: extras,
                    onPressed: onReset,
                  ),
                  if (gap > 0) SizedBox(width: gap),
                  _deleteButton(theme, extras),
                  if (gap > 0) SizedBox(width: gap),
                  _viewerIconButton(
                    icon: Icons.close_rounded,
                    tooltip: '关闭',
                    extras: extras,
                    onPressed: onClose,
                  ),
                ],
              );

              return Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalInset,
                  LumaSpacing.xs,
                  horizontalInset,
                  LumaSpacing.xl,
                ),
                child: available < 288
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: SizedBox(width: 288, child: row),
                      )
                    : row,
              );
            },
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: extras.badgeScrim,
        borderRadius: BorderRadius.circular(LumaRadii.large),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LumaSpacing.xs,
          vertical: LumaSpacing.xxs,
        ),
        child: Row(
          children: [
            _TvPreviewAction(
              focusNode: toolbarFocusNode,
              autofocus: true,
              tooltip: '放大',
              label: '放大',
              icon: Icons.zoom_in_rounded,
              onPressed: zoomIn,
            ),
            _TvPreviewAction(
              tooltip: '缩小',
              label: '缩小',
              icon: Icons.zoom_out_rounded,
              onPressed: zoomOut,
            ),
            _TvPreviewAction(
              tooltip: '还原',
              label: '还原',
              icon: Icons.aspect_ratio_rounded,
              onPressed: onReset,
            ),
            _TvPreviewAction(
              tooltip: '详情',
              label: '详情',
              icon: Icons.info_outline_rounded,
              onPressed: onDetails,
            ),
            const Spacer(),
            _tvDeleteButton(),
            const SizedBox(width: LumaSpacing.xs),
            _TvPreviewAction(
              tooltip: '关闭',
              label: '关闭',
              icon: Icons.close_rounded,
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }

  Widget _viewerIconButton({
    required IconData icon,
    required String tooltip,
    required LumaExtras extras,
    required VoidCallback? onPressed,
    bool selected = false,
    Color? iconColor,
  }) {
    return LumaIconButton(
      icon: icon,
      tooltip: tooltip,
      variant: LumaIconButtonVariant.ghost,
      size: 40,
      shape: BoxShape.circle,
      selected: selected,
      backgroundColor: extras.badgeScrim,
      iconColor: iconColor ?? extras.onPlayerInk,
      onPressed: onPressed,
    );
  }

  /// 普通端删除按钮：进行中以进度环占位保持 48×48 热区与圆底外观一致。
  Widget _deleteButton(ThemeData theme, LumaExtras extras) {
    if (deleteInProgress) {
      return Tooltip(
        message: '删除图片',
        child: Semantics(
          button: true,
          enabled: false,
          label: '正在删除图片',
          child: SizedBox.square(
            dimension: LumaLayout.minTapTarget,
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: extras.badgeScrim,
                ),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return LumaIconButton(
      icon: Icons.delete_outline_rounded,
      tooltip: '删除图片',
      variant: LumaIconButtonVariant.ghost,
      size: 40,
      shape: BoxShape.circle,
      backgroundColor: extras.badgeScrim,
      iconColor: theme.colorScheme.error,
      onPressed: onDelete,
    );
  }

  /// TV 删除动作：带文字的可聚焦大按钮，与工具栏其余动作同规格。
  Widget _tvDeleteButton() {
    return Tooltip(
      message: '删除图片',
      excludeFromSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: LumaTvLayout.controlMinHeight,
        ),
        child: LumaButton(
          label: deleteInProgress ? '删除中' : '删除',
          icon: Icons.delete_outline_rounded,
          variant: LumaButtonVariant.destructive,
          size: LumaButtonSize.large,
          loading: deleteInProgress,
          focusBorderWidth: LumaTvLayout.focusStroke,
          onPressed: onDelete,
        ),
      ),
    );
  }
}

class _TvPreviewAction extends StatelessWidget {
  const _TvPreviewAction({
    required this.tooltip,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
  });

  final String tooltip;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    excludeFromSemantics: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: LumaTvLayout.controlMinHeight,
      ),
      child: LumaButton(
        label: label,
        icon: icon,
        variant: LumaButtonVariant.ghost,
        size: LumaButtonSize.large,
        focusNode: focusNode,
        autofocus: autofocus,
        focusBorderWidth: LumaTvLayout.focusStroke,
        onPressed: onPressed,
      ),
    ),
  );
}
