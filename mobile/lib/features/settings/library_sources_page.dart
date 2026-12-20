// 媒体源管理页面：展示服务端已配置的媒体目录，并支持新增目录与切换视频用途。
// 统一使用 720dp 限宽 LumaPage、LumaTopBar.detail、LumaGroup 与 LumaMenuButton。
import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/extensions.dart';
import '../../core/theme.dart';
import '../../data/models/api_managed_source.dart';
import '../../data/models/api_source.dart';
import '../../data/repositories/access_repository.dart';
import '../../data/repositories/source_repository.dart';
import '../../shared/library/library_kind_presentation.dart';
import '../../shared/states/empty_state.dart';
import '../../shared/states/error_state.dart';
import '../../shared/states/skeleton.dart';
import '../../shared/ui/luma_ui.dart';
import 'new_library_source_page.dart';

/// 管理员媒体源列表页，负责读取媒体目录、触发新增与修改视频用途。
class LibrarySourcesPage extends StatefulWidget {
  /// 创建媒体源管理页。
  const LibrarySourcesPage({
    super.key,
    required this.repository,
    required this.access,
  });

  /// 可写媒体源仓储，用于拉取目录列表与更新视频用途。
  final MutableSourceRepository repository;

  /// 访问控制仓储，新增媒体源时用于选择可授权成员。
  final AccessRepository access;

  @override
  State<LibrarySourcesPage> createState() => _LibrarySourcesPageState();
}

class _LibrarySourcesPageState extends State<LibrarySourcesPage> {
  List<Source>? _sources;
  Object? _error;
  bool _loading = false;
  final Set<String> _saving = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      final sources = await widget.repository.list(refresh: true);
      if (mounted) setState(() => _sources = sources);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _change(Source source, String kind) async {
    if (kind == source.libraryKind) return;
    setState(() => _saving.add(source.id));
    try {
      final updated = await widget.repository.updateLibraryKind(
        source.id,
        kind,
      );
      if (!mounted) return;
      setState(() {
        _sources = [
          for (final item in _sources!) item.id == source.id ? updated : item,
        ];
      });
      context.showLumaSnack('视频用途已更新，重新扫描后作品会自动整理');
    } on Object catch (error) {
      if (!mounted) return;
      context.showLumaSnack('更新失败：${presentUserError(error)}');
    } finally {
      if (mounted) setState(() => _saving.remove(source.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = _sources;
    final surfaces = context.lumaSurfaces;
    final topBar = LumaTopBar.detail(
      title: '媒体源',
      actions: [
        if (sources != null && sources.isNotEmpty)
          LumaIconButton(
            icon: Icons.add_rounded,
            tooltip: '新增媒体源',
            variant: LumaIconButtonVariant.surface,
            onPressed: _createSource,
          ),
        LumaIconButton(
          icon: Icons.refresh_rounded,
          tooltip: '刷新媒体源',
          variant: LumaIconButtonVariant.ghost,
          onPressed: _loading ? null : _load,
        ),
      ],
    );

    if (sources == null) {
      if (_error != null) {
        return LumaPage(
          width: LumaPageWidth.compact,
          topBar: topBar,
          child: ErrorState(
            title: '无法读取媒体源',
            message: '请检查服务器连接后重试。',
            onRetry: _load,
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
            child: const SettingsListSkeleton(items: 3),
          ),
        ),
      );
    }

    if (sources.isEmpty) {
      return LumaPage(
        width: LumaPageWidth.compact,
        topBar: topBar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loading)
              LinearProgressIndicator(
                minHeight: 2,
                color: surfaces.accent,
                backgroundColor: surfaces.sunken,
              ),
            if (_error != null) ...[
              const SizedBox(height: LumaSpacing.sm),
              LumaBanner(
                tone: LumaBannerTone.error,
                title: '媒体源刷新失败',
                message: '当前仍显示上次成功加载的内容。',
                actionLabel: '重试刷新',
                onAction: _load,
              ),
            ],
            Expanded(
              child: EmptyState(
                icon: Icons.video_library_outlined,
                title: '还没有媒体源',
                message: '新增一个已在服务器配置好的媒体目录，即可开始扫描和整理家庭媒体。',
                action: LumaButton(
                  icon: Icons.add_rounded,
                  label: '新增媒体源',
                  onPressed: _createSource,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return LumaPage.slivers(
      width: LumaPageWidth.compact,
      topBar: topBar,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_loading) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(LumaRadii.pill),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: surfaces.accent,
                    backgroundColor: surfaces.sunken,
                  ),
                ),
                const SizedBox(height: LumaSpacing.sm),
              ],
              if (_error != null) ...[
                LumaBanner(
                  tone: LumaBannerTone.error,
                  title: '媒体源刷新失败',
                  message: '当前仍显示上次成功加载的内容。',
                  actionLabel: '重试刷新',
                  onAction: _load,
                ),
                const SizedBox(height: LumaSpacing.md),
              ],
              const SizedBox(height: LumaSpacing.xs),
              Text(
                '请选择目录中视频的用途。目录及子目录中的图片会自动归入照片；电影和电视剧会按作品、季和集自动整理。',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: surfaces.muted),
              ),
              const SizedBox(height: LumaSpacing.lg),
              LumaGroup(
                title: '已配置目录',
                children: [
                  for (final source in sources) _buildSourceTile(source),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 返回需要提示给用户的异常媒体源状态文案；正常启用且在线时返回 null。
  String? _sourceStatusText(Source source) {
    if (!source.enabled) return '已禁用';
    return switch (source.status) {
      'offline' => '离线不可访问',
      'degraded' => '部分文件异常',
      _ => null,
    };
  }

  Widget _buildSourceTile(Source source) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final kindLabel = LibraryKindPresentation.label(source.libraryKind);
    final statusText = _sourceStatusText(source);
    // 禁用优先级高于在线状态，避免已禁用目录误报为离线或部分异常。
    final iconColor = !source.enabled
        ? surfaces.faint
        : switch (source.status) {
            'offline' => theme.colorScheme.error,
            'degraded' => context.luma.warning,
            _ => null,
          };
    return LumaTile(
      icon: LibraryKindPresentation.icon(source.libraryKind),
      iconColor: iconColor,
      title: source.name,
      subtitle: statusText == null
          ? '用途：$kindLabel'
          : '用途：$kindLabel · $statusText',
      trailing: _saving.contains(source.id)
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: surfaces.accent,
              ),
            )
          : LumaMenuButton<String>(
              tooltip: '修改视频用途',
              sheetTitle: '选择视频用途',
              onSelected: (value) => _change(source, value),
              items: [
                LumaMenuItem<String>(
                  value: 'personal',
                  label: '个人视频',
                  icon: Icons.video_library_outlined,
                  description: '按文件夹和日期浏览',
                  selected: source.libraryKind == 'personal',
                ),
                LumaMenuItem<String>(
                  value: 'movies',
                  label: '电影',
                  icon: Icons.movie_outlined,
                  description: '按影片信息整理',
                  selected: source.libraryKind == 'movies',
                ),
                LumaMenuItem<String>(
                  value: 'tv',
                  label: '电视剧',
                  icon: Icons.tv_outlined,
                  description: '按剧、季和集整理',
                  selected: source.libraryKind == 'tv',
                ),
              ],
              builder: (context, openMenu) => LumaIconButton(
                icon: Icons.more_horiz_rounded,
                tooltip: '修改视频用途',
                variant: LumaIconButtonVariant.ghost,
                onPressed: openMenu,
              ),
            ),
    );
  }

  Future<void> _createSource() async {
    final created = await Navigator.of(context).push<ManagedSourceCreation>(
      MaterialPageRoute<ManagedSourceCreation>(
        builder: (_) => NewLibrarySourcePage(
          sources: widget.repository,
          access: widget.access,
        ),
      ),
    );
    if (created == null || !mounted) return;
    await _load();
    if (!mounted) return;
    unawaited(AppScope.of(context).settings.restoreScan());
    context.showLumaSnack('${created.source.name} 已新增，首次扫描已开始');
  }
}
