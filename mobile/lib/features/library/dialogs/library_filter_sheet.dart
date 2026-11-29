// 媒体库筛选弹层：窄屏使用底部抽屉、宽屏与 TV 使用居中圆角弹窗，
// 统一由 showLumaSheet、LumaPill、LumaTile 与 LumaButton 呈现并返回更新后的筛选条件。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/ui/luma_ui.dart';
import '../library_controller.dart';

/// 打开媒体库筛选弹层并返回用户确认后的 [LibraryFilters]；取消或关闭返回 null。
Future<LibraryFilters?> showLibraryFilterSheet(
  BuildContext context,
  LibraryFilters initial, {
  required bool showWatchStatus,
}) {
  var status = showWatchStatus ? initial.status : null;
  var favoritesOnly = initial.favoritesOnly;

  return showLumaSheet<LibraryFilters>(
    context,
    title: '筛选媒体',
    desktopMaxWidth: 480,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) {
        final surfaces = context.lumaSurfaces;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showWatchStatus) ...[
              Text(
                '观看状态',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: surfaces.muted),
              ),
              const SizedBox(height: LumaSpacing.xs),
              Wrap(
                spacing: LumaSpacing.xs,
                runSpacing: LumaSpacing.xxs,
                children: [
                  _StatusPill(
                    label: '不限',
                    value: null,
                    selected: status,
                    onSelect: (value) => setSheetState(() => status = value),
                  ),
                  _StatusPill(
                    label: '未观看',
                    value: WatchStatus.unwatched,
                    selected: status,
                    onSelect: (value) => setSheetState(() => status = value),
                  ),
                  _StatusPill(
                    label: '观看中',
                    value: WatchStatus.watching,
                    selected: status,
                    onSelect: (value) => setSheetState(() => status = value),
                  ),
                  _StatusPill(
                    label: '已观看',
                    value: WatchStatus.watched,
                    selected: status,
                    onSelect: (value) => setSheetState(() => status = value),
                  ),
                ],
              ),
              const SizedBox(height: LumaSpacing.md),
            ],
            LumaGroup(
              children: [
                LumaTile(
                  icon: Icons.favorite_rounded,
                  iconAccent: favoritesOnly,
                  title: '仅显示收藏',
                  onTap: () =>
                      setSheetState(() => favoritesOnly = !favoritesOnly),
                  trailing: LumaSwitch(
                    value: favoritesOnly,
                    semanticsLabel: '仅显示收藏',
                    onChanged: (value) =>
                        setSheetState(() => favoritesOnly = value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: LumaSpacing.lg),
            Row(
              children: [
                LumaButton(
                  label: '重置',
                  variant: LumaButtonVariant.ghost,
                  onPressed: () => setSheetState(() {
                    status = null;
                    favoritesOnly = false;
                  }),
                ),
                const SizedBox(width: LumaSpacing.sm),
                Expanded(
                  child: LumaButton(
                    label: '应用筛选',
                    variant: LumaButtonVariant.primary,
                    adaptiveWidth: true,
                    adaptiveMaxWidth: LumaLayout.shortActionMaxWidth,
                    adaptiveAlignment: Alignment.centerRight,
                    onPressed: () => Navigator.pop(
                      sheetContext,
                      LibraryFilters(
                        status: status,
                        favoritesOnly: favoritesOnly,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.value,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final WatchStatus? value;
  final WatchStatus? selected;
  final ValueChanged<WatchStatus?> onSelect;

  @override
  Widget build(BuildContext context) => LumaPill(
    label: label,
    selected: selected == value,
    onTap: () => onSelect(value),
  );
}
