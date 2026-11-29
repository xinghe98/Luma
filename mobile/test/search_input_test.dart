// 验证 SearchInput 在手机和宽屏、浅色与深色主题下的胶囊形态、垂直居中与清除按钮交互。
// 每次测试结束后自动还原窗口尺寸与文本控制器，不依赖网络或外部存储。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/features/search/widgets/search_input.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  const cases = <(String, Size, Brightness)>[
    ('手机浅色', Size(390, 844), Brightness.light),
    ('手机深色', Size(390, 844), Brightness.dark),
    ('Windows 宽屏浅色', Size(1280, 800), Brightness.light),
    ('Windows 宽屏深色', Size(1280, 800), Brightness.dark),
  ];

  for (final (name, size, brightness) in cases) {
    testWidgets('胶囊搜索框中文字在$name下保持垂直居中并支持清除', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = TextEditingController(text: '中文字');
      addTearDown(controller.dispose);
      var cleared = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: brightness == Brightness.dark
              ? LumaTheme.dark()
              : LumaTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: size.width > 720 ? 720 : size.width - 32,
                child: SearchInput(
                  textController: controller,
                  clearTooltip: '清除搜索',
                  onChanged: (_) {},
                  onSubmitted: (_) {},
                  onClear: () {
                    cleared = true;
                    controller.clear();
                  },
                ),
              ),
            ),
          ),
        ),
      );

      final lumaField = tester.widget<LumaTextField>(
        find.byType(LumaTextField),
      );
      expect(lumaField.pill, isTrue);
      expect(lumaField.height, LumaLayout.inputHeight);

      final frame = find.byKey(const ValueKey('search-input-frame'));
      expect(tester.getSize(frame).height, greaterThanOrEqualTo(52));
      final frameCenter = tester.getCenter(frame);
      final editableCenter = tester.getCenter(find.byType(EditableText));
      expect((frameCenter.dy - editableCenter.dy).abs(), lessThan(1.0));

      final clearButton = find.byTooltip('清除搜索');
      expect(clearButton, findsOneWidget);
      await tester.tap(clearButton);
      await tester.pump();
      expect(cleared, isTrue);
      expect(controller.text, isEmpty);
      expect(find.byTooltip('清除搜索'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
