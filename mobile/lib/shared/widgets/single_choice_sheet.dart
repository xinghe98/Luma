// 通用单选弹层适配层：保留 BottomSheetChoice 与 showSingleChoiceSheet 既有调用契约，
// 底层全部委托给自研 showLumaChoiceSheet 呈现自适应抽屉/弹窗与图标井条目。
import 'package:flutter/material.dart';

import '../ui/luma_sheet.dart';

@immutable
class BottomSheetChoice<T> {
  const BottomSheetChoice({
    required this.value,
    required this.label,
    required this.icon,
    this.description,
  });

  final T value;
  final String label;
  final IconData icon;
  final String? description;
}

/// 在宽屏/TV 使用居中弹窗、窄屏使用底部抽屉，返回用户选中的值。
Future<T?> showSingleChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required String supportingText,
  required T? selectedValue,
  required List<BottomSheetChoice<T>> choices,
  bool? television,
}) {
  return showLumaChoiceSheet<T>(
    context,
    title: title,
    supportingText: supportingText,
    selectedValue: selectedValue,
    television: television,
    choices: [
      for (final choice in choices)
        LumaChoiceOption<T>(
          value: choice.value,
          label: choice.label,
          icon: choice.icon,
          description: choice.description,
        ),
    ],
  );
}
