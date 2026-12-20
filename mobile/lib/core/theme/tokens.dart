import 'package:flutter/material.dart';

abstract final class LumaColors {
  // 「清透画廊 / 中性石墨放映室」调色板：四层单调表面阶梯（sunken < canvas < surface < raised），
  // 全站对齐 Logo 石墨 #18181B / 画框白 #FAFAFA / 晨光 #F5B700；浅色主操作用石墨黑（播放三角配晨光），
  // 浅色常规选中与强调文字保持中性石墨高对比，深色主操作与全端进行中状态统一用晨光琥珀。
  static const darkRailCanvas = Color(0xFF0B0B0D);
  static const darkSunken = Color(0xFF0F0F12);
  static const darkSurface = Color(0xFF151518);
  static const darkSurfaceDim = Color(0xFF0B0B0D);
  static const darkSurfaceContainerLowest = Color(0xFF0F0F12);
  static const darkSurfaceContainerLow = Color(0xFF19191D);
  static const darkSurfaceContainer = Color(0xFF1E1E22);
  static const darkSurfaceContainerHigh = Color(0xFF232328);
  static const darkSurfaceContainerHighest = Color(0xFF28282E);
  static const darkSurfaceBright = Color(0xFF313138);
  static const darkOnSurface = Color(0xFFEFEFED);
  static const darkOnSurfaceVariant = Color(0xFFA6A6AE);
  static const darkFaint = Color(0xFF75757E);
  static const darkOutline = Color(0xFF85858F);
  static const darkOutlineVariant = Color(0xFF35353D);
  static const darkPrimary = Color(0xFFF5B700);
  static const darkOnPrimary = Color(0xFF18181B);
  static const darkPrimaryContainer = Color(0xFF3D2F08);
  static const darkOnPrimaryContainer = Color(0xFFFFE699);
  static const darkPrimaryCta = Color(0xFFF5B700);
  static const darkOnPrimaryCta = Color(0xFF18181B);
  static const darkAccent = Color(0xFFF5B700);
  static const darkAccentText = Color(0xFFFFCC33);
  static const darkSecondary = Color(0xFFC8C8CE);
  static const darkOnSecondary = Color(0xFF242429);
  static const darkSecondaryContainer = Color(0xFF323238);
  static const darkOnSecondaryContainer = Color(0xFFECECEF);
  static const darkTertiary = Color(0xFF9DC5D8);
  static const darkOnTertiary = Color(0xFF0C2633);
  static const darkTertiaryContainer = Color(0xFF223B48);
  static const darkOnTertiaryContainer = Color(0xFFD6ECF7);
  static const darkError = Color(0xFFFFB4A9);
  static const darkOnError = Color(0xFF561E16);
  static const darkErrorContainer = Color(0xFF5E1B13);
  static const darkOnErrorContainer = Color(0xFFFFDAD4);
  static const darkInverseSurface = Color(0xFFEFEFED);
  static const darkOnInverseSurface = Color(0xFF232328);
  static const darkInversePrimary = Color(0xFF1E1E22);
  static const darkSuccess = Color(0xFF8DD19B);
  static const darkWarning = Color(0xFFF5AE7E);

  static const lightRailCanvas = Color(0xFFEFEFED);
  static const lightSunken = Color(0xFFEAEAE7);
  static const lightSurface = Color(0xFFF6F6F4);
  static const lightSurfaceDim = Color(0xFFE4E4E0);
  static const lightSurfaceContainerLowest = Color(0xFFEAEAE7);
  static const lightSurfaceContainerLow = Color(0xFFF9F9F7);
  static const lightSurfaceContainer = Color(0xFFFCFCFA);
  static const lightSurfaceContainerHigh = Color(0xFFFDFDFC);
  static const lightSurfaceContainerHighest = Color(0xFFFFFFFF);
  static const lightSurfaceBright = Color(0xFFFFFFFF);
  static const lightOnSurface = Color(0xFF202024);
  static const lightOnSurfaceVariant = Color(0xFF55555C);
  static const lightFaint = Color(0xFF8B8B93);
  static const lightOutline = Color(0xFF71717A);
  static const lightOutlineVariant = Color(0xFFDDDDE0);
  static const lightPrimary = Color(0xFF1E1E22);
  static const lightOnPrimary = Color(0xFFFAFAFA);
  static const lightPrimaryContainer = Color(0xFFEAEAE7);
  static const lightOnPrimaryContainer = Color(0xFF1E1E22);
  static const lightPrimaryCta = Color(0xFF18181B);
  static const lightOnPrimaryCta = Color(0xFFFAFAFA);
  static const lightAccent = Color(0xFFF5B700);
  static const lightAccentText = Color(0xFF1E1E22);
  static const lightSecondary = Color(0xFF57575F);
  static const lightOnSecondary = Color(0xFFFAFAFA);
  static const lightSecondaryContainer = Color(0xFFEBEBE8);
  static const lightOnSecondaryContainer = Color(0xFF202024);
  static const lightTertiary = Color(0xFF365C6E);
  static const lightOnTertiary = Color(0xFFF5FAFC);
  static const lightTertiaryContainer = Color(0xFFD1E6F0);
  static const lightOnTertiaryContainer = Color(0xFF0E2631);
  static const lightError = Color(0xFFB82A20);
  static const lightOnError = Color(0xFFFFF8F7);
  static const lightErrorContainer = Color(0xFFFFDAD5);
  static const lightOnErrorContainer = Color(0xFF410002);
  static const lightInverseSurface = Color(0xFF232328);
  static const lightOnInverseSurface = Color(0xFFF6F6F4);
  static const lightInversePrimary = Color(0xFFF5B700);
  static const lightSuccess = Color(0xFF276638);
  static const lightWarning = Color(0xFF9C440C);

  // 与亮暗无关的常量：开屏品牌色、中性石墨阴影基色与播放器墨色。
  /// 品牌石墨/画框白；开屏与浮起返回按钮前景色，不作界面大面积底色。
  static const brandGraphite = Color(0xFF18181B);
  static const brandPaper = Color(0xFFFAFAFA);

  /// Logo 晨光黄；统一用于开屏、进度条、收藏星标与浅色播放主钮三角图标。
  static const brandAmber = Color(0xFFF5B700);

  /// 浅色柔和阴影基色（中性石墨，保留既有令牌名以兼容既有组件引用）。
  static const warmShadow = Color(0xFF18181B);
  static const playerInk = Color(0xFF0C0C0E);
  static const onPlayerInk = Color(0xFFEFEFED);
  static const onPlayerInkMuted = Color(0xFFAEAEB6);
  static const badgeScrim = Color(0xB80C0C0E);
  static const shadow = Color(0xFF0C0C0E);
  static const scrim = Color(0xFF0C0C0E);
}

/// 交互态透明度 token；装饰性遮罩的停靠值见 [LumaGradients]。
abstract final class LumaOpacity {
  static const hover = 0.06;
  static const focus = 0.10;
  static const pressed = 0.10;

  /// 导航选中胶囊等低强调选中底色。
  static const selected = 0.12;
  static const disabled = 0.38;
  static const divider = 1.0;
  static const scrim = 0.72;
}

/// 统一的封面/详情遮罩渐变，替代各页面复制的多套停靠值。
abstract final class LumaGradients {
  /// 底部控制层遮罩：顶部透明过渡到底部 85% 墨色。
  static LinearGradient bottomScrim(Color ink) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      ink.withValues(alpha: 0),
      ink.withValues(alpha: 0),
      ink.withValues(alpha: 0.55),
      ink.withValues(alpha: 0.85),
    ],
    stops: const [0, 0.35, 0.7, 1],
  );

  /// 详情首屏顶部到底部的淡出：背景图融入页面底色。
  static LinearGradient heroFade(Color surface) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      surface.withValues(alpha: 0),
      surface.withValues(alpha: 0.55),
      surface.withValues(alpha: 0.92),
      surface,
    ],
    stops: const [0, 0.40, 0.68, 1],
  );

  /// TV 详情横向淡出：左侧页面底色过渡到右侧背景图。
  static LinearGradient sideFade(Color surface) => LinearGradient(
    colors: [
      surface,
      surface.withValues(alpha: 0.92),
      surface.withValues(alpha: 0.4),
      surface.withValues(alpha: 0),
    ],
    stops: const [0, 0.38, 0.62, 1],
  );
}

abstract final class LumaArtworkColors {
  static const palettes = <List<Color>>[
    [Color(0xFF5D6068), Color(0xFF25262B), Color(0xFFC4C6CE)],
    [Color(0xFF706550), Color(0xFF2A2823), Color(0xFFD6C49A)],
    [Color(0xFF556873), Color(0xFF22292E), Color(0xFFB4CAD6)],
    [Color(0xFF6B5F59), Color(0xFF2A2625), Color(0xFFD1BEB4)],
    [Color(0xFF5A695E), Color(0xFF242A26), Color(0xFFBACBBF)],
  ];
}

abstract final class LumaTypography {
  static const fontFamily = 'MiSans';
  static const fontFamilyFallback = <String>['sans-serif'];

  // MiSansVF 为含 wght 轴（150–700，默认 330）的可变字体；iOS CoreText/Impeller 下
  // 需同时提供 fontVariations，避免各级字重回落到默认轴值。
  static const _weight400 = <FontVariation>[FontVariation.weight(400)];
  static const _weight500 = <FontVariation>[FontVariation.weight(500)];
  static const _weight600 = <FontVariation>[FontVariation.weight(600)];

  static TextTheme buildTextTheme(TextTheme base) {
    final themed = base.apply(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );
    // 阶梯按「放映室」层级重排，字距统一归零由字重与行高区分层级。
    return themed.copyWith(
      displayLarge: themed.displayLarge?.copyWith(
        fontSize: 48,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.1,
        letterSpacing: 0,
      ),
      displayMedium: themed.displayMedium?.copyWith(
        fontSize: 40,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.15,
        letterSpacing: 0,
      ),
      displaySmall: themed.displaySmall?.copyWith(
        fontSize: 34,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.2,
        letterSpacing: 0,
      ),
      headlineLarge: themed.headlineLarge?.copyWith(
        fontSize: 30,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.2,
        letterSpacing: 0,
      ),
      headlineMedium: themed.headlineMedium?.copyWith(
        fontSize: 26,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.25,
        letterSpacing: 0,
      ),
      headlineSmall: themed.headlineSmall?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.3,
        letterSpacing: 0,
      ),
      titleLarge: themed.titleLarge?.copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.3,
        letterSpacing: 0,
      ),
      titleMedium: themed.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.35,
        letterSpacing: 0,
      ),
      titleSmall: themed.titleSmall?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        fontVariations: _weight600,
        height: 1.4,
        letterSpacing: 0,
      ),
      bodyLarge: themed.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        fontVariations: _weight400,
        height: 1.55,
        letterSpacing: 0,
      ),
      bodyMedium: themed.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        fontVariations: _weight400,
        height: 1.55,
        letterSpacing: 0,
      ),
      bodySmall: themed.bodySmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        fontVariations: _weight400,
        height: 1.5,
        letterSpacing: 0,
      ),
      labelLarge: themed.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        fontVariations: _weight500,
        height: 1.3,
        letterSpacing: 0,
      ),
      labelMedium: themed.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        fontVariations: _weight500,
        height: 1.3,
        letterSpacing: 0,
      ),
      labelSmall: themed.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        fontVariations: _weight500,
        height: 1.3,
        letterSpacing: 0,
      ),
    );
  }
}

abstract final class LumaLayout {
  static const contentMaxWidth = 1280.0;
  static const detailMaxWidth = 1160.0;
  static const settingsMaxWidth = 720.0;
  static const formMaxWidth = 480.0;
  static const navigationRailBreakpoint = 840.0;
  static const extendedRailBreakpoint = 1100.0;

  /// 宽屏侧栏收起/展开宽度；展开态在 [extendedRailBreakpoint] 以上启用。
  static const navigationRailWidth = 88.0;
  static const navigationRailExtendedWidth = 232.0;

  /// 桌面内容主面板与窗口外框之间的内缩与圆角。
  static const desktopPanelInset = 8.0;
  static const desktopPanelRadius = 20.0;
  static const detailTwoColumnBreakpoint = 760.0;
  static const horizontalCardWidth = 232.0;
  static const pagePaddingH = 20.0;
  static const pagePaddingTabletH = 28.0;
  static const pagePaddingWideH = 32.0;
  static const pagePaddingTop = 12.0;
  static const pagePaddingBottom = 40.0;

  /// 控件视觉高度三档（S 30 / M 36 / L 44）；触控区统一补足至 [minTapTarget]。
  static const buttonHeightSmall = 30.0;
  static const buttonHeight = 36.0;
  static const buttonHeightLarge = 44.0;
  static const iconButtonSize = 36.0;
  static const navigationBarHeight = 64.0;
  static const minTapTarget = 48.0;
  static const inputHeight = 52.0;
  static const actionWidthBreakpoint = 600.0;
  static const actionMaxWidth = 240.0;

  /// 宽屏短操作（断开、应用等）的宽度上限。
  static const shortActionMaxWidth = 200.0;

  static const scrollCacheExtent = 320.0;

  static EdgeInsets pagePadding({
    double top = pagePaddingTop,
    double bottom = pagePaddingBottom,
  }) => EdgeInsets.fromLTRB(pagePaddingH, top, pagePaddingH, bottom);

  /// 根据可用宽度返回统一页面边距，宽屏只增加呼吸感而不改变内容结构。
  static double pageHorizontalPadding(double width) => width >= 840
      ? pagePaddingWideH
      : width >= 600
      ? pagePaddingTabletH
      : pagePaddingH;

  static int gridColumns(double width) => width >= 1200
      ? 5
      : width >= 900
      ? 4
      : width >= 600
      ? 3
      : 2;

  /// 2:3 海报网格列数；与货架、集合页共用同一断点表。
  static int posterColumns(double width) => width < 360
      ? 2
      : width < 600
      ? 3
      : width < 840
      ? 4
      : width < 1100
      ? 5
      : width < 1400
      ? 6
      : 7;

  /// 海报货架卡片宽度；空间越宽卡片越大，但不随容器无限拉伸。
  static double posterShelfWidth(double width) => width >= 1200
      ? 176
      : width >= 600
      ? 160
      : 140;
}

/// TV 十英尺界面的布局常量；仅在设备形态为 television 的分支使用。
abstract final class LumaTvLayout {
  /// 四边安全边距占视口比例，避免电视过扫描裁切内容与焦点。
  static const safeAreaRatio = 0.05;
  static const navigationWidth = 224.0;
  static const navigationWidthCompact = 80.0;
  static const focusStroke = 3.0;
  static const controlMinHeight = 56.0;
  static const cardSpacing = 24.0;
  static const posterMinWidth = 160.0;
  static const landscapeCardMinWidth = 256.0;
  static const featureMinWidth = 760.0;
  static const contentMaxWidth = 1600.0;
  static const pagePadding = 32.0;

  /// 详情首屏进入左右分栏的局部宽度下限。
  static const detailSplitWidth = 900.0;

  /// 详情首屏横幅的最小高度，保证标题与操作区可读。
  static const heroMinHeight = 288.0;

  /// 按扣除导航与边距后的局部宽度计算规则网格列数，夹在 1–5 列。
  static int gridColumns(double width, {double minItemWidth = posterMinWidth}) {
    final columns = ((width + cardSpacing) / (minItemWidth + cardSpacing))
        .floor();
    return columns.clamp(1, 5);
  }

  /// TV 页头在局部宽度不足时重排为上下两行；文字缩放会同步收窄阈值。
  static bool compactHeader(BoxConstraints constraints, TextScaler scaler) =>
      constraints.maxWidth < 640 * scaler.scale(18) / 18;
}

abstract final class LumaSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

abstract final class LumaRadii {
  static const photo = 6.0;
  static const small = 10.0;
  static const controlSmall = 8.0;
  static const control = 10.0;
  static const controlLarge = 12.0;
  static const poster = 12.0;
  static const medium = 14.0;
  static const cover = 14.0;
  static const large = 16.0;
  static const card = 20.0;
  static const extraLarge = 28.0;
  static const pill = 999.0;
  static const badge = 999.0;
}

abstract final class LumaIconSize {
  static const status = 18.0;
  static const inline = 22.0;

  /// 普通端图标按钮内的图标；比 [action] 小一号，配合 40 外观。
  static const compact = 20.0;
  static const action = 24.0;
  static const prominent = 28.0;
  static const emptyState = 40.0;
}

abstract final class LumaStroke {
  static const hairline = 1.0;
  static const focused = 1.5;
}

abstract final class LumaMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration navigation = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 250);

  /// 通用入场与主过渡曲线（M3 Emphasized Decelerate），起手跟手、收尾柔和。
  static const Curve standard = Cubic(0.05, 0.7, 0.1, 1.0);

  /// 通用退场曲线（M3 Emphasized Accelerate），收束干净利落。
  static const Curve exit = Cubic(0.3, 0.0, 0.8, 0.15);

  static Duration forContext(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}
