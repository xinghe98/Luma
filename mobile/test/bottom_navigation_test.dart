// 普通端导航与搜索返回测试：底栏四槽位与滑动胶囊、宽屏侧栏布局与键盘激活、
// 隐藏搜索分支的返回路径。组件级用例驱动 AdaptiveAppNavigation，壳层用例走真实路由。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_router.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/features/shell/app_destination.dart';
import 'package:luma/features/shell/widgets/adaptive_app_navigation.dart';
import 'package:luma/features/shell/widgets/navigation_item.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  group('bottom navigation', () {
    testWidgets('390×844 恰好四个带文字的主目的地槽位', (tester) async {
      _setSurface(tester, const Size(390, 844));
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();

      final surface = tester.getRect(
        find.byKey(const ValueKey('bottom-navigation-surface')),
      );
      expect(surface.width, 390);
      expect(
        find.byKey(const ValueKey('bottom-nav-slot-search')),
        findsNothing,
      );
      final slots = _slotRects(tester);
      expect(slots, hasLength(4));
      for (final entry in AppDestination.primaryDestinations.indexed) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('bottom-nav-${entry.$2.routeName}')),
            matching: find.text(entry.$2.label),
          ),
          findsOneWidget,
        );
        final slot = slots[entry.$1];
        expect(slot.width, closeTo(390 / 4, 0.01));
        expect(slot.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      }
      expect(AppDestination.primaryDestinations.map((d) => d.label), [
        '首页',
        '影视',
        '照片',
        '设置',
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('点照片后激活照片分支，指示器居中于照片槽位', (tester) async {
      _setSurface(tester, const Size(390, 844));
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('bottom-nav-photos')));
      await tester.pumpAndSettle();

      expect(
        find.text('content-${AppDestination.photos.index}'),
        findsOneWidget,
      );
      final photoSlot = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-slot-photos')),
      );
      expect(
        (_indicatorRect(tester).center.dx - photoSlot.center.dx).abs(),
        lessThan(1),
      );
      expect(_slotSelected(tester, AppDestination.photos), isTrue);
    });

    testWidgets('320 宽窄屏标签不溢出', (tester) async {
      _setSurface(tester, const Size(320, 720));
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bottom-nav-settings')));
      await tester.pumpAndSettle();
      final surface = tester.getRect(
        find.byKey(const ValueKey('bottom-navigation-surface')),
      );
      final indicator = _indicatorRect(tester);
      expect(indicator.right, lessThanOrEqualTo(surface.right));
      expect(tester.takeException(), isNull);
    });

    testWidgets('仅在切换到新标签时触发轻触感', (tester) async {
      _setSurface(tester, const Size(390, 844));
      final calls = _recordPlatformCalls(tester);
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('bottom-nav-photos')));
      await tester.pump();
      expect(_hapticCalls(calls), hasLength(1));
      await tester.tap(find.byKey(const ValueKey('bottom-nav-photos')));
      await tester.pump();
      expect(_hapticCalls(calls), hasLength(1));
    });

    testWidgets('减少动画时指示器一帧内到位', (tester) async {
      _setSurface(tester, const Size(390, 844));
      await tester.pumpWidget(
        const _NavigationHarness(disableAnimations: true),
      );
      final initialLeft = _indicatorRect(tester).left;
      await tester.tap(find.byKey(const ValueKey('bottom-nav-videos')));
      await tester.pump();
      expect(_indicatorRect(tester).left, greaterThan(initialLeft));
      final videoSlot = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-slot-videos')),
      );
      expect(
        (_indicatorRect(tester).center.dx - videoSlot.center.dx).abs(),
        lessThan(0.5),
      );
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(
              find.byKey(
                const ValueKey('bottom-navigation-indicator-animation'),
              ),
            )
            .duration,
        Duration.zero,
      );
    });

    testWidgets('390×844 点击切换首帧即同步选中态，胶囊由 Transform 平移且锚点不变', (tester) async {
      _setSurface(tester, const Size(390, 844));
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();

      const surfaceKey = ValueKey('bottom-navigation-surface');
      const animationKey = ValueKey('bottom-navigation-indicator-animation');
      const indicatorKey = ValueKey('bottom-navigation-indicator');
      final positionedFinder = _indicatorPositionedFinder(
        surfaceKey: surfaceKey,
        animationKey: animationKey,
      );
      final transformFinder = _indicatorTransformFinder(
        animationKey: animationKey,
        indicatorKey: indicatorKey,
      );

      expect(positionedFinder, findsOneWidget);
      expect(transformFinder, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(animationKey),
          matching: find.byType(Positioned),
        ),
        findsNothing,
      );

      final slots = _slotRects(tester);
      final anchorPositioned = tester.widget<Positioned>(positionedFinder);
      final initialRect = _indicatorRect(tester);
      expect(_indicatorTranslation(tester, transformFinder), Offset.zero);
      expect((initialRect.center.dx - slots[0].center.dx).abs(), lessThan(0.5));

      // 点击照片后首帧即更新视觉/语义选中态并启动胶囊动画，无需额外空帧。
      await tester.tap(find.byKey(const ValueKey('bottom-nav-photos')));
      await tester.pump();

      expect(
        find.text('content-${AppDestination.photos.index}'),
        findsOneWidget,
      );
      expect(_slotSelected(tester, AppDestination.photos), isTrue);
      expect(_slotSelected(tester, AppDestination.home), isFalse);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('bottom-nav-photos')),
          matching: find.byIcon(AppDestination.photos.selectedIcon),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('bottom-nav-home')),
          matching: find.byIcon(AppDestination.home.icon),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(find.byKey(animationKey))
            .tween
            .end,
        2.0,
      );

      // 不插空帧直接推进半程：胶囊已随 Transform 滑至中点，Positioned 锚点保持不变。
      final halfDuration = LumaMotion.navigation ~/ 2;
      final progress = LumaMotion.standard.transform(
        halfDuration.inMicroseconds / LumaMotion.navigation.inMicroseconds,
      );
      final totalDx = slots[2].center.dx - slots[0].center.dx;
      await tester.pump(halfDuration);

      _expectSamePositioned(
        tester.widget<Positioned>(positionedFinder),
        anchorPositioned,
      );
      final midOffset = _indicatorTranslation(tester, transformFinder);
      expect(midOffset.dx, closeTo(totalDx * progress, 0.5));
      expect(midOffset.dy, closeTo(0, 0.01));
      final midRect = _indicatorRect(tester);
      expect(
        midRect.center.dx,
        closeTo(slots[0].center.dx + totalDx * progress, 0.5),
      );
      expect(midRect.size, initialRect.size);

      // 推进剩余时长到达终点：落位精准且 Positioned 仍未变动。
      await tester.pump(LumaMotion.navigation - halfDuration);

      _expectSamePositioned(
        tester.widget<Positioned>(positionedFinder),
        anchorPositioned,
      );
      final endOffset = _indicatorTranslation(tester, transformFinder);
      expect(endOffset.dx, closeTo(totalDx, 0.5));
      expect(endOffset.dy, closeTo(0, 0.01));
      final endRect = _indicatorRect(tester);
      expect((endRect.center.dx - slots[2].center.dx).abs(), lessThan(0.5));
      expect(endRect.size, initialRect.size);
      expect(tester.takeException(), isNull);
    });

    testWidgets('搜索分支上不画指示器、四项都未选中', (tester) async {
      _setSurface(tester, const Size(390, 844));
      await tester.pumpWidget(
        _NavigationHarness(initialIndex: AppDestination.search.index),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('bottom-navigation-indicator')),
        findsNothing,
      );
      for (final destination in AppDestination.primaryDestinations) {
        expect(_slotSelected(tester, destination), isFalse);
      }
    });

    testWidgets('960×640 收起侧栏：四个目的地、设置固定底部、无搜索入口', (tester) async {
      _setSurface(tester, const Size(960, 640));
      final calls = _recordPlatformCalls(tester);
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('bottom-navigation-surface')),
        findsNothing,
      );
      final surface = tester.getRect(
        find.byKey(const ValueKey('rail-navigation-surface')),
      );
      expect(surface.width, LumaLayout.navigationRailWidth);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('rail-navigation-surface')),
          matching: find.byIcon(Icons.search_rounded),
        ),
        findsNothing,
      );
      final slots = _railSlotRects(tester);
      expect(slots, hasLength(4));
      for (final slot in slots) {
        expect(slot.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      }
      // 设置贴底，与内容目的地之间留出空白。
      expect(slots.last.bottom, closeTo(640 - LumaSpacing.md, 0.01));
      expect(slots.last.top, greaterThan(slots[2].bottom));

      await tester.tap(find.byKey(const ValueKey('rail-nav-photos')));
      await tester.pumpAndSettle();
      expect(
        find.text('content-${AppDestination.photos.index}'),
        findsOneWidget,
      );
      final indicator = tester.getRect(
        find.byKey(const ValueKey('rail-navigation-indicator')),
      );
      expect((indicator.center.dy - slots[2].center.dy).abs(), lessThan(12));
      expect(_hapticCalls(calls), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('1280×800 展开侧栏：文字同行、胶囊落在选中项、Tab+Enter 可切换', (tester) async {
      _setSurface(tester, const Size(1280, 800));
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();

      final surface = tester.getRect(
        find.byKey(const ValueKey('rail-navigation-surface')),
      );
      expect(surface.width, LumaLayout.navigationRailExtendedWidth);
      final homeSlot = tester.getRect(
        find.byKey(const ValueKey('rail-nav-slot-home')),
      );
      final homeIcon = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('rail-nav-slot-home')),
          matching: find.byType(Icon),
        ),
      );
      final homeLabel = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('rail-nav-slot-home')),
          matching: find.text('首页'),
        ),
      );
      expect((homeIcon.center.dy - homeLabel.center.dy).abs(), lessThan(1));
      expect(homeLabel.left, greaterThan(homeIcon.right));
      final indicator = tester.getRect(
        find.byKey(const ValueKey('rail-navigation-indicator')),
      );
      expect((indicator.center.dy - homeSlot.center.dy).abs(), lessThan(1));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.text('content-${AppDestination.videos.index}'),
        findsOneWidget,
      );
      expect(_railSlotSelected(tester, AppDestination.videos), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('1280×800 键盘与点击切换首帧启动，侧栏胶囊由 Transform 平移且锚点不变', (tester) async {
      _setSurface(tester, const Size(1280, 800));
      await tester.pumpWidget(const _NavigationHarness());
      await tester.pumpAndSettle();

      const surfaceKey = ValueKey('rail-navigation-surface');
      const animationKey = ValueKey('rail-navigation-indicator-animation');
      const indicatorKey = ValueKey('rail-navigation-indicator');
      final positionedFinder = _indicatorPositionedFinder(
        surfaceKey: surfaceKey,
        animationKey: animationKey,
      );
      final transformFinder = _indicatorTransformFinder(
        animationKey: animationKey,
        indicatorKey: indicatorKey,
      );

      expect(positionedFinder, findsOneWidget);
      expect(transformFinder, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(animationKey),
          matching: find.byType(Positioned),
        ),
        findsNothing,
      );

      final slots = _railSlotRects(tester);
      final anchorPositioned = tester.widget<Positioned>(positionedFinder);
      final initialRect = _railIndicatorRect(tester);
      expect(_indicatorTranslation(tester, transformFinder), Offset.zero);
      expect((initialRect.center.dy - slots[0].center.dy).abs(), lessThan(0.5));

      // Tab 移焦到影视后按 Enter，首帧即更新视觉/语义选中态并启动胶囊平移。
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(
        find.text('content-${AppDestination.videos.index}'),
        findsOneWidget,
      );
      expect(_railSlotSelected(tester, AppDestination.videos), isTrue);
      expect(_railSlotSelected(tester, AppDestination.home), isFalse);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('rail-nav-videos')),
          matching: find.byIcon(AppDestination.videos.selectedIcon),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('rail-nav-home')),
          matching: find.byIcon(AppDestination.home.icon),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(find.byKey(animationKey))
            .tween
            .end,
        1.0,
      );

      final halfDuration = LumaMotion.navigation ~/ 2;
      final progress = LumaMotion.standard.transform(
        halfDuration.inMicroseconds / LumaMotion.navigation.inMicroseconds,
      );
      final videosDy = slots[1].center.dy - slots[0].center.dy;
      await tester.pump(halfDuration);

      _expectSamePositioned(
        tester.widget<Positioned>(positionedFinder),
        anchorPositioned,
      );
      final midOffset = _indicatorTranslation(tester, transformFinder);
      expect(midOffset.dx, closeTo(0, 0.01));
      expect(midOffset.dy, closeTo(videosDy * progress, 0.5));
      final midRect = _railIndicatorRect(tester);
      expect(
        midRect.center.dy,
        closeTo(slots[0].center.dy + videosDy * progress, 0.5),
      );
      expect(midRect.size, initialRect.size);

      await tester.pump(LumaMotion.navigation - halfDuration);

      _expectSamePositioned(
        tester.widget<Positioned>(positionedFinder),
        anchorPositioned,
      );
      final videosEndOffset = _indicatorTranslation(tester, transformFinder);
      expect(videosEndOffset.dx, closeTo(0, 0.01));
      expect(videosEndOffset.dy, closeTo(videosDy, 0.5));
      final videosEndRect = _railIndicatorRect(tester);
      expect(
        (videosEndRect.center.dy - slots[1].center.dy).abs(),
        lessThan(0.5),
      );
      expect(videosEndRect.size, initialRect.size);

      // 跨槽位点击贴底的设置项：验证非等距槽位分段插值中点与终点落位精准。
      await tester.tap(find.byKey(const ValueKey('rail-nav-settings')));
      await tester.pump();

      expect(_railSlotSelected(tester, AppDestination.settings), isTrue);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('rail-nav-settings')),
          matching: find.byIcon(AppDestination.settings.selectedIcon),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(find.byKey(animationKey))
            .tween
            .end,
        3.0,
      );

      await tester.pump(halfDuration);
      _expectSamePositioned(
        tester.widget<Positioned>(positionedFinder),
        anchorPositioned,
      );
      final midSlot = 1.0 + 2.0 * progress;
      final lower = midSlot.floor();
      final upper = midSlot.ceil();
      final expectedMidCenterY =
          slots[lower].center.dy +
          (slots[upper].center.dy - slots[lower].center.dy) * (midSlot - lower);
      final settingsMidOffset = _indicatorTranslation(tester, transformFinder);
      expect(settingsMidOffset.dx, closeTo(0, 0.01));
      expect(
        settingsMidOffset.dy,
        closeTo(expectedMidCenterY - slots[0].center.dy, 0.5),
      );
      expect(
        _railIndicatorRect(tester).center.dy,
        closeTo(expectedMidCenterY, 0.5),
      );

      await tester.pump(LumaMotion.navigation - halfDuration);
      _expectSamePositioned(
        tester.widget<Positioned>(positionedFinder),
        anchorPositioned,
      );
      final settingsDy = slots[3].center.dy - slots[0].center.dy;
      final settingsEndOffset = _indicatorTranslation(tester, transformFinder);
      expect(settingsEndOffset.dx, closeTo(0, 0.01));
      expect(settingsEndOffset.dy, closeTo(settingsDy, 0.5));
      final settingsEndRect = _railIndicatorRect(tester);
      expect(
        (settingsEndRect.center.dy - slots[3].center.dy).abs(),
        lessThan(0.5),
      );
      expect(settingsEndRect.size, initialRect.size);
      expect(tester.takeException(), isNull);
    });

    testWidgets('侧栏在搜索分支上不画胶囊，深色主题无溢出', (tester) async {
      _setSurface(tester, const Size(1280, 800));
      await tester.pumpWidget(
        _NavigationHarness(
          initialIndex: AppDestination.search.index,
          dark: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('rail-navigation-indicator')),
        findsNothing,
      );
      for (final destination in AppDestination.primaryDestinations) {
        expect(_railSlotSelected(tester, destination), isFalse);
      }
      expect(tester.takeException(), isNull);
    });

    for (final dark in [false, true]) {
      testWidgets('手机空气感底栏无顶线硬边且叠加 20dp 渐隐层 dark=$dark', (tester) async {
        _setSurface(tester, const Size(390, 844));
        await tester.pumpWidget(_NavigationHarness(dark: dark));
        await tester.pumpAndSettle();

        final surfaces = dark ? LumaSurfaces.dark : LumaSurfaces.light;
        final surfaceFinder = find.byKey(
          const ValueKey('bottom-navigation-surface'),
        );
        final surfaceBox = tester.widget<DecoratedBox>(surfaceFinder);
        final surfaceDecoration = surfaceBox.decoration as BoxDecoration;
        expect(surfaceDecoration.border, isNull);
        expect(surfaceDecoration.color, surfaces.surface);
        final surfaceRect = tester.getRect(surfaceFinder);
        expect(surfaceRect.height, LumaLayout.navigationBarHeight);

        final fadeFinder = find.byKey(
          const ValueKey('bottom-navigation-edge-fade'),
        );
        expect(fadeFinder, findsOneWidget);
        expect(
          find.ancestor(of: fadeFinder, matching: find.byType(IgnorePointer)),
          findsWidgets,
        );
        final fadeRect = tester.getRect(fadeFinder);
        expect(fadeRect.height, closeTo(20, 0.01));
        expect(fadeRect.width, closeTo(390, 0.01));
        expect(fadeRect.bottom, closeTo(surfaceRect.top, 0.01));

        final fadeDecoration =
            tester.widget<DecoratedBox>(fadeFinder).decoration as BoxDecoration;
        final gradient = fadeDecoration.gradient as LinearGradient;
        expect(gradient.colors, [
          surfaces.surface.withValues(alpha: 0),
          surfaces.surface,
        ]);

        // 校验中性胶囊与选中/未选中前景色使用 LumaSurfaces 令牌。
        final indicatorBox = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(const ValueKey('bottom-navigation-indicator')),
            matching: find.byType(DecoratedBox),
          ),
        );
        final indicatorDecoration = indicatorBox.decoration as BoxDecoration;
        expect(
          indicatorDecoration.color,
          NavigationCapsule.resolveColor(surfaces, elevated: false),
        );
        expect(indicatorDecoration.boxShadow, isEmpty);
        final selectedIcon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const ValueKey('bottom-nav-home')),
            matching: find.byType(Icon),
          ),
        );
        final unselectedIcon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const ValueKey('bottom-nav-videos')),
            matching: find.byType(Icon),
          ),
        );
        expect(selectedIcon.color, surfaces.ink);
        expect(unselectedIcon.color, surfaces.muted);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (label, size, extended) in [
      ('960×640 收起侧栏', const Size(960, 640), false),
      ('1280×800 展开侧栏', const Size(1280, 800), true),
    ]) {
      for (final dark in [false, true]) {
        testWidgets('$label 展示浮起圆角主面板且侧栏无右硬边 dark=$dark', (tester) async {
          _setSurface(tester, size);
          await tester.pumpWidget(_NavigationHarness(dark: dark));
          await tester.pumpAndSettle();

          final surfaces = dark ? LumaSurfaces.dark : LumaSurfaces.light;
          final elevation = dark ? LumaElevation.dark : LumaElevation.light;

          final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
          expect(scaffold.backgroundColor, surfaces.railCanvas);

          final railFinder = find.byKey(
            const ValueKey('rail-navigation-surface'),
          );
          final railDecoration =
              tester.widget<DecoratedBox>(railFinder).decoration
                  as BoxDecoration;
          expect(railDecoration.color, surfaces.railCanvas);
          expect(railDecoration.border, isNull);
          final railRect = tester.getRect(railFinder);
          expect(
            railRect.width,
            extended
                ? LumaLayout.navigationRailExtendedWidth
                : LumaLayout.navigationRailWidth,
          );

          final panelFinder = find.byKey(
            const ValueKey('desktop-content-panel'),
          );
          expect(panelFinder, findsOneWidget);
          final panelDecoration =
              tester.widget<DecoratedBox>(panelFinder).decoration
                  as BoxDecoration;
          expect(panelDecoration.color, surfaces.canvas);
          expect(
            panelDecoration.borderRadius,
            BorderRadius.circular(LumaLayout.desktopPanelRadius),
          );
          expect(panelDecoration.boxShadow, elevation.float);
          // 底层不重复画描边，避免深色半透明 1px 边缘在前景/背景叠加发亮。
          expect(panelDecoration.border, isNull);
          final foregroundBorderBoxes = tester
              .widgetList<DecoratedBox>(
                find.descendant(
                  of: panelFinder,
                  matching: find.byWidgetPredicate(
                    (w) =>
                        w is DecoratedBox &&
                        w.position == DecorationPosition.foreground &&
                        w.decoration is BoxDecoration &&
                        (w.decoration as BoxDecoration).border ==
                            Border.all(color: surfaces.panelBorder),
                  ),
                ),
              )
              .toList();
          expect(foregroundBorderBoxes.length, dark ? 1 : 0);

          final clip = tester.widget<ClipRRect>(
            find.descendant(of: panelFinder, matching: find.byType(ClipRRect)),
          );
          expect(
            clip.borderRadius,
            BorderRadius.circular(LumaLayout.desktopPanelRadius),
          );
          expect(clip.clipBehavior, Clip.antiAlias);

          final panelRect = tester.getRect(panelFinder);
          expect(panelRect.left, closeTo(railRect.right, 0.01));
          expect(panelRect.top, closeTo(LumaLayout.desktopPanelInset, 0.01));
          expect(
            panelRect.right,
            closeTo(size.width - LumaLayout.desktopPanelInset, 0.01),
          );
          expect(
            panelRect.bottom,
            closeTo(size.height - LumaLayout.desktopPanelInset, 0.01),
          );

          // 校验宽屏侧栏中性浮起胶囊与选中/未选中图标前景色。
          final railIndicatorBox = tester.widget<DecoratedBox>(
            find.descendant(
              of: find.byKey(const ValueKey('rail-navigation-indicator')),
              matching: find.byType(DecoratedBox),
            ),
          );
          final railIndicatorDecoration =
              railIndicatorBox.decoration as BoxDecoration;
          expect(
            railIndicatorDecoration.color,
            NavigationCapsule.resolveColor(surfaces, elevated: true),
          );
          expect(
            railIndicatorDecoration.boxShadow,
            dark ? isEmpty : elevation.card,
          );
          final railSelectedIcon = tester.widget<Icon>(
            find.descendant(
              of: find.byKey(const ValueKey('rail-nav-home')),
              matching: find.byType(Icon),
            ),
          );
          final railUnselectedIcon = tester.widget<Icon>(
            find.descendant(
              of: find.byKey(const ValueKey('rail-nav-videos')),
              matching: find.byType(Icon),
            ),
          );
          expect(railSelectedIcon.color, surfaces.ink);
          expect(railUnselectedIcon.color, surfaces.muted);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('960×640 传入 onOpenSearch 时显示居中 44dp 圆形搜索按钮且不与槽位重叠', (
      tester,
    ) async {
      _setSurface(tester, const Size(960, 640));
      var searchOpens = 0;
      await tester.pumpWidget(
        _NavigationHarness(onOpenSearch: () => searchOpens++),
      );
      await tester.pumpAndSettle();

      final searchEntry = find.byKey(const ValueKey('rail-search-entry'));
      expect(searchEntry, findsOneWidget);
      final buttonFinder = find.descendant(
        of: searchEntry,
        matching: find.byType(LumaIconButton),
      );
      expect(buttonFinder, findsOneWidget);
      final button = tester.widget<LumaIconButton>(buttonFinder);
      expect(button.variant, LumaIconButtonVariant.surface);
      expect(button.icon, Icons.search_rounded);
      expect(button.tooltip, '搜索');
      expect(button.size, LumaLayout.iconButtonSize);

      final searchRect = tester.getRect(searchEntry);
      final railRect = tester.getRect(
        find.byKey(const ValueKey('rail-navigation-surface')),
      );
      final slots = _railSlotRects(tester);
      expect(searchRect.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      expect(searchRect.bottom, lessThanOrEqualTo(slots.first.top));
      expect(slots.last.top, greaterThan(slots[2].bottom));
      expect(
        (tester.getRect(buttonFinder).center.dx - railRect.center.dx).abs(),
        lessThan(0.5),
      );
      final indicator = _railIndicatorRect(tester);
      expect((indicator.center.dy - slots.first.center.dy).abs(), lessThan(12));

      await tester.tap(searchEntry);
      await tester.pump();
      expect(searchOpens, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(searchOpens, 2);
      expect(tester.takeException(), isNull);
    });

    for (final dark in [false, true]) {
      testWidgets('1280×800 传入 onOpenSearch 时展开搜索胶囊支持点击与键盘激活 dark=$dark', (
        tester,
      ) async {
        _setSurface(tester, const Size(1280, 800));
        var searchOpens = 0;
        await tester.pumpWidget(
          _NavigationHarness(dark: dark, onOpenSearch: () => searchOpens++),
        );
        await tester.pumpAndSettle();

        final searchEntry = find.byKey(const ValueKey('rail-search-entry'));
        expect(searchEntry, findsOneWidget);
        expect(
          find.descendant(of: searchEntry, matching: find.text('搜索')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: searchEntry, matching: find.text('Ctrl F')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: searchEntry,
            matching: find.byIcon(Icons.search_rounded),
          ),
          findsOneWidget,
        );

        final searchRect = tester.getRect(searchEntry);
        final slots = _railSlotRects(tester);
        expect(
          searchRect.height,
          greaterThanOrEqualTo(LumaLayout.minTapTarget),
        );
        expect(searchRect.bottom, lessThanOrEqualTo(slots.first.top));
        expect(slots.last.top, greaterThan(slots[2].bottom));
        final indicator = _railIndicatorRect(tester);
        expect(
          (indicator.center.dy - slots.first.center.dy).abs(),
          lessThan(1),
        );

        await tester.tap(searchEntry);
        await tester.pump();
        expect(searchOpens, 1);

        // 首个 Tab 落在搜索入口，Enter 触发搜索；继续 Tab 到影视可正常切换。
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(searchOpens, 2);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(
          find.text('content-${AppDestination.videos.index}'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('search return', () {
    testWidgets('首页顶栏搜索进入搜索分支，返回按钮回到首页', (tester) async {
      _setSurface(tester, const Size(390, 844));
      final harness = await _pumpShell(tester);

      await tester.tap(
        find
            .descendant(
              of: find.byType(Scaffold).first,
              matching: find.byTooltip('搜索'),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.search.path);
      expect(
        find.byKey(const ValueKey('bottom-navigation-indicator')),
        findsNothing,
      );
      final back = find.byTooltip('返回');
      expect(back, findsOneWidget);

      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.home.path);
    });

    testWidgets('照片分支 Ctrl+F 后系统 Back 回到照片', (tester) async {
      _setSurface(tester, const Size(390, 844));
      final harness = await _pumpShell(tester);

      await tester.tap(find.byKey(const ValueKey('bottom-nav-photos')));
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.photos.path);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.search.path);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.photos.path);
    });

    testWidgets('宽屏壳层 960×640 点击侧栏搜索按钮进入搜索，返回回到来源主分支', (tester) async {
      _setSurface(tester, const Size(960, 640));
      final harness = await _pumpShell(tester);

      expect(
        find.byKey(const ValueKey('desktop-content-panel')),
        findsOneWidget,
      );
      final searchEntry = find.byKey(const ValueKey('rail-search-entry'));
      expect(searchEntry, findsOneWidget);

      await tester.tap(searchEntry);
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.search.path);
      expect(
        find.byKey(const ValueKey('rail-navigation-indicator')),
        findsNothing,
      );

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.home.path);
      expect(tester.takeException(), isNull);
    });

    testWidgets('宽屏壳层 1280×800 侧栏搜索胶囊可点击与键盘激活进入搜索', (tester) async {
      _setSurface(tester, const Size(1280, 800));
      final harness = await _pumpShell(tester);

      expect(
        find.byKey(const ValueKey('desktop-content-panel')),
        findsOneWidget,
      );
      final searchEntry = find.byKey(const ValueKey('rail-search-entry'));
      expect(searchEntry, findsOneWidget);
      expect(
        find.descendant(of: searchEntry, matching: find.text('Ctrl F')),
        findsOneWidget,
      );

      await tester.tap(searchEntry);
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.search.path);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.home.path);

      // 键盘 Tab 聚焦侧栏搜索入口后按 Enter 同样进入 /search。
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.search.path);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(harness.currentPath, AppDestination.home.path);
      expect(tester.takeException(), isNull);
    });
  });
}

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

List<MethodCall> _recordPlatformCalls(WidgetTester tester) {
  final calls = <MethodCall>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    calls.add(call);
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}

List<MethodCall> _hapticCalls(List<MethodCall> calls) => calls
    .where((call) => call.method == 'HapticFeedback.vibrate')
    .toList(growable: false);

List<Rect> _slotRects(WidgetTester tester) => AppDestination.primaryDestinations
    .map(
      (destination) => tester.getRect(
        find.byKey(ValueKey('bottom-nav-slot-${destination.routeName}')),
      ),
    )
    .toList(growable: false);

Rect _indicatorRect(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('bottom-navigation-indicator')));

Rect _railIndicatorRect(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('rail-navigation-indicator')));

/// 定位外层栏内包裹指示器动画的固定锚点 Positioned。
Finder _indicatorPositionedFinder({
  required Key surfaceKey,
  required Key animationKey,
}) => find.descendant(
  of: find.byKey(surfaceKey),
  matching: find.ancestor(
    of: find.byKey(animationKey),
    matching: find.byType(Positioned),
  ),
);

/// 定位动画构建器内包裹指示器胶囊的平移 Transform。
Finder _indicatorTransformFinder({
  required Key animationKey,
  required Key indicatorKey,
}) => find.descendant(
  of: find.byKey(animationKey),
  matching: find.ancestor(
    of: find.byKey(indicatorKey),
    matching: find.byType(Transform),
  ),
);

void _expectSamePositioned(Positioned actual, Positioned expected) {
  expect(actual.left, expected.left);
  expect(actual.top, expected.top);
  expect(actual.right, expected.right);
  expect(actual.bottom, expected.bottom);
  expect(actual.width, expected.width);
  expect(actual.height, expected.height);
}

Offset _indicatorTranslation(WidgetTester tester, Finder transformFinder) {
  final offset = MatrixUtils.getAsTranslation(
    tester.widget<Transform>(transformFinder).transform,
  );
  expect(offset, isNotNull);
  return offset!;
}

List<Rect> _railSlotRects(WidgetTester tester) => AppDestination
    .primaryDestinations
    .map(
      (destination) => tester.getRect(
        find.byKey(ValueKey('rail-nav-slot-${destination.routeName}')),
      ),
    )
    .toList(growable: false);

bool _railSlotSelected(WidgetTester tester, AppDestination destination) =>
    tester
        .widget<Semantics>(
          find.byKey(ValueKey('rail-nav-${destination.routeName}')),
        )
        .properties
        .selected!;

bool _slotSelected(WidgetTester tester, AppDestination destination) => tester
    .widget<Semantics>(
      find.byKey(ValueKey('bottom-nav-${destination.routeName}')),
    )
    .properties
    .selected!;

class _ShellHarness {
  _ShellHarness(this.router);

  final GoRouter router;

  String get currentPath => router.routerDelegate.currentConfiguration.uri.path;
}

/// 用 mock 依赖启动真实路由与壳层，不连接任何真实服务器。
Future<_ShellHarness> _pumpShell(WidgetTester tester) async {
  final dependencies = AppDependencies(
    mediaRepository: MockMediaRepository(),
    connectionService: MockConnectionService(),
  );
  dependencies.session.connect(
    const ServerProfile(
      name: 'server.local',
      address: 'http://server.local:8080',
      token: 'token',
      hostName: 'server.local',
    ),
  );
  final router = createAppRouter(dependencies)..go(AppDestination.home.path);
  addTearDown(router.dispose);
  addTearDown(dependencies.dispose);
  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp.router(theme: LumaTheme.light(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return _ShellHarness(router);
}

class _NavigationHarness extends StatefulWidget {
  const _NavigationHarness({
    this.disableAnimations = false,
    this.initialIndex = 0,
    this.dark = false,
    this.onOpenSearch,
  });

  final bool disableAnimations;
  final int initialIndex;
  final bool dark;
  final VoidCallback? onOpenSearch;

  @override
  State<_NavigationHarness> createState() => _NavigationHarnessState();
}

class _NavigationHarnessState extends State<_NavigationHarness> {
  late var _selectedIndex = widget.initialIndex;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: widget.dark ? LumaTheme.dark() : LumaTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: widget.disableAnimations),
        child: AdaptiveAppNavigation(
          selectedIndex: _selectedIndex,
          onSelect: (value) => setState(() => _selectedIndex = value),
          onOpenSearch: widget.onOpenSearch,
          content: Center(child: Text('content-$_selectedIndex')),
        ),
      ),
    );
  }
}
