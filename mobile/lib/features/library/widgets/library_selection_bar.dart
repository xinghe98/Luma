// 照片批量选择悬浮操作栏：展示已选计数、删除进度、全选已加载、取消与失败提示。
// 组件仅负责呈现与回调，选择状态和删除批次流程由 LibraryPage 持有。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';

/// 底部悬浮圆角批量操作栏；宽屏限宽居中，[deleting] 时切换为进度提示与停止按钮。
class LibrarySelectionBar extends StatelessWidget {
  const LibrarySelectionBar({
    super.key,
    required this.selectedCount,
    required this.deleting,
    required this.deleteTotal,
    required this.deleteDone,
    required this.onSelectAll,
    required this.onDelete,
    required this.onCancelOrStop,
    this.error,
  });

  final int selectedCount;

  /// 是否正在执行批量删除；为 true 时隐藏计数改用进度，操作区只保留停止。
  final bool deleting;

  /// 本批次确认删除的总数；仅在 [deleting] 时使用。
  final int deleteTotal;

  /// 本批次已完成请求的条数（含失败）；仅在 [deleting] 时使用。
  final int deleteDone;

  /// 全选当前已加载项。
  final VoidCallback onSelectAll;

  /// 触发删除已选照片。
  final VoidCallback onDelete;

  /// 普通态退出选择；删除中语义为「停止剩余批次」（当前请求完成即止）。
  final VoidCallback onCancelOrStop;

  /// 最近一次批次的失败或提示信息；删除中不展示。
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final textTheme = theme.textTheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LumaLayout.pagePaddingH,
          LumaSpacing.xs,
          LumaLayout.pagePaddingH,
          LumaSpacing.sm,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: LumaSurface(
              key: const ValueKey('library-selection-bar'),
              raised: true,
              radius: LumaRadii.large,
              elevation: LumaElevationLevel.float,
              padding: const EdgeInsets.symmetric(
                horizontal: LumaSpacing.md,
                vertical: LumaSpacing.xxs,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: LumaSpacing.sm,
                    runSpacing: LumaSpacing.xxs,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (deleting) ...[
                            SizedBox(
                              width: LumaIconSize.status,
                              height: LumaIconSize.status,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: surfaces.accent,
                              ),
                            ),
                            const SizedBox(width: LumaSpacing.xs),
                          ],
                          Text(
                            deleting
                                ? '删除中 $deleteDone/$deleteTotal'
                                : '已选 $selectedCount 项',
                            style: textTheme.titleSmall?.copyWith(
                              color: surfaces.ink,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: LumaSpacing.xs,
                        runSpacing: LumaSpacing.xxs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (!deleting) ...[
                            LumaButton(
                              label: '全选已加载',
                              icon: Icons.select_all_rounded,
                              variant: LumaButtonVariant.ghost,
                              size: LumaButtonSize.small,
                              onPressed: onSelectAll,
                            ),
                            LumaButton(
                              label: '删除($selectedCount)',
                              icon: Icons.delete_outline_rounded,
                              variant: LumaButtonVariant.destructive,
                              size: LumaButtonSize.small,
                              onPressed: selectedCount == 0 ? null : onDelete,
                            ),
                          ],
                          LumaButton(
                            label: deleting ? '停止剩余' : '取消',
                            icon: deleting
                                ? Icons.stop_rounded
                                : Icons.close_rounded,
                            variant: deleting
                                ? LumaButtonVariant.secondary
                                : LumaButtonVariant.ghost,
                            size: LumaButtonSize.small,
                            onPressed: onCancelOrStop,
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (!deleting && error != null) ...[
                    const SizedBox(height: LumaSpacing.xxs),
                    Text(
                      error!,
                      style: textTheme.bodySmall?.copyWith(color: scheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
