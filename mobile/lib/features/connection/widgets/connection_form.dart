// 连接表单：承载地址、端口、账号密码输入、传输安全提示与主提交动作。
// 普通端收入单张无硬框 LumaSurface 并使用 LumaTextField / LumaButton / LumaBanner；
// TV 端保留 TvTextFieldGate + TvFieldHalo 遥控器浏览闸门与完整焦点链。
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme.dart';
import '../../../shared/layout/adaptive_action_width.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../settings/dialogs/tv_field_halo.dart';
import '../../shell/widgets/tv_field_gate.dart';
import '../connection_controller.dart';
import 'connection_notice.dart';

/// 服务器连接表单，负责字段级校验、输入焦点流转与连接提交。
class ConnectionForm extends StatefulWidget {
  /// 创建连接表单。
  const ConnectionForm({
    super.key,
    required this.controller,
    required this.hostController,
    required this.portController,
    required this.usernameController,
    required this.passwordController,
    required this.enabled,
    this.proxied = false,
    this.television = false,
    this.connectFocusNode,
    required this.onConnect,
  });

  final ConnectionController controller;
  final TextEditingController hostController;
  final TextEditingController portController;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool enabled;
  final bool proxied;

  /// TV：字段外层持浏览焦点，OK 才进入编辑；连接按钮在失败后接回焦点。
  final bool television;

  /// 可选的「立即连接」按钮焦点节点；TV 在连接失败后交回该按钮。
  final FocusNode? connectFocusNode;
  final VoidCallback onConnect;

  @override
  State<ConnectionForm> createState() => _ConnectionFormState();
}

class _ConnectionFormState extends State<ConnectionForm> {
  FocusNode? _hostField;
  FocusNode? _portField;
  FocusNode? _usernameField;
  FocusNode? _passwordField;
  bool _submitted = false;

  /// TV：字段节点不参与方向遍历（浏览焦点落在外层闸门上），
  /// 只经 OK/requestFocus 进入编辑；Next 链由提交回调显式驱动。
  FocusNode _createField(String label) => FocusNode(
    debugLabel: 'connection-field-$label',
    skipTraversal: widget.television,
  );

  FocusNode get _host => _hostField ??= _createField('host');
  FocusNode get _port => _portField ??= _createField('port');
  FocusNode get _username => _usernameField ??= _createField('username');
  FocusNode get _password => _passwordField ??= _createField('password');

  /// 显式 Next 链（普通端与 TV 共用）：地址 → 端口 → 用户名 → 密码 → 提交。
  void _submitHost(String value) => _port.requestFocus();
  void _submitPort(String value) => _username.requestFocus();
  void _submitUsername(String value) => _password.requestFocus();

  /// 校验失败时把焦点移到第一个出错的字段，并阻止提交。
  void _handleConnect() {
    setState(() => _submitted = true);
    if (_hostError != null) {
      _host.requestFocus();
      return;
    }
    if (_portError != null) {
      _port.requestFocus();
      return;
    }
    widget.onConnect();
  }

  String? get _hostError {
    final text = widget.hostController.text.trim();
    if (text.isEmpty) return '请输入服务器地址';
    if (text.contains(' ')) return '地址不能包含空格';
    return null;
  }

  String? get _portError {
    final text = widget.portController.text.trim();
    if (text.isEmpty) return null;
    final port = int.tryParse(text);
    if (port == null || port < 1 || port > 65535) return '端口范围为 1–65535';
    return null;
  }

  @override
  void initState() {
    super.initState();
    widget.hostController.addListener(_revalidate);
    widget.portController.addListener(_revalidate);
  }

  /// 已提交后随输入实时刷新错误提示，让修正立即生效。
  void _revalidate() {
    if (_submitted && mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.hostController.removeListener(_revalidate);
    widget.portController.removeListener(_revalidate);
    _hostField?.dispose();
    _portField?.dispose();
    _usernameField?.dispose();
    _passwordField?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final isLoading = widget.controller.isLoading;
    final inputEnabled = widget.enabled && !isLoading;
    // iOS 纯数字键盘缺少下一项按键；启用 signed 拉起带 Return/Next 的数字与符号键盘，
    // 仍由 digitsOnly 过滤器限制只输入数字。
    final portKeyboardType =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
        ? const TextInputType.numberWithOptions(signed: true)
        : TextInputType.number;

    final hostAndPort = LayoutBuilder(
      builder: (context, constraints) {
        final host = widget.television
            ? _buildTvHostField(enabled: inputEnabled)
            : LumaTextField(
                controller: widget.hostController,
                focusNode: _host,
                autofocus: false,
                enabled: inputEnabled,
                label: '服务器地址',
                hintText: '192.168.1.10',
                prefixIcon: Icons.dns_outlined,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                onSubmitted: _submitHost,
                errorText: _submitted ? _hostError : null,
              );
        final port = widget.television
            ? _buildTvPortField(enabled: inputEnabled)
            : LumaTextField(
                controller: widget.portController,
                focusNode: _port,
                enabled: inputEnabled,
                label: '端口',
                hintText: '8080',
                prefixIcon: Icons.tag_rounded,
                keyboardType: portKeyboardType,
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onSubmitted: _submitPort,
                errorText: _submitted ? _portError : null,
              );
        final minRowWidth = widget.television ? 400.0 : 340.0;
        if (constraints.maxWidth < minRowWidth ||
            MediaQuery.textScalerOf(context).scale(18) > 25) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              host,
              const SizedBox(height: LumaSpacing.md),
              port,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: host),
            const SizedBox(width: LumaSpacing.sm),
            Expanded(flex: 2, child: port),
          ],
        );
      },
    );

    final usernameField = widget.television
        ? _buildTvUsernameField(enabled: inputEnabled)
        : LumaTextField(
            controller: widget.usernameController,
            focusNode: _username,
            enabled: inputEnabled,
            label: '用户名',
            prefixIcon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: _submitUsername,
          );

    final passwordField = widget.television
        ? _buildTvPasswordField(enabled: inputEnabled, isLoading: isLoading)
        : LumaTextField(
            controller: widget.passwordController,
            focusNode: _password,
            enabled: inputEnabled,
            label: '密码',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: true,
            showPasswordToggle: true,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: isLoading ? null : (_) => _handleConnect(),
          );

    // 传输安全说明保持柔和中性色，未出错时不使用错误红。
    final transportHint = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            widget.proxied ? Icons.shield_outlined : Icons.lock_open_rounded,
            size: 15,
            color: surfaces.muted,
          ),
        ),
        const SizedBox(width: LumaSpacing.xs),
        Expanded(
          child: Text(
            widget.proxied
                ? '用户名和密码将通过 VMess 通道发送到内网服务器。'
                : '当前服务器使用 HTTP，用户名和密码仅应在可信局域网内传输。',
            style: theme.textTheme.bodySmall?.copyWith(color: surfaces.muted),
          ),
        ),
      ],
    );

    final submitAction = widget.television
        ? AdaptiveActionWidth(
            maxWidth: 520,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: LumaTvLayout.controlMinHeight,
              ),
              child: LumaButton(
                label: isLoading ? '正在连接' : '立即连接',
                icon: Icons.link_rounded,
                size: LumaButtonSize.large,
                expand: true,
                loading: isLoading,
                focusNode: widget.connectFocusNode,
                focusBorderWidth: LumaTvLayout.focusStroke,
                onPressed: !widget.enabled || isLoading ? null : _handleConnect,
              ),
            ),
          )
        : LumaButton(
            label: isLoading ? '正在连接' : '立即连接',
            icon: Icons.link_rounded,
            size: LumaButtonSize.large,
            adaptiveWidth: true,
            loading: isLoading,
            onPressed: !widget.enabled || isLoading ? null : _handleConnect,
          );

    final fieldsAndAction = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hostAndPort,
        const SizedBox(height: LumaSpacing.md),
        usernameField,
        const SizedBox(height: LumaSpacing.md),
        passwordField,
        const SizedBox(height: LumaSpacing.sm),
        transportHint,
        const SizedBox(height: LumaSpacing.md),
        submitAction,
      ],
    );

    final noticeChild = widget.controller.message == null
        ? const SizedBox.shrink(key: ValueKey('connection-notice-empty'))
        : Padding(
            key: ValueKey(widget.controller.message),
            padding: const EdgeInsets.only(top: LumaSpacing.sm),
            child: ConnectionNotice(
              phase: widget.controller.phase,
              message: widget.controller.message!,
            ),
          );

    final noticeSlot = AnimatedSize(
      duration: LumaMotion.forContext(context, LumaMotion.normal),
      curve: LumaMotion.standard,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: LumaMotion.forContext(context, LumaMotion.normal),
        switchInCurve: LumaMotion.standard,
        switchOutCurve: LumaMotion.standard,
        child: noticeChild,
      ),
    );

    // TV 焦点顺序：地址 → 端口 → 用户名 → 密码 → 立即连接；代理入口位于表单标题旁。
    if (widget.television) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [fieldsAndAction, noticeSlot],
      );
    }

    // 普通端将输入与主按钮收入单张无硬框 LumaSurface；状态横幅落于卡片下方的画布层。
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LumaSurface(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? LumaSpacing.md : LumaSpacing.lg,
                vertical: LumaSpacing.md,
              ),
              child: fieldsAndAction,
            ),
            noticeSlot,
          ],
        );
      },
    );
  }

  Widget _buildTvHostField({required bool enabled}) => _tvField(
    fieldFocusNode: _host,
    child: TextField(
      controller: widget.hostController,
      focusNode: _host,
      autofocus: false,
      enabled: enabled,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      onSubmitted: _submitHost,
      decoration: InputDecoration(
        labelText: '服务器地址',
        hintText: '192.168.1.10',
        prefixIcon: const Icon(Icons.dns_outlined),
        errorText: _submitted ? _hostError : null,
      ),
    ),
  );

  Widget _buildTvPortField({required bool enabled}) => _tvField(
    fieldFocusNode: _port,
    child: TextField(
      controller: widget.portController,
      focusNode: _port,
      enabled: enabled,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onSubmitted: _submitPort,
      decoration: InputDecoration(
        labelText: '端口',
        hintText: '8080',
        prefixIcon: const Icon(Icons.tag_rounded),
        errorText: _submitted ? _portError : null,
      ),
    ),
  );

  Widget _buildTvUsernameField({required bool enabled}) => _tvField(
    fieldFocusNode: _username,
    child: TextField(
      controller: widget.usernameController,
      focusNode: _username,
      enabled: enabled,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      enableSuggestions: false,
      onSubmitted: _submitUsername,
      decoration: const InputDecoration(
        labelText: '用户名',
        prefixIcon: Icon(Icons.person_outline_rounded),
      ),
    ),
  );

  Widget _buildTvPasswordField({
    required bool enabled,
    required bool isLoading,
  }) => _tvField(
    fieldFocusNode: _password,
    child: TextField(
      controller: widget.passwordController,
      focusNode: _password,
      enabled: enabled,
      obscureText: true,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      enableSuggestions: false,
      onSubmitted: isLoading ? null : (_) => _handleConnect(),
      decoration: const InputDecoration(
        labelText: '密码',
        prefixIcon: Icon(Icons.lock_outline_rounded),
      ),
    ),
  );

  /// TV：字段包一层浏览闸门，闸门持焦点时描边并确保字段可见。
  Widget _tvField({required FocusNode fieldFocusNode, required Widget child}) {
    return TvTextFieldGate(
      fieldFocusNode: fieldFocusNode,
      autofocus: identical(fieldFocusNode, _host),
      builder: (context, gateFocused) => TvFieldHalo(
        focused: gateFocused,
        child: Theme(
          data: Theme.of(context).copyWith(
            inputDecorationTheme: Theme.of(context).inputDecorationTheme
                .copyWith(
                  constraints: const BoxConstraints(
                    minHeight: LumaTvLayout.controlMinHeight,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: LumaSpacing.md,
                    vertical: LumaSpacing.md,
                  ),
                ),
          ),
          child: child,
        ),
      ),
    );
  }
}
