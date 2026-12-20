// 轻影扩展视觉令牌：补足 Material 色板之外的四层表面阶梯、柔和暖阴影与强调色分工。
// 仅承载不可变视觉常量，与 LumaThemeBuilder 协同注册到 ThemeData.extensions。
import 'package:flutter/material.dart';

import 'tokens.dart';

/// 表面高度语义：flat 零阴影，card 供分组/信息卡，float 供浮钮/弹层/桌面面板。
enum LumaElevationLevel { flat, card, float }

/// 补充 Material 色板未覆盖的轻影视觉语义，不承载业务状态。
@immutable
class LumaExtras extends ThemeExtension<LumaExtras> {
  const LumaExtras({
    required this.success,
    required this.warning,
    required this.playerInk,
    required this.onPlayerInk,
    required this.onPlayerInkMuted,
    required this.badgeScrim,
  });

  final Color success;
  final Color warning;
  final Color playerInk;
  final Color onPlayerInk;
  final Color onPlayerInkMuted;
  final Color badgeScrim;

  static const light = LumaExtras(
    success: LumaColors.lightSuccess,
    warning: LumaColors.lightWarning,
    playerInk: LumaColors.playerInk,
    onPlayerInk: LumaColors.onPlayerInk,
    onPlayerInkMuted: LumaColors.onPlayerInkMuted,
    badgeScrim: LumaColors.badgeScrim,
  );

  static const dark = LumaExtras(
    success: LumaColors.darkSuccess,
    warning: LumaColors.darkWarning,
    playerInk: LumaColors.playerInk,
    onPlayerInk: LumaColors.onPlayerInk,
    onPlayerInkMuted: LumaColors.onPlayerInkMuted,
    badgeScrim: LumaColors.badgeScrim,
  );

  @override
  LumaExtras copyWith({
    Color? success,
    Color? warning,
    Color? playerInk,
    Color? onPlayerInk,
    Color? onPlayerInkMuted,
    Color? badgeScrim,
  }) {
    return LumaExtras(
      success: success ?? this.success,
      warning: warning ?? this.warning,
      playerInk: playerInk ?? this.playerInk,
      onPlayerInk: onPlayerInk ?? this.onPlayerInk,
      onPlayerInkMuted: onPlayerInkMuted ?? this.onPlayerInkMuted,
      badgeScrim: badgeScrim ?? this.badgeScrim,
    );
  }

  @override
  LumaExtras lerp(ThemeExtension<LumaExtras>? other, double t) {
    if (other is! LumaExtras) return this;
    return LumaExtras(
      success: Color.lerp(success, other.success, t) ?? success,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      playerInk: Color.lerp(playerInk, other.playerInk, t) ?? playerInk,
      onPlayerInk: Color.lerp(onPlayerInk, other.onPlayerInk, t) ?? onPlayerInk,
      onPlayerInkMuted:
          Color.lerp(onPlayerInkMuted, other.onPlayerInkMuted, t) ??
          onPlayerInkMuted,
      badgeScrim: Color.lerp(badgeScrim, other.badgeScrim, t) ?? badgeScrim,
    );
  }
}

/// 轻影四层单调表面、主操作色与微边界色，供全部自研 `Luma*` 组件直接读取。
@immutable
class LumaSurfaces extends ThemeExtension<LumaSurfaces> {
  const LumaSurfaces({
    required this.railCanvas,
    required this.sunken,
    required this.canvas,
    required this.surface,
    required this.raised,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.primaryCta,
    required this.onPrimaryCta,
    required this.playIconOnPrimaryCta,
    required this.accent,
    required this.accentText,
    required this.accentTint,
    required this.hairline,
    required this.controlBorder,
    required this.raisedBorder,
    required this.panelBorder,
    required this.isDark,
  });

  /// 桌面端侧栏外壳底色；略沉于主面板画布，便于无硬边托出圆角主面板。
  final Color railCanvas;

  /// 凹陷层：输入框填充、分段轨道、禁用按钮与中性图标井底色。
  final Color sunken;

  /// 页面主画布（同时也是桌面浮起主面板的底色）。
  final Color canvas;

  /// 标准表面：分组卡片、次级按钮、底栏实色。
  final Color surface;

  /// 浮起层：圆形浮钮、分段滑块、抽屉、弹窗与菜单。
  final Color raised;

  final Color ink;
  final Color muted;
  final Color faint;

  /// 页面唯一主 CTA 填充色（浅色中性石墨 / 深色晨光琥珀）。
  final Color primaryCta;
  final Color onPrimaryCta;

  /// 播放类主 CTA 上播放三角的图标色（浅色晨光琥珀 / 深色中性石墨）。
  final Color playIconOnPrimaryCta;

  /// 进度条、正在播放、开关开启、焦点环与评分星号使用的晨光强调色。
  final Color accent;
  final Color accentText;
  final Color accentTint;

  /// 列表组内缩进细线（6%–7% 极低存在感）。
  final Color hairline;

  /// 次级按钮、图标钮与筛选控件的 1px 柔和微描边。
  final Color controlBorder;

  /// 深色 `raised` 表面的极轻 1px 高光边（6% 中性白）；浅色为透明。
  final Color raisedBorder;

  /// 桌面浮起主面板边缘微轮廓（深色 6% 中性白边，浅色透明由阴影承托）。
  final Color panelBorder;

  final bool isDark;

  static final light = LumaSurfaces(
    railCanvas: LumaColors.lightRailCanvas,
    sunken: LumaColors.lightSunken,
    canvas: LumaColors.lightSurface,
    surface: LumaColors.lightSurfaceContainer,
    raised: LumaColors.lightSurfaceContainerHighest,
    ink: LumaColors.lightOnSurface,
    muted: LumaColors.lightOnSurfaceVariant,
    faint: LumaColors.lightFaint,
    primaryCta: LumaColors.lightPrimaryCta,
    onPrimaryCta: LumaColors.lightOnPrimaryCta,
    playIconOnPrimaryCta: LumaColors.darkPrimary,
    accent: LumaColors.lightAccent,
    accentText: LumaColors.lightAccentText,
    accentTint: LumaColors.lightAccent.withValues(alpha: 0.16),
    hairline: LumaColors.lightOnSurface.withValues(alpha: 0.06),
    controlBorder: LumaColors.lightOnSurface.withValues(alpha: 0.11),
    raisedBorder: Colors.transparent,
    panelBorder: Colors.transparent,
    isDark: false,
  );

  static final dark = LumaSurfaces(
    railCanvas: LumaColors.darkRailCanvas,
    sunken: LumaColors.darkSunken,
    canvas: LumaColors.darkSurface,
    surface: LumaColors.darkSurfaceContainer,
    raised: LumaColors.darkSurfaceContainerHighest,
    ink: LumaColors.darkOnSurface,
    muted: LumaColors.darkOnSurfaceVariant,
    faint: LumaColors.darkFaint,
    primaryCta: LumaColors.darkPrimaryCta,
    onPrimaryCta: LumaColors.darkOnPrimaryCta,
    playIconOnPrimaryCta: LumaColors.darkOnPrimaryCta,
    accent: LumaColors.darkAccent,
    accentText: LumaColors.darkAccentText,
    accentTint: LumaColors.darkAccent.withValues(alpha: 0.16),
    hairline: LumaColors.darkOnSurface.withValues(alpha: 0.07),
    controlBorder: LumaColors.darkOnSurface.withValues(alpha: 0.10),
    raisedBorder: LumaColors.darkOnSurface.withValues(alpha: 0.06),
    panelBorder: LumaColors.darkOnSurface.withValues(alpha: 0.06),
    isDark: true,
  );

  @override
  LumaSurfaces copyWith({
    Color? railCanvas,
    Color? sunken,
    Color? canvas,
    Color? surface,
    Color? raised,
    Color? ink,
    Color? muted,
    Color? faint,
    Color? primaryCta,
    Color? onPrimaryCta,
    Color? playIconOnPrimaryCta,
    Color? accent,
    Color? accentText,
    Color? accentTint,
    Color? hairline,
    Color? controlBorder,
    Color? raisedBorder,
    Color? panelBorder,
    bool? isDark,
  }) {
    return LumaSurfaces(
      railCanvas: railCanvas ?? this.railCanvas,
      sunken: sunken ?? this.sunken,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      raised: raised ?? this.raised,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      faint: faint ?? this.faint,
      primaryCta: primaryCta ?? this.primaryCta,
      onPrimaryCta: onPrimaryCta ?? this.onPrimaryCta,
      playIconOnPrimaryCta: playIconOnPrimaryCta ?? this.playIconOnPrimaryCta,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      accentTint: accentTint ?? this.accentTint,
      hairline: hairline ?? this.hairline,
      controlBorder: controlBorder ?? this.controlBorder,
      raisedBorder: raisedBorder ?? this.raisedBorder,
      panelBorder: panelBorder ?? this.panelBorder,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  LumaSurfaces lerp(ThemeExtension<LumaSurfaces>? other, double t) {
    if (other is! LumaSurfaces) return this;
    return LumaSurfaces(
      railCanvas: Color.lerp(railCanvas, other.railCanvas, t) ?? railCanvas,
      sunken: Color.lerp(sunken, other.sunken, t) ?? sunken,
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      raised: Color.lerp(raised, other.raised, t) ?? raised,
      ink: Color.lerp(ink, other.ink, t) ?? ink,
      muted: Color.lerp(muted, other.muted, t) ?? muted,
      faint: Color.lerp(faint, other.faint, t) ?? faint,
      primaryCta: Color.lerp(primaryCta, other.primaryCta, t) ?? primaryCta,
      onPrimaryCta:
          Color.lerp(onPrimaryCta, other.onPrimaryCta, t) ?? onPrimaryCta,
      playIconOnPrimaryCta:
          Color.lerp(playIconOnPrimaryCta, other.playIconOnPrimaryCta, t) ??
          playIconOnPrimaryCta,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentText: Color.lerp(accentText, other.accentText, t) ?? accentText,
      accentTint: Color.lerp(accentTint, other.accentTint, t) ?? accentTint,
      hairline: Color.lerp(hairline, other.hairline, t) ?? hairline,
      controlBorder:
          Color.lerp(controlBorder, other.controlBorder, t) ?? controlBorder,
      raisedBorder:
          Color.lerp(raisedBorder, other.raisedBorder, t) ?? raisedBorder,
      panelBorder: Color.lerp(panelBorder, other.panelBorder, t) ?? panelBorder,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// 轻影阴影令牌：浅色使用中性石墨微影与两档弥散阴影（spread = 0），深色一律为空。
@immutable
class LumaElevation extends ThemeExtension<LumaElevation> {
  const LumaElevation({
    required this.control,
    required this.card,
    required this.float,
  });

  /// 交互控件（次级按钮、图标钮、分段滑块）的极轻贴地微影。
  final List<BoxShadow> control;

  /// 分组表面与标准卡片的柔和中性阴影。
  final List<BoxShadow> card;

  /// 圆形浮钮、弹窗/抽屉与桌面浮起面板的轻柔阴影。
  final List<BoxShadow> float;

  static final light = LumaElevation(
    control: [
      BoxShadow(
        color: LumaColors.warmShadow.withValues(alpha: 0.05),
        blurRadius: 2,
        offset: const Offset(0, 1),
      ),
    ],
    card: [
      BoxShadow(
        color: LumaColors.warmShadow.withValues(alpha: 0.04),
        blurRadius: 2,
        offset: const Offset(0, 1),
      ),
      BoxShadow(
        color: LumaColors.warmShadow.withValues(alpha: 0.05),
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ],
    float: [
      BoxShadow(
        color: LumaColors.warmShadow.withValues(alpha: 0.04),
        blurRadius: 4,
        offset: const Offset(0, 2),
      ),
      BoxShadow(
        color: LumaColors.warmShadow.withValues(alpha: 0.08),
        blurRadius: 22,
        offset: const Offset(0, 10),
      ),
    ],
  );

  static const dark = LumaElevation(control: [], card: [], float: []);

  /// 按语义层级返回阴影列表。
  List<BoxShadow> of(LumaElevationLevel level) => switch (level) {
    LumaElevationLevel.flat => const [],
    LumaElevationLevel.card => card,
    LumaElevationLevel.float => float,
  };

  @override
  LumaElevation copyWith({
    List<BoxShadow>? control,
    List<BoxShadow>? card,
    List<BoxShadow>? float,
  }) {
    return LumaElevation(
      control: control ?? this.control,
      card: card ?? this.card,
      float: float ?? this.float,
    );
  }

  @override
  LumaElevation lerp(ThemeExtension<LumaElevation>? other, double t) {
    if (other is! LumaElevation) return this;
    return LumaElevation(
      control: BoxShadow.lerpList(control, other.control, t) ?? control,
      card: BoxShadow.lerpList(card, other.card, t) ?? card,
      float: BoxShadow.lerpList(float, other.float, t) ?? float,
    );
  }
}

extension LumaThemeContext on BuildContext {
  LumaExtras get luma =>
      Theme.of(this).extension<LumaExtras>() ?? LumaExtras.light;

  LumaSurfaces get lumaSurfaces =>
      Theme.of(this).extension<LumaSurfaces>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? LumaSurfaces.dark
          : LumaSurfaces.light);

  LumaElevation get lumaElevation =>
      Theme.of(this).extension<LumaElevation>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? LumaElevation.dark
          : LumaElevation.light);
}
