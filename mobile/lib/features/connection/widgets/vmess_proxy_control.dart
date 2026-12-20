// VMess 代理入口与配置弹层：普通端在连接页表单下方以 LumaTile 展示网络与代理入口，
// TV 端保留顶部操作钮；配置弹层统一委托 showLumaSheet，按状态切换录入、启停与换节点流程。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../data/proxy/vmess_proxy_controller.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../settings/dialogs/tv_field_halo.dart';
import '../../shell/widgets/tv_field_gate.dart';

/// 普通端连接页代理入口行：配合 LumaGroup 放在表单卡片下方，点击打开代理配置弹层。
class VmessProxyTile extends StatelessWidget {
  /// 创建网络与代理入口行。
  const VmessProxyTile({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onStart,
    required this.onStop,
    required this.onImport,
    required this.onDelete,
  });

  final VmessProxyController controller;
  final bool enabled;
  final Future<bool> Function() onStart;
  final Future<void> Function() onStop;
  final Future<void> Function(String value) onImport;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final active = controller.isActive;
        final profileName = controller.profile?.displayName.trim();
        final trailingValue = active
            ? (profileName != null && profileName.isNotEmpty
                  ? '代理已开 · $profileName'
                  : '代理已开')
            : '未启用';
        return LumaTile(
          icon: active ? Icons.shield_rounded : Icons.shield_outlined,
          iconAccent: active,
          title: '网络与代理',
          trailingValue: trailingValue,
          showChevron: true,
          enabled: enabled,
          onTap: enabled
              ? () => unawaited(
                  showVmessProxyDialog(
                    context,
                    controller: controller,
                    onStart: onStart,
                    onStop: onStop,
                    onImport: onImport,
                    onDelete: onDelete,
                  ),
                )
              : null,
        );
      },
    );
  }
}

/// 代理快捷操作钮：供 TV 连接页标题旁与独立挂载场景使用，文案随代理状态切换。
class VmessProxyAppBarAction extends StatelessWidget {
  /// 创建代理快捷操作钮。
  const VmessProxyAppBarAction({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onStart,
    required this.onStop,
    required this.onImport,
    required this.onDelete,
  });

  final VmessProxyController controller;
  final bool enabled;
  final Future<bool> Function() onStart;
  final Future<void> Function() onStop;
  final Future<void> Function(String value) onImport;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final television =
        AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final label = controller.isActive ? '代理已开' : '代理';
        final button = LumaButton(
          label: label,
          variant: LumaButtonVariant.ghost,
          accentText: true,
          size: television ? LumaButtonSize.large : LumaButtonSize.medium,
          focusBorderWidth: television ? LumaTvLayout.focusStroke : 2,
          onPressed: enabled
              ? () => unawaited(
                  showVmessProxyDialog(
                    context,
                    controller: controller,
                    onStart: onStart,
                    onStop: onStop,
                    onImport: onImport,
                    onDelete: onDelete,
                  ),
                )
              : null,
        );
        if (!television) return button;
        return ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: LumaTvLayout.controlMinHeight,
          ),
          child: button,
        );
      },
    );
  }
}

/// 打开 VMess 代理弹层：窄屏底部抽屉、宽屏与 TV 居中大圆角浮层。
///
/// 未配置时直接录入分享链接；已保存时展示节点卡并支持一键启停、更换或隔离删除。
Future<void> showVmessProxyDialog(
  BuildContext context, {
  required VmessProxyController controller,
  required Future<bool> Function() onStart,
  required Future<void> Function() onStop,
  required Future<void> Function(String value) onImport,
  required Future<void> Function() onDelete,
}) {
  final isTelevision =
      AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
  return showLumaSheet<void>(
    context,
    desktopMaxWidth: isTelevision ? 560 : 480,
    showCloseButton: false,
    television: isTelevision,
    contentPadding: const EdgeInsets.fromLTRB(
      LumaSpacing.lg,
      LumaSpacing.md,
      LumaSpacing.lg,
      LumaSpacing.lg,
    ),
    builder: (context) => _VmessProxySheetContent(
      controller: controller,
      onStart: onStart,
      onStop: onStop,
      onImport: onImport,
      onDelete: onDelete,
    ),
  );
}

class _VmessProxySheetContent extends StatefulWidget {
  const _VmessProxySheetContent({
    required this.controller,
    required this.onStart,
    required this.onStop,
    required this.onImport,
    required this.onDelete,
  });

  final VmessProxyController controller;
  final Future<bool> Function() onStart;
  final Future<void> Function() onStop;
  final Future<void> Function(String value) onImport;
  final Future<void> Function() onDelete;

  @override
  State<_VmessProxySheetContent> createState() =>
      _VmessProxySheetContentState();
}

class _VmessProxySheetContentState extends State<_VmessProxySheetContent> {
  late final TextEditingController _link;
  FocusNode? _linkFocusNode;
  var _submitting = false;
  var _replacing = false;
  bool? _isTelevision;

  VmessProxyController get _controller => widget.controller;

  bool get isTelevision => _isTelevision ?? false;

  /// TV：链接字段焦点节点不参与方向遍历，浏览焦点在 TvTextFieldGate 闸门上；
  /// 普通端不注入节点，保持系统默认行为。
  FocusNode get _linkFocus => _linkFocusNode ??= FocusNode(
    debugLabel: 'vmess-link-field',
    skipTraversal: isTelevision,
  );

  bool get _busy {
    final phase = _controller.phase;
    return _submitting ||
        phase == VmessProxyPhase.loading ||
        phase == VmessProxyPhase.starting ||
        phase == VmessProxyPhase.stopping;
  }

  bool get _hasSavedProfile => _controller.profile != null;

  bool get _showLinkEditor => !_hasSavedProfile || _replacing;

  double get _focusStroke => isTelevision ? LumaTvLayout.focusStroke : 2;

  @override
  void initState() {
    super.initState();
    _link = TextEditingController();
    _link.addListener(_onChanged);
    _controller.addListener(_onChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 独立嵌入时沿用普通端交互；应用内由 AppScope 提供设备形态。
    _isTelevision ??=
        AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _linkFocusNode?.dispose();
    _link
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    // 删除配置后回到首次录入态。
    if (!_hasSavedProfile && _replacing) {
      _replacing = false;
    }
    setState(() {});
  }

  /// 构造链接输入框；TV 包一层浏览闸门（OK 才编辑，编辑态 Back 先退回外层
  /// 而不关闭弹层），且不自动聚焦以避免直接弹出 IME。
  Widget _buildLinkField({required bool enabled, required bool autofocus}) {
    final pasteButton = LumaIconButton(
      icon: Icons.content_paste_rounded,
      tooltip: '粘贴',
      variant: LumaIconButtonVariant.ghost,
      size: isTelevision ? 44 : 36,
      focusBorderWidth: _focusStroke,
      onPressed: !enabled ? null : () => unawaited(_paste()),
    );
    final field = LumaTextField(
      controller: _link,
      enabled: enabled,
      focusNode: isTelevision ? _linkFocus : null,
      autofocus: isTelevision ? false : autofocus,
      label: _hasSavedProfile ? '新的 VMess 链接' : 'VMess 链接',
      hintText: 'vmess://…',
      minLines: 1,
      maxLines: 3,
      keyboardType: TextInputType.visiblePassword,
      textInputAction: TextInputAction.done,
      height: isTelevision ? LumaTvLayout.controlMinHeight : LumaLayout.inputHeight,
      suffix: pasteButton,
      onSubmitted: (_) {
        if (!enabled) return;
        unawaited(_replacing ? _replaceAndStart() : _connect());
      },
    );
    if (!isTelevision) return field;
    return TvTextFieldGate(
      // 编辑区首次挂载即落在闸门，打开或更换节点均不自动弹出 IME。
      autofocus: true,
      fieldFocusNode: _linkFocus,
      builder: (context, focused) =>
          TvFieldHalo(focused: focused, child: field),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final profile = _controller.profile;
    final active = _controller.isActive;
    final showDisconnect =
        active || _controller.phase == VmessProxyPhase.stopping;
    final message = _controller.message;
    final subtitle = _dialogSubtitle(showDisconnect: showDisconnect);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: isTelevision ? 0 : 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _dialogTitle(showDisconnect: showDisconnect),
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: surfaces.ink,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: LumaSpacing.xxs),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: surfaces.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (!isTelevision)
              LumaIconButton(
                icon: Icons.close_rounded,
                tooltip: '关闭',
                variant: LumaIconButtonVariant.ghost,
                size: 32,
                backgroundColor: surfaces.sunken.withValues(alpha: 0.72),
                iconColor: surfaces.muted,
                onPressed: _busy ? null : () => Navigator.pop(context),
              ),
          ],
        ),
        const SizedBox(height: LumaSpacing.md),
        if (_hasSavedProfile && !_replacing)
          _SavedProfileCard(
            displayName: profile!.displayName,
            statusLabel: _statusLabel(active: active),
            active: active,
            failure: _controller.phase == VmessProxyPhase.failure,
            busy: _busy,
          ),
        if (_showLinkEditor)
          _buildLinkField(
            enabled: !_busy && !showDisconnect,
            autofocus: !_hasSavedProfile && !showDisconnect,
          ),
        if (message != null) ...[
          const SizedBox(height: LumaSpacing.sm),
          LumaBanner(
            tone: LumaBannerTone.error,
            title: message,
            focusBorderWidth: _focusStroke,
          ),
        ],
        const SizedBox(height: LumaSpacing.md),
        ..._buildActionColumn(showDisconnect: showDisconnect),
      ],
    );
  }

  /// 构建弹层操作区：窄屏与 TV 端纵向全宽排布并隔离删除项；宽屏弹窗采用紧凑右对齐动作栏。
  List<Widget> _buildActionColumn({required bool showDisconnect}) {
    final surfaces = context.lumaSurfaces;
    final isWideDialog =
        !isTelevision &&
        MediaQuery.sizeOf(context).width >= LumaLayout.actionWidthBreakpoint;

    if (isWideDialog) {
      return _buildWideDialogActions(
        showDisconnect: showDisconnect,
        surfaces: surfaces,
      );
    }

    final secondarySize =
        isTelevision ? LumaButtonSize.large : LumaButtonSize.medium;

    final Widget primary;
    if (showDisconnect) {
      primary = _actionButton(
        label: _disconnectLabel,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.large,
        expand: true,
        autofocus: isTelevision,
        loading:
            _controller.phase == VmessProxyPhase.stopping || _submitting,
        onPressed: _busy ? null : () => unawaited(_disconnect()),
      );
    } else if (_replacing) {
      primary = _actionButton(
        label: _replaceLabel,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.large,
        expand: true,
        loading: _submitting ||
            _controller.phase == VmessProxyPhase.starting ||
            _controller.phase == VmessProxyPhase.loading,
        onPressed: _busy || _link.text.trim().isEmpty
            ? null
            : () => unawaited(_replaceAndStart()),
      );
    } else {
      primary = _actionButton(
        label: _primaryLabel,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.large,
        expand: true,
        autofocus: isTelevision && _hasSavedProfile,
        loading: _submitting ||
            _controller.phase == VmessProxyPhase.starting ||
            _controller.phase == VmessProxyPhase.loading,
        onPressed: _busy ? null : () => unawaited(_onPrimaryPressed()),
      );
    }

    if (showDisconnect) {
      return [
        primary,
        const SizedBox(height: LumaSpacing.xs),
        _actionButton(
          label: '关闭',
          variant: LumaButtonVariant.ghost,
          size: secondarySize,
          expand: true,
          onPressed: _busy ? null : () => Navigator.pop(context),
        ),
      ];
    }

    if (_replacing) {
      return [
        primary,
        const SizedBox(height: LumaSpacing.xs),
        _actionButton(
          label: '返回',
          variant: LumaButtonVariant.secondary,
          size: secondarySize,
          expand: true,
          onPressed: _busy
              ? null
              : () => setState(() {
                  _replacing = false;
                  _link.clear();
                }),
        ),
      ];
    }

    if (_hasSavedProfile) {
      return [
        primary,
        const SizedBox(height: LumaSpacing.xs),
        Row(
          children: [
            Expanded(
              child: _actionButton(
                label: '更换节点',
                variant: LumaButtonVariant.secondary,
                size: secondarySize,
                expand: true,
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _replacing = true;
                        _link.clear();
                      }),
              ),
            ),
            const SizedBox(width: LumaSpacing.xs),
            Expanded(
              child: _actionButton(
                label: '取消',
                variant: LumaButtonVariant.ghost,
                size: secondarySize,
                expand: true,
                onPressed: _busy ? null : () => Navigator.pop(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: LumaSpacing.sm),
        SizedBox(
          height: LumaStroke.hairline,
          width: double.infinity,
          child: ColoredBox(color: surfaces.hairline),
        ),
        const SizedBox(height: LumaSpacing.sm),
        _actionButton(
          label: '删除',
          icon: Icons.delete_outline_rounded,
          variant: LumaButtonVariant.destructive,
          size: secondarySize,
          expand: true,
          onPressed: _busy ? null : () => unawaited(_delete()),
        ),
      ];
    }

    return [
      primary,
      const SizedBox(height: LumaSpacing.xs),
      _actionButton(
        label: '取消',
        variant: LumaButtonVariant.ghost,
        size: secondarySize,
        expand: true,
        onPressed: _busy ? null : () => Navigator.pop(context),
      ),
    ];
  }

  /// 构建宽屏桌面弹窗的 36dp 紧凑动作栏；大字体或窄约束下自动将删除动作下移隔离以防挤压。
  List<Widget> _buildWideDialogActions({
    required bool showDisconnect,
    required LumaSurfaces surfaces,
  }) {
    if (showDisconnect) {
      final closeBtn = _actionButton(
        label: '关闭',
        variant: LumaButtonVariant.ghost,
        size: LumaButtonSize.medium,
        onPressed: _busy ? null : () => Navigator.pop(context),
      );
      final primaryDisconnectBtn = _actionButton(
        label: _disconnectLabel,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        loading:
            _controller.phase == VmessProxyPhase.stopping || _submitting,
        onPressed: _busy ? null : () => unawaited(_disconnect()),
      );
      return [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: LumaSpacing.xs,
          runSpacing: LumaSpacing.xs,
          children: [closeBtn, primaryDisconnectBtn],
        ),
      ];
    }

    final primaryLoading =
        _submitting ||
        _controller.phase == VmessProxyPhase.starting ||
        _controller.phase == VmessProxyPhase.loading;

    if (_replacing) {
      final backSecondaryBtn = _actionButton(
        label: '返回',
        variant: LumaButtonVariant.secondary,
        size: LumaButtonSize.medium,
        onPressed: _busy
            ? null
            : () => setState(() {
                _replacing = false;
                _link.clear();
              }),
      );
      final primarySaveStartBtn = _actionButton(
        label: _replaceLabel,
        variant: LumaButtonVariant.primary,
        size: LumaButtonSize.medium,
        loading: primaryLoading,
        onPressed: _busy || _link.text.trim().isEmpty
            ? null
            : () => unawaited(_replaceAndStart()),
      );
      return [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: LumaSpacing.xs,
          runSpacing: LumaSpacing.xs,
          children: [backSecondaryBtn, primarySaveStartBtn],
        ),
      ];
    }

    final cancelGhostBtn = _actionButton(
      label: '取消',
      variant: LumaButtonVariant.ghost,
      size: LumaButtonSize.medium,
      onPressed: _busy ? null : () => Navigator.pop(context),
    );
    final primaryBtn = _actionButton(
      label: _primaryLabel,
      variant: LumaButtonVariant.primary,
      size: LumaButtonSize.medium,
      loading: primaryLoading,
      onPressed: _busy ? null : () => unawaited(_onPrimaryPressed()),
    );

    if (_hasSavedProfile) {
      final deleteBtn = _actionButton(
        label: '删除',
        icon: Icons.delete_outline_rounded,
        variant: LumaButtonVariant.destructive,
        size: LumaButtonSize.medium,
        onPressed: _busy ? null : () => unawaited(_delete()),
      );
      final replaceSecondaryBtn = _actionButton(
        label: '更换节点',
        variant: LumaButtonVariant.secondary,
        size: LumaButtonSize.medium,
        onPressed: _busy
            ? null
            : () => setState(() {
                _replacing = true;
                _link.clear();
              }),
      );
      final trailingGroup = Wrap(
        alignment: WrapAlignment.end,
        spacing: LumaSpacing.xs,
        runSpacing: LumaSpacing.xs,
        children: [cancelGhostBtn, replaceSecondaryBtn, primaryBtn],
      );

      return [
        LayoutBuilder(
          builder: (context, constraints) {
            final scaledFont = MediaQuery.textScalerOf(context).scale(14);
            if (constraints.maxWidth < 380 || scaledFont > 19.6) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  trailingGroup,
                  const SizedBox(height: LumaSpacing.sm),
                  SizedBox(
                    height: LumaStroke.hairline,
                    width: double.infinity,
                    child: ColoredBox(color: surfaces.hairline),
                  ),
                  const SizedBox(height: LumaSpacing.sm),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: deleteBtn,
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                deleteBtn,
                const SizedBox(width: LumaSpacing.xs),
                Expanded(child: trailingGroup),
              ],
            );
          },
        ),
      ];
    }

    return [
      Wrap(
        alignment: WrapAlignment.end,
        spacing: LumaSpacing.xs,
        runSpacing: LumaSpacing.xs,
        children: [cancelGhostBtn, primaryBtn],
      ),
    ];
  }

  /// 构造弹层按钮；TV 端补足 56dp 最小高度与 3dp 焦点描边。
  Widget _actionButton({
    required String label,
    IconData? icon,
    required LumaButtonVariant variant,
    required LumaButtonSize size,
    bool expand = false,
    bool autofocus = false,
    bool loading = false,
    required VoidCallback? onPressed,
  }) {
    final button = LumaButton(
      label: label,
      icon: icon,
      variant: variant,
      size: size,
      expand: expand,
      autofocus: autofocus,
      loading: loading,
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

  String get _disconnectLabel {
    final stopping = _controller.phase == VmessProxyPhase.stopping;
    return stopping || _submitting ? '关闭中…' : '关闭代理';
  }

  String _dialogTitle({required bool showDisconnect}) {
    if (showDisconnect) return '代理运行中';
    if (_hasSavedProfile && !_replacing) return '已保存的代理';
    if (_replacing) return '更换代理节点';
    return '连接代理';
  }

  String? _dialogSubtitle({required bool showDisconnect}) {
    if (showDisconnect) return null;
    if (!_hasSavedProfile && !_replacing) {
      return '仅代理轻影流量。粘贴一条 VMess 分享链接即可。';
    }
    if (_hasSavedProfile && _replacing) {
      return '粘贴新链接以替换当前节点。';
    }
    return null;
  }

  String get _primaryLabel {
    if (_controller.phase == VmessProxyPhase.starting) return '启动中…';
    if (_controller.phase == VmessProxyPhase.loading) return '处理中…';
    if (_controller.phase == VmessProxyPhase.failure) {
      return switch (_failureKind) {
        _ProxyFailureKind.stop => '重试关闭',
        _ProxyFailureKind.delete => '重试删除',
        _ProxyFailureKind.start ||
        _ProxyFailureKind.other => _hasSavedProfile ? '重新启动' : '重试',
      };
    }
    if (_hasSavedProfile) return '启动代理';
    return '保存并启动';
  }

  _ProxyFailureKind get _failureKind {
    final message = _controller.message;
    if (message == VmessProxyController.stopFailureMessage) {
      return _ProxyFailureKind.stop;
    }
    if (message != null && message.contains('删除失败')) {
      return _ProxyFailureKind.delete;
    }
    if (message == VmessProxyController.failureMessage ||
        (message != null && message.contains('导入'))) {
      return _ProxyFailureKind.start;
    }
    return _ProxyFailureKind.other;
  }

  String get _replaceLabel {
    if (_controller.phase == VmessProxyPhase.starting ||
        _controller.phase == VmessProxyPhase.loading) {
      return '处理中…';
    }
    return '保存并启动';
  }

  String _statusLabel({required bool active}) {
    if (active) return '运行中';
    return switch (_controller.phase) {
      VmessProxyPhase.starting => '正在启动…',
      VmessProxyPhase.stopping => '正在关闭…',
      VmessProxyPhase.loading => '正在处理…',
      VmessProxyPhase.failure => _failureStatusLabel,
      _ => '已保存，可直接启动',
    };
  }

  /// 失败态按 controller 消息区分启停/删除，避免一律写成“启动失败”。
  String get _failureStatusLabel => switch (_failureKind) {
    _ProxyFailureKind.stop => '关闭失败 · 可重试',
    _ProxyFailureKind.delete => '删除失败 · 可重试',
    _ProxyFailureKind.start || _ProxyFailureKind.other =>
      _controller.message != null && _controller.message!.contains('导入')
          ? '配置无效 · 可重试'
          : '启动失败 · 可重试',
  };

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    setState(() {
      _link.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    });
  }

  Future<void> _onPrimaryPressed() async {
    if (_controller.phase == VmessProxyPhase.failure) {
      switch (_failureKind) {
        case _ProxyFailureKind.stop:
          await _disconnect();
          return;
        case _ProxyFailureKind.delete:
          await _delete();
          return;
        case _ProxyFailureKind.start:
        case _ProxyFailureKind.other:
          break;
      }
    }
    await _connect();
  }

  Future<void> _connect() async {
    if (_busy || _controller.isActive) return;
    final typed = _link.text.trim();
    setState(() => _submitting = true);
    try {
      if (!_hasSavedProfile) {
        if (typed.isNotEmpty) {
          await widget.onImport(typed);
          if (_controller.phase == VmessProxyPhase.failure) return;
        } else {
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          final clip = data?.text?.trim() ?? '';
          if (clip.isEmpty) {
            await widget.onImport('');
            return;
          }
          await widget.onImport(clip);
          if (_controller.phase == VmessProxyPhase.failure) return;
        }
      }

      final started = await widget.onStart();
      if (!mounted) return;
      if (started || _controller.isActive) {
        _link.clear();
        _replacing = false;
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _replaceAndStart() async {
    if (_busy || _controller.isActive) return;
    final typed = _link.text.trim();
    if (typed.isEmpty) return;
    setState(() => _submitting = true);
    try {
      await widget.onImport(typed);
      if (_controller.phase == VmessProxyPhase.failure) return;
      final started = await widget.onStart();
      if (!mounted) return;
      if (started || _controller.isActive) {
        _link.clear();
        _replacing = false;
        Navigator.pop(context);
      } else if (mounted) {
        setState(() => _replacing = false);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _disconnect() async {
    if (_busy) return;
    setState(() => _submitting = true);
    try {
      await widget.onStop();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _delete() async {
    if (_busy || _controller.isActive) return;
    final confirmed = await showLumaConfirmSheet(
      context,
      title: '删除代理配置？',
      message: '删除后需要重新填写 VMess 分享链接。',
      confirmLabel: '删除',
      destructive: true,
      television: isTelevision,
    );
    if (!confirmed || !mounted) return;
    setState(() => _submitting = true);
    try {
      await widget.onDelete();
      if (mounted) {
        _link.clear();
        _replacing = false;
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

/// 弹层内已保存节点信息卡：使用 LumaSurface 与 LumaIconWell 呈现节点名称与运行状态。
class _SavedProfileCard extends StatelessWidget {
  const _SavedProfileCard({
    required this.displayName,
    required this.statusLabel,
    required this.active,
    required this.failure,
    required this.busy,
  });

  final String displayName;
  final String statusLabel;
  final bool active;
  final bool failure;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final statusColor = active
        ? surfaces.accentText
        : failure
        ? scheme.error
        : surfaces.muted;

    return LumaSurface(
      color: surfaces.canvas,
      elevation: LumaElevationLevel.flat,
      radius: LumaRadii.large,
      padding: const EdgeInsets.all(LumaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LumaIconWell(
                icon: active ? Icons.shield_rounded : Icons.shield_outlined,
                accent: active,
              ),
              const SizedBox(width: LumaSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: surfaces.ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (busy) ...[
            const SizedBox(height: LumaSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(LumaRadii.pill),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: surfaces.accent,
                backgroundColor: surfaces.sunken,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _ProxyFailureKind { start, stop, delete, other }
