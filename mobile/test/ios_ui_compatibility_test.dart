// iOS UI 与体验打磨测试：验证 LumaPage、ConnectionPage 与开屏遮罩的状态栏反色、
// 连接页 iOS 数字键盘与点击空白收起焦点，以及 MiSansVF 可变字体全层级 fontVariations 字重。
// 每个用例通过 try/finally 临时覆写 debugDefaultTargetPlatformOverride 并立即恢复。
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_device_profile.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_connection_service.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/features/connection/connection_page.dart';
import 'package:luma/main.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  group('LumaPage iOS 状态栏前景色同步', () {
    for (final (name, size, brightness, expectedStyle) in [
      (
        'iPhone 浅色',
        const Size(390, 844),
        Brightness.light,
        SystemUiOverlayStyle.dark,
      ),
      (
        'iPhone 深色',
        const Size(390, 844),
        Brightness.dark,
        SystemUiOverlayStyle.light,
      ),
      (
        'iPad 浅色',
        const Size(1024, 768),
        Brightness.light,
        SystemUiOverlayStyle.dark,
      ),
      (
        'iPad 深色',
        const Size(1024, 768),
        Brightness.dark,
        SystemUiOverlayStyle.light,
      ),
    ]) {
      testWidgets('$name LumaPage 按页面底色同步 SystemUiOverlayStyle', (
        tester,
      ) async {
        await _runOnIos(tester, size, () async {
          await tester.pumpWidget(
            MaterialApp(
              theme: brightness == Brightness.dark
                  ? LumaTheme.dark()
                  : LumaTheme.light(),
              home: const LumaPage(
                topBar: LumaTopBar.large(title: '首页'),
                child: Text('内容'),
              ),
            ),
          );
          await tester.pump();

          final regionFinder = find.descendant(
            of: find.byType(LumaPage),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          );
          expect(regionFinder, findsOneWidget);
          expect(
            tester
                .widget<AnnotatedRegion<SystemUiOverlayStyle>>(regionFinder)
                .value,
            expectedStyle,
          );
          expect(
            find.descendant(
              of: find.byType(LumaPage),
              matching: find.byType(Scaffold),
            ),
            findsOneWidget,
          );
          expect(
            SystemChrome.latestStyle?.statusBarBrightness,
            expectedStyle.statusBarBrightness,
          );
          expect(
            SystemChrome.latestStyle?.statusBarIconBrightness,
            expectedStyle.statusBarIconBrightness,
          );
        });
      });
    }

    testWidgets('LumaPage 自定义深色背景时在浅色主题下也发出亮色状态栏样式', (tester) async {
      await _runOnIos(tester, const Size(390, 844), () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: LumaTheme.light(),
            home: const LumaPage(
              backgroundColor: LumaColors.darkSurface,
              child: Text('暗底内容'),
            ),
          ),
        );
        await tester.pump();

        final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.descendant(
            of: find.byType(LumaPage),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          ),
        );
        expect(region.value, SystemUiOverlayStyle.light);
      });
    });
  });

  group('ConnectionPage iOS 状态栏、键盘与焦点交互', () {
    for (final (name, size, brightness, expectedStyle) in [
      (
        'iPhone 浅色',
        const Size(390, 844),
        Brightness.light,
        SystemUiOverlayStyle.dark,
      ),
      (
        'iPhone 深色',
        const Size(390, 844),
        Brightness.dark,
        SystemUiOverlayStyle.light,
      ),
      (
        'iPad 浅色',
        const Size(1024, 768),
        Brightness.light,
        SystemUiOverlayStyle.dark,
      ),
      (
        'iPad 深色',
        const Size(1024, 768),
        Brightness.dark,
        SystemUiOverlayStyle.light,
      ),
    ]) {
      testWidgets('$name 连接页同步状态栏、启用带 Next 键数字键盘并支持点击空白收起焦点', (tester) async {
        await _runOnIos(tester, size, () async {
          final dependencies = AppDependencies(
            mediaRepository: MockMediaRepository(),
            connectionService: MockConnectionService(),
          );
          addTearDown(dependencies.dispose);

          await tester.pumpWidget(
            AppScope(
              dependencies: dependencies,
              child: MaterialApp(
                theme: brightness == Brightness.dark
                    ? LumaTheme.dark()
                    : LumaTheme.light(),
                home: const ConnectionPage(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // 状态栏反色与画布主题一致。
          final regionFinder = find.descendant(
            of: find.byType(ConnectionPage),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          );
          expect(regionFinder, findsOneWidget);
          expect(
            tester
                .widget<AnnotatedRegion<SystemUiOverlayStyle>>(regionFinder)
                .value,
            expectedStyle,
          );
          expect(
            SystemChrome.latestStyle?.statusBarBrightness,
            expectedStyle.statusBarBrightness,
          );
          expect(
            SystemChrome.latestStyle?.statusBarIconBrightness,
            expectedStyle.statusBarIconBrightness,
          );

          // 滚动视图支持拖动收起软键盘。
          final scrollView = tester.widget<SingleChildScrollView>(
            find.byType(SingleChildScrollView),
          );
          expect(
            scrollView.keyboardDismissBehavior,
            ScrollViewKeyboardDismissBehavior.onDrag,
          );

          // iOS 端口输入框使用 signed 数字键盘以提供 Next 键，并保留纯数字过滤。
          final portField = _innerTextField(tester, '端口');
          expect(
            portField.keyboardType,
            const TextInputType.numberWithOptions(signed: true),
          );
          expect(portField.textInputAction, TextInputAction.next);

          // 聚焦端口框后点击空白处，焦点正确收起。
          await tester.tap(_innerFieldFinder('端口'));
          await tester.pump();
          expect(portField.focusNode!.hasFocus, isTrue);

          await tester.tapAt(const Offset(8, 100));
          await tester.pump();
          expect(portField.focusNode!.hasFocus, isFalse);

          // 键盘「下一项」按 地址 -> 端口 -> 用户名 -> 密码 顺序驱动焦点流转。
          await tester.tap(_innerFieldFinder('服务器地址'));
          await tester.pump();
          expect(_innerTextField(tester, '服务器地址').focusNode!.hasFocus, isTrue);

          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pump();
          expect(_innerTextField(tester, '端口').focusNode!.hasFocus, isTrue);

          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pump();
          expect(_innerTextField(tester, '用户名').focusNode!.hasFocus, isTrue);

          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pump();
          expect(_innerTextField(tester, '密码').focusNode!.hasFocus, isTrue);

          // 空白处收起手势不吞掉按钮点击。
          await tester.tap(find.widgetWithText(LumaButton, '立即连接'));
          await tester.pump();
          expect(find.text('请输入服务器地址'), findsOneWidget);
          expect(_innerTextField(tester, '服务器地址').focusNode!.hasFocus, isTrue);
        });
      });
    }

    testWidgets('非 iOS 平台端口输入框保持 TextInputType.number', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        _configureViewport(tester, const Size(390, 844));
        final dependencies = AppDependencies(
          mediaRepository: MockMediaRepository(),
          connectionService: MockConnectionService(),
        );
        addTearDown(dependencies.dispose);

        await tester.pumpWidget(
          AppScope(
            dependencies: dependencies,
            child: MaterialApp(
              theme: LumaTheme.light(),
              home: const ConnectionPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          _innerTextField(tester, '端口').keyboardType,
          TextInputType.number,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('TV 连接页也按主题亮度同步状态栏样式', (tester) async {
      _configureViewport(tester, const Size(1280, 720));
      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        connectionService: MockConnectionService(),
        deviceProfile: AppDeviceProfile.television,
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: LumaTheme.dark(),
            home: const ConnectionPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.descendant(
          of: find.byType(ConnectionPage),
          matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        ),
      );
      expect(region.value, SystemUiOverlayStyle.light);
    });
  });

  group('LumaTypography 可变字体 fontVariations', () {
    test('浅色与深色主题全部字号层级均同步设置 fontWeight 与 wght fontVariations', () {
      for (final theme in [LumaTheme.light(), LumaTheme.dark()]) {
        final t = theme.textTheme;
        final expectedWeights = <String, (TextStyle?, FontWeight, double)>{
          'displayLarge': (t.displayLarge, FontWeight.w600, 600),
          'displayMedium': (t.displayMedium, FontWeight.w600, 600),
          'displaySmall': (t.displaySmall, FontWeight.w600, 600),
          'headlineLarge': (t.headlineLarge, FontWeight.w600, 600),
          'headlineMedium': (t.headlineMedium, FontWeight.w600, 600),
          'headlineSmall': (t.headlineSmall, FontWeight.w600, 600),
          'titleLarge': (t.titleLarge, FontWeight.w600, 600),
          'titleMedium': (t.titleMedium, FontWeight.w600, 600),
          'titleSmall': (t.titleSmall, FontWeight.w600, 600),
          'bodyLarge': (t.bodyLarge, FontWeight.w400, 400),
          'bodyMedium': (t.bodyMedium, FontWeight.w400, 400),
          'bodySmall': (t.bodySmall, FontWeight.w400, 400),
          'labelLarge': (t.labelLarge, FontWeight.w500, 500),
          'labelMedium': (t.labelMedium, FontWeight.w500, 500),
          'labelSmall': (t.labelSmall, FontWeight.w500, 500),
        };

        for (final entry in expectedWeights.entries) {
          final (style, expectedWeight, expectedAxisValue) = entry.value;
          expect(style, isNotNull, reason: entry.key);
          expect(style!.fontWeight, expectedWeight, reason: entry.key);
          expect(
            style.fontVariations,
            isNotNull,
            reason: '${entry.key} 应包含 fontVariations',
          );
          expect(
            style.fontVariations,
            contains(
              isA<FontVariation>()
                  .having((v) => v.axis, 'axis', 'wght')
                  .having((v) => v.value, 'value', expectedAxisValue),
            ),
            reason: '${entry.key} wght 轴值应与 fontWeight 一致',
          );
        }
      }
    });
  });

  group('开屏遮罩状态栏反色', () {
    for (final (name, size) in [
      ('iPhone 竖屏', const Size(390, 844)),
      ('iPad 宽屏', const Size(1024, 768)),
    ]) {
      testWidgets(
        '$name 深色模式下白底开屏可见期间强制发出 SystemUiOverlayStyle.dark，退场后切回深色页样式',
        (tester) async {
          await _runOnIos(tester, size, () async {
            final platform = tester.binding.platformDispatcher;
            platform.platformBrightnessTestValue = Brightness.dark;
            addTearDown(platform.clearPlatformBrightnessTestValue);

            final dependencies = AppDependencies(
              mediaRepository: MockMediaRepository(),
              connectionService: MockConnectionService(),
            );
            dependencies.settings.setThemeMode(ThemeMode.dark);
            addTearDown(dependencies.dispose);

            await tester.pumpWidget(LumaApp(dependencies: dependencies));
            await tester.pump();

            final splash = find.bySemanticsLabel('轻影正在启动');
            expect(splash, findsOneWidget);

            final splashRegion = tester
                .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
                  find
                      .ancestor(
                        of: splash,
                        matching: find.byType(
                          AnnotatedRegion<SystemUiOverlayStyle>,
                        ),
                      )
                      .first,
                );
            expect(splashRegion.value, SystemUiOverlayStyle.dark);
            expect(
              SystemChrome.latestStyle?.statusBarBrightness,
              SystemUiOverlayStyle.dark.statusBarBrightness,
            );
            expect(
              SystemChrome.latestStyle?.statusBarIconBrightness,
              SystemUiOverlayStyle.dark.statusBarIconBrightness,
            );

            // 开屏最短展示 + 淡出结束后移除遮罩，状态栏自动切回底层深色连接页样式。
            await tester.pump(const Duration(milliseconds: 2700));
            await tester.pump(const Duration(milliseconds: 400));
            expect(splash, findsNothing);
            expect(
              SystemChrome.latestStyle?.statusBarBrightness,
              SystemUiOverlayStyle.light.statusBarBrightness,
            );
            expect(
              SystemChrome.latestStyle?.statusBarIconBrightness,
              SystemUiOverlayStyle.light.statusBarIconBrightness,
            );
          });
        },
      );
    }
  });
}

void _configureViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  addTearDown(() {
    tester.view.resetPadding();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _runOnIos(
  WidgetTester tester,
  Size size,
  Future<void> Function() body,
) async {
  _configureViewport(tester, size);
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

Finder _lumaField(String label) => find.byWidgetPredicate(
  (widget) => widget is LumaTextField && widget.label == label,
);

Finder _innerFieldFinder(String label) =>
    find.descendant(of: _lumaField(label), matching: find.byType(TextField));

TextField _innerTextField(WidgetTester tester, String label) =>
    tester.widget<TextField>(_innerFieldFinder(label));
