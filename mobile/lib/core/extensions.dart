import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../app/controllers/media_controller.dart';
import '../data/api/api_exception.dart';
import '../data/models/media_item.dart';

/// 将底层网络与运行时异常整理为用户可读的中文提示，屏蔽原始堆栈和对象类名。
String presentUserError(Object error, {String fallback = '操作失败，请稍后重试'}) {
  if (error is ApiException) {
    final text = error.message.trim();
    if (text.isEmpty || text == 'Request failed') return fallback;
    return text;
  }
  if (error is DioException) {
    final inner = error.error;
    if (inner is ApiException) {
      return presentUserError(inner, fallback: fallback);
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => '请求超时，请检查网络连接',
      DioExceptionType.connectionError => '无法连接服务器，请检查网络状态',
      DioExceptionType.cancel => '请求已取消',
      _ => fallback,
    };
  }
  if (error is StateError) {
    final text = error.message.trim();
    if (text.isNotEmpty && _containsChinese(text)) return text;
    return fallback;
  }
  if (error is FormatException) {
    final text = error.message.trim();
    if (text.isNotEmpty && _containsChinese(text)) return text;
    return fallback;
  }
  if (error is String) {
    final text = error.trim();
    if (text.isNotEmpty && _containsChinese(text)) return text;
  }
  return fallback;
}

bool _containsChinese(String value) =>
    RegExp(r'[\u4e00-\u9fff]').hasMatch(value);

extension LumaSnackBar on BuildContext {
  /// 统一的轻提示入口，避免各处重复拼装 [SnackBar]。
  void showLumaSnack(String message) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 切换媒体收藏状态并弹出统一结果或友好错误提示。
  Future<void> toggleFavoriteWithFeedback(
    MediaController media,
    MediaItem item,
  ) async {
    final nextFavorite = !item.isFavorite;
    try {
      media.remember(item, notify: false);
      await media.toggleFavorite(item.id);
      if (!mounted) return;
      showLumaSnack(nextFavorite ? '已加入收藏' : '已取消收藏');
    } on Object catch (error) {
      if (!mounted) return;
      showLumaSnack('收藏失败：${presentUserError(error, fallback: '请检查网络连接后重试')}');
    }
  }
}
