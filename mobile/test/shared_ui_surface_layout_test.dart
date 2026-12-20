// 轻影 S1-a 表面与布局原语综合测试：覆盖页面骨架、顶栏、表面、分区、分组行、开关与信息卡。
// 验证深浅主题、320×640 / 1280×800 视口、1.0 / 1.3 / 2.0 文字缩放零溢出、48dp 触控区、
// 点击与键盘激活路径，以及详情浮起返回钮在深色主题下的近白底深色图标视觉不变量。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/shared/ui/luma_group.dart';
import 'package:luma/shared/ui/luma_icon_button.dart';
import 'package:luma/shared/ui/luma_key_value_list.dart';
import 'package:luma/shared/ui/luma_page.dart';
import 'package:luma/shared/ui/luma_section.dart';
import 'package:luma/shared/ui/luma_segmented.dart';
import 'package:luma/shared/ui/luma_surface.dart';
import 'package:luma/shared/ui/luma_top_bar.dart';

/// 配置隔离测试视口、文字缩放与轻影主题，并在测试结束时恢复默认窗口状态。
Future<void> _pumpThemed(
  WidgetTester tester, {
  required Widget child,
  Brightness brightness = Brightness.light,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final theme = brightness == Brightness.dark
      ? LumaTheme.dark()
      : LumaTheme.light();

  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      builder: (context, home) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: home!,
      ),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('LumaPageMetrics 与 LumaPage', () {
    test('边距与限宽纯按局部宽度计算且无负值', () {
      expect(LumaPageMetrics.horizontalPadding(320), LumaLayout.pagePaddingH);
      expect(
        LumaPageMetrics.horizontalPadding(600),
        LumaLayout.pagePaddingTabletH,
      );
      expect(
        LumaPageMetrics.horizontalPadding(840),
        LumaLayout.pagePaddingWideH,
      );

      // 320px 手机端保留 20px 边距，内容宽度 280px。
      expect(LumaPageMetrics.sideInset(320), 20);
      expect(LumaPageMetrics.contentWidth(320), 280);

      // 1280px 桌面端在 compact(720) 档位下居中，两侧各留 280px。
      expect(
        LumaPageMetrics.sideInset(
          1280,
          maxWidth: LumaPageWidth.compact.maxWidth,
        ),
        280,
      );
      expect(
        LumaPageMetrics.contentWidth(
          1280,
          maxWidth: LumaPageWidth.compact.maxWidth,
        ),
        720,
      );

      // 1600px 超宽屏在 standard(1280) 档位下限宽 1280px。
      expect(
        LumaPageMetrics.sideInset(
          1600,
          maxWidth: LumaPageWidth.standard.maxWidth,
        ),
        160,
      );
      expect(
        LumaPageMetrics.contentWidth(
          1600,
          maxWidth: LumaPageWidth.standard.maxWidth,
        ),
        1280,
      );

      // 极端窄宽度不产生负数。
      expect(LumaPageMetrics.sideInset(0), 0);
      expect(LumaPageMetrics.contentWidth(0), 0);
      expect(LumaPageMetrics.sideInset(20), 10);
      expect(LumaPageMetrics.contentWidth(20), 0);
    });

    testWidgets('LumaPage 在窄屏与宽屏下按档位居中限宽并渲染 canvas 底色', (tester) async {
      const bodyKey = Key('page-body');

      // 宽屏 1280×800 + compact(720)：居中限宽 720px，两侧留白 280px。
      await _pumpThemed(
        tester,
        brightness: Brightness.dark,
        size: const Size(1280, 800),
        child: const LumaPage(
          width: LumaPageWidth.compact,
          useSafeArea: false,
          child: SizedBox(key: bodyKey, height: 120),
        ),
      );

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, LumaSurfaces.dark.canvas);

      final wideRect = tester.getRect(find.byKey(bodyKey));
      expect(wideRect.width, 720);
      expect(wideRect.left, 280);
      expect(wideRect.right, 1000);

      // 窄屏 320×640 + standard(1280)：左右 20px 边距，内容宽 280px。
      await _pumpThemed(
        tester,
        brightness: Brightness.light,
        size: const Size(320, 640),
        child: const LumaPage(
          width: LumaPageWidth.standard,
          useSafeArea: false,
          child: SizedBox(key: bodyKey, height: 120),
        ),
      );

      final lightScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(lightScaffold.backgroundColor, LumaSurfaces.light.canvas);

      final narrowRect = tester.getRect(find.byKey(bodyKey));
      expect(narrowRect.width, 280);
      expect(narrowRect.left, 20);
      expect(narrowRect.right, 300);
    });

    testWidgets('LumaPage.slivers 对齐 LumaSliverTopBar 且支持下拉刷新与控制器', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var refreshed = false;
      const scrollKey = Key('slivers-scroll');
      const cardKey = Key('sliver-card');

      await _pumpThemed(
        tester,
        size: const Size(1280, 800),
        child: LumaPage.slivers(
          width: LumaPageWidth.detail,
          useSafeArea: false,
          controller: controller,
          scrollKey: scrollKey,
          cacheExtent: 480,
          onRefresh: () async {
            refreshed = true;
          },
          slivers: const [
            LumaSliverTopBar(title: '媒体库', subtitle: '全部本地影片'),
            SliverToBoxAdapter(
              child: LumaSurface(key: cardKey, child: Text('首张卡片')),
            ),
          ],
        ),
      );

      expect(find.byKey(scrollKey), findsOneWidget);
      final scrollView = tester.widget<CustomScrollView>(find.byKey(scrollKey));
      expect(scrollView.cacheExtent, 480);

      // LumaSliverTopBar 位于 LumaPage.slivers 内不得叠加双层水平边距。
      final titleLeft = tester.getTopLeft(find.text('媒体库')).dx;
      final cardLeft = tester.getTopLeft(find.byKey(cardKey)).dx;
      expect(titleLeft, closeTo(cardLeft, 0.5));
      expect(tester.getSize(find.byKey(cardKey)).width, 1160);

      await tester.drag(find.byKey(scrollKey), const Offset(0, 320));
      await tester.pumpAndSettle();
      expect(refreshed, isTrue);
    });
  });

  group('LumaSurface 与 LumaIconWell', () {
    testWidgets('浅色使用暖阴影、深色取消阴影并给 raised 增加微高光边', (tester) async {
      const cardKey = Key('surface-card');
      const raisedKey = Key('surface-raised');

      // 浅色主题
      await _pumpThemed(
        tester,
        brightness: Brightness.light,
        child: const Scaffold(
          body: Column(
            children: [
              LumaSurface(key: cardKey, child: Text('普通表面')),
              LumaSurface(key: raisedKey, raised: true, child: Text('浮起表面')),
            ],
          ),
        ),
      );

      BoxDecoration outerDecorationOf(Key key) {
        final box = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byKey(key),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        return box.decoration as BoxDecoration;
      }

      final lightCard = outerDecorationOf(cardKey);
      final lightRaised = outerDecorationOf(raisedKey);
      expect(lightCard.color, LumaSurfaces.light.surface);
      expect(lightCard.boxShadow, isNotEmpty);
      expect(lightRaised.color, LumaSurfaces.light.raised);
      expect(lightRaised.boxShadow, LumaElevation.light.float);

      // 深色主题
      await _pumpThemed(
        tester,
        brightness: Brightness.dark,
        child: const Scaffold(
          body: Column(
            children: [
              LumaSurface(key: cardKey, child: Text('普通表面')),
              LumaSurface(key: raisedKey, raised: true, child: Text('浮起表面')),
            ],
          ),
        ),
      );

      final darkCard = outerDecorationOf(cardKey);
      final darkRaised = outerDecorationOf(raisedKey);
      expect(darkCard.color, LumaSurfaces.dark.surface);
      expect(darkCard.boxShadow, isEmpty);
      expect(darkRaised.color, LumaSurfaces.dark.raised);
      expect(darkRaised.boxShadow, isEmpty);

      // 深色 raised 具备前景微高光描边。
      final raisedDecorations = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byKey(raisedKey),
              matching: find.byType(DecoratedBox),
            ),
          )
          .where((d) => d.position == DecorationPosition.foreground)
          .toList();
      expect(raisedDecorations, hasLength(1));
      final border =
          (raisedDecorations.single.decoration as BoxDecoration).border!
              as Border;
      expect(border.top.color, LumaSurfaces.dark.raisedBorder);
    });

    testWidgets('可点击 LumaSurface 满足 48dp 触控区并支持点击与键盘 Tab+Enter 激活', (
      tester,
    ) async {
      var taps = 0;
      const surfaceKey = Key('interactive-surface');

      await _pumpThemed(
        tester,
        child: Scaffold(
          body: Center(
            child: LumaSurface(
              key: surfaceKey,
              padding: const EdgeInsets.all(LumaSpacing.xs),
              semanticsLabel: '打开详情',
              focusBorderWidth: LumaTvLayout.focusStroke,
              onTap: () => taps++,
              child: const Text('点我'),
            ),
          ),
        ),
      );

      final size = tester.getSize(find.byKey(surfaceKey));
      expect(size.width, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      expect(size.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));

      await tester.tap(find.byKey(surfaceKey));
      await tester.pump();
      expect(taps, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 2);
    });

    testWidgets('LumaIconWell 正确渲染中性、强调与自定义 14% 浅底配色', (tester) async {
      const customColor = Color(0xFF3B6170);
      const neutralKey = Key('well-neutral');
      const accentKey = Key('well-accent');
      const customKey = Key('well-custom');

      await _pumpThemed(
        tester,
        brightness: Brightness.light,
        child: const Scaffold(
          body: Row(
            children: [
              LumaIconWell(key: neutralKey, icon: Icons.folder_rounded),
              LumaIconWell(
                key: accentKey,
                icon: Icons.star_rounded,
                accent: true,
              ),
              LumaIconWell(
                key: customKey,
                icon: Icons.movie_rounded,
                color: customColor,
                borderRadius: BorderRadius.all(Radius.circular(10)),
              ),
            ],
          ),
        ),
      );

      BoxDecoration boxOf(Key key) =>
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byKey(key),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;

      Icon iconOf(Key key) => tester.widget<Icon>(
        find.descendant(of: find.byKey(key), matching: find.byType(Icon)),
      );

      expect(boxOf(neutralKey).color, LumaSurfaces.light.sunken);
      expect(boxOf(neutralKey).shape, BoxShape.circle);
      expect(iconOf(neutralKey).color, LumaSurfaces.light.muted);

      expect(boxOf(accentKey).color, LumaSurfaces.light.accentTint);
      expect(iconOf(accentKey).color, LumaSurfaces.light.accentText);

      expect(boxOf(customKey).color, customColor.withValues(alpha: 0.14));
      expect(boxOf(customKey).shape, BoxShape.rectangle);
      expect(iconOf(customKey).color, customColor);
    });
  });

  group('LumaTopBar', () {
    testWidgets('LumaTopBar.large 支持无 AppBar 大标题、点击/双击及键盘回顶', (tester) async {
      var scrollTopCount = 0;

      await _pumpThemed(
        tester,
        size: const Size(390, 844),
        child: LumaPage(
          useSafeArea: false,
          topBar: LumaTopBar.large(
            title: '首页',
            subtitle: '晚上好，欢迎回来',
            onScrollToTop: () => scrollTopCount++,
          ),
          child: const SizedBox.expand(),
        ),
      );

      expect(find.byType(AppBar), findsNothing);
      expect(find.bySemanticsLabel(RegExp('回到顶部')), findsOneWidget);

      final titleButton = find.bySemanticsLabel(RegExp('回到顶部'));
      expect(
        tester.getSize(titleButton).height,
        greaterThanOrEqualTo(LumaLayout.minTapTarget),
      );

      await tester.tap(find.text('首页'));
      await tester.pump();
      expect(scrollTopCount, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(scrollTopCount, 2);
    });

    testWidgets(
      'LumaTopBar.detail(floatingBack: true) 在深浅主题下均为近白圆底与深色图标且触控区 ≥ 48dp',
      (tester) async {
        const backKey = Key('detail-floating-back');

        for (final brightness in [Brightness.light, Brightness.dark]) {
          var backed = 0;
          await _pumpThemed(
            tester,
            brightness: brightness,
            size: const Size(390, 844),
            child: LumaPage(
              useSafeArea: false,
              topBar: LumaTopBar.detail(
                title: '星际穿越',
                backButtonKey: backKey,
                floatingBack: true,
                onBack: () => backed++,
              ),
              child: const SizedBox.expand(),
            ),
          );

          final size = tester.getSize(find.byKey(backKey));
          expect(size.width, greaterThanOrEqualTo(LumaLayout.minTapTarget));
          expect(size.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));

          final circleBox = tester
              .widgetList<DecoratedBox>(
                find.descendant(
                  of: find.byKey(backKey),
                  matching: find.byType(DecoratedBox),
                ),
              )
              .firstWhere(
                (box) =>
                    box.decoration is BoxDecoration &&
                    (box.decoration as BoxDecoration).shape == BoxShape.circle,
              );
          final decoration = circleBox.decoration as BoxDecoration;
          expect(decoration.color, LumaColors.brandPaper);

          final icon = tester.widget<Icon>(
            find.descendant(
              of: find.byKey(backKey),
              matching: find.byType(Icon),
            ),
          );
          expect(icon.color, LumaColors.brandGraphite);

          // 标题左右视觉对称居中。
          final barCenter = tester.getCenter(find.byType(LumaTopBar)).dx;
          final titleCenter = tester.getCenter(find.text('星际穿越')).dx;
          expect(titleCenter, closeTo(barCenter, 1.0));

          // 点击与键盘激活均触发返回。
          await tester.tap(find.byKey(backKey));
          await tester.pump();
          expect(backed, 1);

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(backed, 2);
        }
      },
    );

    testWidgets('LumaTopBar.detail 非浮起态使用 surfaces.raised 与 surfaces.ink', (
      tester,
    ) async {
      const backKey = Key('detail-standard-back');

      await _pumpThemed(
        tester,
        brightness: Brightness.dark,
        child: const LumaPage(
          useSafeArea: false,
          topBar: LumaTopBar.detail(
            title: '设置详情',
            backButtonKey: backKey,
            floatingBack: false,
          ),
          child: SizedBox.expand(),
        ),
      );

      final rectBox = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byKey(backKey),
              matching: find.byType(DecoratedBox),
            ),
          )
          .firstWhere(
            (box) =>
                box.decoration is BoxDecoration &&
                (box.decoration as BoxDecoration).borderRadius ==
                    BorderRadius.circular(LumaRadii.control) &&
                (box.decoration as BoxDecoration).color != null,
          );
      final decoration = rectBox.decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.rectangle);
      expect(decoration.color, LumaSurfaces.dark.raised);
      expect(
        (decoration.border! as Border).top.color,
        LumaSurfaces.dark.controlBorder,
      );
      expect(decoration.boxShadow, isEmpty);

      final icon = tester.widget<Icon>(
        find.descendant(of: find.byKey(backKey), matching: find.byType(Icon)),
      );
      expect(icon.color, LumaSurfaces.dark.ink);
    });

    testWidgets(
      'LumaTopBar.large(bottomBuilder) 在宽屏单行垂直居中对齐，在手机端与大字号下自动折行齐边',
      (tester) async {
        var selected = 'all';
        var searchOpened = 0;

        Widget buildBar() => StatefulBuilder(
          builder: (context, setState) => LumaPage(
            useSafeArea: false,
            topBar: LumaTopBar.large(
              title: '影视',
              onScrollToTop: () {},
              actions: [
                LumaIconButton(
                  key: const ValueKey('top-bar-search'),
                  icon: Icons.search_rounded,
                  tooltip: '搜索',
                  onPressed: () => searchOpened++,
                ),
              ],
              bottomBuilder: (context, isInline, contentWidth) {
                final segmented = LumaSegmented<String>(
                  key: const ValueKey('top-bar-segmented'),
                  value: selected,
                  expanded: !isInline,
                  onChanged: (next) => setState(() => selected = next),
                  options: const [
                    LumaSegmentOption(value: 'all', label: '全部'),
                    LumaSegmentOption(value: 'movie', label: '电影'),
                    LumaSegmentOption(value: 'series', label: '电视剧'),
                  ],
                );
                return isInline
                    ? Align(alignment: Alignment.centerLeft, child: segmented)
                    : segmented;
              },
            ),
            child: const SizedBox.expand(),
          ),
        );

        // 1) 手机 390×844 浅色：折行铺满，左右与标题和搜索钮严格齐边。
        await _pumpThemed(
          tester,
          brightness: Brightness.light,
          size: const Size(390, 844),
          child: buildBar(),
        );
        final narrowTitle = tester.getRect(find.text('影视'));
        final narrowSearch = tester.getRect(
          find.byKey(const ValueKey('top-bar-search')),
        );
        final narrowSeg = tester.getRect(
          find.byKey(const ValueKey('top-bar-segmented')),
        );
        expect(narrowSeg.top, greaterThanOrEqualTo(narrowSearch.bottom));
        expect(narrowSeg.left, closeTo(narrowTitle.left, 0.5));
        expect(narrowSeg.right, closeTo(narrowSearch.right, 0.5));

        // 2) 宽屏 1280×800 深色：标题、分段与搜索钮合并单行，44dp 视觉轨道与圆钮齐平。
        await _pumpThemed(
          tester,
          brightness: Brightness.dark,
          size: const Size(1280, 800),
          child: buildBar(),
        );
        final wideTitle = tester.getRect(find.text('影视'));
        final wideSearch = tester.getRect(
          find.byKey(const ValueKey('top-bar-search')),
        );
        final wideSeg = tester.getRect(
          find.byKey(const ValueKey('top-bar-segmented')),
        );
        final wideTrack = tester.getRect(
          find.byKey(const ValueKey('luma-segmented-track')),
        );
        final wideCircle = tester.getRect(
          find.descendant(
            of: find.byKey(const ValueKey('top-bar-search')),
            matching: find.byType(AnimatedContainer),
          ),
        );
        expect(wideSeg.left, greaterThan(wideTitle.right));
        expect(wideSeg.right, lessThan(wideSearch.left));
        expect(wideSeg.center.dy, closeTo(wideTitle.center.dy, 1.0));
        expect(wideSeg.center.dy, closeTo(wideSearch.center.dy, 0.5));
        expect(wideTrack.top, closeTo(wideCircle.top, 0.5));
        expect(wideTrack.bottom, closeTo(wideCircle.bottom, 0.5));

        // 键盘激活分段与搜索按钮均正常响应。
        await tester.tap(find.text('电影'));
        await tester.pumpAndSettle();
        expect(selected, 'movie');
        await tester.tap(find.byKey(const ValueKey('top-bar-search')));
        await tester.pump();
        expect(searchOpened, 1);

        // 3) 960 宽叠加 2.0x 大字号：超出安全单行阈值时自动退回双行且无溢出。
        await _pumpThemed(
          tester,
          brightness: Brightness.light,
          size: const Size(960, 640),
          textScale: 2.0,
          child: buildBar(),
        );
        final scaledSearch = tester.getRect(
          find.byKey(const ValueKey('top-bar-search')),
        );
        final scaledSeg = tester.getRect(
          find.byKey(const ValueKey('top-bar-segmented')),
        );
        expect(scaledSeg.top, greaterThanOrEqualTo(scaledSearch.bottom));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('LumaSection', () {
    testWidgets('渲染分区标题与全部幽灵链接，满足 48dp 触控区并支持点击与键盘激活', (tester) async {
      var seeAllCount = 0;

      await _pumpThemed(
        tester,
        size: const Size(320, 640),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(LumaSpacing.md),
            child: LumaSection(
              title: '最近添加的电影',
              subtitle: '共 24 部',
              onSeeAll: () => seeAllCount++,
            ),
          ),
        ),
      );

      expect(find.text('最近添加的电影'), findsOneWidget);
      expect(find.text('全部'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);

      final seeAllButton = find.bySemanticsLabel(RegExp('全部'));
      final size = tester.getSize(seeAllButton);
      expect(size.width, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      expect(size.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));

      await tester.tap(find.text('全部'));
      await tester.pump();
      expect(seeAllCount, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(seeAllCount, 2);
    });
  });

  group('LumaGroup、LumaTile 与 LumaSwitch', () {
    testWidgets('整组共享唯一一层 LumaSurface、无裸 Material 组件、含缩进细线与交互反馈', (
      tester,
    ) async {
      var tapped = 0;
      var disabledTapped = 0;
      var switchValue = false;
      const tileKey = Key('server-tile');
      const disabledKey = Key('disabled-tile');

      await _pumpThemed(
        tester,
        size: const Size(390, 844),
        child: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(LumaSpacing.md),
              child: LumaGroup(
                title: '播放与连接',
                children: [
                  LumaTile(
                    semanticsKey: tileKey,
                    icon: Icons.dns_rounded,
                    iconAccent: true,
                    title: '服务器地址',
                    subtitle: '家庭 NAS',
                    trailingValue: '192.168.1.8',
                    showChevron: true,
                    onTap: () => tapped++,
                  ),
                  LumaTile(
                    icon: Icons.dark_mode_rounded,
                    title: '硬件解码',
                    trailing: LumaSwitch(
                      value: switchValue,
                      semanticsLabel: '硬件解码开关',
                      onChanged: (next) => setState(() => switchValue = next),
                    ),
                  ),
                  LumaTile(
                    semanticsKey: disabledKey,
                    icon: Icons.delete_outline_rounded,
                    title: '退出并断开',
                    destructive: true,
                    enabled: false,
                    onTap: () => disabledTapped++,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 不包含任何裸 Material 样板组件。
      expect(find.byType(Card), findsNothing);
      expect(find.byType(ListTile), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(Divider), findsNothing);

      // 整组共享唯一一张 LumaSurface。
      expect(find.byType(LumaSurface), findsOneWidget);

      // 3 个条目间恰好有 2 条 1px 缩进细线（默认缩进 68）。
      final hairlines = tester
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .where((box) => box.color == LumaSurfaces.light.hairline)
          .toList();
      expect(hairlines, hasLength(2));

      // 列表行最小高度 ≥ 56dp，开关触控区 ≥ 48×48dp。
      expect(
        tester.getSize(find.byKey(tileKey)).height,
        greaterThanOrEqualTo(56),
      );
      final switchSize = tester.getSize(find.byType(LumaSwitch));
      expect(switchSize.width, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      expect(switchSize.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));

      // 点击与键盘激活 LumaTile。
      await tester.tap(find.byKey(tileKey));
      await tester.pump();
      expect(tapped, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tapped, 2);

      // 禁用项不响应点击。
      await tester.tap(find.byKey(disabledKey), warnIfMissed: false);
      await tester.pump();
      expect(disabledTapped, 0);

      // 破坏性标题使用主题 error 色。
      final destructiveTitle = tester.widget<Text>(find.text('退出并断开'));
      expect(
        destructiveTitle.style?.color,
        LumaTheme.light().colorScheme.error,
      );

      // 验证 LumaSwitch 语义状态、点击切换与键盘 Enter/Space 切换。
      final semanticsHandle = tester.ensureSemantics();
      try {
        expect(
          tester.getSemantics(find.byType(LumaSwitch)),
          matchesSemantics(
            label: '硬件解码开关',
            hasToggledState: true,
            isToggled: false,
            hasEnabledState: true,
            isEnabled: true,
            isButton: true,
            isFocusable: true,
            hasTapAction: true,
            hasFocusAction: true,
          ),
        );

        await tester.tap(find.byType(LumaSwitch));
        await tester.pumpAndSettle();
        expect(switchValue, isTrue);

        expect(
          tester.getSemantics(find.byType(LumaSwitch)),
          matchesSemantics(
            label: '硬件解码开关',
            hasToggledState: true,
            isToggled: true,
            hasEnabledState: true,
            isEnabled: true,
            isButton: true,
            isFocusable: true,
            hasTapAction: true,
            hasFocusAction: true,
          ),
        );

        // Tab 到开关后用 Space 切换回关闭，再用 Enter 切回开启。
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(switchValue, isFalse);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(switchValue, isTrue);
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('禁用态 LumaSwitch 暴露 disabled 语义且不响应点击', (tester) async {
      var changed = false;
      await _pumpThemed(
        tester,
        child: Scaffold(
          body: Center(
            child: LumaSwitch(
              value: true,
              enabled: false,
              semanticsLabel: '已锁定选项',
              onChanged: (_) => changed = true,
            ),
          ),
        ),
      );

      final semanticsHandle = tester.ensureSemantics();
      try {
        expect(
          tester.getSemantics(find.byType(LumaSwitch)),
          matchesSemantics(
            label: '已锁定选项',
            hasToggledState: true,
            isToggled: true,
            hasEnabledState: true,
            isEnabled: false,
          ),
        );
      } finally {
        semanticsHandle.dispose();
      }

      await tester.tap(find.byType(LumaSwitch));
      await tester.pump();
      expect(changed, isFalse);
    });
  });

  group('LumaKeyValueList 与 LumaOverviewStrip', () {
    testWidgets('键值卡与三栏概览条各自共享单张 LumaSurface 并在宽/窄屏自适应布局', (tester) async {
      const overviewEntries = [
        LumaKeyValueEntry(
          label: '影片',
          value: '1,248',
          icon: Icons.movie_rounded,
          iconAccent: true,
        ),
        LumaKeyValueEntry(label: '剧集', value: '312', icon: Icons.tv_rounded),
        LumaKeyValueEntry(
          label: '照片',
          value: '8,940',
          icon: Icons.photo_library_rounded,
        ),
      ];

      const detailEntries = [
        LumaKeyValueEntry(
          label: '编码格式',
          value: 'HEVC Main 10 · 4K HDR10',
          icon: Icons.high_quality_rounded,
        ),
        LumaKeyValueEntry(
          label: '文件路径',
          value: '/media/movies/interstellar_2014_2160p_remux_hdr10.mkv',
        ),
      ];

      // 宽屏 1280×800：概览条采用等宽三栏 Row。
      await _pumpThemed(
        tester,
        size: const Size(1280, 800),
        child: const LumaPage(
          useSafeArea: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LumaOverviewStrip(entries: overviewEntries),
              SizedBox(height: LumaSpacing.md),
              LumaKeyValueList(title: '媒体信息', entries: detailEntries),
            ],
          ),
        ),
      );

      expect(find.byType(LumaSurface), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byType(LumaOverviewStrip),
          matching: find.byType(Wrap),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);

      // 极窄 320×640 叠加 2.0x 文字缩放：概览条自动切至 Wrap 安全换行，零溢出。
      await _pumpThemed(
        tester,
        size: const Size(320, 640),
        textScale: 2.0,
        child: const LumaPage(
          useSafeArea: false,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LumaOverviewStrip(entries: overviewEntries),
                SizedBox(height: LumaSpacing.md),
                LumaKeyValueList(title: '媒体信息', entries: detailEntries),
              ],
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(LumaOverviewStrip),
          matching: find.byType(Wrap),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('全组件矩阵验收（浅/深 × 320/1280 × 1.0/1.3/2.0）', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final size in [const Size(320, 640), const Size(1280, 800)]) {
        for (final textScale in [1.0, 1.3, 2.0]) {
          final label =
              '${brightness.name} ${size.width.toInt()}x${size.height.toInt()} scale=$textScale';
          testWidgets('零溢出渲染：$label', (tester) async {
            await _pumpThemed(
              tester,
              brightness: brightness,
              size: size,
              textScale: textScale,
              child: LumaPage.slivers(
                useSafeArea: false,
                topBar: LumaTopBar.detail(
                  title: '轻影组件全览页面标题测试',
                  floatingBack: true,
                  onBack: () {},
                ),
                slivers: [
                  LumaSliverTopBar(
                    title: '放映室设置',
                    subtitle: '统一管理服务器连接、解码器偏好与本地缓存策略',
                    onScrollToTop: () {},
                  ),
                  const SliverToBoxAdapter(
                    child: LumaOverviewStrip(
                      entries: [
                        LumaKeyValueEntry(
                          label: '影片数量',
                          value: '1,248',
                          icon: Icons.movie_rounded,
                          iconAccent: true,
                        ),
                        LumaKeyValueEntry(
                          label: '剧集总数',
                          value: '312',
                          icon: Icons.tv_rounded,
                        ),
                        LumaKeyValueEntry(
                          label: '已用缓存',
                          value: '2.4 GB',
                          icon: Icons.storage_rounded,
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: LumaSpacing.lg),
                  ),
                  SliverToBoxAdapter(
                    child: LumaSection(
                      title: '常规偏好与播放策略',
                      subtitle: '同时适配手机触控与桌面键鼠',
                      onSeeAll: () {},
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: LumaSpacing.sm),
                  ),
                  SliverToBoxAdapter(
                    child: LumaGroup(
                      title: '播放设置',
                      children: [
                        LumaTile(
                          icon: Icons.speed_rounded,
                          iconAccent: true,
                          title: '默认播放倍速与硬件加速',
                          subtitle: '启用后优先调用系统原生视频解码管线',
                          trailingValue: '自动 1.0x',
                          showChevron: true,
                          onTap: () {},
                        ),
                        LumaTile(
                          icon: Icons.subtitles_rounded,
                          title: '自动加载外挂中文字幕',
                          trailing: LumaSwitch(value: true, onChanged: (_) {}),
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: LumaSpacing.lg),
                  ),
                  const SliverToBoxAdapter(
                    child: LumaKeyValueList(
                      title: '诊断信息',
                      entries: [
                        LumaKeyValueEntry(
                          label: '服务端版本',
                          value: 'Luma Server v1.6.1 (linux/amd64)',
                          icon: Icons.info_outline_rounded,
                        ),
                        LumaKeyValueEntry(
                          label: '媒体路径',
                          value:
                              '/mnt/nas/cinema/collection/4k_hdr_remux_2026/sample.mkv',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );

            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
