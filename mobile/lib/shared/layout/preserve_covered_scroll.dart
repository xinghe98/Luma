import 'package:flutter/material.dart';

import '../../app/route_transition.dart';

/// 在上层路由覆盖及播放器横竖屏切回期间保留来源列表的纵向滚动位置。
///
/// 当上层播放器锁定横屏并周期写入观看进度时，底层列表若重建会因列数增多而将
/// [ScrollPosition] 夹紧到更短的横屏高度；本组件在路由被覆盖前冻结偏移，并在返回且
/// 屏幕方向恢复到离开前状态后精确还原。
class PreserveCoveredScroll extends StatefulWidget {
  const PreserveCoveredScroll({
    super.key,
    required this.controller,
    required this.child,
  });

  final ScrollController controller;
  final Widget child;

  @override
  State<PreserveCoveredScroll> createState() => _PreserveCoveredScrollState();
}

class _PreserveCoveredScrollState extends State<PreserveCoveredScroll> {
  List<ModalRoute<dynamic>> _routes = const [];
  final List<Animation<double>> _secondaryAnimations = [];
  double _lastActiveOffset = 0;
  Orientation? _lastActiveOrientation;
  bool _covered = false;
  double? _restoreOffset;
  Orientation? _restoreOrientation;
  bool _restoreScheduled = false;
  bool _restoring = false;
  int _matchedOrientationPasses = 0;

  bool get _isRouteCurrent => _routes.every((route) => route.isCurrent);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detachSecondaryListeners();
    _routes = dependOnAncestorRoutes(context);
    for (final route in _routes) {
      final secondary = route.secondaryAnimation;
      if (secondary != null) {
        secondary.addListener(_onSecondaryChanged);
        _secondaryAnimations.add(secondary);
      }
    }
    _syncRouteState();
  }

  @override
  void didUpdateWidget(covariant PreserveCoveredScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onScroll);
    widget.controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _detachSecondaryListeners();
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _detachSecondaryListeners() {
    for (final animation in _secondaryAnimations) {
      animation.removeListener(_onSecondaryChanged);
    }
    _secondaryAnimations.clear();
  }

  void _onSecondaryChanged() {
    if (!mounted) return;
    _syncRouteState();
  }

  void _syncRouteState() {
    if (!_isRouteCurrent) {
      if (!_covered) {
        _covered = true;
        _restoreOffset = _lastActiveOffset;
        _restoreOrientation = _lastActiveOrientation;
        _matchedOrientationPasses = 0;
      }
      return;
    }
    if (_covered) {
      _covered = false;
      _matchedOrientationPasses = 0;
      if (_restoreOffset != null) _scheduleRestore();
    }
  }

  void _onScroll() {
    if (_restoring || !widget.controller.hasClients) return;
    if (!_isRouteCurrent) {
      _syncRouteState();
      return;
    }
    if (_covered || _restoreOffset != null) return;
    _lastActiveOffset = widget.controller.offset;
    _lastActiveOrientation =
        MediaQuery.maybeOrientationOf(context) ?? _lastActiveOrientation;
  }

  void _scheduleRestore() {
    if (_restoreScheduled) return;
    _restoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreScheduled = false;
      if (!mounted || _covered || _restoreOffset == null || !_isRouteCurrent) {
        return;
      }
      if (!widget.controller.hasClients) return;
      final position = widget.controller.position;
      if (position.isScrollingNotifier.value) return;
      final desired = _restoreOffset!;
      final clamped = desired.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((position.pixels - clamped).abs() > 0.5) {
        _restoring = true;
        try {
          widget.controller.jumpTo(clamped);
        } finally {
          _restoring = false;
        }
      }
      final orientation = MediaQuery.maybeOrientationOf(context);
      final expectedOrientation = _restoreOrientation;
      if (expectedOrientation == null || orientation == expectedOrientation) {
        _matchedOrientationPasses++;
        if ((clamped - desired).abs() <= 0.5 ||
            _matchedOrientationPasses >= 2) {
          _clearPendingRestore(orientation);
        } else {
          _scheduleRestore();
        }
      }
    });
  }

  void _clearPendingRestore(Orientation? orientation) {
    _restoreOffset = null;
    _restoreOrientation = null;
    _matchedOrientationPasses = 0;
    if (orientation != null) _lastActiveOrientation = orientation;
    if (widget.controller.hasClients) {
      _lastActiveOffset = widget.controller.offset;
    }
  }

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.orientationOf(context);
    _syncRouteState();
    if (!_covered && _restoreOffset == null) {
      _lastActiveOrientation = orientation;
      if (widget.controller.hasClients) {
        _lastActiveOffset = widget.controller.offset;
      }
    } else if (!_covered && _restoreOffset != null) {
      _scheduleRestore();
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (!_covered && _restoreOffset != null) {
          final userDragged =
              (notification is ScrollStartNotification &&
                  notification.dragDetails != null) ||
              (notification is ScrollUpdateNotification &&
                  notification.dragDetails != null);
          if (userDragged) _clearPendingRestore(orientation);
        }
        return false;
      },
      child: widget.child,
    );
  }
}
