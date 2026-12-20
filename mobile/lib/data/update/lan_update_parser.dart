// 内网 OTA 清单纯解析、版本比较与同源安全校验。
// 不依赖平台 API 或网络 IO，供 LanUpdater 与单元测试直接调用。
import 'dart:convert';

import 'app_update_models.dart';

/// `version.json` 解析与安全校验结果。
sealed class ManifestParseOutcome {
  const ManifestParseOutcome();
}

/// 清单合法且通过同源与轨道校验。
final class ManifestParseValid extends ManifestParseOutcome {
  const ManifestParseValid(this.release);
  final AppUpdateRelease release;
}

/// 清单 JSON 结构、字段或扩展名不合法。
final class ManifestParseInvalid extends ManifestParseOutcome {
  const ManifestParseInvalid();
}

/// 下载地址与构建期锁定的内网基址不同源（防清单篡改重定向到外部主机）。
final class ManifestParseHostMismatch extends ManifestParseOutcome {
  const ManifestParseHostMismatch();
}

/// 纯逻辑解析与校验工具，防止清单篡改、跨轨道误装与路径穿越。
abstract final class LanUpdateParser {
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-fA-F]{64}$');
  static final RegExp _unsafeNameChars = RegExp(r'[^A-Za-z0-9._-]');
  static final RegExp _multiDots = RegExp(r'\.{2,}');
  static final RegExp _semverPrefix = RegExp(r'^(\d+)\.(\d+)\.(\d+)');
  static const int _maxVersionStemLength = 32;

  /// 解析轨道 `version.json` 并校验 `appId`、`platform`、扩展名与同源边界。
  ///
  /// 优先读取 `downloadUrl` / `apkUrl`，为空时按 [trackBaseUrl] 解析相对
  /// `filePath` / `apkPath`；无论何种来源都必须满足 [isSameOrigin]。
  static ManifestParseOutcome parseManifest({
    required String jsonText,
    required String trackBaseUrl,
    required String expectedAppId,
    required UpdatePlatformTrack expectedTrack,
  }) {
    if (expectedAppId.trim().isEmpty || trackBaseUrl.trim().isEmpty) {
      return const ManifestParseInvalid();
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on Object {
      return const ManifestParseInvalid();
    }
    if (decoded is! Map<String, Object?>) {
      return const ManifestParseInvalid();
    }

    final appId = _trimmedString(decoded['appId']);
    final platformRaw = _trimmedString(decoded['platform']);
    final platform = UpdatePlatformTrack.fromSegment(platformRaw);
    final versionCode = _positiveInt(decoded['versionCode']);
    final versionName = _trimmedString(decoded['versionName']);
    final sha256 = _trimmedString(decoded['sha256']);
    final sizeBytes = _nonNegativeInt(decoded['sizeBytes']);

    if (appId != expectedAppId ||
        platform != expectedTrack ||
        versionCode == null ||
        versionName.isEmpty ||
        !isValidSha256(sha256) ||
        sizeBytes == null) {
      return const ManifestParseInvalid();
    }

    final rawUrl = _firstNonEmpty(
      _trimmedString(decoded['downloadUrl']),
      _trimmedString(decoded['apkUrl']),
    );
    final rawPath = _firstNonEmpty(
      _trimmedString(decoded['filePath']),
      _trimmedString(decoded['apkPath']),
    );
    final resolvedUrl = _resolveDownloadUrl(
      rawUrl: rawUrl,
      rawPath: rawPath,
      trackBaseUrl: trackBaseUrl,
    );
    if (resolvedUrl == null) {
      return const ManifestParseInvalid();
    }
    if (!isSameOrigin(trackBaseUrl, resolvedUrl)) {
      return const ManifestParseHostMismatch();
    }
    final resolvedUri = Uri.tryParse(resolvedUrl);
    if (resolvedUri == null ||
        !resolvedUri.path.toLowerCase().endsWith(
          expectedTrack.expectedExtension,
        )) {
      return const ManifestParseInvalid();
    }

    final fileName = _firstNonEmpty(
      _trimmedString(decoded['fileName']),
      _trimmedString(decoded['apkFile']),
      resolvedUri.pathSegments.isNotEmpty
          ? resolvedUri.pathSegments.last
          : sanitizeFileName(versionName, versionCode, expectedTrack),
    );

    return ManifestParseValid(
      AppUpdateRelease(
        versionName: versionName,
        versionCode: versionCode,
        appId: appId,
        platform: expectedTrack,
        downloadUrl: resolvedUrl,
        fileName: fileName,
        sizeBytes: sizeBytes,
        sha256: sha256.toLowerCase(),
        note: _trimmedString(decoded['note']),
        builtAt: _trimmedString(decoded['builtAt']),
      ),
    );
  }

  /// 校验两 URL 均为合法 `http`/`https`（不含 userInfo），且协议、主机与有效端口一致。
  static bool isSameOrigin(String baseUrl, String targetUrl) {
    final baseOrigin = _parseOrigin(baseUrl);
    final targetOrigin = _parseOrigin(targetUrl);
    if (baseOrigin == null || targetOrigin == null) return false;
    return baseOrigin == targetOrigin;
  }

  /// 校验字符串是否为 64 位十六进制 SHA-256 摘要。
  static bool isValidSha256(String value) => _sha256Pattern.hasMatch(value);

  /// 判断远端版本是否严格高于当前版本；绝不触发降级。
  ///
  /// 优先按 `versionCode` 比较；仅当 `versionCode` 相等时再比较 `x.y.z` 语义版本号。
  static bool isNewerVersion({
    required int remoteVersionCode,
    required String remoteVersionName,
    required int currentVersionCode,
    required String currentVersionName,
  }) {
    if (remoteVersionCode > currentVersionCode) return true;
    if (remoteVersionCode < currentVersionCode) return false;
    final remoteSemver = _parseSemver(remoteVersionName);
    final currentSemver = _parseSemver(currentVersionName);
    if (remoteSemver == null || currentSemver == null) return false;
    for (var i = 0; i < 3; i++) {
      if (remoteSemver[i] != currentSemver[i]) {
        return remoteSemver[i] > currentSemver[i];
      }
    }
    return false;
  }

  /// 生成仅含安全 ASCII 字符的本地缓存文件名，彻底阻断路径穿越。
  static String sanitizeFileName(
    String versionName,
    int versionCode,
    UpdatePlatformTrack track,
  ) {
    var cleaned = versionName
        .trim()
        .replaceAll(_unsafeNameChars, '_')
        .replaceAll(_multiDots, '.')
        .replaceAll(RegExp(r'^[._-]+|[._-]+$'), '');
    if (cleaned.length > _maxVersionStemLength) {
      cleaned = cleaned.substring(0, _maxVersionStemLength);
    }
    if (cleaned.isEmpty) cleaned = 'update';
    final safeCode = versionCode < 0 ? 0 : versionCode;
    return 'luma-$cleaned-b$safeCode-${track.pathSegment}'
        '${track.expectedExtension}';
  }

  static String? _resolveDownloadUrl({
    required String rawUrl,
    required String rawPath,
    required String trackBaseUrl,
  }) {
    if (rawUrl.isNotEmpty) {
      final parsed = Uri.tryParse(rawUrl);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        return null;
      }
      return parsed.toString();
    }
    if (rawPath.isEmpty) return null;
    final normalizedBase = trackBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (normalizedBase.isEmpty) return null;
    final baseUri = Uri.tryParse('$normalizedBase/');
    if (baseUri == null) return null;
    try {
      return baseUri.resolve(rawPath).toString();
    } on Object {
      return null;
    }
  }

  static _Origin? _parseOrigin(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme || uri.userInfo.isNotEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    final defaultPort = switch (scheme) {
      'http' => 80,
      'https' => 443,
      _ => null,
    };
    if (defaultPort == null) return null;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return null;
    final effectivePort = uri.hasPort ? uri.port : defaultPort;
    if (effectivePort < 1 || effectivePort > 65535) return null;
    return _Origin(scheme: scheme, host: host, port: effectivePort);
  }

  static List<int>? _parseSemver(String raw) {
    final match = _semverPrefix.firstMatch(raw.trim());
    if (match == null) return null;
    return <int>[
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    ];
  }

  static String _trimmedString(Object? value) =>
      value is String ? value.trim() : '';

  static int? _positiveInt(Object? value) {
    if (value is int && value > 0) return value;
    return null;
  }

  static int? _nonNegativeInt(Object? value) {
    if (value == null) return 0;
    if (value is int && value >= 0) return value;
    return null;
  }

  static String _firstNonEmpty(String a, String b, [String c = '']) {
    if (a.isNotEmpty) return a;
    if (b.isNotEmpty) return b;
    return c;
  }
}

final class _Origin {
  const _Origin({required this.scheme, required this.host, required this.port});

  final String scheme;
  final String host;
  final int port;

  @override
  bool operator ==(Object other) =>
      other is _Origin &&
      other.scheme == scheme &&
      other.host == host &&
      other.port == port;

  @override
  int get hashCode => Object.hash(scheme, host, port);
}
