// 普通端与 TV 导航的分派入口：TV 走焦点驱动侧栏，其他设备按可用宽度选择
// 空气感手机底栏或宽屏侧栏 + 浮起圆角主面板。两种普通端导航共用滑动胶囊与同一份目的地数据。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import 'app_bottom_navigation.dart';
import 'app_navigation_rail.dart';
import 'tv_app_navigation.dart';

/// 手机内容区底部与底栏交界上方的柔和向上渐隐高度。
const _bottomNavFadeHeight = 20.0;

/// 按设备形态与可用宽度挂载导航，并把 [content] 放进剩余区域。
///
/// [selectedIndex] 与 [onSelect] 使用分支序号；搜索分支没有主导航槽位。
/// 传入 [onOpenSearch] 时，宽屏侧栏在品牌标志下方渲染独立搜索入口。
class AdaptiveAppNavigation extends StatelessWidget {
  const AdaptiveAppNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.content,
    this.onOpenSearch,
    this.isTelevision = false,
    this.focusContentOnStart = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget content;

  /// 宽屏侧栏顶置搜索入口回调；为 null 时不渲染侧栏搜索槽位，窄屏与 TV 忽略。
  final VoidCallback? onOpenSearch;

  /// TV 使用左侧焦点导航；普通端按宽度在底栏与侧栏之间切换。
  final bool isTelevision;

  /// 电视首次进入时收起导航并浏览内容；手机和桌面忽略。
  final bool focusContentOnStart;

  @override
  Widget build(BuildContext context) {
    if (isTelevision) {
      return TvAppNavigation(
        selectedIndex: selectedIndex,
        onSelect: onSelect,
        content: content,
        focusContentOnStart: focusContentOnStart,
      );
    }
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < LumaLayout.navigationRailBreakpoint) {
          return Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                content,
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: _bottomNavFadeHeight,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      key: const ValueKey('bottom-navigation-edge-fade'),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            surfaces.surface.withValues(alpha: 0),
                            surfaces.surface,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: AppBottomNavigation(
              selectedIndex: selectedIndex,
              onSelect: onSelect,
            ),
          );
        }
        final panelRadius = BorderRadius.circular(
          LumaLayout.desktopPanelRadius,
        );
        final panelBorder = surfaces.isDark
            ? Border.all(color: surfaces.panelBorder)
            : null;
        return Scaffold(
          backgroundColor: surfaces.railCanvas,
          body: SafeArea(
            child: Row(
              children: [
                AppNavigationRail(
                  selectedIndex: selectedIndex,
                  onSelect: onSelect,
                  extended:
                      constraints.maxWidth >= LumaLayout.extendedRailBreakpoint,
                  onOpenSearch: onOpenSearch,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      0,
                      LumaLayout.desktopPanelInset,
                      LumaLayout.desktopPanelInset,
                      LumaLayout.desktopPanelInset,
                    ),
                    child: DecoratedBox(
                      key: const ValueKey('desktop-content-panel'),
                      decoration: BoxDecoration(
                        color: surfaces.canvas,
                        borderRadius: panelRadius,
                        boxShadow: elevation.float,
                      ),
                      child: ClipRRect(
                        borderRadius: panelRadius,
                        clipBehavior: Clip.antiAlias,
                        child: surfaces.isDark
                            ? DecoratedBox(
                                position: DecorationPosition.foreground,
                                decoration: BoxDecoration(
                                  borderRadius: panelRadius,
                                  border: panelBorder,
                                ),
                                child: content,
                              )
                            : content,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
