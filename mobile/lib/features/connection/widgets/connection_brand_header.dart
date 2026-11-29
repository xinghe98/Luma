// 连接页品牌头部：画布直落 + 56dp 横版 Logo + 左对齐标题与柔和副文案。
// 不读取或修改连接状态，只负责视觉呈现。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/branding/brand_mark.dart';

/// 展示连接流程的品牌入口，不处理表单、焦点或网络请求。
class ConnectionBrandHeader extends StatelessWidget {
  /// 创建连接页品牌头部；[padding] 可由外层容器微调水平对齐。
  const ConnectionBrandHeader({
    super.key,
    this.padding = const EdgeInsets.symmetric(horizontal: LumaSpacing.xxs),
  });

  /// 头部外边距，默认提供轻度光学内缩以与下方表单卡对齐。
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandMark(variant: BrandMarkVariant.horizontal, height: 56),
          const SizedBox(height: LumaSpacing.md),
          Text(
            '连接你的轻影服务器',
            textAlign: TextAlign.left,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: surfaces.ink,
            ),
          ),
          const SizedBox(height: LumaSpacing.xs),
          Text(
            '在可信的家庭网络中，连接并浏览自己的影像。',
            style: theme.textTheme.bodyMedium?.copyWith(color: surfaces.muted),
          ),
        ],
      ),
    );
  }
}
