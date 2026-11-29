// 成员与访问管理页面：统一使用 720dp 限宽 LumaPage、LumaTopBar.detail、LumaGroup 与 LumaBanner，
// 管理家庭成员账号、角色状态、在线标识并导航至新增成员或成员详情页。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_router.dart';
import '../../../core/theme.dart';
import '../../../data/models/api_access.dart';
import '../../../data/repositories/access_repository.dart';
import '../../../data/repositories/source_repository.dart';
import '../../../shared/states/empty_state.dart';
import '../../../shared/states/skeleton.dart';
import '../../../shared/ui/luma_ui.dart';

/// 管理员成员与访问列表页；每 30 秒自动刷新成员在线状态，并在刷新失败时保留已有列表。
class AccessManagementPage extends StatefulWidget {
  /// 创建成员与访问管理页面。
  const AccessManagementPage({
    super.key,
    required this.access,
    required this.sources,
  });

  /// 成员与会话访问控制仓储。
  final AccessRepository access;

  /// 媒体源仓储，供路由跳转或成员权限视图协同使用。
  final SourceRepository sources;

  @override
  State<AccessManagementPage> createState() => _AccessManagementPageState();
}

class _AccessManagementPageState extends State<AccessManagementPage> {
  List<AccessUser>? _users;
  Object? _error;
  int _loadGeneration = 0;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    final topBar = LumaTopBar.detail(
      title: '成员与访问管理',
      actions: [
        if (users != null)
          LumaIconButton(
            icon: Icons.person_add_alt_1_outlined,
            tooltip: '添加成员',
            variant: LumaIconButtonVariant.surface,
            onPressed: _createMember,
          ),
        LumaIconButton(
          icon: Icons.refresh_rounded,
          tooltip: '刷新',
          variant: LumaIconButtonVariant.ghost,
          onPressed: _load,
        ),
      ],
    );

    if (users == null) {
      if (_error != null) {
        return LumaPage(
          width: LumaPageWidth.compact,
          topBar: topBar,
          child: EmptyState(
            icon: Icons.cloud_off_outlined,
            title: '无法读取成员',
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
            child: const SettingsListSkeleton(items: 3, showAction: true),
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
              Text(
                '管理家庭成员可访问的媒体源和设备令牌。在线表示最近 2 分钟内有服务端访问，页面每 30 秒自动刷新。',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: surfaces.muted),
              ),
              const SizedBox(height: LumaSpacing.lg),
              if (_error != null) ...[
                LumaBanner(
                  tone: LumaBannerTone.warning,
                  title: '成员列表刷新失败',
                  message: '稍后会自动重试，当前仍显示上次加载的结果。',
                  actionLabel: '重试',
                  onAction: _load,
                ),
                const SizedBox(height: LumaSpacing.md),
              ],
              if (users.isEmpty)
                EmptyState(
                  icon: Icons.group_outlined,
                  title: '暂无成员',
                  message: '添加家庭成员后，可分别控制其媒体源和设备令牌。',
                  action: LumaButton(
                    icon: Icons.person_add_alt_1_outlined,
                    label: '添加成员',
                    onPressed: _createMember,
                  ),
                )
              else
                LumaGroup(
                  title: '全部成员',
                  children: [for (final user in users) _userTile(user)],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _userTile(AccessUser user) {
    final surfaces = context.lumaSurfaces;
    final online = user.enabled && user.online;
    final roleLabel = user.isAdmin
        ? '管理员'
        : user.enabled
        ? '成员 · 已启用'
        : '成员 · 已停用';
    return LumaTile(
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          LumaIconWell(
            icon: user.isAdmin
                ? Icons.admin_panel_settings_outlined
                : Icons.person_outline_rounded,
            accent: user.isAdmin,
          ),
          Positioned(
            right: -1,
            bottom: -1,
            child: Semantics(
              label: online ? '在线' : '离线',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaces.surface,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: online ? context.luma.success : surfaces.faint,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      title: user.name,
      subtitle: '@${user.username} · $roleLabel',
      trailing: _StatusBadge(label: online ? '在线' : '离线', online: online),
      showChevron: true,
      onTap: () => _openMember(user),
    );
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() => _error = null);
    try {
      final users = await widget.access.listUsers();
      if (!mounted || generation != _loadGeneration) return;
      users.sort((left, right) {
        if (left.isAdmin != right.isAdmin) return left.isAdmin ? -1 : 1;
        return left.name.compareTo(right.name);
      });
      setState(() => _users = users);
    } on Object catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _error = error);
    }
  }

  Future<void> _createMember() async {
    await context.pushNamed<bool>(AppRoute.newMember);
    if (mounted) _load();
  }

  Future<void> _openMember(AccessUser user) async {
    await context.pushNamed<void>(
      AppRoute.memberDetail,
      pathParameters: {'userId': user.id},
      extra: user,
    );
    if (mounted) _load();
  }
}

/// 成员行右侧的非交互在线状态胶囊，仅传达只读状态。
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.online});

  final String label;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final success = context.luma.success;
    final bg = online ? success.withValues(alpha: 0.14) : surfaces.sunken;
    final fg = online ? success : surfaces.muted;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LumaRadii.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
        ),
      ),
    );
  }
}
