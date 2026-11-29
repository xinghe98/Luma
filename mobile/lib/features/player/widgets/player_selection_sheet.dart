// 播放器选集/清晰度/倍速选择弹层：底层统一委托 showLumaSheet，窄屏（< 600dp）呈现
// 底部大圆角抽屉，宽屏与 TV 呈现 28dp 圆角居中弹窗并保留 TvKeyBindings。
// 内部全部使用 LumaSurfaces、LumaPill、LumaButton 与自研焦点胶囊/集数格，
// 消除裸 Material 控件；选择成功关闭，失败保留弹层展示内联重试。
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../shared/states/skeleton.dart';
import '../../../shared/ui/luma_ui.dart';
import '../player_controller.dart';
import '../player_selection_controller.dart';
import 'tv_player_controls.dart' show kTvPlaybackSpeeds;

/// 选择弹层的两种内容；按钮入口共用同一份面板实现。
enum PlayerSelectionKind { episodes, qualities }

/// 打开选集/清晰度弹层；成功返回 true，取消返回 null，失败时保留面板供重试。
/// 底层委托 [showLumaSheet]：TV 或宽度达到 600dp 使用居中 28dp 弹窗，窄屏用底部抽屉。
Future<bool?> showPlayerSelectionSheet(
  BuildContext context, {
  required PlayerSelectionController controller,
  required PlayerSelectionKind kind,
  bool? television,
}) {
  final isTelevision =
      television ??
      (AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false);
  return showLumaSheet<bool>(
    context,
    title: kind == PlayerSelectionKind.episodes ? '选集' : '清晰度',
    desktopMaxWidth: 560,
    television: isTelevision,
    contentPadding: const EdgeInsets.fromLTRB(
      LumaSpacing.lg,
      LumaSpacing.xs,
      LumaSpacing.lg,
      LumaSpacing.lg,
    ),
    builder: (_) => PlayerSelectionPanel(
      controller: controller,
      kind: kind,
      autofocusSelected: true,
      isTelevision: isTelevision,
      showHeader: false,
    ),
  );
}

/// 打开倍速选择弹层；返回被选中的倍速，取消返回 null。
/// 与选集/清晰度共用同一套 [showLumaSheet] 宿主规则，桌面最大宽度 420dp。
Future<double?> showPlayerSpeedSheet(
  BuildContext context, {
  required PlayerController controller,
  bool? television,
}) {
  final isTelevision =
      television ??
      (AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false);
  return showLumaSheet<double>(
    context,
    title: '倍速',
    desktopMaxWidth: 420,
    television: isTelevision,
    contentPadding: const EdgeInsets.fromLTRB(
      LumaSpacing.lg,
      LumaSpacing.xs,
      LumaSpacing.lg,
      LumaSpacing.lg,
    ),
    builder: (_) =>
        _SpeedPanel(controller: controller, isTelevision: isTelevision),
  );
}

/// 选集/清晰度面板主体：监听控制器状态并处理选择提交。
/// 成功选择后自行 pop(true)；切换失败面板保留并展示内联错误。
class PlayerSelectionPanel extends StatefulWidget {
  /// 复用同一份内容呈现两类选择；提交期间禁用选项，关闭时由宿主恢复计时。
  const PlayerSelectionPanel({
    super.key,
    required this.controller,
    required this.kind,
    this.autofocusSelected = false,
    this.isTelevision = false,
    this.showHeader = true,
  });

  final PlayerSelectionController controller;
  final PlayerSelectionKind kind;

  /// 弹层打开时聚焦当前选中项，键盘和遥控器可立即操作。
  final bool autofocusSelected;

  /// 是否按 TV 焦点线宽渲染获焦外框。
  final bool isTelevision;

  /// 是否自行渲染顶部标题与关闭按钮；由 [showLumaSheet] 承载时传 false 避免重复标题栏。
  final bool showHeader;

  @override
  State<PlayerSelectionPanel> createState() => _PlayerSelectionPanelState();
}

class _PlayerSelectionPanelState extends State<PlayerSelectionPanel> {
  String? _selectionError;
  String? _pendingMediaId;
  final _selectedKey = GlobalKey();
  String? _revealedMediaId;

  void _revealSelected() {
    final id = _selectedMediaId;
    if (id == null ||
        id == _revealedMediaId ||
        !_choices.any((choice) => choice.mediaId == id)) {
      return;
    }
    _revealedMediaId = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selectedContext = _selectedKey.currentContext;
      if (selectedContext != null) {
        Scrollable.ensureVisible(selectedContext, alignment: 0.5);
      }
    });
  }

  PlayerSelectionController get _selection => widget.controller;

  bool get _isEpisodes => widget.kind == PlayerSelectionKind.episodes;

  List<PlayerMediaChoice> get _choices =>
      _isEpisodes ? _selection.episodes : _selection.qualities;

  String? get _selectedMediaId => _isEpisodes
      ? _selection.selectedEpisodeMediaId
      : _selection.selectedQualityMediaId;

  /// 提交一次选择；成功关闭面板，失败保留面板并显示错误供重试。
  /// 控制器内部串行化选择请求，切换期间重复点击会被忽略。
  Future<void> _choose(PlayerMediaChoice choice) async {
    if (_selection.switching) return;
    setState(() {
      _selectionError = null;
      _pendingMediaId = choice.mediaId;
    });
    final accepted = _isEpisodes
        ? await _selection.selectEpisode(choice.mediaId)
        : await _selection.selectQuality(choice.mediaId);
    if (!mounted) return;
    if (accepted) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _selectionError = '切换失败，请重试';
        _pendingMediaId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return ListenableBuilder(
      listenable: _selection,
      builder: (context, _) {
        _revealSelected();
        final body = _buildBody(theme, surfaces);
        if (!widget.showHeader) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: body,
          );
        }
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              LumaLayout.pagePaddingH,
              LumaSpacing.sm,
              LumaLayout.pagePaddingH,
              LumaSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEpisodes ? '选集' : '清晰度',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: surfaces.ink,
                        ),
                      ),
                    ),
                    LumaIconButton(
                      icon: Icons.close_rounded,
                      tooltip: '关闭',
                      variant: LumaIconButtonVariant.ghost,
                      focusBorderWidth: widget.isTelevision
                          ? LumaTvLayout.focusStroke
                          : 2,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
                ...body,
              ],
            ),
          ),
        );
      },
    );
  }

  /// 面板主体：加载与错误态在尚无旧选项时占位展示，已有选项时保留列表；
  /// 选择错误以内联重试卡片展示，不会清空已有列表。
  List<Widget> _buildBody(ThemeData theme, LumaSurfaces surfaces) {
    final choices = _choices;
    final error = _selection.error ?? _selectionError;
    if (_selection.loading && choices.isEmpty) {
      return [
        const SizedBox(height: LumaSpacing.sm),
        for (var i = 0; i < 2; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: LumaSpacing.sm),
            child: SkeletonBox(height: 84, radius: LumaRadii.large),
          ),
      ];
    }
    final switching = _selection.switching;
    return [
      if (_selection.loading) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(LumaRadii.pill),
          child: LinearProgressIndicator(
            minHeight: 3,
            backgroundColor: surfaces.sunken,
            valueColor: AlwaysStoppedAnimation<Color>(surfaces.accent),
          ),
        ),
        const SizedBox(height: LumaSpacing.sm),
      ],
      if (error != null)
        _PanelMessage(
          icon: Icons.error_outline_rounded,
          message: error,
          action: LumaButton(
            label: '重试',
            icon: Icons.refresh_rounded,
            variant: LumaButtonVariant.secondary,
            size: LumaButtonSize.small,
            focusBorderWidth: widget.isTelevision
                ? LumaTvLayout.focusStroke
                : 2,
            onPressed: _selection.loading || switching
                ? null
                : () {
                    setState(() => _selectionError = null);
                    unawaited(_selection.refresh());
                  },
          ),
        ),
      if (choices.isEmpty && error == null)
        _PanelMessage(
          icon: Icons.playlist_remove_rounded,
          message: _isEpisodes ? '暂无可播放的剧集' : '暂无可切换的版本',
        ),
      if (choices.isNotEmpty)
        _isEpisodes
            ? _EpisodeGrid(
                choices: choices,
                selectedMediaId: _selectedMediaId,
                selectedKey: _selectedKey,
                switching: switching,
                pendingMediaId: _pendingMediaId,
                autofocusSelected: widget.autofocusSelected,
                isTelevision: widget.isTelevision,
                onChoose: (choice) => unawaited(_choose(choice)),
              )
            : _QualityGrid(
                choices: choices,
                selectedMediaId: _selectedMediaId,
                selectedKey: _selectedKey,
                switching: switching,
                pendingMediaId: _pendingMediaId,
                autofocusSelected: widget.autofocusSelected,
                isTelevision: widget.isTelevision,
                onChoose: (choice) => unawaited(_choose(choice)),
              ),
    ];
  }
}

/// 选集网格：顶部为 LumaPill 分段胶囊（每 50 集一段，多季按季划分），
/// 下面是等宽集数格子，当前集以琥珀浅底 + 描边标注「正在播放」。
class _EpisodeGrid extends StatefulWidget {
  const _EpisodeGrid({
    required this.choices,
    required this.selectedMediaId,
    required this.selectedKey,
    required this.switching,
    required this.pendingMediaId,
    required this.autofocusSelected,
    required this.isTelevision,
    required this.onChoose,
  });

  final List<PlayerMediaChoice> choices;
  final String? selectedMediaId;
  final GlobalKey selectedKey;
  final bool switching;
  final String? pendingMediaId;
  final bool autofocusSelected;
  final bool isTelevision;
  final ValueChanged<PlayerMediaChoice> onChoose;

  @override
  State<_EpisodeGrid> createState() => _EpisodeGridState();
}

class _EpisodeGridState extends State<_EpisodeGrid> {
  /// 当前展开的分段在 [_segments] 里的下标；首次定位到选中集所在段。
  int _segment = 0;
  bool _initialized = false;

  /// 把选项按季或每 50 集切成段；段标题供顶部分段胶囊行显示。
  List<_EpisodeSegment> get _segments {
    final choices = widget.choices;
    // 没有结构化季集信息时退化为单段，保持网格可用。
    final hasNumbers = choices.any((c) => c.episode != null);
    if (!hasNumbers) {
      return [_EpisodeSegment(label: '全部', choices: choices)];
    }
    final segments = <_EpisodeSegment>[];
    var index = 0;
    while (index < choices.length) {
      final start = index;
      final season = choices[index].season;
      // 同季最多 50 集为一段；季变化或超过 50 集时另起一段。
      final seasonChoices = <PlayerMediaChoice>[];
      while (index < choices.length &&
          choices[index].season == season &&
          seasonChoices.length < 50) {
        seasonChoices.add(choices[index]);
        index++;
      }
      final first = seasonChoices.first.episode;
      final last = seasonChoices.last.episode;
      final label = season == null
          ? (first == last ? '$first' : '$first-$last')
          : season == 0
          ? (first == last ? '特别篇' : '特别篇 $first-$last')
          : (first == last ? '第 $season 季' : '第 $season 季 $first-$last');
      segments.add(
        _EpisodeSegment(
          label: label,
          choices: List.unmodifiable(seasonChoices),
        ),
      );
      assert(index > start, '分段必须前进');
    }
    return segments;
  }

  @override
  Widget build(BuildContext context) {
    final segments = _segments;
    if (!_initialized) {
      _initialized = true;
      final selected = widget.selectedMediaId;
      if (selected != null) {
        for (var i = 0; i < segments.length; i++) {
          if (segments[i].choices.any((c) => c.mediaId == selected)) {
            _segment = i;
            break;
          }
        }
      }
    }
    final segment = segments[_segment.clamp(0, segments.length - 1)];
    final focusWidth = widget.isTelevision ? LumaTvLayout.focusStroke : 2.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (segments.length > 1)
          SizedBox(
            height: LumaLayout.minTapTarget,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: segments.length,
              separatorBuilder: (_, _) => const SizedBox(width: LumaSpacing.xs),
              itemBuilder: (context, index) {
                final item = segments[index];
                final selected = index == _segment;
                return LumaPill(
                  label: item.label,
                  selected: selected,
                  accentSelected: true,
                  enabled: !widget.switching,
                  focusBorderWidth: focusWidth,
                  onTap: () => setState(() => _segment = index),
                );
              },
            ),
          ),
        if (segments.length > 1) const SizedBox(height: LumaSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            // 每格最小 96dp，等比填满；保持 3-6 列易扫读的剧集网格。
            final columns = (constraints.maxWidth / 96).floor().clamp(3, 6);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              addAutomaticKeepAlives: false,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: LumaSpacing.xs,
                crossAxisSpacing: LumaSpacing.xs,
                // 行高容纳集号 + 副标题 + 进度条，随文字缩放等比增加且不小于 48dp。
                mainAxisExtent: math.max(
                  LumaLayout.minTapTarget,
                  56 * textScale + 8,
                ),
              ),
              itemCount: segment.choices.length,
              itemBuilder: (context, index) {
                final choice = segment.choices[index];
                final selected = choice.mediaId == widget.selectedMediaId;
                return KeyedSubtree(
                  key: selected ? widget.selectedKey : null,
                  child: _EpisodeCell(
                    key: ValueKey('player-choice-${choice.mediaId}'),
                    choice: choice,
                    selected: selected,
                    autofocus:
                        widget.autofocusSelected &&
                        choice.mediaId == widget.selectedMediaId,
                    enabled: !widget.switching,
                    switching:
                        widget.switching &&
                        choice.mediaId == widget.pendingMediaId,
                    isTelevision: widget.isTelevision,
                    onTap: () => widget.onChoose(choice),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

@immutable
class _EpisodeSegment {
  const _EpisodeSegment({required this.label, required this.choices});
  final String label;
  final List<PlayerMediaChoice> choices;
}

/// 单个集数格：未选落于 sunken 柔和圆角面，选中态使用 accentTint + 琥珀描边并标「正在播放」；
/// 底部进度条复用服务端续播进度，看完的集显示对勾，键盘/遥控均支持直接激活。
class _EpisodeCell extends StatefulWidget {
  const _EpisodeCell({
    super.key,
    required this.choice,
    required this.selected,
    required this.enabled,
    required this.switching,
    required this.isTelevision,
    required this.onTap,
    this.autofocus = false,
  });

  final PlayerMediaChoice choice;
  final bool selected;
  final bool enabled;
  final bool switching;
  final bool isTelevision;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  State<_EpisodeCell> createState() => _EpisodeCellState();
}

class _EpisodeCellState extends State<_EpisodeCell> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(_EpisodeCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && (_hovered || _pressed)) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _activate() {
    if (widget.enabled) widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final choice = widget.choice;
    final selected = widget.selected;
    final radius = BorderRadius.circular(LumaRadii.large);
    final focusWidth = widget.isTelevision ? LumaTvLayout.focusStroke : 2.0;

    final baseBg = selected ? surfaces.accentTint : surfaces.sunken;
    final background = !widget.enabled
        ? baseBg.withValues(alpha: LumaOpacity.disabled)
        : _pressed
        ? Color.alphaBlend(
            (selected ? surfaces.accent : surfaces.ink).withValues(alpha: 0.12),
            baseBg,
          )
        : _hovered
        ? Color.alphaBlend(
            (selected ? surfaces.accent : surfaces.ink).withValues(alpha: 0.06),
            baseBg,
          )
        : baseBg;

    final titleColor = !widget.enabled
        ? surfaces.faint
        : selected
        ? surfaces.accentText
        : surfaces.ink;
    final subtitleColor = !widget.enabled
        ? surfaces.faint
        : selected
        ? surfaces.accentText.withValues(alpha: 0.88)
        : surfaces.muted;

    final progress =
        choice.progressMs != null &&
            choice.durationMs != null &&
            choice.durationMs! > 0
        ? (choice.progressMs! / choice.durationMs!).clamp(0.0, 1.0)
        : 0.0;
    final title = choice.episode != null ? '${choice.episode}' : choice.label;

    return Semantics(
      button: true,
      selected: selected,
      enabled: widget.enabled,
      label: choice.description ?? choice.label,
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: widget.autofocus,
          canRequestFocus: widget.enabled,
          skipTraversal: !widget.enabled,
          descendantsAreFocusable: false,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: MouseRegion(
            cursor: widget.enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (_) {
              if (widget.enabled && !_hovered) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (_hovered) setState(() => _hovered = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: widget.enabled
                  ? (_) {
                      if (!_pressed) setState(() => _pressed = true);
                    }
                  : null,
              onTapUp: widget.enabled
                  ? (_) {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTapCancel: widget.enabled
                  ? () {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTap: widget.enabled ? _activate : null,
              child: AnimatedContainer(
                duration: LumaMotion.forContext(context, LumaMotion.fast),
                curve: LumaMotion.standard,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: radius,
                  border: selected
                      ? Border.all(
                          color: surfaces.accent,
                          width: LumaStroke.focused,
                        )
                      : null,
                ),
                foregroundDecoration: _focused
                    ? BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          color: surfaces.accent,
                          width: focusWidth,
                        ),
                      )
                    : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: LumaSpacing.sm,
                  vertical: LumaSpacing.xxs,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: titleColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (widget.switching)
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                surfaces.accent,
                              ),
                            ),
                          )
                        else if (selected)
                          Icon(
                            Icons.play_arrow_rounded,
                            size: 18,
                            color: surfaces.accentText,
                          )
                        else if (choice.completed)
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: surfaces.muted,
                          ),
                      ],
                    ),
                    if (selected || choice.title != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        selected ? '正在播放' : (choice.title ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: subtitleColor,
                        ),
                      ),
                    ],
                    if (progress > 0 && !choice.completed) ...[
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(LumaRadii.pill),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: surfaces.raised.withValues(
                            alpha: 0.65,
                          ),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            surfaces.accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 清晰度网格：等宽胶囊/圆角卡，当前项以琥珀浅底 + 描边与勾选标识，描述行展示编码信息。
class _QualityGrid extends StatelessWidget {
  const _QualityGrid({
    required this.choices,
    required this.selectedMediaId,
    required this.selectedKey,
    required this.switching,
    required this.pendingMediaId,
    required this.autofocusSelected,
    required this.isTelevision,
    required this.onChoose,
  });

  final List<PlayerMediaChoice> choices;
  final String? selectedMediaId;
  final GlobalKey selectedKey;
  final bool switching;
  final String? pendingMediaId;
  final bool autofocusSelected;
  final bool isTelevision;
  final ValueChanged<PlayerMediaChoice> onChoose;

  @override
  Widget build(BuildContext context) {
    final hasDescription = choices.any((choice) => choice.description != null);
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final columns = (constraints.maxWidth / 128).floor().clamp(2, 4);
        final extent = math.max(
          LumaLayout.minTapTarget,
          (hasDescription ? 56.0 : 42.0) * textScale + 8,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          addAutomaticKeepAlives: false,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: LumaSpacing.xs,
            crossAxisSpacing: LumaSpacing.xs,
            mainAxisExtent: extent,
          ),
          itemCount: choices.length,
          itemBuilder: (context, index) {
            final choice = choices[index];
            final selected = choice.mediaId == selectedMediaId;
            return KeyedSubtree(
              key: selected ? selectedKey : null,
              child: _ChoicePill(
                key: ValueKey('player-choice-${choice.mediaId}'),
                label: choice.label,
                description: choice.description,
                selected: selected,
                autofocus: autofocusSelected && selected,
                enabled: !switching,
                switching: switching && choice.mediaId == pendingMediaId,
                isTelevision: isTelevision,
                onTap: () => onChoose(choice),
              ),
            );
          },
        );
      },
    );
  }
}

/// 等宽选择胶囊/卡片：清晰度与倍速共用；单行项呈全胶囊圆角，含副标题项呈 16dp 柔和圆角，
/// 未选为 sunken 底面，选中为 accentTint + 琥珀描边，获焦呈现琥珀焦点环。
class _ChoicePill extends StatefulWidget {
  const _ChoicePill({
    super.key,
    required this.label,
    this.description,
    required this.selected,
    required this.enabled,
    required this.switching,
    required this.isTelevision,
    required this.onTap,
    this.autofocus = false,
  });

  final String label;
  final String? description;
  final bool selected;
  final bool enabled;
  final bool switching;
  final bool isTelevision;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  State<_ChoicePill> createState() => _ChoicePillState();
}

class _ChoicePillState extends State<_ChoicePill> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(_ChoicePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && (_hovered || _pressed)) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _activate() {
    if (widget.enabled) widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final selected = widget.selected;
    final radius = BorderRadius.circular(
      widget.description == null ? LumaRadii.pill : LumaRadii.large,
    );
    final focusWidth = widget.isTelevision ? LumaTvLayout.focusStroke : 2.0;

    final baseBg = selected ? surfaces.accentTint : surfaces.sunken;
    final background = !widget.enabled
        ? baseBg.withValues(alpha: LumaOpacity.disabled)
        : _pressed
        ? Color.alphaBlend(
            (selected ? surfaces.accent : surfaces.ink).withValues(alpha: 0.12),
            baseBg,
          )
        : _hovered
        ? Color.alphaBlend(
            (selected ? surfaces.accent : surfaces.ink).withValues(alpha: 0.06),
            baseBg,
          )
        : baseBg;

    final fgColor = !widget.enabled
        ? surfaces.faint
        : selected
        ? surfaces.accentText
        : surfaces.ink;
    final descColor = !widget.enabled
        ? surfaces.faint
        : selected
        ? surfaces.accentText.withValues(alpha: 0.85)
        : surfaces.muted;

    return Semantics(
      button: true,
      selected: selected,
      enabled: widget.enabled,
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: widget.autofocus,
          canRequestFocus: widget.enabled,
          skipTraversal: !widget.enabled,
          descendantsAreFocusable: false,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: MouseRegion(
            cursor: widget.enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (_) {
              if (widget.enabled && !_hovered) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (_hovered) setState(() => _hovered = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: widget.enabled
                  ? (_) {
                      if (!_pressed) setState(() => _pressed = true);
                    }
                  : null,
              onTapUp: widget.enabled
                  ? (_) {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTapCancel: widget.enabled
                  ? () {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTap: widget.enabled ? _activate : null,
              child: AnimatedContainer(
                duration: LumaMotion.forContext(context, LumaMotion.fast),
                curve: LumaMotion.standard,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: radius,
                  border: selected
                      ? Border.all(
                          color: surfaces.accent,
                          width: LumaStroke.focused,
                        )
                      : null,
                ),
                foregroundDecoration: _focused
                    ? BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          color: surfaces.accent,
                          width: focusWidth,
                        ),
                      )
                    : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: LumaSpacing.sm,
                  vertical: LumaSpacing.xs,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: fgColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (widget.switching) ...[
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                surfaces.accent,
                              ),
                            ),
                          ),
                        ] else if (selected) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.check_rounded, size: 16, color: fgColor),
                        ],
                      ],
                    ),
                    if (widget.description != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.description!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: descColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 倍速面板：固定档位的等宽全胶囊网格，当前倍速以琥珀浅底 + 描边高亮。
class _SpeedPanel extends StatelessWidget {
  const _SpeedPanel({required this.controller, required this.isTelevision});

  final PlayerController controller;
  final bool isTelevision;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final current = controller.speed;
        return LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            final columns = (constraints.maxWidth / 96).floor().clamp(3, 5);
            final extent = math.max(
              LumaLayout.minTapTarget,
              40.0 * textScale + 8,
            );
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: LumaSpacing.xs,
                crossAxisSpacing: LumaSpacing.xs,
                mainAxisExtent: extent,
              ),
              itemCount: kTvPlaybackSpeeds.length,
              itemBuilder: (context, index) {
                final speed = kTvPlaybackSpeeds[index];
                final label = speed == speed.roundToDouble()
                    ? '${speed.toStringAsFixed(1)}×'
                    : '$speed×';
                final selected = (speed - current).abs() < 0.001;
                return _ChoicePill(
                  key: ValueKey('player-speed-$speed'),
                  label: label,
                  selected: selected,
                  autofocus: selected,
                  enabled: true,
                  switching: false,
                  isTelevision: isTelevision,
                  onTap: () => Navigator.of(context).pop(speed),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// 面板空态与加载失败态的占位信息；采用软底图标井与自研次级按钮，不铺陈线框。
class _PanelMessage extends StatelessWidget {
  const _PanelMessage({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LumaSpacing.md),
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: surfaces.sunken,
            ),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                icon,
                size: LumaIconSize.inline,
                color: surfaces.muted,
              ),
            ),
          ),
          const SizedBox(height: LumaSpacing.sm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: surfaces.muted),
          ),
          if (action != null) ...[
            const SizedBox(height: LumaSpacing.sm),
            action!,
          ],
        ],
      ),
    );
  }
}
