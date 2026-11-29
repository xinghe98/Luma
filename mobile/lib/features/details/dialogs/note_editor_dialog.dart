// 笔记编辑弹层：统一使用 showLumaSheet、LumaTextField 与 LumaButton 呈现，
// 支持窄屏底部抽屉与宽屏/TV 居中圆角弹窗，退出时由弹层自动清理焦点与软键盘。
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';

/// 打开笔记编辑弹层并返回用户保存的去首尾空白文案；取消或 Escape 关闭返回 null。
Future<String?> showNoteEditorDialog(BuildContext context, String note) {
  final isTelevision =
      AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
  return showLumaSheet<String>(
    context,
    title: '编辑笔记',
    desktopMaxWidth: 480,
    television: isTelevision,
    builder: (sheetContext) => _NoteEditorSheetBody(
      initialNote: note,
      autofocus: !isTelevision,
    ),
  );
}

class _NoteEditorSheetBody extends StatefulWidget {
  const _NoteEditorSheetBody({
    required this.initialNote,
    required this.autofocus,
  });

  final String initialNote;
  final bool autofocus;

  @override
  State<_NoteEditorSheetBody> createState() => _NoteEditorSheetBodyState();
}

class _NoteEditorSheetBodyState extends State<_NoteEditorSheetBody> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaTextField(
          controller: _controller,
          autofocus: widget.autofocus,
          minLines: 3,
          maxLines: 5,
          hintText: '写下关于这段影像的想法',
        ),
        const SizedBox(height: LumaSpacing.lg),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: LumaSpacing.xs,
          runSpacing: LumaSpacing.xs,
          children: [
            LumaButton(
              label: '取消',
              variant: LumaButtonVariant.ghost,
              onPressed: () => Navigator.of(context).pop(),
            ),
            LumaButton(
              label: '保存',
              variant: LumaButtonVariant.primary,
              onPressed: () =>
                  Navigator.of(context).pop(_controller.text.trim()),
            ),
          ],
        ),
      ],
    );
  }
}
