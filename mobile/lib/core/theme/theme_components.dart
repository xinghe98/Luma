import 'package:flutter/material.dart';

import 'tokens.dart';

ThemeData applyLumaComponentThemes({
  required ThemeData base,
  required ColorScheme scheme,
  required Color scaffold,
  required TextTheme textTheme,
  required BorderRadius radiusMd,
  required OutlinedBorder buttonShape,
}) {
  final isDark = scheme.brightness == Brightness.dark;
  final sunken = isDark ? LumaColors.darkSunken : LumaColors.lightSunken;
  return base.copyWith(
    textTheme: textTheme,
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LumaRadii.card),
      ),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: scaffold,
      foregroundColor: scheme.onSurface,
      titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      iconTheme: IconThemeData(
        color: scheme.onSurface,
        size: LumaIconSize.action,
      ),
      actionsIconTheme: IconThemeData(
        color: scheme.onSurface,
        size: LumaIconSize.action,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: LumaColors.brandGraphite,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: LumaColors.brandPaper,
      ),
      actionTextColor: LumaColors.darkPrimary,
      shape: const StadiumBorder(),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: LumaSpacing.lg,
        vertical: LumaSpacing.md,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: isDark ? LumaColors.darkAccent : LumaColors.lightAccent,
      linearTrackColor: sunken,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: sunken,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: LumaSpacing.md,
        vertical: LumaSpacing.sm + LumaSpacing.xxs / 2,
      ),
      constraints: const BoxConstraints(minHeight: LumaLayout.inputHeight),
      prefixIconConstraints: const BoxConstraints.tightFor(
        width: LumaLayout.minTapTarget,
        height: LumaLayout.minTapTarget,
      ),
      suffixIconConstraints: const BoxConstraints.tightFor(
        width: LumaLayout.minTapTarget,
        height: LumaLayout.minTapTarget,
      ),
      border: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(
          color: isDark ? LumaColors.darkAccent : LumaColors.lightAccent,
          width: LumaStroke.focused,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.error, width: LumaStroke.focused),
      ),
    ),
    // 兜底按钮主题：36 高微圆角矩形，padded 让触控区补足 48；TV 主题会放大到 56。
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, LumaLayout.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.md),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
        iconSize: LumaIconSize.status,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, LumaLayout.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.md),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: buttonShape,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
        textStyle: textTheme.labelLarge,
        iconSize: LumaIconSize.status,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, LumaLayout.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.sm),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
        iconSize: LumaIconSize.status,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(
          LumaLayout.iconButtonSize,
          LumaLayout.iconButtonSize,
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LumaRadii.control),
        ),
        iconSize: LumaIconSize.compact,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: sunken,
      selectedColor: scheme.primaryContainer,
      labelStyle: textTheme.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.sm),
      labelPadding: const EdgeInsets.symmetric(horizontal: LumaSpacing.xxs),
      showCheckmark: false,
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      labelStyle: textTheme.labelLarge,
      unselectedLabelStyle: textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w500,
      ),
      overlayColor: WidgetStatePropertyAll(
        scheme.primary.withValues(alpha: 0.08),
      ),
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainer),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LumaRadii.large),
        ),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: LumaSpacing.md),
      ),
      textStyle: WidgetStatePropertyAll(textTheme.bodyLarge),
      hintStyle: WidgetStatePropertyAll(
        textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
      ),
      constraints: const BoxConstraints(minHeight: LumaLayout.inputHeight),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainer,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LumaRadii.extraLarge),
      ),
      titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainer,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(LumaRadii.extraLarge),
        ),
      ),
      showDragHandle: true,
      dragHandleColor: scheme.outlineVariant,
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: radiusMd),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: LumaSpacing.md,
        vertical: LumaSpacing.xs,
      ),
      minVerticalPadding: LumaSpacing.xs,
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle: textTheme.titleMedium?.copyWith(color: scheme.onSurface),
      subtitleTextStyle: textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: isDark ? LumaColors.darkAccent : LumaColors.lightAccent,
      inactiveTrackColor: scheme.onSurface.withValues(alpha: 0.24),
      thumbColor: isDark ? LumaColors.darkAccent : LumaColors.lightAccent,
      overlayColor: (isDark ? LumaColors.darkAccent : LumaColors.lightAccent)
          .withValues(alpha: 0.14),
      trackHeight: 4,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: RoundedRectangleBorder(borderRadius: radiusMd),
      elevation: 0,
      highlightElevation: 0,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.windows: _LumaDesktopPageTransitionsBuilder(),
        TargetPlatform.linux: _LumaDesktopPageTransitionsBuilder(),
        TargetPlatform.macOS: _LumaDesktopPageTransitionsBuilder(),
      },
    ),
  );
}

/// 桌面端通用轻量页面转场：淡入配合轻微水平位移，替代默认缩放跳变。
class _LumaDesktopPageTransitionsBuilder extends PageTransitionsBuilder {
  const _LumaDesktopPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: LumaMotion.standard,
      reverseCurve: LumaMotion.exit,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.025, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
