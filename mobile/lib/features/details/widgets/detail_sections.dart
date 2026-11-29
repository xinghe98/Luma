// 详情页标签与笔记区块：标签使用可点击 LumaPill 直达搜索，笔记以 LumaSurface 承载并支持点击编辑。
// 文件属性已合并至 MediaMetadata 的统一 LumaKeyValueList，避免页面底部信息分散。
import 'package:flutter/material.dart';

import '../../../app/app_navigation.dart';
import '../../../app/app_scope.dart';
import '../../../core/extensions.dart';
import '../../../core/theme.dart';
import '../../../data/models/media_item.dart';
import '../../../features/search/search_request.dart';
import '../../../features/shell/app_destination.dart';
import '../../../shared/ui/luma_ui.dart';
import '../details_controller.dart';
import '../dialogs/note_editor_dialog.dart';

/// 展示详情页的标签胶囊与笔记卡片，并处理标签检索与笔记保存反馈。
class DetailSections extends StatelessWidget {
  const DetailSections({super.key, required this.controller});

  final DetailsController controller;

  @override
  Widget build(BuildContext context) {
    final item = controller.item;
    if (item == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.tags.isNotEmpty) ...[
          const LumaSection(title: '标签'),
          const SizedBox(height: LumaSpacing.xs),
          Wrap(
            spacing: LumaSpacing.xs,
            runSpacing: LumaSpacing.xxs,
            children: [
              for (final tag in item.tags)
                LumaPill(
                  label: tag,
                  elevated: true,
                  onTap: () => _searchTag(context, tag),
                ),
            ],
          ),
          const SizedBox(height: LumaSpacing.xl),
        ],
        LumaSection(
          title: '笔记',
          trailing: LumaButton(
            label: '编辑',
            icon: Icons.edit_outlined,
            variant: LumaButtonVariant.ghost,
            size: LumaButtonSize.small,
            onPressed: () => _editNote(context, item),
          ),
        ),
        const SizedBox(height: LumaSpacing.xs),
        LumaSurface(
          onTap: () => _editNote(context, item),
          semanticsLabel: '编辑笔记',
          child: Text(
            item.note.isEmpty ? '还没有笔记。记录关于这段影像的想法。' : item.note,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: item.note.isEmpty ? surfaces.muted : surfaces.ink,
            ),
          ),
        ),
      ],
    );
  }

  /// 点击标签时优先按标签 id 进入搜索分支，未匹配到 id 时退化为文本查询。
  void _searchTag(BuildContext context, String tag) {
    final scope = AppScope.of(context);
    final match = scope.media.tags
        .where((entry) => entry.name == tag)
        .firstOrNull;
    scope.searchRequest.value = SearchRequest(label: tag, tagId: match?.id);
    context.goToDestination(AppDestination.search);
  }

  Future<void> _editNote(BuildContext context, MediaItem item) async {
    final note = await showNoteEditorDialog(context, item.note);
    if (note == null || !context.mounted) return;
    try {
      await controller.saveNote(note);
      if (!context.mounted) return;
      context.showLumaSnack('笔记已保存');
    } on Object catch (error) {
      if (!context.mounted) return;
      context.showLumaSnack('笔记保存失败：${presentUserError(error)}');
    }
  }
}
