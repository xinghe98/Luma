// 首页普通端的版心计算：委托 LumaPageMetrics 保持全站一致的左右留白，
// 并派生视频货架与海报货架卡片宽度。TV 首页不使用。
import '../../../core/theme.dart';
import '../../../shared/ui/luma_page.dart';

abstract final class HomeLayout {
  /// 按区块可用宽度返回单侧留白，与全站 [LumaPageMetrics] 对齐。
  static double sideInset(double width) => LumaPageMetrics.sideInset(width);

  /// 扣除左右留白后的版心宽度。
  static double contentWidth(double width) =>
      LumaPageMetrics.contentWidth(width);

  /// 宽屏视频货架卡片宽度：与下方网格同列宽，换行与横滑的卡片大小一致。
  static double shelfCardWidth(double contentWidth) {
    final columns = LumaLayout.gridColumns(contentWidth);
    return (contentWidth - (columns - 1) * LumaSpacing.md) / columns;
  }

  /// 2:3 影视海报货架卡片宽度，复用全局断点表。
  static double posterCardWidth(double width) =>
      LumaLayout.posterShelfWidth(width);
}
