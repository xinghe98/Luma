// 成员详情页面：在 720dp 限宽 LumaPage 内管理账号启停状态、媒体源授权、密码重置与已登录设备。
// 协同 AccessRepository、SourceRepository、LoginSessionTile 与 showConfirmationDialog 完成变更。
import 'package:flutter/material.dart';

import '../../../core/extensions.dart';
import '../../../core/theme.dart';
import '../../../data/models/api_access.dart';
import '../../../data/models/api_source.dart';
import '../../../data/repositories/access_repository.dart';
import '../../../data/repositories/source_repository.dart';
import '../../../shared/library/library_kind_presentation.dart';
import '../../../shared/states/empty_state.dart';
import '../../../shared/states/skeleton.dart';
import '../../../shared/ui/luma_ui.dart';
import '../dialogs/confirmation_dialog.dart';
import 'access_widgets.dart';

/// 管理员成员详情页，负责调整单个成员的登录状态、密码、媒体源权限及已登录设备。
class MemberDetailPage extends StatefulWidget {
  /// 创建成员详情页。
  const MemberDetailPage({
    super.key,
    required this.access,
    required this.sources,
    required this.user,
  });

  /// 成员与会话访问控制仓储。
  final AccessRepository access;

  /// 媒体源仓储，用于拉取全部可授权目录。
  final SourceRepository sources;

  /// 进入页面时已知的成员模型，用于首帧即时渲染。
  final AccessUser user;

  @override
  State<MemberDetailPage> createState() => _MemberDetailPageState();
}

class _MemberDetailPageState extends State<MemberDetailPage> {
  late AccessUser _user;
  List<Source>? _sources;
  List<LoginSession>? _sessions;
  Set<String> _grants = {};
  Object? _error;
  final _saving = <String>{};
  bool _savingUser = false;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    _load();
  }

  bool get _busy => _savingUser || _saving.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final title = _user.name.isNotEmpty ? _user.name : _user.username;
    final topBar = LumaTopBar.detail(
      title: title,
      actions: [
        LumaIconButton(
          icon: Icons.refresh_rounded,
          tooltip: '刷新',
          variant: LumaIconButtonVariant.ghost,
          onPressed: _busy ? null : _load,
        ),
      ],
    );

    if (_sources == null || _sessions == null) {
      if (_error != null) {
        return LumaPage(
          width: LumaPageWidth.compact,
          topBar: topBar,
          child: EmptyState(
            icon: Icons.cloud_off_outlined,
            title: '无法读取成员资料',
            message: '请检查服务器连接后重试。',
            action: LumaButton(
              icon: Icons.refresh_rounded,
              label: '重新加载',
              onPressed: _load,
            ),
          ),
        );
      }
      return LumaPage(
        width: LumaPageWidth.compact,
        applyHorizontalPadding: false,
        topBar: topBar,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LumaLayout.settingsMaxWidth,
            ),
            child: const SettingsListSkeleton(items: 4),
          ),
        ),
      );
    }

    final surfaces = context.lumaSurfaces;
    return LumaPage.slivers(
      width: LumaPageWidth.compact,
      topBar: topBar,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: LumaSpacing.xs),
              if (_error != null) ...[
                LumaBanner(
                  tone: LumaBannerTone.error,
                  title: '成员资料刷新失败',
                  message: '当前仍显示上次成功加载的资料。',
                  actionLabel: '重试刷新',
                  onAction: _load,
                ),
                const SizedBox(height: LumaSpacing.md),
              ],
              LumaGroup(
                title: '账号与安全',
                children: [
                  LumaTile(
                    icon: _user.isAdmin
                        ? Icons.admin_panel_settings_outlined
                        : Icons.person_outline_rounded,
                    iconAccent: _user.isAdmin,
                    title: _user.name,
                    subtitle: '@${_user.username}',
                    trailingValue: _user.isAdmin
                        ? '管理员'
                        : (_user.enabled ? '已启用' : '已停用'),
                  ),
                  if (!_user.isAdmin)
                    LumaTile(
                      icon: Icons.verified_user_outlined,
                      title: '允许成员登录',
                      subtitle: _user.enabled
                          ? '关闭后会撤销全部已登录设备'
                          : '当前已停用，开启后成员可重新登录',
                      enabled: !_busy,
                      onTap: _busy ? null : () => _setEnabled(!_user.enabled),
                      trailing: ExcludeFocus(
                        child: LumaSwitch(
                          value: _user.enabled,
                          semanticsLabel: '允许成员登录',
                          onChanged: _busy ? null : _setEnabled,
                        ),
                      ),
                    ),
                  LumaTile(
                    icon: Icons.lock_reset_outlined,
                    title: '重置密码',
                    subtitle: '重置后所有已登录设备会退出登录',
                    showChevron: true,
                    enabled: !_busy,
                    onTap: _busy ? null : _resetPassword,
                  ),
                ],
              ),
              const SizedBox(height: LumaSpacing.lg),
              LumaGroup(
                title: '媒体源访问',
                children: _user.isAdmin
                    ? const [
                        LumaTile(
                          icon: Icons.folder_copy_outlined,
                          title: '全部媒体源',
                          subtitle: '管理员始终可以访问全部媒体源。',
                        ),
                      ]
                    : _sources!.isEmpty
                    ? const [
                        LumaTile(
                          icon: Icons.folder_off_outlined,
                          title: '暂无媒体源',
                          subtitle: '添加媒体源后可在此分配成员访问权限。',
                        ),
                      ]
                    : [
                        for (final source in _sources!)
                          LumaTile(
                            icon: LibraryKindPresentation.icon(
                              source.libraryKind,
                            ),
                            title: source.name,
                            subtitle: LibraryKindPresentation.label(
                              source.libraryKind,
                            ),
                            enabled: !_busy,
                            onTap: _busy
                                ? null
                                : () => _changeGrant(
                                    source.id,
                                    !_grants.contains(source.id),
                                  ),
                            trailing: _saving.contains(source.id)
                                ? SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: surfaces.accent,
                                    ),
                                  )
                                : ExcludeFocus(
                                    child: LumaSwitch(
                                      value: _grants.contains(source.id),
                                      semanticsLabel: source.name,
                                      onChanged: _busy
                                          ? null
                                          : (value) =>
                                                _changeGrant(source.id, value),
                                    ),
                                  ),
                          ),
                      ],
              ),
              const SizedBox(height: LumaSpacing.lg),
              LumaGroup(
                title: '登录设备',
                children: _sessions!.isEmpty
                    ? const [
                        LumaTile(
                          icon: Icons.devices_outlined,
                          title: '尚无登录设备',
                          subtitle: '成员登录后设备会显示在这里。',
                        ),
                      ]
                    : [
                        for (final session in _sessions!)
                          LoginSessionTile(
                            session: session,
                            revoking: _saving.contains(session.id),
                            onRevoke: _busy
                                ? null
                                : () => _revokeSession(session),
                          ),
                      ],
              ),
              if (!_user.isAdmin && _user.enabled) ...[
                const SizedBox(height: LumaSpacing.xl),
                LumaGroup(
                  children: [
                    LumaTile(
                      icon: Icons.person_off_outlined,
                      title: '停用此成员',
                      subtitle: '停用后该成员将无法登录，已登录设备会失效',
                      destructive: true,
                      enabled: !_busy,
                      onTap: _busy ? null : () => _setEnabled(false),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// 拉取成员资料。force 用于撤销等 mutation 之后，忽略本地 busy 锁。
  Future<void> _load({bool force = false}) async {
    if (_busy && !force) return;
    setState(() => _error = null);
    try {
      final values = await Future.wait<Object>([
        _sourcesFuture(),
        widget.access.listSessions(_user.id),
        _user.isAdmin
            ? Future.value(<String>[])
            : widget.access.listGrants(_user.id),
      ]);
      if (mounted) {
        setState(() {
          _sources = values[0] as List<Source>;
          _sessions = (values[1] as List<LoginSession>)
              .where((session) => !session.isRevoked)
              .toList(growable: false);
          _grants = Set<String>.from(values[2] as List<String>);
        });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<List<Source>> _sourcesFuture() => widget.sources.list(refresh: true);

  /// 停用成员时会撤销其全部登录设备（服务端在同一事务内执行），先确认再提交。
  Future<void> _setEnabled(bool value) async {
    if (!value) {
      final confirmed = await showConfirmationDialog(
        context,
        title: '禁用成员登录？',
        message: '禁用后该成员将无法登录，已登录设备会失效。',
        confirmLabel: '禁用',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _savingUser = true);
    try {
      final user = await widget.access.updateUser(_user.id, enabled: value);
      if (mounted) setState(() => _user = user);
    } on Object catch (error) {
      if (mounted) context.showLumaSnack('更新失败：${presentUserError(error)}');
    } finally {
      if (mounted) setState(() => _savingUser = false);
    }
  }

  Future<void> _changeGrant(String sourceID, bool grant) async {
    setState(() => _saving.add(sourceID));
    try {
      if (grant) {
        await widget.access.grantSource(_user.id, sourceID);
      } else {
        await widget.access.revokeSource(_user.id, sourceID);
      }
      if (mounted) {
        setState(
          () => grant ? _grants.add(sourceID) : _grants.remove(sourceID),
        );
      }
    } on Object catch (error) {
      if (mounted) context.showLumaSnack('授权更新失败：${presentUserError(error)}');
    } finally {
      if (mounted) setState(() => _saving.remove(sourceID));
    }
  }

  Future<void> _revokeSession(LoginSession session) async {
    final confirmed = await showConfirmationDialog(
      context,
      title: '撤销设备？',
      message: '该设备需要重新输入用户名和密码登录。',
      confirmLabel: '撤销',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving.add(session.id));
    try {
      await widget.access.revokeSession(session.id);
      if (!mounted) return;
      // 先本地移除，避免 _load 被 busy 挡住导致列表不刷新。
      setState(() {
        _sessions = [
          for (final item in _sessions ?? const <LoginSession>[])
            if (item.id != session.id) item,
        ];
        _saving.remove(session.id);
      });
      await _load(force: true);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saving.remove(session.id));
        context.showLumaSnack('撤销失败：${presentUserError(error)}');
      }
    }
  }

  Future<void> _resetPassword() async {
    final next = await showLumaSheet<String>(
      context,
      title: '重置密码',
      subtitle: '重置后成员所有已登录设备会退出登录。',
      builder: (_) => const _ResetPasswordSheet(),
    );
    if (!mounted || next == null) return;
    setState(() => _savingUser = true);
    try {
      await widget.access.resetPassword(_user.id, next);
      if (!mounted) return;
      setState(() {
        _sessions = const [];
        _savingUser = false;
      });
      context.showLumaSnack('密码已重置，成员设备已退出登录');
      await _load(force: true);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _savingUser = false);
        context.showLumaSnack('重置失败：${presentUserError(error)}');
      }
    }
  }
}

/// 重置密码弹层内容；自行持有输入控制器，在 State.dispose 中释放。
class _ResetPasswordSheet extends StatefulWidget {
  const _ResetPasswordSheet();

  @override
  State<_ResetPasswordSheet> createState() => _ResetPasswordSheetState();
}

class _ResetPasswordSheetState extends State<_ResetPasswordSheet> {
  late final TextEditingController _password;
  late final TextEditingController _confirmation;
  bool _submitted = false;
  String? _passwordError;
  String? _confirmationError;

  @override
  void initState() {
    super.initState();
    _password = TextEditingController();
    _confirmation = TextEditingController();
  }

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  /// 校验两次密码一致且长度足够后关闭弹层并返回新密码；错误显示在字段下方。
  void _confirm() {
    final password = _password.text;
    final confirmation = _confirmation.text;
    setState(() {
      _submitted = true;
      final passwordLength = password.runes.length;
      _passwordError = passwordLength < 10 || passwordLength > 128
          ? '密码须为 10 至 128 个字符'
          : null;
      _confirmationError = password != confirmation ? '两次输入的密码不一致' : null;
    });
    if (_passwordError != null || _confirmationError != null) return;
    Navigator.pop(context, password);
  }

  @override
  Widget build(BuildContext context) {
    final isWideDialog =
        MediaQuery.sizeOf(context).width >= LumaLayout.actionWidthBreakpoint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaTextField(
          controller: _password,
          label: '新密码',
          helperText: '10 至 128 个字符',
          errorText: _submitted ? _passwordError : null,
          maxLength: 128,
          obscureText: true,
          showPasswordToggle: true,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: LumaSpacing.md),
        LumaTextField(
          controller: _confirmation,
          label: '确认密码',
          errorText: _submitted ? _confirmationError : null,
          obscureText: true,
          showPasswordToggle: true,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _confirm(),
        ),
        const SizedBox(height: LumaSpacing.lg),
        if (isWideDialog)
          Wrap(
            alignment: WrapAlignment.end,
            spacing: LumaSpacing.xs,
            runSpacing: LumaSpacing.xs,
            children: [
              LumaButton(
                label: '取消',
                variant: LumaButtonVariant.ghost,
                size: LumaButtonSize.medium,
                onPressed: () => Navigator.pop(context),
              ),
              LumaButton(
                label: '确认',
                size: LumaButtonSize.medium,
                onPressed: _confirm,
              ),
            ],
          )
        else ...[
          LumaButton(
            label: '确认',
            size: LumaButtonSize.large,
            expand: true,
            onPressed: _confirm,
          ),
          const SizedBox(height: LumaSpacing.xs),
          LumaButton(
            label: '取消',
            variant: LumaButtonVariant.ghost,
            size: LumaButtonSize.medium,
            expand: true,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ],
    );
  }
}
