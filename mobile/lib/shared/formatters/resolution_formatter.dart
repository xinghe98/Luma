// 分辨率语义格式化：将原始宽高或清晰度标识映射为卡片与标题栏可读的简洁档位。
// 仅在 4K / 1080p / 720p 明确命中时输出，其余非常规尺寸返回空串以避免视觉噪音。

final _dimensionPattern = RegExp(r'(\d+)\s*[xX×]\s*(\d+)');

/// 将服务端返回的分辨率字符串格式化为语义档位（4K / 1080p / 720p）。
///
/// 无法识别或低于 720p 的非常规分辨率返回空字符串，供卡片副标题直接跳过。
String formatSemanticResolution(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final upper = trimmed.toUpperCase();
  if (upper == '4K' || upper == 'UHD' || upper.contains('2160')) return '4K';
  if (upper == '1080P' || upper == 'FHD' || upper.contains('1080')) {
    return '1080p';
  }
  if (upper == '720P' || upper == 'HD' || upper.contains('720')) {
    return '720p';
  }
  final match = _dimensionPattern.firstMatch(trimmed);
  if (match == null) return '';
  final w = int.tryParse(match.group(1)!) ?? 0;
  final h = int.tryParse(match.group(2)!) ?? 0;
  if (w <= 0 || h <= 0) return '';
  final shortSide = w < h ? w : h;
  final longSide = w > h ? w : h;
  if (shortSide >= 2000 || longSide >= 3800) return '4K';
  if (shortSide >= 1000 || longSide >= 1900) return '1080p';
  if (shortSide >= 680 || longSide >= 1260) return '720p';
  return '';
}
