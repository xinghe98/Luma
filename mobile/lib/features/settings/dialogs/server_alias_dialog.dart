// 服务器别名编辑弹层：统一使用 showLumaSheet、LumaTextField 与 LumaButton 呈现；
// TV 端保留 TvTextFieldGate 浏览闸门与 TvFieldHalo 焦点描边，退出时由弹层自动清理焦点与软键盘。
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../shell/widgets/tv_field_gate.dart';
import 'tv_field_halo.dart';

/// 打开服务器别名编辑弹层；取消或 Escape 返回 null，恢复默认返回空字符串。
Future<String?> showServerAliasDialog(
  BuildContext context,
  String currentName,
) {
  final isTelevision =
      AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
  return showLumaSheet<String>(
    context,
    title: '服务器别名',
    desktopMaxWidth: isTelevision ? 560 : 460,
    showCloseButton: !isTelevision,
    television: isTelevision,
    builder: (_) => _ServerAliasDialog(
      currentName: currentName,
      isTelevision: isTelevision,
    ),
  );
}

class _ServerAliasDialog extends StatefulWidget {
  const _ServerAliasDialog({
    required this.currentName,
    required this.isTelevision,
  });

  final String currentName;
  final bool isTelevision;

  @override
  State<_ServerAliasDialog> createState() => _ServerAliasDialogState();
}

class _ServerAliasDialogState extends State<_ServerAliasDialog> {
  late final TextEditingController _controller;
  FocusNode? _fieldFocusNode;

  bool get isTelevision => widget.isTelevision;

  /// TV：字段焦点节点不参与方向遍历，浏览焦点在 TvTextFieldGate 闸门上；
  /// 普通端不注入节点，保持输入框默认焦点管理。
  FocusNode get _fieldFocus => _fieldFocusNode ??= FocusNode(
    debugLabel: 'server-alias-field',
    skipTraversal: isTelevision,
  );

  double get _focusStroke => isTelevision ? LumaTvLayout.focusStroke : 2;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _fieldFocusNode?.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildField() {
    final field = LumaTextField(
      controller: _controller,
      focusNode: isTelevision ? _fieldFocus : null,
      // TV 由闸门持浏览焦点，OK 才进入编辑弹出 IME；普通端保持自动聚焦。
      autofocus: !isTelevision,
      label: '服务器名称',
      helperText: '仅保存在此设备',
      maxLength: 80,
      textInputAction: TextInputAction.done,
      height: isTelevision
          ? LumaTvLayout.controlMinHeight
          : LumaLayout.inputHeight,
      onSubmitted: (_) => Navigator.pop(context, _controller.text),
    );
    if (!isTelevision) return field;
    return TvTextFieldGate(
      // 打开弹层即落在字段闸门，方向键向下可达操作按钮。
      autofocus: true,
      fieldFocusNode: _fieldFocus,
      builder: (context, focused) =>
          TvFieldHalo(focused: focused, child: field),
    );
  }

  /// 构造动作胶囊钮；TV 端补足 56dp 最小高度与 3dp 焦点描边。
  Widget _actionButton({
    required String label,
    required LumaButtonVariant variant,
    required VoidCallback onPressed,
  }) {
    final button = LumaButton(
      label: label,
      variant: variant,
      size: isTelevision ? LumaButtonSize.large : LumaButtonSize.medium,
      focusBorderWidth: _focusStroke,
      onPressed: onPressed,
    );
    if (!isTelevision) return button;
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: LumaTvLayout.controlMinHeight,
      ),
      child: button,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildField(),
        const SizedBox(height: LumaSpacing.lg),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: LumaSpacing.xs,
          runSpacing: LumaSpacing.xs,
          children: [
            _actionButton(
              label: '恢复默认',
              variant: LumaButtonVariant.ghost,
              onPressed: () => Navigator.pop(context, ''),
            ),
            _actionButton(
              label: '取消',
              variant: LumaButtonVariant.ghost,
              onPressed: () => Navigator.pop(context),
            ),
            _actionButton(
              label: '保存',
              variant: LumaButtonVariant.primary,
              onPressed: () => Navigator.pop(context, _controller.text),
            ),
          ],
        ),
      ],
    );
  }
}
