// 媒体库结果列表包装：桥接 MediaGridState 与统一空态清除操作。
import 'package:flutter/material.dart';

import '../../../app/controllers/media_controller.dart';
import '../../../data/models/media_item.dart';
import '../../../shared/media/media_actions.dart';
import '../../../shared/states/empty_state.dart';
import '../../../shared/states/media_grid_state.dart';
import '../../../shared/ui/luma_ui.dart';

/// 展示媒体结果网格，并在空结果时提供轻影次操作按钮以清除筛选。
class LibraryResults extends StatelessWidget {
  const LibraryResults({
    super.key,
    required this.media,
    required this.items,
    required this.heroTagPrefix,
    required this.emptyHint,
    required this.onOpenMedia,
    required this.onFavorite,
    required this.onClear,
    this.loadState,
    this.onRetry,
  });

  final MediaController media;
  final List<MediaItem> items;
  final String heroTagPrefix;
  final String emptyHint;
  final MediaOpenCallback onOpenMedia;
  final ValueChanged<MediaItem> onFavorite;
  final VoidCallback onClear;
  final LoadState? loadState;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return MediaGridState(
      loadState: loadState ?? media.loadState,
      items: items,
      heroTagPrefix: heroTagPrefix,
      onRetry: onRetry ?? media.load,
      onOpenMedia: onOpenMedia,
      onFavorite: onFavorite,
      emptyState: EmptyState(
        title: emptyHint,
        message: '尝试清除筛选条件，或等待服务器扫描完成。',
        icon: Icons.filter_alt_off_outlined,
        action: LumaButton(
          label: '清除筛选条件',
          variant: LumaButtonVariant.secondary,
          onPressed: onClear,
        ),
      ),
    );
  }
}
