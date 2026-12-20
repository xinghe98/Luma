// 上传队列缩略图网格与单片条目：以响应式惰性 SliverGrid 呈现本地缩略图，
// 仅在滚入视口时按格子像素上限解码（bounded by imageCache），并覆盖上传状态与移除操作。
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';
import '../image_upload_controller.dart';
import 'upload_queue_summary.dart';

/// 按局部可用宽度计算上传队列缩略图列数：手机 3 列、平板 4 列、桌面 5 列。
int uploadQueueGridColumns(double width) => width >= 960
    ? 5
    : width >= 600
    ? 4
    : 3;

/// 响应式惰性缩略图网格 Sliver：根据局部宽度切换 3–5 列，
/// 配合大字号自适应每格总高度，避免网格内文字截断或溢出。
class UploadQueueGridSliver extends StatelessWidget {
  const UploadQueueGridSliver({
    super.key,
    required this.entries,
    this.canRemove,
    this.onRemoveAt,
  });

  final List<ImageUploadEntry> entries;

  /// 判断某条目当前是否允许移除；为空时所有条目均不可移除。
  final bool Function(ImageUploadEntry entry)? canRemove;

  /// 移除指定索引条目的回调；为空时不渲染移除按钮。
  final ValueChanged<int>? onRemoveAt;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = uploadQueueGridColumns(width);
        final spacing = width < 400 ? LumaSpacing.xs : LumaSpacing.sm;
        final tileWidth = math.max(
          48.0,
          (width - spacing * (columns - 1)) / columns,
        );
        final scaler = MediaQuery.textScalerOf(context);
        // 底部说明区按当前文字缩放预留：1 行文件名 + 最多 2 行状态/错误文案。
        final captionHeight =
            scaler.scale(12) * 1.55 +
            LumaSpacing.xxs +
            scaler.scale(11) * 1.4 * 2 +
            LumaSpacing.xs;
        final mainAxisExtent = tileWidth + LumaSpacing.xs + captionHeight;

        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: spacing,
            crossAxisSpacing: spacing,
            mainAxisExtent: mainAxisExtent,
          ),
          delegate: SliverChildBuilderDelegate((context, index) {
            final entry = entries[index];
            final removable =
                onRemoveAt != null && (canRemove?.call(entry) ?? false);
            return UploadQueueTile(
              key: ValueKey(entry.image.path),
              entry: entry,
              onRemove: removable ? () => onRemoveAt!(index) : null,
            );
          }, childCount: entries.length),
        );
      },
    );
  }
}

/// 队列缩略图格：正方形本地缩略图 + 状态叠层 + 文件名与状态/错误说明。
/// [onRemove] 为 null 时隐藏移除按钮（上传中或已完成）。
class UploadQueueTile extends StatelessWidget {
  const UploadQueueTile({super.key, required this.entry, this.onRemove});

  final ImageUploadEntry entry;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final extras = context.luma;
    final filename =
        entry.status == ImageUploadStatus.success && entry.result != null
        ? entry.result!.filename
        : entry.image.filename;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(LumaRadii.poster),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _LocalThumbnail(path: entry.image.path),
                ..._statusOverlays(context, surfaces, scheme, extras),
              ],
            ),
          ),
        ),
        const SizedBox(height: LumaSpacing.xs),
        Text(
          filename,
          style: theme.textTheme.bodySmall?.copyWith(
            color: surfaces.ink,
            fontWeight: FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          _subtitle(),
          style: theme.textTheme.labelSmall?.copyWith(
            color: _subtitleColor(surfaces, scheme, extras),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  List<Widget> _statusOverlays(
    BuildContext context,
    LumaSurfaces surfaces,
    ColorScheme scheme,
    LumaExtras extras,
  ) {
    switch (entry.status) {
      case ImageUploadStatus.pending:
        if (onRemove == null) return const [];
        return [_RemoveCornerButton(onRemove: onRemove!)];
      case ImageUploadStatus.uploading:
        final total = entry.image.contentLength;
        // onSendProgress 含 multipart 开销，须 clamp 防止进度值超过 1。
        final value = total > 0
            ? (entry.sentBytes / total).clamp(0.0, 1.0)
            : null;
        final percent = total > 0
            ? (entry.sentBytes / total * 100).clamp(0, 100)
            : 0;
        return [
          ColoredBox(
            color: LumaColors.scrim.withValues(alpha: 0.52),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      value: value,
                      color: surfaces.accent,
                      backgroundColor: LumaColors.brandPaper.withValues(
                        alpha: 0.28,
                      ),
                    ),
                  ),
                  const SizedBox(height: LumaSpacing.xxs),
                  Text(
                    '${percent.toStringAsFixed(0)}%',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: LumaColors.brandPaper,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ];
      case ImageUploadStatus.success:
        return [
          Positioned(
            top: LumaSpacing.xs,
            right: LumaSpacing.xs,
            child: _CornerStatusBadge(
              icon: Icons.check_rounded,
              backgroundColor: extras.success,
              foregroundColor: LumaColors.brandPaper,
              tooltip: '已上传',
            ),
          ),
        ];
      case ImageUploadStatus.failed:
        return [
          ColoredBox(color: scheme.error.withValues(alpha: 0.16)),
          Positioned(
            top: LumaSpacing.xs,
            left: LumaSpacing.xs,
            child: _CornerStatusBadge(
              icon: Icons.error_outline_rounded,
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
              tooltip: entry.retryable ? '失败，可在下方重试' : '失败',
            ),
          ),
          if (onRemove != null) _RemoveCornerButton(onRemove: onRemove!),
        ];
    }
  }

  String _subtitle() {
    switch (entry.status) {
      case ImageUploadStatus.pending:
        return entry.errorMessage ??
            formatUploadBytes(entry.image.contentLength);
      case ImageUploadStatus.uploading:
        final total = entry.image.contentLength;
        final sent = entry.sentBytes;
        final percent = total > 0 ? (sent / total * 100).clamp(0, 100) : 0;
        return '上传中 ${percent.toStringAsFixed(0)}%';
      case ImageUploadStatus.success:
        return '已上传';
      case ImageUploadStatus.failed:
        return entry.errorMessage ?? '上传失败';
    }
  }

  Color _subtitleColor(
    LumaSurfaces surfaces,
    ColorScheme scheme,
    LumaExtras extras,
  ) => switch (entry.status) {
    ImageUploadStatus.failed => scheme.error,
    ImageUploadStatus.success => extras.success,
    ImageUploadStatus.uploading => surfaces.accentText,
    ImageUploadStatus.pending =>
      entry.errorMessage != null ? scheme.error : surfaces.muted,
  };
}

/// 缩略图右上角移除钮：视觉直径 28dp，由 LumaIconButton 自动补足 48dp 触控区，
/// 深色半透底配近白图标保证在浅色与深色照片上均可辨识。
class _RemoveCornerButton extends StatelessWidget {
  const _RemoveCornerButton({required this.onRemove});

  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      right: 0,
      child: LumaIconButton(
        icon: Icons.close_rounded,
        tooltip: '移除',
        size: 28,
        iconSize: 16,
        shape: BoxShape.circle,
        variant: LumaIconButtonVariant.surface,
        backgroundColor: LumaColors.badgeScrim,
        iconColor: LumaColors.brandPaper,
        onPressed: onRemove,
      ),
    );
  }
}

/// 缩略图角标：承载已上传与失败状态图标及悬停提示。
class _CornerStatusBadge extends StatelessWidget {
  const _CornerStatusBadge({
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.tooltip,
  });

  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          shape: BoxShape.circle,
        ),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Center(child: Icon(icon, size: 16, color: foregroundColor)),
        ),
      ),
    );
  }
}

/// 本地文件缩略图：按格子实际像素宽度上限走 ResizeImage 解码，
/// 不把原尺寸图片留进 imageCache；加载中与解码失败回退柔和占位。
class _LocalThumbnail extends StatelessWidget {
  const _LocalThumbnail({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.hasBoundedWidth && constraints.maxWidth > 0
            ? constraints.maxWidth
            : 120.0;
        final cacheWidth = (side * dpr).round().clamp(1, 512);
        return Image(
          image: ResizeImage(
            FileImage(File(path)),
            width: cacheWidth,
            policy: ResizeImagePolicy.fit,
          ),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _placeholder(surfaces),
          frameBuilder: (_, child, frame, wasSync) {
            if (wasSync || frame != null) return child;
            return _placeholder(surfaces);
          },
        );
      },
    );
  }

  Widget _placeholder(LumaSurfaces surfaces) => ColoredBox(
    color: surfaces.sunken,
    child: Center(child: Icon(Icons.image_outlined, color: surfaces.faint)),
  );
}
