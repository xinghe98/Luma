// 内网 OTA 更新弹层：复用轻影 showLumaSheet 原语，窄屏呈现底部抽屉、宽屏与 TV 呈现居中弹窗。
// 承载版本说明、流式下载进度条、未知来源授权引导与失败重试，并支持遥控器方向键与 Escape 退出。
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../details/widgets/tv_scrollable_detail_region.dart';
import '../update_controller.dart';

/// 更新弹层稳定测试标识，供手机、桌面与 TV widget 测试定位交互控件。
abstract final class LumaUpdateDialogKeys {
  static const sheetBody = ValueKey('luma-update-sheet-body');
  static const downloadButton = ValueKey('luma-update-download-btn');
  static const cancelButton = ValueKey('luma-update-cancel-btn');
  static const dismissButton = ValueKey('luma-update-dismiss-btn');
  static const permissionButton = ValueKey('luma-update-permission-btn');
  static const progressBar = ValueKey('luma-update-progress-bar');
}

/// 若控制器当前需要展示更新弹层且尚未打开，则弹出统一更新弹层。
///
/// 通过 [UpdateController.claimSheetPresentation] 防止宿主与设置页重复弹出；
/// 弹层关闭时自动同步状态并释放展示权。
Future<void> presentLumaUpdateSheetIfNeeded(
  BuildContext context,
  UpdateController controller,
) async {
  if (!controller.state.dialogVisible || controller.state.available == null) {
    return;
  }
  if (!controller.claimSheetPresentation()) return;

  final isTelevision =
      AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
  try {
    await showLumaSheet<void>(
      context,
      desktopMaxWidth: isTelevision ? 560 : 500,
      television: isTelevision,
      showCloseButton: false,
      builder: (sheetContext) => _LumaUpdateSheetBody(
        controller: controller,
        isTelevision: isTelevision,
        onRequestClose: () => Navigator.of(sheetContext).maybePop(),
      ),
    );
  } finally {
    controller.releaseSheetPresentation();
    if (controller.state.dialogVisible) {
      controller.dismissDialog();
    }
  }
}

class _LumaUpdateSheetBody extends StatefulWidget {
  const _LumaUpdateSheetBody({
    required this.controller,
    required this.isTelevision,
    required this.onRequestClose,
  });

  final UpdateController controller;
  final bool isTelevision;
  final VoidCallback onRequestClose;

  @override
  State<_LumaUpdateSheetBody> createState() => _LumaUpdateSheetBodyState();
}

class _LumaUpdateSheetBodyState extends State<_LumaUpdateSheetBody> {
  bool _popScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted || _popScheduled) return;
    final route = ModalRoute.of(context);
    // 仅当本弹层路由仍处于栈顶（未被 Escape/返回键/遮罩先一步 pop）时才由状态驱动关闭，
    // 防止在退场动画期间重复 pop 误关底层页面。
    if (!widget.controller.state.dialogVisible &&
        route != null &&
        route.isCurrent) {
      _popScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final currentRoute = ModalRoute.of(context);
        if (currentRoute != null && currentRoute.isCurrent) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  Widget _buildButton({
    required Key key,
    required String label,
    required LumaButtonVariant variant,
    required VoidCallback onPressed,
    bool autofocus = false,
  }) {
    final button = LumaButton(
      key: key,
      label: label,
      variant: variant,
      size: widget.isTelevision ? LumaButtonSize.large : LumaButtonSize.medium,
      autofocus: autofocus,
      focusBorderWidth: widget.isTelevision ? LumaTvLayout.focusStroke : 2,
      onPressed: onPressed,
    );
    if (!widget.isTelevision) return button;
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: LumaTvLayout.controlMinHeight,
      ),
      child: button,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final state = widget.controller.state;
        final release = state.available;
        if (release == null) return const SizedBox.shrink();

        final subtitleParts = <String>[
          '构建 #${release.versionCode}',
          if (release.sizeBytes > 0) _formatSizeMb(release.sizeBytes),
          release.platform.displayName,
        ];
        final noteText = release.note.trim().isEmpty
            ? '常规优化与问题修复'
            : release.note.trim();

        final noteContent = Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 168),
          padding: const EdgeInsets.all(LumaSpacing.md),
          decoration: BoxDecoration(
            color: surfaces.sunken,
            borderRadius: BorderRadius.circular(LumaRadii.medium),
            border: Border.all(
              color: surfaces.hairline,
              width: LumaStroke.hairline,
            ),
          ),
          child: widget.isTelevision
              ? TvScrollableDetailRegion(
                  child: Text(
                    noteText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: surfaces.ink,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Text(
                    noteText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: surfaces.ink,
                    ),
                  ),
                ),
        );

        return PopScope(
          canPop: !state.isDownloading,
          child: Column(
            key: LumaUpdateDialogKeys.sheetBody,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: surfaces.accentTint,
                      borderRadius: BorderRadius.circular(LumaRadii.medium),
                    ),
                    child: Icon(
                      Icons.system_update_rounded,
                      color: surfaces.accentText,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: LumaSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '发现新版本 v${release.versionName}',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: surfaces.ink,
                          ),
                        ),
                        const SizedBox(height: LumaSpacing.xxs),
                        Text(
                          subtitleParts.join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: surfaces.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LumaSpacing.md),
              noteContent,
              if (state.isDownloading) ...[
                const SizedBox(height: LumaSpacing.md),
                _DownloadProgressSection(
                  downloadedBytes: state.downloadedBytes,
                  totalBytes: state.totalBytes,
                ),
              ] else if (state.needsInstallPermission) ...[
                const SizedBox(height: LumaSpacing.md),
                const LumaBanner(
                  tone: LumaBannerTone.info,
                  title: '需要开启未知应用安装权限',
                  message: '请在系统设置中允许轻影安装应用，返回后将自动继续安装。',
                ),
              ] else if (state.errorReason != null) ...[
                const SizedBox(height: LumaSpacing.md),
                LumaBanner(
                  tone: LumaBannerTone.error,
                  title: '更新未完成',
                  message: state.errorReason!.userMessage,
                ),
              ] else if (widget.controller.exitsAppAfterInstallLaunch) ...[
                const SizedBox(height: LumaSpacing.sm),
                Text(
                  '下载校验完成后将启动安装程序并自动退出当前窗口。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.muted,
                  ),
                ),
              ],
              const SizedBox(height: LumaSpacing.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: LumaSpacing.xs,
                runSpacing: LumaSpacing.xs,
                children: [
                  if (state.isDownloading)
                    _buildButton(
                      key: LumaUpdateDialogKeys.cancelButton,
                      label: '取消下载',
                      variant: LumaButtonVariant.destructive,
                      autofocus: widget.isTelevision,
                      onPressed: () =>
                          unawaited(widget.controller.cancelDownload()),
                    )
                  else ...[
                    _buildButton(
                      key: LumaUpdateDialogKeys.dismissButton,
                      label: state.errorReason != null ? '关闭' : '稍后再说',
                      variant: LumaButtonVariant.ghost,
                      onPressed: widget.onRequestClose,
                    ),
                    if (state.needsInstallPermission)
                      _buildButton(
                        key: LumaUpdateDialogKeys.permissionButton,
                        label: '前往授权',
                        variant: LumaButtonVariant.primary,
                        autofocus: widget.isTelevision,
                        onPressed: () => unawaited(
                          widget.controller.openUnknownSourcesSettings(),
                        ),
                      )
                    else
                      _buildButton(
                        key: LumaUpdateDialogKeys.downloadButton,
                        label: state.errorReason != null ? '重试' : '立即更新',
                        variant: LumaButtonVariant.primary,
                        autofocus: widget.isTelevision,
                        onPressed: () =>
                            unawaited(widget.controller.startDownload()),
                      ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DownloadProgressSection extends StatelessWidget {
  const _DownloadProgressSection({
    required this.downloadedBytes,
    required this.totalBytes,
  });

  final int downloadedBytes;
  final int totalBytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final hasTotal = totalBytes > 0;
    final fraction = hasTotal
        ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
        : null;
    final percent = hasTotal
        ? ((downloadedBytes.clamp(0, totalBytes) * 100) ~/ totalBytes).clamp(
            0,
            100,
          )
        : null;
    final statusText = hasTotal
        ? '正在下载 ${_formatMbNumber(downloadedBytes)} / ${_formatMbNumber(totalBytes)} MB ($percent%)'
        : downloadedBytes > 0
        ? '正在下载 ${_formatSizeMb(downloadedBytes)}'
        : '正在连接内网更新服务…';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(LumaRadii.pill),
          child: LinearProgressIndicator(
            key: LumaUpdateDialogKeys.progressBar,
            value: fraction,
            minHeight: 6,
            color: surfaces.accent,
            backgroundColor: surfaces.sunken,
          ),
        ),
        const SizedBox(height: LumaSpacing.xs),
        Text(
          statusText,
          style: theme.textTheme.labelMedium?.copyWith(
            color: surfaces.muted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

String _formatMbNumber(int bytes) {
  final safe = bytes < 0 ? 0 : bytes;
  return (safe / (1024 * 1024)).toStringAsFixed(1);
}

String _formatSizeMb(int bytes) => '${_formatMbNumber(bytes)} MB';
