// 新增媒体源表单页：在 720dp 限宽 LumaPage 内完成命名、目录与用途选择及成员授权，
// 通过 LumaTextField、LumaGroup、showLumaChoiceSheet 与 LumaButton 统一跨端交互。
import 'package:flutter/material.dart';

import '../../core/extensions.dart';
import '../../core/theme.dart';
import '../../data/models/api_access.dart';
import '../../data/repositories/access_repository.dart';
import '../../data/repositories/source_repository.dart';
import '../../shared/library/library_kind_presentation.dart';
import '../../shared/ui/luma_ui.dart';

/// 管理员新增受管媒体源表单页；提交成功后返回新建的媒体源记录。
class NewLibrarySourcePage extends StatefulWidget {
  /// 创建新增媒体源页面。
  const NewLibrarySourcePage({
    super.key,
    required this.sources,
    required this.access,
  });

  /// 可写媒体源仓储，用于读取服务端白名单目录并创建媒体源。
  final MutableSourceRepository sources;

  /// 访问控制仓储，用于加载可初始授权的普通成员列表。
  final AccessRepository access;

  @override
  State<NewLibrarySourcePage> createState() => _NewLibrarySourcePageState();
}

class _NewLibrarySourcePageState extends State<NewLibrarySourcePage> {
  static const _libraryKindChoices = [
    LumaChoiceOption<String>(
      value: 'personal',
      label: '个人视频',
      icon: Icons.video_library_outlined,
      description: '按文件夹和日期浏览',
    ),
    LumaChoiceOption<String>(
      value: 'movies',
      label: '电影',
      icon: Icons.movie_outlined,
      description: '按影片信息整理',
    ),
    LumaChoiceOption<String>(
      value: 'tv',
      label: '电视剧',
      icon: Icons.tv_outlined,
      description: '按剧、季和集整理',
    ),
  ];

  final _name = TextEditingController();
  final _selectedUsers = <String>{};
  List<AccessUser>? _users;
  List<String>? _roots;
  Object? _loadError;
  Object? _rootsLoadError;
  bool _submitting = false;
  String _libraryKind = 'personal';
  String? _selectedRoot;

  @override
  void initState() {
    super.initState();
    _loadUsers();
    _loadRoots();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadRoots() async {
    setState(() => _rootsLoadError = null);
    try {
      final roots = await widget.sources.listAvailableRoots();
      if (!mounted) return;
      setState(() => _roots = roots);
    } on Object catch (error) {
      if (mounted) setState(() => _rootsLoadError = error);
    }
  }

  Future<void> _loadUsers() async {
    setState(() => _loadError = null);
    try {
      final users = await widget.access.listUsers();
      if (!mounted) return;
      setState(() {
        _users = users
            .where((user) => !user.isAdmin && user.enabled)
            .toList(growable: false);
      });
    } on Object catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  void _setUserSelected(String userId, bool selected) {
    setState(() {
      if (selected) {
        _selectedUsers.add(userId);
      } else {
        _selectedUsers.remove(userId);
      }
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final name = _name.text.trim();
    final rootPath = _selectedRoot;
    if (name.isEmpty) {
      context.showLumaSnack('请输入媒体源名称');
      return;
    }
    if (rootPath == null) {
      context.showLumaSnack('请选择媒体目录');
      return;
    }
    setState(() => _submitting = true);
    try {
      final created = await widget.sources.createManagedSource(
        name: name,
        rootPath: rootPath,
        libraryKind: _libraryKind,
        userIds: _selectedUsers.toList(growable: false),
      );
      if (mounted) Navigator.of(context).pop(created);
    } on Object catch (error) {
      if (mounted) context.showLumaSnack('新增失败：${presentUserError(error)}');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _selectLibraryKind() async {
    if (_submitting) return;
    final kind = await showLumaChoiceSheet<String>(
      context,
      title: '选择视频用途',
      supportingText: '决定扫描后视频的整理方式。',
      selectedValue: _libraryKind,
      choices: _libraryKindChoices,
    );
    if (!mounted || kind == null || kind == _libraryKind) return;
    setState(() => _libraryKind = kind);
  }

  Future<void> _selectRoot() async {
    final roots = _roots;
    if (_submitting || roots == null || roots.isEmpty) return;
    final root = await showLumaChoiceSheet<String>(
      context,
      title: '选择媒体目录',
      supportingText: '仅显示服务器已配置的目录。',
      selectedValue: _selectedRoot,
      choices: [
        for (final root in roots)
          LumaChoiceOption<String>(
            value: root,
            label: root,
            icon: Icons.folder_outlined,
          ),
      ],
    );
    if (!mounted || root == null || root == _selectedRoot) return;
    setState(() => _selectedRoot = root);
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    return LumaPage.slivers(
      width: LumaPageWidth.compact,
      topBar: const LumaTopBar.detail(title: '新增媒体源'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: LumaSpacing.xs),
              Text(
                '选择已由服务端配置的媒体目录。保存后会立即开始首次扫描。',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: surfaces.muted),
              ),
              const SizedBox(height: LumaSpacing.lg),
              LumaSurface(
                child: LumaTextField(
                  controller: _name,
                  enabled: !_submitting,
                  maxLength: 200,
                  textInputAction: TextInputAction.next,
                  label: '媒体源名称',
                  hintText: '例如：家庭影片',
                  prefixIcon: Icons.drive_file_rename_outline,
                ),
              ),
              const SizedBox(height: LumaSpacing.lg),
              if (_rootsLoadError != null) ...[
                LumaBanner(
                  tone: LumaBannerTone.error,
                  title: '无法读取可用媒体目录',
                  message: '请检查服务器连接后重试。',
                  actionLabel: '重试',
                  onAction: _submitting ? null : _loadRoots,
                ),
                const SizedBox(height: LumaSpacing.md),
              ],
              LumaGroup(
                title: '目录与用途',
                children: [
                  if (_rootsLoadError == null) _buildRootRow(surfaces),
                  LumaTile(
                    icon: LibraryKindPresentation.icon(_libraryKind),
                    title: LibraryKindPresentation.label(_libraryKind),
                    subtitle: '视频用途 · 决定扫描后视频的整理方式',
                    showChevron: true,
                    enabled: !_submitting,
                    onTap: _selectLibraryKind,
                  ),
                ],
              ),
              const SizedBox(height: LumaSpacing.lg),
              _buildMembersSection(surfaces),
              const SizedBox(height: LumaSpacing.xl),
              LumaButton(
                label: _submitting ? '正在新增' : '新增并开始扫描',
                icon: Icons.create_new_folder_outlined,
                size: LumaButtonSize.large,
                loading: _submitting,
                adaptiveWidth: true,
                onPressed: _submitting || _roots?.isEmpty != false
                    ? null
                    : _submit,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRootRow(LumaSurfaces surfaces) {
    final roots = _roots;
    if (roots == null) {
      return LumaTile(
        icon: Icons.folder_outlined,
        title: '媒体目录',
        subtitle: '正在读取服务器已配置的目录…',
        trailing: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: surfaces.accent,
          ),
        ),
      );
    }
    if (roots.isEmpty) {
      return const LumaTile(
        icon: Icons.folder_off_outlined,
        title: '暂无可用媒体目录',
        subtitle: '服务端尚未配置可用媒体目录。请在服务端的 security.allowed_roots 中添加目录后重试。',
      );
    }
    return LumaTile(
      icon: Icons.folder_outlined,
      title: _selectedRoot ?? '选择已配置的媒体目录',
      subtitle: '媒体目录 · 仅可选择服务器已配置的目录',
      showChevron: true,
      enabled: !_submitting,
      onTap: _selectRoot,
    );
  }

  Widget _buildMembersSection(LumaSurfaces surfaces) {
    if (_loadError != null) {
      return LumaBanner(
        tone: LumaBannerTone.error,
        title: '无法读取可访问成员',
        message: '可先完成新增，稍后在成员与访问管理中补授权限。',
        actionLabel: '重试',
        onAction: _submitting ? null : _loadUsers,
      );
    }
    if (_users == null) {
      return LumaGroup(
        title: '可访问成员',
        children: [
          LumaTile(
            icon: Icons.group_outlined,
            title: '正在读取成员…',
            trailing: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: surfaces.accent,
              ),
            ),
          ),
        ],
      );
    }
    if (_users!.isEmpty) {
      return const LumaGroup(
        title: '可访问成员',
        children: [
          LumaTile(
            icon: Icons.group_outlined,
            title: '暂无可授权成员',
            subtitle: '没有可授权的成员。新媒体源暂时仅管理员可见。',
          ),
        ],
      );
    }
    return LumaGroup(
      title: '可访问成员',
      children: [
        for (final user in _users!)
          LumaTile(
            icon: Icons.person_outline_rounded,
            title: user.name,
            subtitle: '@${user.username}',
            enabled: !_submitting,
            onTap: _submitting
                ? null
                : () => _setUserSelected(
                    user.id,
                    !_selectedUsers.contains(user.id),
                  ),
            trailing: ExcludeFocus(
              child: LumaSwitch(
                value: _selectedUsers.contains(user.id),
                semanticsLabel: user.name,
                onChanged: _submitting
                    ? null
                    : (selected) => _setUserSelected(user.id, selected),
              ),
            ),
          ),
      ],
    );
  }
}
