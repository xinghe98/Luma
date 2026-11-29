// 轻影分组列表、标准列表项与去 Material 化胶囊开关原语。
// 协同 LumaSurface、LumaIconWell 与 LumaFocusableSurface 取代 Card/ListTile/Switch。
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../interaction/luma_focusable_surface.dart';
import 'luma_surface.dart';

/// 将相邻的列表项组织进唯一一层 [LumaSurface] 内，并以极细缩进线分隔。
///
/// 自动为首尾子项注入对应圆角槽位，保证键盘聚焦或鼠标悬停时轮廓与整组圆角贴合。
class LumaGroup extends StatelessWidget {
  /// 创建分组列表容器。
  const LumaGroup({
    super.key,
    this.title,
    this.footer,
    required this.children,
    this.dividerIndent = 68,
    this.dividerEndIndent = 0,
    this.radius = LumaRadii.card,
    this.elevation = LumaElevationLevel.card,
  });

  /// 可选分组上方 muted 标题。
  final String? title;

  /// 可选分组下方 muted 说明文案。
  final String? footer;

  /// 组内列表项；空列表时不渲染空白卡片。
  final List<Widget> children;

  /// 项间 1px 细线的起始缩进，默认 68dp（16 边距 + 38 图标井 + 14 间距）。
  final double dividerIndent;

  /// 项间细线的末尾缩进，默认 0dp 延伸至右缘。
  final double dividerEndIndent;

  /// 外层表面圆角，默认 [LumaRadii.card]。
  final double radius;

  /// 外层表面阴影层级，默认 [LumaElevationLevel.card]。
  final LumaElevationLevel elevation;

  BorderRadius _slotRadiusFor(int index, int total) {
    if (total <= 1) return BorderRadius.circular(radius);
    if (index == 0) {
      return BorderRadius.vertical(top: Radius.circular(radius));
    }
    if (index == total - 1) {
      return BorderRadius.vertical(bottom: Radius.circular(radius));
    }
    return BorderRadius.zero;
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;

    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(
        _LumaGroupSlotScope(
          borderRadius: _slotRadiusFor(i, children.length),
          child: children[i],
        ),
      );
      if (i < children.length - 1) {
        rows.add(
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: dividerIndent,
              end: dividerEndIndent,
            ),
            child: SizedBox(
              height: LumaStroke.hairline,
              width: double.infinity,
              child: ColoredBox(color: surfaces.hairline),
            ),
          ),
        );
      }
    }

    final card = LumaSurface(
      radius: radius,
      padding: EdgeInsets.zero,
      elevation: elevation,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );

    if ((title == null || title!.isEmpty) &&
        (footer == null || footer!.isEmpty)) {
      return card;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null && title!.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: LumaSpacing.md,
              end: LumaSpacing.md,
              bottom: LumaSpacing.xs,
            ),
            child: Text(
              title!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: surfaces.muted,
              ),
            ),
          ),
        card,
        if (footer != null && footer!.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: LumaSpacing.md,
              end: LumaSpacing.md,
              top: LumaSpacing.xs,
            ),
            child: Text(
              footer!,
              style: theme.textTheme.bodySmall?.copyWith(color: surfaces.muted),
            ),
          ),
      ],
    );
  }
}

/// 轻影标准列表行，替代 `ListTile` / `SwitchListTile`。
///
/// 最小高度 56dp、内边距 16×12dp、无水波纹；传入 [icon] 时自动包装为
/// [LumaIconWell] 并与 [LumaGroup] 默认 68dp 缩进线对齐。
class LumaTile extends StatelessWidget {
  /// 创建标准列表行。
  const LumaTile({
    super.key,
    this.icon,
    this.iconColor,
    this.iconAccent = false,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailingValue,
    this.trailing,
    this.showChevron = false,
    this.destructive = false,
    this.enabled = true,
    this.onTap,
    this.onLongPress,
    this.focusBorderWidth = 2,
    this.focusNode,
    this.autofocus = false,
    this.focusId,
    this.semanticsKey,
    this.semanticsLabel,
    this.borderRadius,
  });

  /// 图标数据；当 [leading] 为空时自动包装为 [LumaIconWell]。
  final IconData? icon;

  /// 自定义图标色；[destructive] 为 true 且未显式指定时自动采用错误色。
  final Color? iconColor;

  /// 图标井是否使用主题琥珀强调色方案。
  final bool iconAccent;

  /// 自定义左侧前导组件；提供时优先于 [icon]。
  final Widget? leading;

  /// 主标题文本。
  final String title;

  /// 可选说明副标题，以 `muted` 色安全换行显示。
  final String? subtitle;

  /// 右侧只读状态值文本（`muted` 色），窄屏自动限宽省略避免挤压标题。
  final String? trailingValue;

  /// 右侧自定义控件（如 [LumaSwitch] 或徽章）。
  final Widget? trailing;

  /// 是否在最右侧展示导航右箭头。
  final bool showChevron;

  /// 是否标记为破坏性操作（标题与默认图标切至 `colorScheme.error`）。
  final bool destructive;

  /// 是否启用交互；禁用时降不透明度并屏蔽点击与键盘激活。
  final bool enabled;

  /// 点击或键盘激活回调。
  final VoidCallback? onTap;

  /// 长按回调，仅在启用且 [onTap] 非空时生效。
  final VoidCallback? onLongPress;

  /// 键盘焦点描边宽度，默认 2dp，TV 端可传入 [LumaTvLayout.focusStroke]。
  final double focusBorderWidth;

  /// 可选外部焦点节点。
  final FocusNode? focusNode;

  /// 是否在挂载时自动请求焦点。
  final bool autofocus;

  /// TV 焦点集合内的稳定标识。
  final String? focusId;

  /// 透传给外层 `Semantics` 节点的定位键。
  final Key? semanticsKey;

  /// 可选显式无障碍语义标签；为空时由子树文本自动合成。
  final String? semanticsLabel;

  /// 显式覆盖交互高亮与焦点圆角；为空时继承 [LumaGroup] 槽位圆角。
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final errorColor = theme.colorScheme.error;

    final resolvedLeading =
        leading ??
        (icon != null
            ? LumaIconWell(
                icon: icon!,
                accent: !destructive && iconAccent,
                color: iconColor ?? (destructive ? errorColor : null),
              )
            : null);

    final titleColor = destructive ? errorColor : surfaces.ink;
    final resolvedRadius =
        borderRadius ??
        _LumaGroupSlotScope.maybeOf(context) ??
        BorderRadius.circular(LumaRadii.medium);

    final hasTrailingValue = trailingValue != null && trailingValue!.isNotEmpty;
    final hasTrailingArea = hasTrailingValue || trailing != null || showChevron;

    Widget rowContent = LayoutBuilder(
      builder: (context, constraints) {
        final maxValueWidth = constraints.hasBoundedWidth
            ? (constraints.maxWidth * 0.42).clamp(64.0, 260.0)
            : 200.0;

        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: LumaSpacing.md,
              vertical: LumaSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (resolvedLeading != null) ...[
                  resolvedLeading,
                  // 16 边距 + 38 图标井 + 14 间距 = 68dp，精确对齐 LumaGroup 默认缩进线。
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: titleColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: surfaces.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasTrailingArea) ...[
                  const SizedBox(width: LumaSpacing.xs),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasTrailingValue)
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxValueWidth),
                          child: Text(
                            trailingValue!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: surfaces.muted,
                            ),
                          ),
                        ),
                      if (trailing != null) ...[
                        if (hasTrailingValue)
                          const SizedBox(width: LumaSpacing.xs),
                        trailing!,
                      ],
                      if (showChevron) ...[
                        if (hasTrailingValue || trailing != null)
                          const SizedBox(width: LumaSpacing.xxs),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: LumaIconSize.compact,
                          color: surfaces.faint,
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );

    if (enabled && onTap != null) {
      rowContent = LumaFocusableSurface(
        label: semanticsLabel ?? '',
        onActivate: onTap!,
        onLongPress: onLongPress,
        borderRadius: resolvedRadius,
        focusBorderWidth: focusBorderWidth,
        focusNode: focusNode,
        autofocus: autofocus,
        focusId: focusId,
        child: rowContent,
      );
    }

    if (!enabled) {
      rowContent = Opacity(opacity: LumaOpacity.disabled, child: rowContent);
    }

    return Semantics(
      key: semanticsKey,
      container: true,
      enabled: enabled,
      label: (!enabled || onTap == null) ? semanticsLabel : null,
      child: rowContent,
    );
  }
}

/// 去 Material 化胶囊开关：46×28 轨道、150ms 平滑白色圆钮与 48dp 触控区。
///
/// 轨道关闭态使用 `surfaces.sunken`，开启态使用 `surfaces.accent`；提供完整
/// `Semantics(toggled, enabled)` 及键盘 Focus + Enter/Space 切换。
class LumaSwitch extends StatelessWidget {
  /// 创建轻影胶囊开关。
  const LumaSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.semanticsLabel,
    this.focusNode,
    this.autofocus = false,
    this.focusBorderWidth = 2,
  });

  /// 当前开关状态。
  final bool value;

  /// 状态变更回调；为空时视为禁用态。
  final ValueChanged<bool>? onChanged;

  /// 是否允许切换；与 [onChanged] 同时有效时才可交互。
  final bool enabled;

  /// 可选无障碍语义标签。
  final String? semanticsLabel;

  /// 可选外部焦点节点。
  final FocusNode? focusNode;

  /// 是否在挂载时自动请求焦点。
  final bool autofocus;

  /// 键盘焦点描边宽度，默认 2dp，TV 端可传入 [LumaTvLayout.focusStroke]。
  final double focusBorderWidth;

  static const _trackWidth = 46.0;
  static const _trackHeight = 28.0;
  static const _thumbSize = 22.0;
  static const _thumbInset = 3.0;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final isEnabled = enabled && onChanged != null;
    final duration = LumaMotion.forContext(context, LumaMotion.fast);

    // 浅色取 surfaces.raised 暖白；深色沿用浅色暖白圆钮，保证在深灰/琥珀轨道上都清晰。
    final thumbColor = surfaces.isDark
        ? LumaSurfaces.light.raised
        : surfaces.raised;

    final track = Center(
      child: AnimatedContainer(
        duration: duration,
        curve: LumaMotion.standard,
        width: _trackWidth,
        height: _trackHeight,
        padding: const EdgeInsets.all(_thumbInset),
        decoration: BoxDecoration(
          color: value ? surfaces.accent : surfaces.sunken,
          borderRadius: BorderRadius.circular(LumaRadii.pill),
        ),
        child: AnimatedAlign(
          duration: duration,
          curve: LumaMotion.standard,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: SizedBox(
            width: _thumbSize,
            height: _thumbSize,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: thumbColor,
                shape: BoxShape.circle,
                boxShadow: surfaces.isDark
                    ? const []
                    : [
                        BoxShadow(
                          color: LumaColors.warmShadow.withValues(alpha: 0.14),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
              ),
            ),
          ),
        ),
      ),
    );

    Widget control = SizedBox(
      width: LumaLayout.minTapTarget,
      height: LumaLayout.minTapTarget,
      child: isEnabled
          ? LumaFocusableSurface(
              label: semanticsLabel ?? '',
              onActivate: () => onChanged!(!value),
              borderRadius: BorderRadius.circular(LumaRadii.pill),
              focusBorderWidth: focusBorderWidth,
              focusNode: focusNode,
              autofocus: autofocus,
              paintHoverFill: false,
              child: track,
            )
          : track,
    );

    if (!isEnabled) {
      control = Opacity(opacity: LumaOpacity.disabled, child: control);
    }

    return Semantics(
      toggled: value,
      enabled: isEnabled,
      label: isEnabled ? null : semanticsLabel,
      child: control,
    );
  }
}

/// 向 [LumaGroup] 内直接子项传递圆角槽位，避免首尾项焦点框与整组圆角错位。
class _LumaGroupSlotScope extends InheritedWidget {
  const _LumaGroupSlotScope({required this.borderRadius, required super.child});

  final BorderRadius borderRadius;

  static BorderRadius? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_LumaGroupSlotScope>()
      ?.borderRadius;

  @override
  bool updateShouldNotify(_LumaGroupSlotScope oldWidget) =>
      borderRadius != oldWidget.borderRadius;
}
