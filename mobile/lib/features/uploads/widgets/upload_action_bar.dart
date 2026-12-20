// 上传页底部悬浮操作栏：以浮起圆角 LumaSurface 承载主次操作按钮，
// 按队列状态切换选择、继续添加、开始上传、上传中、重试失败与完成动作。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/layout/adaptive_action_width.dart';
import '../../../shared/ui/luma_ui.dart';
import '../image_upload_controller.dart';

/// 悬浮在安全区之上的上传操作栏；宽屏限宽居中，窄屏或大字号自动纵向重排。
class UploadActionBar extends StatelessWidget {
  const UploadActionBar({
    super.key,
    required this.controller,
    required this.onPick,
    required this.onStart,
    required this.onRetry,
    required this.onDone,
    this.canPick = true,
  });

  /// 媒体源未就绪/为空时置 false，选图按钮禁用（无目录不开 picker）。
  final bool canPick;

  final ImageUploadController controller;
  final VoidCallback onPick;
  final VoidCallback onStart;
  final VoidCallback onRetry;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final uploading = controller.uploading;
    final hasItems = controller.selectedCount > 0;
    final hasPending = controller.hasPendingItems;
    final pendingCount = controller.queue
        .where((entry) => entry.status == ImageUploadStatus.pending)
        .length;
    final hasRetryable = controller.hasRetryableFailure;
    final hasSuccess = controller.hasSuccessfulUpload;
    final invalidated = controller.sessionInvalidated;

    final bool showSecondary;
    final Widget primary;
    if (invalidated) {
      showSecondary = false;
      primary = const LumaButton(
        label: '会话已切换',
        icon: Icons.lock_outline_rounded,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        expand: true,
        onPressed: null,
      );
    } else if (uploading) {
      showSecondary = hasItems;
      primary = const LumaButton(
        label: '上传中...',
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        loading: true,
        expand: true,
        onPressed: null,
      );
    } else if (hasRetryable && !hasPending) {
      showSecondary = hasItems;
      primary = LumaButton(
        label: '重试失败',
        icon: Icons.refresh_rounded,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        expand: true,
        onPressed: onRetry,
      );
    } else if (hasPending) {
      showSecondary = hasItems;
      primary = LumaButton(
        label: '开始上传（$pendingCount）',
        icon: Icons.cloud_upload_outlined,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        expand: true,
        onPressed: controller.selectedSourceId == null ? null : onStart,
      );
    } else if (hasSuccess) {
      showSecondary = hasItems;
      primary = LumaButton(
        label: '完成',
        icon: Icons.check_rounded,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        expand: true,
        onPressed: onDone,
      );
    } else {
      showSecondary = false;
      primary = LumaButton(
        label: '选择图片',
        icon: Icons.add_photo_alternate_outlined,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        expand: true,
        onPressed: canPick ? onPick : null,
      );
    }

    final secondary = showSecondary
        ? LumaButton(
            label: '继续添加',
            icon: Icons.add_rounded,
            variant: LumaButtonVariant.secondary,
            size: LumaButtonSize.medium,
            onPressed: canPick && !uploading ? onPick : null,
          )
        : null;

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
            constraints: BoxConstraints(maxWidth: showSecondary ? 420 : 280),
            child: LumaSurface(
              key: const ValueKey('upload-action-bar'),
              raised: true,
              elevation: LumaElevationLevel.float,
              radius: LumaRadii.large,
              padding: const EdgeInsets.symmetric(
                horizontal: LumaSpacing.sm,
                vertical: LumaSpacing.xxs,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (secondary == null) {
                    return AdaptiveActionWidth(
                      maxWidth: LumaLayout.actionMaxWidth,
                      child: primary,
                    );
                  }
                  final scaledFont = MediaQuery.textScalerOf(context).scale(14);
                  // 窄屏或大字号下纵向重排，保证主次按钮文案完整不溢出。
                  final stackVertically =
                      constraints.maxWidth < 310 || scaledFont > 20;
                  if (stackVertically) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        primary,
                        const SizedBox(height: LumaSpacing.xs),
                        LumaButton(
                          label: '继续添加',
                          icon: Icons.add_rounded,
                          variant: LumaButtonVariant.secondary,
                          size: LumaButtonSize.medium,
                          expand: true,
                          onPressed: canPick && !uploading ? onPick : null,
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      secondary,
                      const SizedBox(width: LumaSpacing.sm),
                      Expanded(child: primary),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
