// 宽屏侧栏：品牌标识与可选搜索入口在顶，内容目的地依次排列，设置固定在底部。
// 落于 railCanvas 无右硬边表面，与手机底栏共用 NavigationItem 与滑动胶囊，
// 宽于 extended 断点时展开为图标与文字同行。由 AdaptiveAppNavigation 按可用宽度挂载。
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/branding/brand_mark.dart';
import '../../../shared/ui/luma_ui.dart';
import '../app_destination.dart';
import 'navigation_item.dart';

/// 品牌区、搜索槽位与条目几何；收起态图标在上、文字在下，展开态单行。
const _brandHeight = 72.0;
const _searchEntryHeight = LumaLayout.minTapTarget;
const _extendedSearchVisualHeight = 40.0;
const _compactItemHeight = 64.0;
const _compactCapsule = Size(56, 32);
const _extendedItemHeight = 56.0;
const _extendedCapsuleHeight = 48.0;

/// 宽屏侧栏导航；[extended] 为 true 时宽度展开并在胶囊内显示文字。
///
/// [selectedIndex] 与 [onSelect] 使用分支序号；搜索分支不占主导航槽位，此时不画胶囊。
/// 传入 [onOpenSearch] 时在品牌标志下方展示独立搜索入口（展开为凹槽胶囊，收起为圆形浮钮）。
/// 条目可经 Tab 获得焦点，Enter/Space 激活；不触发轻触感。切换分支首帧即启动胶囊平移。
class AppNavigationRail extends StatelessWidget {
  const AppNavigationRail({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.extended,
    this.onOpenSearch,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final bool extended;

  /// 点击或键盘激活顶置搜索入口的回调；为 null 时不渲染该槽位。
  final VoidCallback? onOpenSearch;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final duration = LumaMotion.forContext(context, LumaMotion.navigation);
    final destinations = AppDestination.primaryDestinations;
    final selectedSlot = AppDestination.primaryIndexOf(selectedIndex);
    final hasSearch = onOpenSearch != null;
    final width = extended
        ? LumaLayout.navigationRailExtendedWidth
        : LumaLayout.navigationRailWidth;
    final itemHeight = extended ? _extendedItemHeight : _compactItemHeight;
    final capsule = extended
        ? Rect.fromLTWH(
            LumaSpacing.sm,
            (itemHeight - _extendedCapsuleHeight) / 2,
            width - LumaSpacing.sm * 2,
            _extendedCapsuleHeight,
          )
        : Rect.fromLTWH(
            (width - _compactCapsule.width) / 2,
            LumaSpacing.xs - 2,
            _compactCapsule.width,
            _compactCapsule.height,
          );

    return DecoratedBox(
      key: const ValueKey('rail-navigation-surface'),
      decoration: BoxDecoration(color: surfaces.railCanvas),
      child: SizedBox(
        width: width,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 将品牌区与可选搜索区的底部作为主目的地起点；设置固定底部，高度不足时顺延不重叠。
            final topCount = destinations.length - 1;
            final topStart =
                _brandHeight +
                (hasSearch
                    ? _searchEntryHeight + LumaSpacing.sm
                    : LumaSpacing.xs);
            final bottomTop = math.max(
              constraints.maxHeight - LumaSpacing.md - itemHeight,
              topStart + topCount * itemHeight,
            );
            final itemTops = [
              for (var i = 0; i < topCount; i++) topStart + i * itemHeight,
              bottomTop,
            ];
            final slotCapsules = [
              for (final top in itemTops) capsule.shift(Offset(0, top)),
            ];
            final baseCapsule = slotCapsules.first;
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _brandHeight,
                  child: Align(
                    alignment: extended
                        ? const AlignmentDirectional(-1, 0)
                        : Alignment.center,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: extended ? LumaSpacing.lg : 0,
                      ),
                      child: BrandMark(
                        variant: extended
                            ? BrandMarkVariant.horizontal
                            : BrandMarkVariant.symbol,
                        compact: true,
                        height: extended ? 28 : 32,
                      ),
                    ),
                  ),
                ),
                if (hasSearch)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: _brandHeight,
                    height: _searchEntryHeight,
                    child: _RailSearchEntry(
                      key: const ValueKey('rail-search-entry'),
                      extended: extended,
                      selected: selectedIndex == AppDestination.search.index,
                      onTap: onOpenSearch!,
                    ),
                  ),
                if (selectedSlot != null)
                  Positioned.fromRect(
                    rect: baseCapsule,
                    child: TweenAnimationBuilder<double>(
                      key: const ValueKey(
                        'rail-navigation-indicator-animation',
                      ),
                      tween: Tween(end: selectedSlot.toDouble()),
                      duration: duration,
                      curve: LumaMotion.standard,
                      builder: (context, value, child) {
                        final current = lerpNavigationSlots(
                          slotCapsules,
                          value,
                        );
                        return Transform.translate(
                          offset: current.topLeft - baseCapsule.topLeft,
                          child: child,
                        );
                      },
                      child: const NavigationCapsule(
                        key: ValueKey('rail-navigation-indicator'),
                        elevated: true,
                      ),
                    ),
                  ),
                for (final (slot, destination) in destinations.indexed)
                  Positioned(
                    key: ValueKey('rail-nav-slot-${destination.routeName}'),
                    left: 0,
                    top: itemTops[slot],
                    width: width,
                    height: itemHeight,
                    child: NavigationItem(
                      semanticsKey: ValueKey(
                        'rail-nav-${destination.routeName}',
                      ),
                      destination: destination,
                      layout: extended
                          ? NavigationItemLayout.inline
                          : NavigationItemLayout.stacked,
                      capsule: capsule,
                      selected: slot == selectedSlot,
                      semanticallySelected: slot == selectedSlot,
                      onTap: () => onSelect(destination.index),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 侧栏顶置搜索入口：展开态为带快捷键提示的凹槽胶囊，收起态为 44dp 圆形浮钮。
class _RailSearchEntry extends StatefulWidget {
  const _RailSearchEntry({
    super.key,
    required this.extended,
    required this.selected,
    required this.onTap,
  });

  final bool extended;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_RailSearchEntry> createState() => _RailSearchEntryState();
}

class _RailSearchEntryState extends State<_RailSearchEntry> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(_RailSearchEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.extended != widget.extended) {
      _hovered = false;
      _pressed = false;
      _focused = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.extended) {
      return Center(
        child: LumaIconButton(
          variant: widget.selected
              ? LumaIconButtonVariant.accent
              : LumaIconButtonVariant.surface,
          icon: Icons.search_rounded,
          tooltip: '搜索',
          selected: widget.selected,
          onPressed: widget.onTap,
        ),
      );
    }

    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final baseColor = widget.selected
        ? NavigationCapsule.resolveColor(surfaces, elevated: true)
        : (surfaces.isDark ? surfaces.sunken : surfaces.surface);
    final fillColor = _pressed
        ? Color.alphaBlend(
            surfaces.ink.withValues(alpha: LumaOpacity.pressed),
            baseColor,
          )
        : _hovered
        ? Color.alphaBlend(
            surfaces.ink.withValues(alpha: LumaOpacity.hover),
            baseColor,
          )
        : baseColor;
    final contentColor = widget.selected ? surfaces.ink : surfaces.muted;
    final radius = BorderRadius.circular(LumaRadii.pill);
    const verticalInset =
        (_searchEntryHeight - _extendedSearchVisualHeight) / 2;

    return Semantics(
      button: true,
      enabled: true,
      selected: widget.selected,
      label: '搜索',
      excludeSemantics: true,
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: Focus(
          descendantsAreFocusable: false,
          onFocusChange: (value) {
            if (_focused != value) {
              setState(() => _focused = value);
            }
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) {
              if (!_hovered) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (_hovered) setState(() => _hovered = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) {
                if (!_pressed) setState(() => _pressed = true);
              },
              onTapUp: (_) {
                if (_pressed) setState(() => _pressed = false);
              },
              onTapCancel: () {
                if (_pressed) setState(() => _pressed = false);
              },
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: LumaSpacing.sm,
                  vertical: verticalInset,
                ),
                child: AnimatedContainer(
                  duration: LumaMotion.forContext(context, LumaMotion.fast),
                  curve: LumaMotion.standard,
                  height: _extendedSearchVisualHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: LumaSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: radius,
                    border: surfaces.isDark
                        ? Border.all(
                            color: surfaces.raisedBorder,
                            width: LumaStroke.hairline,
                          )
                        : null,
                    boxShadow: widget.selected && !surfaces.isDark
                        ? elevation.card
                        : const [],
                  ),
                  foregroundDecoration: _focused
                      ? BoxDecoration(
                          borderRadius: radius,
                          border: Border.all(color: surfaces.accent, width: 2),
                        )
                      : null,
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: LumaIconSize.compact,
                        color: contentColor,
                      ),
                      const SizedBox(width: LumaSpacing.xs),
                      Expanded(
                        child: Text(
                          '搜索',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: contentColor,
                            fontWeight: widget.selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: LumaSpacing.xs),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: surfaces.isDark
                              ? surfaces.raised
                              : surfaces.railCanvas,
                          borderRadius: radius,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LumaSpacing.xs,
                            vertical: 2,
                          ),
                          child: Text(
                            'Ctrl F',
                            maxLines: 1,
                            softWrap: false,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: surfaces.faint,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
