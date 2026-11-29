// 搜索筛选区：普通端分两行呈现凹槽范围分段与限长横向标签条（超出 12 个收纳至统一弹层）；
// TV 端保持单行可遥控胶囊与按需展开的标签菜单，避免海量标签挤占结果区焦点路径。
// 与 LumaSegmented、LumaPill、LumaMenuButton、showLumaSheet 协作，不持有业务筛选状态。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_tag.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/ui/luma_ui.dart';
import '../search_controller.dart';

/// 搜索范围与标签筛选组件，按设备形态切换普通两行筛选与 TV 单行遥控筛选。
class SearchFilters extends StatelessWidget {
  /// 创建搜索筛选区；未传 [scope] 与 [onScope] 时自动兼容既有 [type] / [onType] 契约。
  const SearchFilters({
    super.key,
    required this.type,
    required this.tagId,
    required this.tags,
    required this.onType,
    required this.onTag,
    this.scope,
    this.onScope,
    this.isTagSuppressingCatalog = false,
    this.television = false,
  });

  /// 普通端单行横向直接展示的标签数量上限，超出部分由「全部标签」弹层承载。
  static const int inlineTagLimit = 12;

  final MediaType? type;
  final String? tagId;
  final List<Tag> tags;
  final ValueChanged<MediaType?> onType;
  final void Function(String id, String name) onTag;

  /// 普通端当前激活的搜索范围；为空时由 [type] 推导。
  final SearchScope? scope;

  /// 普通端切换搜索范围回调；为空时回落至 [onType]。
  final ValueChanged<SearchScope>? onScope;

  /// 标签生效且范围覆盖影视时为 true，在筛选栏下方展示克制提示文案。
  final bool isTagSuppressingCatalog;

  /// TV 将类型保留为单行胶囊，并将全部标签收纳到可遥控浮起菜单。
  final bool television;

  SearchScope get _resolvedScope =>
      scope ??
      switch (type) {
        MediaType.video => SearchScope.video,
        MediaType.image => SearchScope.photo,
        null => SearchScope.all,
      };

  void _handleScopeChange(SearchScope next) {
    final callback = onScope;
    if (callback != null) {
      callback(next);
      return;
    }
    onType(switch (next) {
      SearchScope.video => MediaType.video,
      SearchScope.photo => MediaType.image,
      SearchScope.all || SearchScope.catalog => null,
    });
  }

  /// 计算普通端行内展示的最多 12 个标签；若当前选中标签在 12 之后，置首确保可见与可取消。
  List<Tag> _visibleInlineTags() {
    if (tags.length <= inlineTagLimit) return tags;
    final leading = tags.take(inlineTagLimit).toList(growable: false);
    if (tagId == null || leading.any((tag) => tag.id == tagId)) {
      return leading;
    }
    final selected = tags.where((tag) => tag.id == tagId).firstOrNull;
    if (selected == null) return leading;
    return [selected, ...tags.where((tag) => tag.id != tagId).take(inlineTagLimit - 1)];
  }

  Future<void> _openAllTagsSheet(BuildContext context) async {
    await showLumaSheet<void>(
      context,
      title: '全部标签',
      subtitle: '标签仅筛选视频与照片',
      builder: (sheetContext) => Wrap(
        spacing: LumaSpacing.xs,
        runSpacing: LumaSpacing.xxs,
        children: [
          for (final tag in tags)
            LumaPill(
              label: tag.name,
              selected: tag.id == tagId,
              onTap: () {
                Navigator.of(sheetContext).pop();
                onTag(tag.id, tag.name);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (television) {
      return _buildTelevisionBar();
    }
    final surfaces = context.lumaSurfaces;
    final inlineTags = _visibleInlineTags();
    final hasOverflowTags = tags.length > inlineTagLimit;

    return Padding(
      padding: const EdgeInsets.only(top: LumaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final scaledLabel = MediaQuery.textScalerOf(context).scale(12);
              final expandSegmented =
                  constraints.maxWidth < LumaLayout.actionWidthBreakpoint &&
                  scaledLabel <= 16;
              return LumaSegmented<SearchScope>(
                key: const ValueKey('search-scope-segmented'),
                value: _resolvedScope,
                expanded: expandSegmented,
                onChanged: _handleScopeChange,
                options: const [
                  LumaSegmentOption(value: SearchScope.all, label: '全部'),
                  LumaSegmentOption(value: SearchScope.catalog, label: '影视'),
                  LumaSegmentOption(value: SearchScope.video, label: '视频'),
                  LumaSegmentOption(value: SearchScope.photo, label: '照片'),
                ],
              );
            },
          ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: LumaSpacing.xs),
            SingleChildScrollView(
              key: const ValueKey('search-tag-strip'),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var index = 0; index < inlineTags.length; index++) ...[
                    if (index > 0) const SizedBox(width: LumaSpacing.xs),
                    LumaPill(
                      label: inlineTags[index].name,
                      selected: tagId == inlineTags[index].id,
                      onTap: () =>
                          onTag(inlineTags[index].id, inlineTags[index].name),
                    ),
                  ],
                  if (hasOverflowTags) ...[
                    const SizedBox(width: LumaSpacing.xs),
                    LumaPill(
                      key: const ValueKey('search-all-tags-button'),
                      label: '全部标签',
                      trailingIcon: Icons.chevron_right_rounded,
                      elevated: true,
                      onTap: () => _openAllTagsSheet(context),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (isTagSuppressingCatalog)
            Padding(
              padding: const EdgeInsets.only(top: LumaSpacing.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: surfaces.muted,
                  ),
                  const SizedBox(width: LumaSpacing.xxs + 2),
                  Flexible(
                    child: Text(
                      '标签仅筛选视频与照片',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: surfaces.muted),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTelevisionBar() {
    final selectedTag = tags.where((tag) => tag.id == tagId).firstOrNull;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final option in <(MediaType?, String)>[
            (null, '全部'),
            (MediaType.video, '视频'),
            (MediaType.image, '照片'),
          ]) ...[
            LumaPill(
              label: option.$2,
              selected: type == option.$1,
              focusBorderWidth: LumaTvLayout.focusStroke,
              onTap: () => onType(option.$1),
            ),
            const SizedBox(width: 12),
          ],
          LumaMenuButton<String>(
            tooltip: '选择标签',
            television: true,
            enabled: tags.isNotEmpty,
            onSelected: (id) {
              final tag = tags.firstWhere((item) => item.id == id);
              onTag(tag.id, tag.name);
            },
            items: [
              for (final tag in tags)
                LumaMenuItem<String>(
                  value: tag.id,
                  label: tag.name,
                  selected: tag.id == tagId,
                ),
            ],
            builder: (context, openMenu) => Tooltip(
              message: '选择标签',
              excludeFromSemantics: true,
              child: LumaPill(
                label: selectedTag?.name ?? '标签',
                icon: Icons.label_outline_rounded,
                trailingIcon: Icons.arrow_drop_down_rounded,
                selected: selectedTag != null,
                enabled: tags.isNotEmpty,
                focusBorderWidth: LumaTvLayout.focusStroke,
                onTap: tags.isNotEmpty ? openMenu : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
