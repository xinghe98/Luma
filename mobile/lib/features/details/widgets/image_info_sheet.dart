// 照片画廊内置信息面板：以 showLumaSheet 呈现（窄屏底部抽屉、宽屏 28dp 圆角弹层），
// 允许在全屏预览内就地查看元数据、切换收藏、编辑笔记、按标签搜索或删除照片，关闭后停留在原照片。
// 协同 AppScope、MediaController、showNoteEditorDialog、confirmImageDeletion 与 Luma* 原语，
// 首帧直接展示传入条目并在后台异步刷新完整资料，退出时自动释放监听。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scope.dart';
import '../../../app/controllers/media_controller.dart';
import '../../../core/extensions.dart';
import '../../../core/theme.dart';
import '../../../data/models/media_item.dart';
import '../../../shared/formatters/date_formatter.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import '../../../shared/media/image_delete_dialog.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../search/search_request.dart';
import '../../shell/app_destination.dart';
import '../dialogs/note_editor_dialog.dart';

/// 在当前路由之上打开照片信息面板，不关闭底层全屏预览或照片页。
///
/// [onDeleted] 在用户确认并完成删图后于面板关闭后触发，便于画廊前进到下一张；
/// [onTagTap] 在用户点击标签胶囊时回调 `(tagId, tagName)`，未传入时默认写入
/// `AppScope.searchRequest` 并跳转至搜索分支。
Future<void> showImageInfoSheet(
  BuildContext context, {
  required MediaItem item,
  VoidCallback? onDeleted,
  void Function(String tagId, String tagName)? onTagTap,
}) {
  return showLumaSheet<void>(
    context,
    title: item.title,
    subtitle: _quickInfoLine(item),
    desktopMaxWidth: 500,
    builder: (sheetContext) => _ImageInfoSheetBody(
      initialItem: item,
      onDeleted: onDeleted,
      onTagTap: onTagTap,
    ),
  );
}

/// 组装标题栏下方的一行语义摘要：清晰度档位 · 文件大小 · 添加日期。
String? _quickInfoLine(MediaItem item) {
  final semantic = formatSemanticResolution(item.resolution);
  final parts = <String>[
    if (semantic.isNotEmpty) semantic else if (item.format.isNotEmpty) item.format,
    if (item.fileSize.isNotEmpty) item.fileSize,
    formatMediaDate(item.addedAt),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

class _ImageInfoSheetBody extends StatefulWidget {
  const _ImageInfoSheetBody({
    required this.initialItem,
    this.onDeleted,
    this.onTagTap,
  });

  final MediaItem initialItem;
  final VoidCallback? onDeleted;
  final void Function(String tagId, String tagName)? onTagTap;

  @override
  State<_ImageInfoSheetBody> createState() => _ImageInfoSheetBodyState();
}

class _ImageInfoSheetBodyState extends State<_ImageInfoSheetBody> {
  MediaController? _media;
  bool _refreshTriggered = false;
  bool _deleting = false;
  bool _togglingFavorite = false;
  bool _savingNote = false;
  String? _actionError;

  bool get _busy => _deleting || _togglingFavorite || _savingNote;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = AppScope.maybeOf(context)?.media;
    _media = media;
    if (!_refreshTriggered && media != null) {
      _refreshTriggered = true;
      // 首帧已渲染传入摘要，后台静默补齐笔记、标签与完整路径等字段。
      unawaited(
        media.fetchDetail(widget.initialItem.id).then<void>((_) {}, onError: (_) {}),
      );
    }
  }

  MediaItem _currentItem() {
    final media = _media;
    if (media == null) return widget.initialItem;
    return media.findById(widget.initialItem.id) ?? widget.initialItem;
  }

  Future<void> _toggleFavorite(MediaItem item) async {
    final media = _media;
    if (media == null || _busy) return;
    setState(() {
      _togglingFavorite = true;
      _actionError = null;
    });
    try {
      await media.toggleFavorite(item.id);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _actionError = '收藏操作失败：${presentUserError(error)}');
    } finally {
      if (mounted) setState(() => _togglingFavorite = false);
    }
  }

  Future<void> _editNote(MediaItem item) async {
    final media = _media;
    if (media == null || _busy) return;
    final edited = await showNoteEditorDialog(context, item.note);
    if (edited == null || !mounted) return;
    setState(() {
      _savingNote = true;
      _actionError = null;
    });
    try {
      await media.saveNote(item.id, edited);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _actionError = '笔记保存失败：${presentUserError(error)}');
    } finally {
      if (mounted) setState(() => _savingNote = false);
    }
  }

  Future<void> _deleteItem(MediaItem item) async {
    final media = _media;
    if (media == null || _busy) return;
    final generation = media.sessionGeneration;
    final confirmed = await confirmImageDeletion(context, count: 1);
    if (!mounted || !confirmed || generation != media.sessionGeneration) return;
    setState(() {
      _deleting = true;
      _actionError = null;
    });
    try {
      await media.deleteImage(item.id);
      if (!mounted || generation != media.sessionGeneration) return;
      Navigator.of(context).pop();
      widget.onDeleted?.call();
    } on Object catch (error) {
      if (!mounted || generation != media.sessionGeneration) return;
      setState(() {
        _deleting = false;
        _actionError = '删除失败：${presentUserError(error)}';
      });
    }
  }

  void _handleTagTap(String tagName) {
    final scope = AppScope.maybeOf(context);
    final match = scope?.media.tags
        .where((entry) => entry.name == tagName)
        .firstOrNull;
    final tagId = match?.id ?? '';
    Navigator.of(context).pop();
    final onTagTap = widget.onTagTap;
    if (onTagTap != null) {
      onTagTap(tagId, tagName);
      return;
    }
    if (scope != null) {
      scope.searchRequest.value = SearchRequest(
        label: tagName,
        tagId: tagId.isEmpty ? null : tagId,
      );
      GoRouter.maybeOf(context)?.goNamed(AppDestination.search.routeName);
    }
  }

  List<LumaKeyValueEntry> _buildEntries(MediaItem item) {
    final semantic = formatSemanticResolution(item.resolution);
    final resolutionText = item.resolution.isEmpty
        ? ''
        : (semantic.isNotEmpty && semantic != item.resolution
              ? '$semantic · ${item.resolution}'
              : item.resolution);
    final sourceLabel = item.sourceName.isNotEmpty
        ? item.sourceName
        : item.sourceId;
    return [
      LumaKeyValueEntry(
        icon: Icons.calendar_today_outlined,
        label: '添加时间',
        value: formatMediaDate(item.addedAt),
      ),
      if (resolutionText.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.aspect_ratio_rounded,
          label: '尺寸',
          value: resolutionText,
        ),
      if (item.format.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.image_outlined,
          label: '格式',
          value: item.format,
        ),
      if (item.fileSize.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.data_usage_rounded,
          label: '文件大小',
          value: item.fileSize,
        ),
      if (item.filename.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.insert_drive_file_outlined,
          label: '文件名',
          value: item.filename,
        ),
      if (item.directory.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.folder_outlined,
          label: '路径',
          value: item.directory,
        ),
      if (sourceLabel.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.storage_rounded,
          label: '媒体源',
          value: sourceLabel,
        ),
    ];
  }

  Widget _buildContent(BuildContext context, MediaItem item) {
    final surfaces = context.lumaSurfaces;
    final theme = Theme.of(context);
    final hasMedia = _media != null;
    final entries = _buildEntries(item);

    return Column(
      key: const ValueKey('image-info-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: LumaSpacing.xs,
          runSpacing: LumaSpacing.xs,
          children: [
            LumaButton(
              label: item.isFavorite ? '已收藏' : '收藏',
              icon: item.isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              variant: item.isFavorite
                  ? LumaButtonVariant.primary
                  : LumaButtonVariant.secondary,
              size: LumaButtonSize.small,
              loading: _togglingFavorite,
              onPressed: hasMedia && !_busy
                  ? () => _toggleFavorite(item)
                  : null,
            ),
            LumaButton(
              label: item.note.isEmpty ? '添加笔记' : '编辑笔记',
              icon: Icons.edit_outlined,
              variant: LumaButtonVariant.secondary,
              size: LumaButtonSize.small,
              loading: _savingNote,
              onPressed: hasMedia && !_busy ? () => _editNote(item) : null,
            ),
            LumaButton(
              label: '删除',
              icon: Icons.delete_outline_rounded,
              variant: LumaButtonVariant.destructive,
              size: LumaButtonSize.small,
              loading: _deleting,
              onPressed: hasMedia && !_busy ? () => _deleteItem(item) : null,
            ),
          ],
        ),
        if (_actionError != null) ...[
          const SizedBox(height: LumaSpacing.sm),
          LumaBanner(
            tone: LumaBannerTone.error,
            title: _actionError!,
          ),
        ],
        if (item.note.isNotEmpty) ...[
          const SizedBox(height: LumaSpacing.md),
          Text(
            '笔记',
            style: theme.textTheme.labelMedium?.copyWith(color: surfaces.muted),
          ),
          const SizedBox(height: LumaSpacing.xs),
          LumaSurface(
            radius: LumaRadii.large,
            onTap: hasMedia && !_busy ? () => _editNote(item) : null,
            semanticsLabel: '编辑笔记',
            child: Text(
              item.note,
              style: theme.textTheme.bodyMedium?.copyWith(color: surfaces.ink),
            ),
          ),
        ],
        if (item.tags.isNotEmpty) ...[
          const SizedBox(height: LumaSpacing.md),
          Text(
            '标签',
            style: theme.textTheme.labelMedium?.copyWith(color: surfaces.muted),
          ),
          const SizedBox(height: LumaSpacing.xs),
          Wrap(
            spacing: LumaSpacing.xs,
            runSpacing: LumaSpacing.xxs,
            children: [
              for (final tag in item.tags)
                LumaPill(
                  label: tag,
                  elevated: true,
                  onTap: () => _handleTagTap(tag),
                ),
            ],
          ),
        ],
        if (entries.isNotEmpty) ...[
          const SizedBox(height: LumaSpacing.md),
          LumaKeyValueList(
            title: '详细信息',
            entries: entries,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = _media;
    if (media == null) {
      return _buildContent(context, widget.initialItem);
    }
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) => _buildContent(context, _currentItem()),
    );
  }
}
