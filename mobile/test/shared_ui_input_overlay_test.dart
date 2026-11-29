// 轻影输入、弹层与菜单原语测试：覆盖 LumaTextField、showLumaSheet、
// showLumaChoiceSheet、showLumaConfirmSheet 与 LumaMenuButton 在手机、桌面、TV、
// 深浅主题与 320px + 2.0 字体缩放下的交互、焦点、键盘控制与残余清理。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/shared/interaction/tv_key_bindings.dart';
import 'package:luma/shared/ui/luma_menu.dart';
import 'package:luma/shared/ui/luma_sheet.dart';
import 'package:luma/shared/ui/luma_text_field.dart';

Widget _wrapApp({
  required Widget home,
  ThemeData? theme,
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: theme ?? LumaTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(body: SafeArea(child: home)),
  );
}

void _setSurfaceSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('LumaTextField', () {
    testWidgets('支持外置顶部标签、输入回调、静止零描边与聚焦 1.5px 琥珀描边', (tester) async {
      final controller = TextEditingController();
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);

      String? changed;
      String? submitted;

      await tester.pumpWidget(
        _wrapApp(
          home: Padding(
            padding: const EdgeInsets.all(16),
            child: LumaTextField(
              controller: controller,
              focusNode: focusNode,
              label: '服务器地址',
              hintText: '192.168.1.10',
              helperText: '请输入局域网地址',
              prefixIcon: Icons.dns_outlined,
              onChanged: (value) => changed = value,
              onSubmitted: (value) => submitted = value,
            ),
          ),
        ),
      );

      final surfaces = LumaTheme.light().extension<LumaSurfaces>()!;
      AnimatedContainer boxWidget() => tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('luma-text-field-box')),
      );

      // 外置顶部标签位于输入框上方，容器填充为 sunken、默认 16dp 圆角且静止零描边。
      final labelBottom = tester.getBottomLeft(find.text('服务器地址')).dy;
      final boxTop = tester
          .getTopLeft(find.byKey(const ValueKey('luma-text-field-box')))
          .dy;
      expect(boxTop - labelBottom, closeTo(6.0, 0.5));
      expect(find.text('请输入局域网地址'), findsOneWidget);

      final restDecoration = boxWidget().decoration! as BoxDecoration;
      final restForeground = boxWidget().foregroundDecoration! as BoxDecoration;
      expect(restDecoration.color, surfaces.sunken);
      expect(restDecoration.borderRadius, BorderRadius.circular(LumaRadii.large));
      expect(restForeground.border, isNull);

      // 聚焦后绘制 1.5px surfaces.accent 描边。
      focusNode.requestFocus();
      await tester.pumpAndSettle();
      final focusedBorder =
          (boxWidget().foregroundDecoration! as BoxDecoration).border!
              as Border;
      expect(focusedBorder.top.color, surfaces.accent);
      expect(focusedBorder.top.width, LumaStroke.focused);

      // 输入并提交触发回调。
      await tester.enterText(find.byType(TextField), '10.0.0.8');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(changed, '10.0.0.8');
      expect(submitted, '10.0.0.8');

      // 失焦后恢复零描边。
      focusNode.unfocus();
      await tester.pumpAndSettle();
      expect(
        (boxWidget().foregroundDecoration! as BoxDecoration).border,
        isNull,
      );
    });

    testWidgets('密码显隐切换提供 48dp 触控区并实时切换 obscureText', (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          home: const Padding(
            padding: EdgeInsets.all(16),
            child: LumaTextField(
              label: '密码',
              obscureText: true,
              showPasswordToggle: true,
            ),
          ),
        ),
      );

      expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);

      final toggleFinder = find.byTooltip('显示密码');
      expect(toggleFinder, findsOneWidget);
      final toggleSize = tester.getSize(toggleFinder);
      expect(toggleSize.width, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      expect(toggleSize.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));

      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        isFalse,
      );
      expect(find.byTooltip('隐藏密码'), findsOneWidget);

      await tester.tap(find.byTooltip('隐藏密码'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    });

    testWidgets('错误态显示下方提示与 1.5px scheme.error 描边，胶囊态使用 pill 圆角', (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          theme: LumaTheme.dark(),
          home: const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                LumaTextField(
                  label: '端口',
                  helperText: '默认 8080',
                  errorText: '端口范围为 1–65535',
                ),
                SizedBox(height: 16),
                LumaTextField(
                  pill: true,
                  hintText: '搜索标题或标签',
                  prefixIcon: Icons.search_rounded,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('端口范围为 1–65535'), findsOneWidget);
      expect(find.text('默认 8080'), findsNothing);

      final boxes = tester
          .widgetList<AnimatedContainer>(
            find.byKey(const ValueKey('luma-text-field-box')),
          )
          .toList();
      final errorBorder =
          (boxes[0].foregroundDecoration! as BoxDecoration).border! as Border;
      expect(errorBorder.top.color, LumaTheme.dark().colorScheme.error);
      expect(errorBorder.top.width, LumaStroke.focused);

      final pillDecoration = boxes[1].decoration! as BoxDecoration;
      expect(pillDecoration.borderRadius, BorderRadius.circular(LumaRadii.pill));
    });

    testWidgets('320px 窄屏与 2.0 字体缩放下自动增高且无溢出', (tester) async {
      _setSurfaceSize(tester, const Size(320, 640));

      await tester.pumpWidget(
        _wrapApp(
          textScale: 2.0,
          home: const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: LumaTextField(
              label: '服务器地址与访问路径',
              hintText: '192.168.1.10',
              errorText: '地址格式不正确，请检查后再重试',
              prefixIcon: Icons.dns_outlined,
              obscureText: true,
              showPasswordToggle: true,
              maxLength: 64,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final boxSize = tester.getSize(
        find.byKey(const ValueKey('luma-text-field-box')),
      );
      expect(boxSize.height, greaterThan(LumaLayout.inputHeight));
      expect(boxSize.width, lessThanOrEqualTo(320));
    });
  });

  group('showLumaSheet', () {
    testWidgets('390px 窄屏呈现底部抽屉（顶部把手与 28dp 顶圆角），点击关闭后无残余 barrier', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(390, 844));
      late BuildContext hostContext;

      await tester.pumpWidget(
        _wrapApp(
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Center(child: Text('宿主页面'));
            },
          ),
        ),
      );

      final future = showLumaSheet<String>(
        hostContext,
        title: '筛选条件',
        subtitle: '按来源与排序过滤内容',
        builder: (_) => const Text('抽屉正文内容'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsOneWidget);
      expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsNothing);
      expect(find.byKey(const ValueKey('luma-sheet-handle')), findsOneWidget);
      expect(find.text('抽屉正文内容'), findsOneWidget);

      final surface = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('luma-sheet-bottom')),
      );
      final decoration = surface.decoration as BoxDecoration;
      expect(decoration.color, LumaTheme.light().extension<LumaSurfaces>()!.raised);
      expect(
        decoration.borderRadius,
        const BorderRadius.vertical(
          top: Radius.circular(LumaRadii.extraLarge),
        ),
      );
      expect(decoration.boxShadow, isNotEmpty);

      // 底部抽屉应紧贴视口底部。
      final rect = tester.getRect(find.byKey(const ValueKey('luma-sheet-bottom')));
      expect(rect.bottom, closeTo(844, 0.5));

      // 点击 48dp 关闭按钮并核验无残余遮罩与弹层。
      final closeBtn = find.byTooltip('关闭');
      expect(tester.getSize(closeBtn).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(closeBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(closeBtn);
      await tester.pumpAndSettle();

      expect(await future, isNull);
      expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsNothing);
      expect(find.text('抽屉正文内容'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is ModalBarrier && w.semanticsLabel == '关闭弹层',
        ),
        findsNothing,
      );
    });

    testWidgets('1280px 宽屏呈现居中圆角弹窗，深色主题使用 raisedBorder 且 Escape 退场无残余', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(1280, 800));
      late BuildContext hostContext;

      await tester.pumpWidget(
        _wrapApp(
          theme: LumaTheme.dark(),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Center(child: Text('桌面宿主'));
            },
          ),
        ),
      );

      final fieldFocus = FocusNode();
      addTearDown(fieldFocus.dispose);

      final future = showLumaSheet<void>(
        hostContext,
        title: '服务器别名',
        builder: (_) => LumaTextField(
          focusNode: fieldFocus,
          autofocus: true,
          hintText: '客厅媒体库',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsNothing);
      expect(find.byKey(const ValueKey('luma-sheet-handle')), findsNothing);
      expect(fieldFocus.hasFocus, isTrue);

      final darkSurfaces = LumaTheme.dark().extension<LumaSurfaces>()!;
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.byKey(const ValueKey('luma-sheet-dialog')),
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, darkSurfaces.raised);
      expect(
        decoration.borderRadius,
        BorderRadius.circular(LumaRadii.extraLarge),
      );
      expect(decoration.boxShadow, isEmpty);
      expect(
        (decoration.border! as Border).top.color,
        darkSurfaces.raisedBorder,
      );

      // 弹窗应水平与垂直居中。
      final dialogRect = tester.getRect(
        find.byKey(const ValueKey('luma-sheet-dialog')),
      );
      expect(dialogRect.center.dx, closeTo(640, 1.0));
      expect(dialogRect.center.dy, closeTo(400, 1.0));

      // 按 Escape 关闭并确认输入焦点与遮罩均已释放。
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await future;
      expect(fieldFocus.hasFocus, isFalse);
      expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is ModalBarrier && w.semanticsLabel == '关闭弹层',
        ),
        findsNothing,
      );
    });

    testWidgets('TV 模式强制居中弹窗并自动包裹 TvKeyBindings', (tester) async {
      _setSurfaceSize(tester, const Size(500, 640));
      late BuildContext hostContext;

      await tester.pumpWidget(
        _wrapApp(
          theme: LumaTheme.dark(),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final future = showLumaSheet<void>(
        hostContext,
        title: '电视选项',
        television: true,
        builder: (_) => const Text('电视弹层内容'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsOneWidget);
      expect(find.byType(TvKeyBindings), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await future;
    });

    testWidgets('dismissible 为 false 时拦截遮罩点击与 Escape，只能由内容主动关闭', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(1280, 800));
      late BuildContext hostContext;

      await tester.pumpWidget(
        _wrapApp(
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final future = showLumaSheet<String>(
        hostContext,
        title: '不可轻点关闭',
        dismissible: false,
        showCloseButton: false,
        builder: (sheetCtx) => GestureDetector(
          onTap: () => Navigator.of(sheetCtx).pop('done'),
          child: const Text('确认完成'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsOneWidget);

      await tester.tap(find.text('确认完成'));
      await tester.pumpAndSettle();
      expect(await future, 'done');
      expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsNothing);
    });
  });

  group('showLumaChoiceSheet & showLumaConfirmSheet', () {
    testWidgets('showLumaChoiceSheet 展示自定义选项行并回传选中结果，不使用 ListTile', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(390, 844));
      late BuildContext hostContext;

      await tester.pumpWidget(
        _wrapApp(
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final future = showLumaChoiceSheet<String>(
        hostContext,
        title: '主题外观',
        supportingText: '随时切换浅色暖相纸与深色放映室',
        selectedValue: 'system',
        choices: const [
          LumaChoiceOption(
            value: 'system',
            label: '跟随系统',
            icon: Icons.brightness_auto_rounded,
            description: '自动同步系统外观',
          ),
          LumaChoiceOption(
            value: 'dark',
            label: '深色',
            icon: Icons.dark_mode_rounded,
            description: '适合夜间观影',
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.byType(ListTile), findsNothing);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('适合夜间观影'), findsOneWidget);

      await tester.tap(find.text('深色'));
      await tester.pumpAndSettle();

      expect(await future, 'dark');
    });

    testWidgets('showLumaChoiceSheet 在 TV 下自动聚焦选中项并响应确认键', (tester) async {
      _setSurfaceSize(tester, const Size(1280, 720));
      late BuildContext hostContext;

      await tester.pumpWidget(
        _wrapApp(
          theme: LumaTheme.dark(),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final future = showLumaChoiceSheet<String>(
        hostContext,
        title: '排序方式',
        selectedValue: 'title',
        television: true,
        choices: const [
          LumaChoiceOption(
            value: 'newest',
            label: '最近加入',
            icon: Icons.schedule_rounded,
          ),
          LumaChoiceOption(
            value: 'title',
            label: '标题名称',
            icon: Icons.sort_by_alpha_rounded,
          ),
        ],
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();

      expect(await future, 'title');
    });

    testWidgets('showLumaConfirmSheet 支持确认、取消与 Escape 返回 false，且 320px/2.0 无溢出', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(320, 640));
      late BuildContext hostContext;

      await tester.pumpWidget(
        _wrapApp(
          textScale: 2.0,
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      // 确认分支（同时验证无 AlertDialog / FilledButton / TextButton）。
      final confirmFuture = showLumaConfirmSheet(
        hostContext,
        title: '断开当前服务器',
        message: '断开后需要重新连接服务器才能继续浏览片库。',
        confirmLabel: '断开连接',
        destructive: true,
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);

      await tester.tap(find.text('断开连接'));
      await tester.pumpAndSettle();
      expect(await confirmFuture, isTrue);

      // 取消按钮分支。
      final cancelFuture = showLumaConfirmSheet(
        hostContext,
        title: '移除记录',
        message: '确定清除这条记录？',
        confirmLabel: '移除',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await cancelFuture, isFalse);

      // Escape 分支返回 false。
      final escFuture = showLumaConfirmSheet(
        hostContext,
        title: '清空历史',
        message: '操作不可撤销。',
        confirmLabel: '清空',
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await escFuture, isFalse);
    });
  });

  group('LumaMenuButton', () {
    testWidgets('宽屏打开 16dp 圆角浮起菜单，支持点击选择、方向键遍历与 Escape 关闭', (tester) async {
      _setSurfaceSize(tester, const Size(1280, 800));
      final picked = <String>[];

      await tester.pumpWidget(
        _wrapApp(
          home: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LumaMenuButton<String>(
                tooltip: '更多操作',
                sheetTitle: '排序方式',
                items: const [
                  LumaMenuItem(
                    value: 'newest',
                    label: '最近加入',
                    icon: Icons.schedule_rounded,
                    selected: true,
                  ),
                  LumaMenuItem(
                    value: 'title',
                    label: '标题名称',
                    icon: Icons.sort_by_alpha_rounded,
                  ),
                  LumaMenuItem(
                    value: 'delete',
                    label: '删除',
                    icon: Icons.delete_outline_rounded,
                    destructive: true,
                  ),
                ],
                onSelected: picked.add,
                child: const Icon(Icons.more_horiz_rounded),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(find.byType(MenuAnchor), findsNothing);

      // 触发按钮触控热区 >= 48dp。
      final triggerFinder = find.byTooltip('更多操作');
      expect(tester.getSize(triggerFinder).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(triggerFinder).height, greaterThanOrEqualTo(48));

      // 点击打开浮起菜单并检查视觉表面、圆角与行高/触控区。
      await tester.tap(triggerFinder);
      await tester.pumpAndSettle();

      final popupFinder = find.byKey(const ValueKey('luma-menu-popup'));
      expect(popupFinder, findsOneWidget);
      final popupDecoration =
          tester.widget<DecoratedBox>(popupFinder).decoration as BoxDecoration;
      expect(
        popupDecoration.color,
        LumaTheme.light().extension<LumaSurfaces>()!.raised,
      );
      expect(popupDecoration.borderRadius, BorderRadius.circular(LumaRadii.large));
      expect(popupDecoration.boxShadow, isNotEmpty);

      // 验证菜单项触控区 >= 48dp 且在安全视口内。
      final popupRect = tester.getRect(popupFinder);
      expect(popupRect.right, lessThanOrEqualTo(1280));
      expect(popupRect.left, greaterThanOrEqualTo(0));
      expect(
        tester.getSize(find.ancestor(
          of: find.text('标题名称'),
          matching: find.byType(GestureDetector),
        ).first).height,
        greaterThanOrEqualTo(LumaLayout.minTapTarget),
      );

      // 方向键下移（从已选中的第 0 项移至第 1 项「标题名称」）+ Enter 确认。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(picked, ['title']);
      expect(popupFinder, findsNothing);

      // 再次打开并按 Escape 关闭，不触发 onSelected 且无残余菜单。
      await tester.tap(triggerFinder);
      await tester.pumpAndSettle();
      expect(popupFinder, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(popupFinder, findsNothing);
      expect(picked, ['title']);
    });

    testWidgets('窄屏且 adaptiveSheetOnMobile 为 true 时自动回落至底部抽屉并回传选中值', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(390, 844));
      String? selected;

      await tester.pumpWidget(
        _wrapApp(
          home: Center(
            child: LumaMenuButton<String>(
              sheetTitle: '排序方式',
              items: const [
                LumaMenuItem(
                  value: 'newest',
                  label: '最近加入',
                  icon: Icons.schedule_rounded,
                  selected: true,
                ),
                LumaMenuItem(
                  value: 'title',
                  label: '标题名称',
                  icon: Icons.sort_by_alpha_rounded,
                ),
              ],
              onSelected: (value) => selected = value,
              builder: (context, openMenu) => GestureDetector(
                onTap: openMenu,
                child: const Text('排序按钮'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('排序按钮'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsOneWidget);
      expect(find.byKey(const ValueKey('luma-menu-popup')), findsNothing);
      expect(find.text('排序方式'), findsOneWidget);

      await tester.tap(find.text('标题名称'));
      await tester.pumpAndSettle();

      expect(selected, 'title');
      expect(find.byKey(const ValueKey('luma-sheet-bottom')), findsNothing);
    });

    testWidgets('深色主题浮起菜单使用 raisedBorder 零阴影，支持方向上键循环与点击选择', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(1280, 800));
      final picked = <String>[];

      await tester.pumpWidget(
        _wrapApp(
          theme: LumaTheme.dark(),
          home: Center(
            child: LumaMenuButton<String>(
              tooltip: '深色菜单',
              items: const [
                LumaMenuItem(value: 'a', label: '选项一', selected: true),
                LumaMenuItem(value: 'b', label: '选项二'),
                LumaMenuItem(value: 'c', label: '删除项目', destructive: true),
              ],
              onSelected: picked.add,
              child: const Icon(Icons.more_vert_rounded),
            ),
          ),
        ),
      );

      await tester.tap(find.byTooltip('深色菜单'));
      await tester.pumpAndSettle();

      final popupFinder = find.byKey(const ValueKey('luma-menu-popup'));
      final darkSurfaces = LumaTheme.dark().extension<LumaSurfaces>()!;
      final decoration =
          tester.widget<DecoratedBox>(popupFinder).decoration as BoxDecoration;
      expect(decoration.color, darkSurfaces.raised);
      expect(decoration.boxShadow, isEmpty);
      expect(
        (decoration.border! as Border).top.color,
        darkSurfaces.raisedBorder,
      );

      // 从首项按上方向键循环到末项「删除项目」，按 Enter 激活。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(picked, ['c']);
      expect(popupFinder, findsNothing);
    });
  });
}
