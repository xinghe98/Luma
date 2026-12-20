// 验证轻影操作、筛选与反馈原语（LumaButton / LumaIconButton / LumaPill /
// LumaSegmented / LumaBanner）在明暗主题、窄宽屏与多档字体缩放下的视觉契约、
// 触控热区、键盘激活、阴影性能策略与零溢出表现。
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/shared/ui/luma_banner.dart';
import 'package:luma/shared/ui/luma_button.dart';
import 'package:luma/shared/ui/luma_icon_button.dart';
import 'package:luma/shared/ui/luma_pill.dart';
import 'package:luma/shared/ui/luma_segmented.dart';

Widget _wrap({
  required ThemeData theme,
  required Widget child,
  double textScale = 1.0,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    key: ValueKey<Object>((theme.brightness, textScale, disableAnimations)),
    theme: theme,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('全组件矩阵渲染零溢出（明暗主题 × 320px/1280px × 字体缩放 1.0/1.3/2.0）', () {
    final themes = <(String, ThemeData)>[
      ('浅色', LumaTheme.light()),
      ('深色', LumaTheme.dark()),
    ];
    const viewports = <(String, Size)>[
      ('320px窄屏', Size(320, 800)),
      ('1280px宽屏', Size(1280, 800)),
    ];
    const scales = <double>[1.0, 1.3, 2.0];

    for (final (themeName, theme) in themes) {
      for (final (vpName, size) in viewports) {
        for (final scale in scales) {
          testWidgets('$themeName · $vpName · 缩放 $scale 无溢出且不含裸 Material 控件', (
            tester,
          ) async {
            await tester.binding.setSurfaceSize(size);
            addTearDown(() => tester.binding.setSurfaceSize(null));

            await tester.pumpWidget(
              _wrap(
                theme: theme,
                textScale: scale,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(LumaSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: LumaSpacing.xs,
                        runSpacing: LumaSpacing.xs,
                        children: [
                          LumaButton(
                            label: '继续观看',
                            icon: Icons.play_arrow_rounded,
                            playAccent: true,
                            size: LumaButtonSize.large,
                            onPressed: () {},
                          ),
                          LumaButton(
                            label: '次级操作',
                            variant: LumaButtonVariant.secondary,
                            onPressed: () {},
                          ),
                          LumaButton(
                            label: '更多信息',
                            variant: LumaButtonVariant.ghost,
                            size: LumaButtonSize.small,
                            accentText: true,
                            onPressed: () {},
                          ),
                          LumaButton(
                            label: '移除记录',
                            variant: LumaButtonVariant.destructive,
                            onPressed: () {},
                          ),
                          const LumaButton(label: '暂不可用'),
                        ],
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      LumaButton(
                        label: '自适应保存设置',
                        adaptiveWidth: true,
                        onPressed: () {},
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      Wrap(
                        spacing: LumaSpacing.xs,
                        children: [
                          LumaIconButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: '返回',
                            variant: LumaIconButtonVariant.floating,
                            onPressed: () {},
                          ),
                          LumaIconButton(
                            icon: Icons.search_rounded,
                            tooltip: '搜索',
                            variant: LumaIconButtonVariant.surface,
                            badgeDot: true,
                            onPressed: () {},
                          ),
                          LumaIconButton(
                            icon: Icons.favorite_rounded,
                            tooltip: '收藏',
                            variant: LumaIconButtonVariant.ghost,
                            selected: true,
                            onPressed: () {},
                          ),
                          LumaIconButton(
                            icon: Icons.play_arrow_rounded,
                            tooltip: '立即播放',
                            variant: LumaIconButtonVariant.accent,
                            playAccent: true,
                            size: 56,
                            onPressed: () {},
                          ),
                        ],
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      Wrap(
                        spacing: LumaSpacing.xs,
                        children: [
                          LumaPill(
                            label: '全部影视',
                            selected: true,
                            onTap: () {},
                          ),
                          LumaPill(
                            label: '科幻',
                            elevated: true,
                            onTap: () {},
                          ),
                          LumaPill(
                            label: '4K 原盘',
                            selected: true,
                            accentSelected: true,
                            onTap: () {},
                            onRemove: () {},
                          ),
                        ],
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      LumaSegmented<String>(
                        options: const [
                          LumaSegmentOption(value: 'all', label: '全部'),
                          LumaSegmentOption(value: 'movie', label: '电影'),
                          LumaSegmentOption(value: 'series', label: '电视剧'),
                        ],
                        value: 'movie',
                        expanded: true,
                        onChanged: (_) {},
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      LumaSegmented<String>(
                        options: const [
                          LumaSegmentOption(value: 'recent', label: '最近加入'),
                          LumaSegmentOption(value: 'rating', label: '评分最高'),
                          LumaSegmentOption(value: 'year', label: '上映年份'),
                          LumaSegmentOption(value: 'name', label: '名称排序'),
                        ],
                        value: 'recent',
                        expanded: false,
                        onChanged: (_) {},
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      LumaBanner(
                        title: '媒体库同步遇到网络波动',
                        message: '已保留当前已加载内容，可稍后手动重试同步。',
                        tone: LumaBannerTone.error,
                        actionLabel: '重新加载',
                        onAction: () {},
                        onDismiss: () {},
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pump();

            expect(tester.takeException(), isNull);
            expect(find.byType(FilledButton), findsNothing);
            expect(find.byType(OutlinedButton), findsNothing);
            expect(find.byType(TextButton), findsNothing);
            expect(find.byType(IconButton), findsNothing);
            expect(find.byType(ChoiceChip), findsNothing);
            expect(find.byType(FilterChip), findsNothing);
            expect(find.byType(ActionChip), findsNothing);
            expect(find.byType(MaterialBanner), findsNothing);
          });
        }
      }
    }
  });

  group('LumaButton', () {
    testWidgets('playAccent 在浅色暖石墨主钮上配暖琥珀图标，在深色琥珀主钮上配深墨图标', (
      tester,
    ) async {
      for (final (theme, surfaces) in [
        (LumaTheme.light(), LumaSurfaces.light),
        (LumaTheme.dark(), LumaSurfaces.dark),
      ]) {
        await tester.pumpWidget(
          _wrap(
            theme: theme,
            child: Center(
              child: LumaButton(
                label: '播放',
                icon: Icons.play_arrow_rounded,
                playAccent: true,
                onPressed: () {},
              ),
            ),
          ),
        );

        final container = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(LumaButton),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.color, surfaces.primaryCta);

        final icon = tester.widget<Icon>(find.byIcon(Icons.play_arrow_rounded));
        expect(icon.color, surfaces.playIconOnPrimaryCta);
        if (!surfaces.isDark) {
          expect(decoration.color, LumaColors.lightPrimaryCta);
          expect(icon.color, LumaColors.darkPrimary);
        } else {
          expect(decoration.color, LumaColors.darkPrimaryCta);
          expect(icon.color, LumaColors.darkOnPrimaryCta);
        }

        final label = tester.widget<Text>(find.text('播放'));
        expect(label.style?.color, surfaces.onPrimaryCta);
      }
    });

    testWidgets('禁用态一律使用 sunken 底色与 faint 文字且不可触发', (tester) async {
      for (final (theme, surfaces) in [
        (LumaTheme.light(), LumaSurfaces.light),
        (LumaTheme.dark(), LumaSurfaces.dark),
      ]) {
        await tester.pumpWidget(
          _wrap(
            theme: theme,
            child: const Center(
              child: LumaButton(
                label: '提交',
                icon: Icons.check_rounded,
                playAccent: true,
                onPressed: null,
              ),
            ),
          ),
        );

        final container = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(LumaButton),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.color, surfaces.sunken);

        final text = tester.widget<Text>(find.text('提交'));
        expect(text.style?.color, surfaces.faint);

        final icon = tester.widget<Icon>(find.byIcon(Icons.check_rounded));
        expect(icon.color, surfaces.faint);
      }
    });

    testWidgets('三档尺寸均保证至少 48dp 触控区，loading 时阻断点击并展示 16dp 进度环', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LumaButton(
                  key: const ValueKey('btn-s'),
                  label: '小按钮',
                  size: LumaButtonSize.small,
                  onPressed: () {},
                ),
                LumaButton(
                  key: const ValueKey('btn-m'),
                  label: '中按钮',
                  size: LumaButtonSize.medium,
                  onPressed: () {},
                ),
                LumaButton(
                  key: const ValueKey('btn-l'),
                  label: '大按钮',
                  size: LumaButtonSize.large,
                  onPressed: () {},
                ),
                LumaButton(
                  key: const ValueKey('btn-loading'),
                  label: '连接中',
                  icon: Icons.link_rounded,
                  loading: true,
                  onPressed: () => taps++,
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(const ValueKey('btn-s'))).height,
        greaterThanOrEqualTo(LumaLayout.minTapTarget),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('btn-m'))).height,
        greaterThanOrEqualTo(LumaLayout.minTapTarget),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('btn-l'))).height,
        greaterThanOrEqualTo(LumaLayout.minTapTarget),
      );
      // 校验视觉高度与微圆角阶梯：S 30/8、M 36/10、L 44/12。
      for (final (key, expectedHeight, expectedRadius) in [
        (const ValueKey('btn-s'), LumaLayout.buttonHeightSmall, LumaRadii.controlSmall),
        (const ValueKey('btn-m'), LumaLayout.buttonHeight, LumaRadii.control),
        (const ValueKey('btn-l'), LumaLayout.buttonHeightLarge, LumaRadii.controlLarge),
      ]) {
        final visualFinder = find.descendant(
          of: find.byKey(key),
          matching: find.byType(AnimatedContainer),
        );
        expect(tester.getSize(visualFinder).height, closeTo(expectedHeight, 0.5));
        final dec =
            tester.widget<AnimatedContainer>(visualFinder).decoration!
                as BoxDecoration;
        expect(dec.borderRadius, BorderRadius.circular(expectedRadius));
      }

      expect(find.byIcon(Icons.link_rounded), findsNothing);
      final spinner = find.descendant(
        of: find.byKey(const ValueKey('btn-loading')),
        matching: find.byType(CircularProgressIndicator),
      );
      expect(spinner, findsOneWidget);
      expect(tester.getSize(spinner), const Size(16, 16));

      await tester.tap(find.byKey(const ValueKey('btn-loading')));
      await tester.pump();
      expect(taps, 0);
    });

    testWidgets('支持鼠标悬停、TV 3dp 焦点环与 Enter/Space 键盘激活', (tester) async {
      var count = 0;
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Center(
            child: LumaButton(
              label: '确认操作',
              focusNode: focusNode,
              focusBorderWidth: LumaTvLayout.focusStroke,
              onPressed: () => count++,
            ),
          ),
        ),
      );

      // 悬停态亮度微抬（+4% 白混合）
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(LumaButton)));
      await tester.pumpAndSettle();

      final hoveredContainer = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(LumaButton),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final hoveredBg = (hoveredContainer.decoration! as BoxDecoration).color;
      expect(
        hoveredBg,
        Color.lerp(LumaSurfaces.light.primaryCta, Colors.white, 0.04),
      );

      // 聚焦后绘制 3dp 焦点环，Enter 与 Space 均可激活
      focusNode.requestFocus();
      await tester.pumpAndSettle();

      final focusedContainer = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(LumaButton),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final fgDecoration = focusedContainer.foregroundDecoration as BoxDecoration?;
      expect(fgDecoration, isNotNull);
      final border = fgDecoration!.border! as Border;
      expect(border.top.width, LumaTvLayout.focusStroke);
      expect(border.top.color, LumaSurfaces.light.accent);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(count, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(count, 2);
    });

    testWidgets('secondary 变体使用 controlBorder 与贴地微影而非弥散大阴影', (tester) async {
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Center(
            child: LumaButton(
              label: '次级',
              variant: LumaButtonVariant.secondary,
              onPressed: () {},
            ),
          ),
        ),
      );
      final dec =
          tester
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: find.byType(LumaButton),
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration!
              as BoxDecoration;
      expect(dec.color, LumaSurfaces.light.raised);
      expect(
        (dec.border! as Border).top.color,
        LumaSurfaces.light.controlBorder,
      );
      expect(dec.boxShadow, LumaElevation.light.control);
      for (final shadow in dec.boxShadow!) {
        expect(shadow.blurRadius, lessThanOrEqualTo(4));
      }
    });

    testWidgets('adaptiveWidth 在窄屏占满并在宽屏限制宽度且居中', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.md),
            child: LumaButton(
              key: const ValueKey('adaptive-btn'),
              label: '保存连接',
              adaptiveWidth: true,
              onPressed: () {},
            ),
          ),
        ),
      );
      final narrowPill = find.descendant(
        of: find.byKey(const ValueKey('adaptive-btn')),
        matching: find.byType(AnimatedContainer),
      );
      expect(tester.getRect(narrowPill).width, 358);

      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.md),
            child: LumaButton(
              key: const ValueKey('adaptive-btn'),
              label: '保存连接',
              adaptiveWidth: true,
              onPressed: () {},
            ),
          ),
        ),
      );
      final wideRect = tester.getRect(narrowPill);
      expect(wideRect.width, LumaLayout.actionMaxWidth);
      expect(wideRect.center.dx, closeTo(640, 0.01));
    });
  });

  group('LumaIconButton', () {
    testWidgets('floating 变体在浅色与深色主题均遵守近白圆底配深色图标不变量', (
      tester,
    ) async {
      for (final theme in [LumaTheme.light(), LumaTheme.dark()]) {
        await tester.pumpWidget(
          _wrap(
            theme: theme,
            child: Center(
              child: LumaIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: '返回',
                variant: LumaIconButtonVariant.floating,
                onPressed: () {},
              ),
            ),
          ),
        );

        final box = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(LumaIconButton),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, LumaColors.brandPaper);

        final icon = tester.widget<Icon>(find.byIcon(Icons.arrow_back_rounded));
        expect(icon.color, LumaColors.brandGraphite);

        // 视觉 44dp，热区自动扩充到 48dp
        expect(tester.getSize(find.byType(LumaIconButton)), const Size(48, 48));
      }
    });

    testWidgets('36dp 外观仍保证 48dp 触控区，accent+playAccent 与禁用态配色正确', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LumaIconButton(
                  key: const ValueKey('small-icon'),
                  icon: Icons.more_horiz_rounded,
                  tooltip: '更多',
                  size: 36,
                  onPressed: () {},
                ),
                LumaIconButton(
                  key: const ValueKey('accent-play'),
                  icon: Icons.play_arrow_rounded,
                  tooltip: '播放',
                  variant: LumaIconButtonVariant.accent,
                  playAccent: true,
                  size: 56,
                  onPressed: () {},
                ),
                const LumaIconButton(
                  key: ValueKey('disabled-icon'),
                  icon: Icons.download_rounded,
                  tooltip: '下载',
                  onPressed: null,
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(const ValueKey('small-icon'))),
        const Size(48, 48),
      );
      final smallIconVisual = find.descendant(
        of: find.byKey(const ValueKey('small-icon')),
        matching: find.byType(AnimatedContainer),
      );
      final smallIconDec =
          tester.widget<AnimatedContainer>(smallIconVisual).decoration!
              as BoxDecoration;
      expect(smallIconDec.shape, BoxShape.rectangle);
      expect(smallIconDec.borderRadius, BorderRadius.circular(LumaRadii.control));
      expect(smallIconDec.boxShadow, LumaElevation.light.control);
      expect(
        (smallIconDec.border! as Border).top.color,
        LumaSurfaces.light.controlBorder,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('accent-play'))),
        const Size(56, 56),
      );
      final accentVisual = find.descendant(
        of: find.byKey(const ValueKey('accent-play')),
        matching: find.byType(AnimatedContainer),
      );
      expect(
        (tester.widget<AnimatedContainer>(accentVisual).decoration!
                as BoxDecoration)
            .shape,
        BoxShape.circle,
      );

      final playIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('accent-play')),
          matching: find.byType(Icon),
        ),
      );
      expect(playIcon.color, LumaSurfaces.light.playIconOnPrimaryCta);

      final disabledBox = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(const ValueKey('disabled-icon')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(
        (disabledBox.decoration! as BoxDecoration).color,
        LumaSurfaces.light.sunken,
      );
      final disabledIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('disabled-icon')),
          matching: find.byType(Icon),
        ),
      );
      expect(disabledIcon.color, LumaSurfaces.light.faint);
    });

    testWidgets('variant 在 surface 与 accent 之间动态切换时不触发 BoxDecoration 断言', (
      tester,
    ) async {
      var selected = false;
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: StatefulBuilder(
            builder: (context, setState) => Center(
              child: LumaIconButton(
                icon: Icons.search_rounded,
                tooltip: '切换搜索态',
                variant: selected
                    ? LumaIconButtonVariant.accent
                    : LumaIconButtonVariant.surface,
                onPressed: () => setState(() => selected = !selected),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(LumaIconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('支持键盘焦点与 Enter/Space 激活', (tester) async {
      var activated = 0;
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.dark(),
          child: Center(
            child: LumaIconButton(
              icon: Icons.favorite_rounded,
              tooltip: '收藏',
              focusNode: focusNode,
              onPressed: () => activated++,
            ),
          ),
        ),
      );

      focusNode.requestFocus();
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activated, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(activated, 2);
    });
  });

  group('LumaPill', () {
    testWidgets('支持选中切换、elevated 与 accentSelected 配色及 48dp 触控区', (
      tester,
    ) async {
      var selected = false;
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LumaPill(
                      key: const ValueKey('filter-pill'),
                      label: '已收藏',
                      selected: selected,
                      elevated: true,
                      onTap: () => setState(() => selected = !selected),
                    ),
                    LumaPill(
                      key: const ValueKey('accent-pill'),
                      label: '正在筛选',
                      selected: true,
                      accentSelected: true,
                      onTap: () {},
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(const ValueKey('filter-pill'))).height,
        greaterThanOrEqualTo(LumaLayout.minTapTarget),
      );

      BoxDecoration pillDecoration(Key key) {
        final box = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(AnimatedContainer),
          ),
        );
        return box.decoration! as BoxDecoration;
      }

      // 未选中 elevated 使用 raised + controlBorder + 贴地微影，圆角 8dp。
      final unselectedDec = pillDecoration(const ValueKey('filter-pill'));
      expect(unselectedDec.color, LumaSurfaces.light.raised);
      expect(
        unselectedDec.borderRadius,
        BorderRadius.circular(LumaRadii.controlSmall),
      );
      expect(
        (unselectedDec.border! as Border).top.color,
        LumaSurfaces.light.controlBorder,
      );
      expect(unselectedDec.boxShadow, LumaElevation.light.control);
      expect(
        tester.getSize(
          find.descendant(
            of: find.byKey(const ValueKey('filter-pill')),
            matching: find.byType(AnimatedContainer),
          ),
        ).height,
        closeTo(LumaLayout.buttonHeightSmall, 0.5),
      );

      // 点击后选中，切换为 primaryCta
      await tester.tap(find.byKey(const ValueKey('filter-pill')));
      await tester.pumpAndSettle();
      final selectedDec = pillDecoration(const ValueKey('filter-pill'));
      expect(selectedDec.color, LumaSurfaces.light.primaryCta);

      // accentSelected 使用 accentTint 底与 accentText 字
      final accentDec = pillDecoration(const ValueKey('accent-pill'));
      expect(accentDec.color, LumaSurfaces.light.accentTint);
      final accentText = tester.widget<Text>(find.text('正在筛选'));
      expect(accentText.style?.color, LumaSurfaces.light.accentText);
    });

    testWidgets('同时提供 onTap 与 onRemove 时两者独立触发，仅提供 onRemove 时点击移除', (
      tester,
    ) async {
      var tapCount = 0;
      var removeCount = 0;
      var removeOnlyCount = 0;

      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LumaPill(
                  key: const ValueKey('split-pill'),
                  label: '动作片',
                  onTap: () => tapCount++,
                  onRemove: () => removeCount++,
                ),
                LumaPill(
                  key: const ValueKey('remove-only-pill'),
                  label: '2025',
                  onRemove: () => removeOnlyCount++,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('动作片'));
      await tester.pump();
      expect(tapCount, 1);
      expect(removeCount, 0);

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('split-pill')),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pump();
      expect(tapCount, 1);
      expect(removeCount, 1);

      await tester.tap(find.byKey(const ValueKey('remove-only-pill')));
      await tester.pump();
      expect(removeOnlyCount, 1);

      // 键盘 Tab 与 Enter 激活主体与移除动作
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tapCount, 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(removeCount, 2);
    });
  });

  group('LumaSegmented', () {
    testWidgets('点击切换滑块，滑动期间不绘制阴影，落定后淡入 card 阴影', (tester) async {
      var current = 'light';
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(LumaSpacing.md),
                  child: LumaSegmented<String>(
                    expanded: true,
                    value: current,
                    options: const [
                      LumaSegmentOption(value: 'light', label: '浅色'),
                      LumaSegmentOption(value: 'dark', label: '深色'),
                      LumaSegmentOption(value: 'system', label: '跟随系统'),
                    ],
                    onChanged: (next) => setState(() => current = next),
                  ),
                ),
              );
            },
          ),
        ),
      );

      final settledShadow = find.byKey(
        const ValueKey('luma-segmented-settled-shadow'),
      );
      expect(settledShadow, findsOneWidget);
      expect(
        tester.getSize(find.byType(LumaSegmented<String>)).height,
        greaterThanOrEqualTo(LumaLayout.minTapTarget),
      );

      // 切换至「深色」：滑动中段不绘制阴影
      await tester.tap(find.text('深色'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(current, 'dark');
      expect(settledShadow, findsNothing);

      // 150ms 滑块落定后阴影淡入
      await tester.pumpAndSettle();
      expect(settledShadow, findsOneWidget);
    });

    testWidgets('视觉轨道保持 36dp 高度居中于 48dp 触控区，与 36dp 图标按钮视觉齐平', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                LumaSegmented<String>(
                  key: const ValueKey('seg-height-check'),
                  value: 'all',
                  options: const [
                    LumaSegmentOption(value: 'all', label: '全部'),
                    LumaSegmentOption(value: 'movie', label: '电影'),
                  ],
                  onChanged: (_) {},
                ),
                const SizedBox(width: LumaSpacing.sm),
                LumaIconButton(
                  key: const ValueKey('btn-height-check'),
                  icon: Icons.search_rounded,
                  tooltip: '搜索',
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final segRect = tester.getRect(
        find.byKey(const ValueKey('seg-height-check')),
      );
      final trackBox = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('luma-segmented-track')),
      );
      expect(
        (trackBox.decoration as BoxDecoration).borderRadius,
        BorderRadius.circular(LumaRadii.control),
      );
      final trackRect = tester.getRect(
        find.byKey(const ValueKey('luma-segmented-track')),
      );
      final settledShadowBox = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('luma-segmented-settled-shadow')),
      );
      expect(
        (settledShadowBox.decoration as BoxDecoration).boxShadow,
        LumaElevation.light.control,
      );
      final circleRect = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('btn-height-check')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(segRect.height, closeTo(LumaLayout.minTapTarget, 0.5));
      expect(trackRect.height, closeTo(LumaLayout.buttonHeight, 0.5));
      expect(trackRect.top, closeTo(circleRect.top, 0.5));
      expect(trackRect.bottom, closeTo(circleRect.bottom, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('支持键盘 Tab 焦点切换与 Enter/Space 激活，并暴露独立选中语义', (
      tester,
    ) async {
      var current = 'all';
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.dark(),
          child: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: LumaSegmented<String>(
                  value: current,
                  options: const [
                    LumaSegmentOption(value: 'all', label: '全部'),
                    LumaSegmentOption(value: 'movie', label: '电影'),
                    LumaSegmentOption(value: 'series', label: '电视剧'),
                  ],
                  onChanged: (next) => setState(() => current = next),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tab 到第一项「全部」，再 Tab 到第二项「电影」，Enter 激活
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(current, 'movie');

      // 再 Tab 到第三项「电视剧」，Space 激活
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(current, 'series');

      final semantics = tester.getSemantics(find.text('电视剧'));
      expect(semantics.flagsCollection.isSelected, isNotNull);
    });

    testWidgets('disableAnimations 开启时直接落定无悬空动画', (tester) async {
      var current = 'a';
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          disableAnimations: true,
          child: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: LumaSegmented<String>(
                  expanded: true,
                  value: current,
                  options: const [
                    LumaSegmentOption(value: 'a', label: '选项一'),
                    LumaSegmentOption(value: 'b', label: '选项二'),
                  ],
                  onChanged: (next) => setState(() => current = next),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('选项二'));
      await tester.pump();
      expect(current, 'b');
      expect(
        find.byKey(const ValueKey('luma-segmented-settled-shadow')),
        findsOneWidget,
      );
    });

    testWidgets('紧凑模式切换同样满足滑动无阴影、落定淡入阴影', (tester) async {
      var current = 'all';
      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: LumaSegmented<String>(
                  expanded: false,
                  value: current,
                  options: const [
                    LumaSegmentOption(value: 'all', label: '全部'),
                    LumaSegmentOption(value: 'recent', label: '最近加入'),
                    LumaSegmentOption(value: 'fav', label: '已收藏'),
                  ],
                  onChanged: (next) => setState(() => current = next),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final settledShadow = find.byKey(
        const ValueKey('luma-segmented-settled-shadow'),
      );
      expect(settledShadow, findsOneWidget);

      await tester.tap(find.text('最近加入'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(current, 'recent');
      expect(settledShadow, findsNothing);

      await tester.pumpAndSettle();
      expect(settledShadow, findsOneWidget);
    });
  });

  group('LumaBanner', () {
    testWidgets('覆盖四种 tone 并正确触发动作与关闭回调', (tester) async {
      var retried = 0;
      var dismissed = 0;

      await tester.pumpWidget(
        _wrap(
          theme: LumaTheme.light(),
          child: ListView(
            padding: const EdgeInsets.all(LumaSpacing.md),
            children: [
              const LumaBanner(
                title: '已切换至局域网直连',
                message: '当前播放延迟更低。',
                tone: LumaBannerTone.info,
              ),
              const SizedBox(height: LumaSpacing.xs),
              const LumaBanner(
                title: '字幕编码存在异常',
                tone: LumaBannerTone.warning,
              ),
              const SizedBox(height: LumaSpacing.xs),
              LumaBanner(
                title: '媒体库刷新失败',
                message: '保留上次成功加载的列表。',
                tone: LumaBannerTone.error,
                actionLabel: '重试',
                onAction: () => retried++,
                onDismiss: () => dismissed++,
              ),
              const SizedBox(height: LumaSpacing.xs),
              const LumaBanner(
                title: '正在扫描新增影片',
                tone: LumaBannerTone.progress,
              ),
            ],
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.getSize(find.byType(CircularProgressIndicator)),
        const Size(18, 18),
      );

      await tester.tap(find.text('重试'));
      await tester.pump();
      expect(retried, 1);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      expect(dismissed, 1);
    });
  });
}
