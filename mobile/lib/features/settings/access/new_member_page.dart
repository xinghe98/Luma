// 新成员页面：在 720dp 限宽 LumaPage 内创建家庭成员账号并授予媒体源访问权限。
// 使用幂等 requestId 防止重试重复建号，密码仅在提交时传入 AccessRepository 并在建号后立即清空。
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
import 'access_request_id.dart';

/// 管理员添加成员页面，支持字段级校验、媒体源初始授权及部分授权失败后的恢复重试。
class NewMemberPage extends StatefulWidget {
  /// 创建添加成员页面。
  const NewMemberPage({super.key, required this.access, required this.sources});

  /// 成员与授权访问控制仓储。
  final AccessRepository access;

  /// 媒体源仓储，用于拉取可供初始授权的媒体目录。
  final SourceRepository sources;

  @override
  State<NewMemberPage> createState() => _NewMemberPageState();
}

class _NewMemberPageState extends State<NewMemberPage> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _selected = <String>{};
  final String _requestId = newAccessRequestId();
  List<Source>? _sources;
  AccessUser? _createdUser;
  Set<String>? _pendingSourceIds;
  Object? _error;
  bool _submitting = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    for (final field in [_name, _username, _password, _confirmation]) {
      field.addListener(_revalidate);
    }
    _load();
  }

  /// 提交失败后随输入刷新字段错误，修正后提示立即消失。
  void _revalidate() {
    if (_submitted && mounted) setState(() {});
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _setSourceSelected(String sourceId, bool selected) {
    setState(() {
      if (selected) {
        _selected.add(sourceId);
      } else {
        _selected.remove(sourceId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const topBar = LumaTopBar.detail(title: '添加成员');
    final sources = _sources;
    final accountCreated = _createdUser != null;

    if (sources == null) {
      if (_error != null) {
        return LumaPage(
          width: LumaPageWidth.compact,
          topBar: topBar,
          child: EmptyState(
            icon: Icons.cloud_off_outlined,
            title: '无法读取媒体源',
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
            child: const SettingsListSkeleton(items: 4, showAction: true),
          ),
        ),
      );
    }

    final fieldsEnabled = !_submitting && !accountCreated;
    return LumaPage.slivers(
      width: LumaPageWidth.compact,
      topBar: topBar,
      // 预留底部滚动余量，避免部分授权失败弹出 SnackBar 时遮挡底部「继续授权」主按钮。
      bottomPadding: LumaLayout.pagePaddingBottom + LumaSpacing.xxl,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: LumaSpacing.xs),
              LumaSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LumaTextField(
                      controller: _name,
                      enabled: fieldsEnabled,
                      maxLength: 80,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      label: '成员名称',
                      prefixIcon: Icons.person_outline_rounded,
                      errorText: _submitted && _name.text.trim().isEmpty
                          ? '请填写成员名称'
                          : null,
                    ),
                    const SizedBox(height: LumaSpacing.md),
                    LumaTextField(
                      controller: _username,
                      enabled: fieldsEnabled,
                      maxLength: 32,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      label: '用户名',
                      hintText: 'alice',
                      prefixIcon: Icons.badge_outlined,
                      errorText: _submitted && _username.text.trim().isEmpty
                          ? '请填写用户名'
                          : null,
                    ),
                    const SizedBox(height: LumaSpacing.md),
                    LumaTextField(
                      controller: _password,
                      enabled: fieldsEnabled,
                      maxLength: 128,
                      obscureText: true,
                      showPasswordToggle: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      label: '初始密码',
                      helperText: '10 至 128 个字符',
                      prefixIcon: Icons.lock_outline_rounded,
                      errorText: _submitted ? _passwordError() : null,
                    ),
                    const SizedBox(height: LumaSpacing.md),
                    LumaTextField(
                      controller: _confirmation,
                      enabled: fieldsEnabled,
                      obscureText: true,
                      showPasswordToggle: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                      onSubmitted: (_) => _submit(),
                      label: '确认密码',
                      prefixIcon: Icons.lock_reset_outlined,
                      errorText:
                          _submitted && _password.text != _confirmation.text
                          ? '两次输入的密码不一致'
                          : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LumaSpacing.lg),
              LumaGroup(
                title: '可访问的媒体源',
                children: sources.isEmpty
                    ? const [
                        LumaTile(
                          icon: Icons.folder_off_outlined,
                          title: '暂无媒体源',
                          subtitle: '添加媒体源后可在成员详情中授予权限。',
                        ),
                      ]
                    : [
                        for (final source in sources)
                          LumaTile(
                            icon: LibraryKindPresentation.icon(
                              source.libraryKind,
                            ),
                            title: source.name,
                            subtitle: LibraryKindPresentation.label(
                              source.libraryKind,
                            ),
                            enabled: fieldsEnabled,
                            onTap: fieldsEnabled
                                ? () => _setSourceSelected(
                                    source.id,
                                    !_selected.contains(source.id),
                                  )
                                : null,
                            trailing: ExcludeFocus(
                              child: LumaSwitch(
                                value: _selected.contains(source.id),
                                semanticsLabel: source.name,
                                onChanged: fieldsEnabled
                                    ? (selected) =>
                                          _setSourceSelected(source.id, selected)
                                    : null,
                              ),
                            ),
                          ),
                      ],
              ),
              const SizedBox(height: LumaSpacing.xl),
              LumaButton(
                label: _submitting
                    ? accountCreated
                          ? '正在重试授权'
                          : '正在创建'
                    : accountCreated
                    ? '继续授权'
                    : '创建成员',
                icon: Icons.person_add_alt_1_outlined,
                size: LumaButtonSize.large,
                loading: _submitting,
                adaptiveWidth: true,
                onPressed: _submitting ? null : _submit,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final value = await widget.sources.list(refresh: true);
      if (mounted) setState(() => _sources = value);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// 密码字段的错误文案；空值与长度规则沿用提交时的校验。
  String? _passwordError() {
    if (_password.text.isEmpty) return '请填写初始密码';
    final length = _password.text.runes.length;
    if (length < 10 || length > 128) return '密码须为 10 至 128 个字符';
    return null;
  }

  bool _hasValidationError() =>
      _name.text.trim().isEmpty ||
      _username.text.trim().isEmpty ||
      _passwordError() != null ||
      _password.text != _confirmation.text;

  /// 创建账号后逐个授权；部分失败时保留成员、request ID 和待授权集合供重试。
  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitted = true);
    if (_createdUser == null && _hasValidationError()) return;
    setState(() => _submitting = true);
    try {
      var user = _createdUser;
      if (user == null) {
        user = await widget.access.createUser(
          _name.text.trim(),
          username: _username.text.trim(),
          password: _password.text,
          requestId: _requestId,
        );
        if (!mounted) return;
        _createdUser = user;
        _pendingSourceIds = Set.of(_selected);
        _password.clear();
        _confirmation.clear();
      }
      final pending = _pendingSourceIds!;
      for (final sourceID in pending.toList(growable: false)) {
        try {
          await widget.access.grantSource(user.id, sourceID);
          pending.remove(sourceID);
        } on Object {
          // 继续尝试其余来源，确保一次提交可完成尽可能多的授权。
        }
      }
      if (!mounted) return;
      if (pending.isNotEmpty) {
        context.showLumaSnack(
          '成员已创建，但仍有 ${pending.length} 个媒体源未授权；请点击“继续授权”重试。',
        );
        return;
      }
      context.showLumaSnack('成员已创建');
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (mounted) context.showLumaSnack('成员创建失败：${presentUserError(error)}');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
