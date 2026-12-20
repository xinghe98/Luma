// 内网 OTA 自更新引擎：负责清单拉取、同源校验、流式下载、SHA-256 核验与本地缓存维护。
// 与 LanUpdateParser、AppUpdateInstaller 协作；支持取消订阅时及时中断连接并清理 `.part` 临时文件。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'app_update_models.dart';
import 'lan_update_installer.dart';
import 'lan_update_parser.dart';

/// 构建 [HttpClient] 的工厂类型，单元测试可注入受控内存/回环客户端。
typedef UpdateHttpClientFactory = HttpClient Function();

/// 客户端内网自更新引擎实现。
///
/// 约束：
/// - 仅与构建期锁定的 [baseUrl] 对应轨道子路径通信，关闭 3xx 自动重定向；
/// - 下载时流式写入 `.part` 并实时计算 SHA-256，校验通过后原子更名并清理旧包；
/// - 命中已校验缓存时直接复用，不重复下载。
final class LanUpdater implements AppUpdatePort {
  /// 构造内网更新引擎。
  ///
  /// [baseUrl] 为站点 Luma 根路径（如 `http://192.168.31.9:8090/luma`），
  /// 引擎会自动拼接 `/<track>` 轨道子路径。
  LanUpdater({
    required String baseUrl,
    required UpdatePlatformTrack track,
    required int currentVersionCode,
    required String currentVersionName,
    required String currentAppId,
    required AppUpdateInstaller installer,
    UpdateHttpClientFactory? httpClientFactory,
    DateTime Function()? clock,
  }) : _normalizedBaseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
       _track = track,
       _currentVersionCode = currentVersionCode,
       _currentVersionName = currentVersionName,
       _currentAppId = currentAppId,
       _installer = installer,
       _httpClientFactory = httpClientFactory ?? HttpClient.new,
       _clock = clock ?? DateTime.now;

  static const _manifestFileName = 'version.json';
  static const _partSuffix = '.part';
  static const _maxManifestBytes = 256 * 1024;
  static const _checkConnectTimeout = Duration(milliseconds: 3000);
  static const _checkReadTimeout = Duration(milliseconds: 5000);
  static const _downloadConnectTimeout = Duration(milliseconds: 6000);
  static const _downloadIdleTimeout = Duration(seconds: 20);
  static const _progressMinBytes = 128 * 1024;
  static const _progressMinInterval = Duration(milliseconds: 120);
  static const _stalePackageTtl = Duration(hours: 24);

  final String _normalizedBaseUrl;
  final UpdatePlatformTrack _track;
  final int _currentVersionCode;
  final String _currentVersionName;
  final String _currentAppId;
  final AppUpdateInstaller _installer;
  final UpdateHttpClientFactory _httpClientFactory;
  final DateTime Function() _clock;

  /// 指向当前轨道的完整基址（例如 `http://192.168.31.9:8090/luma/android`）。
  String get trackBaseUrl => '$_normalizedBaseUrl/${_track.pathSegment}';

  @override
  bool get isEnabled => _normalizedBaseUrl.isNotEmpty;

  @override
  UpdatePlatformTrack? get track => isEnabled ? _track : null;

  @override
  Future<UpdateCheckResult> checkForUpdate() async {
    if (!isEnabled) return const UpdateDisabled();
    final manifestUrl = '$trackBaseUrl/$_manifestFileName';
    if (!LanUpdateParser.isSameOrigin(trackBaseUrl, manifestUrl)) {
      return const UpdateCheckFailed(UpdateErrorReason.hostMismatch);
    }

    final uri = Uri.tryParse(manifestUrl);
    if (uri == null) {
      return const UpdateCheckFailed(UpdateErrorReason.invalidManifest);
    }

    final client = _httpClientFactory()
      ..connectionTimeout = _checkConnectTimeout;
    try {
      final request = await client.getUrl(uri).timeout(_checkConnectTimeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(_checkReadTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>().catchError((_) {});
        return const UpdateCheckFailed(UpdateErrorReason.networkUnreachable);
      }
      if (response.contentLength > _maxManifestBytes) {
        await response.drain<void>().catchError((_) {});
        return const UpdateCheckFailed(UpdateErrorReason.invalidManifest);
      }

      final bytes = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in response.timeout(_checkReadTimeout)) {
        total += chunk.length;
        if (total > _maxManifestBytes) {
          return const UpdateCheckFailed(UpdateErrorReason.invalidManifest);
        }
        bytes.add(chunk);
      }
      final jsonText = utf8.decode(bytes.takeBytes());
      final outcome = LanUpdateParser.parseManifest(
        jsonText: jsonText,
        trackBaseUrl: trackBaseUrl,
        expectedAppId: _currentAppId,
        expectedTrack: _track,
      );
      return switch (outcome) {
        ManifestParseValid(:final release) =>
          LanUpdateParser.isNewerVersion(
                remoteVersionCode: release.versionCode,
                remoteVersionName: release.versionName,
                currentVersionCode: _currentVersionCode,
                currentVersionName: _currentVersionName,
              )
              ? UpdateAvailable(release)
              : const UpdateUpToDate(),
        ManifestParseInvalid() => const UpdateCheckFailed(
          UpdateErrorReason.invalidManifest,
        ),
        ManifestParseHostMismatch() => const UpdateCheckFailed(
          UpdateErrorReason.hostMismatch,
        ),
      };
    } on FormatException {
      return const UpdateCheckFailed(UpdateErrorReason.invalidManifest);
    } on Object {
      return const UpdateCheckFailed(UpdateErrorReason.networkUnreachable);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Stream<UpdateDownloadEvent> downloadUpdate(AppUpdateRelease release) {
    late final StreamController<UpdateDownloadEvent> controller;
    var cancelled = false;
    HttpClient? activeClient;

    controller = StreamController<UpdateDownloadEvent>(
      onCancel: () {
        cancelled = true;
        activeClient?.close(force: true);
      },
    );

    unawaited(() async {
      File? partFile;
      IOSink? sink;
      var promoted = false;

      void emit(UpdateDownloadEvent event) {
        if (!cancelled && !controller.isClosed) {
          controller.add(event);
        }
      }

      try {
        if (!isEnabled) {
          emit(
            const UpdateDownloadFailed(UpdateErrorReason.networkUnreachable),
          );
          return;
        }
        if (release.platform != _track ||
            !LanUpdateParser.isValidSha256(release.sha256)) {
          emit(const UpdateDownloadFailed(UpdateErrorReason.invalidManifest));
          return;
        }
        if (!LanUpdateParser.isSameOrigin(trackBaseUrl, release.downloadUrl)) {
          emit(const UpdateDownloadFailed(UpdateErrorReason.hostMismatch));
          return;
        }

        final cacheDir = await _installer.resolveUpdateCacheDir();
        if (cacheDir == null) {
          emit(const UpdateDownloadFailed(UpdateErrorReason.storageError));
          return;
        }
        if (!cacheDir.existsSync()) {
          cacheDir.createSync(recursive: true);
        }

        final safeName = LanUpdateParser.sanitizeFileName(
          release.versionName,
          release.versionCode,
          _track,
        );
        final finalFile = File(
          '${cacheDir.path}${Platform.pathSeparator}$safeName',
        );
        partFile = File('${finalFile.path}$_partSuffix');

        if (finalFile.existsSync()) {
          if (await _isValidCachedPackage(finalFile, release)) {
            _deleteQuietly(partFile);
            _touchQuietly(finalFile);
            final size = finalFile.lengthSync();
            emit(
              UpdateDownloadProgress(downloadedBytes: size, totalBytes: size),
            );
            emit(
              UpdateDownloadReady(filePath: finalFile.path, release: release),
            );
            promoted = true;
            return;
          }
          _deleteQuietly(finalFile);
        }

        _deleteQuietly(partFile);
        final uri = Uri.parse(release.downloadUrl);
        final client = _httpClientFactory()
          ..connectionTimeout = _downloadConnectTimeout;
        activeClient = client;

        final request = await client
            .getUrl(uri)
            .timeout(_downloadConnectTimeout);
        request.followRedirects = false;
        final response = await request.close().timeout(_downloadIdleTimeout);
        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>().catchError((_) {});
          emit(
            const UpdateDownloadFailed(UpdateErrorReason.networkUnreachable),
          );
          return;
        }

        final reportedTotal = release.sizeBytes > 0
            ? release.sizeBytes
            : (response.contentLength > 0 ? response.contentLength : -1);

        final digestSink = _SingleDigestSink();
        final hashInput = sha256.startChunkedConversion(digestSink);
        try {
          sink = partFile.openWrite();
        } on FileSystemException {
          emit(const UpdateDownloadFailed(UpdateErrorReason.storageError));
          return;
        }

        var downloaded = 0;
        var lastEmitBytes = 0;
        var lastEmitTime = _clock();
        var emittedAny = false;

        await for (final chunk in response.timeout(_downloadIdleTimeout)) {
          if (cancelled) return;
          if (chunk.isEmpty) continue;
          downloaded += chunk.length;
          // 清单有明确大小时提前阻断超长异常流，避免耗尽设备存储。
          if (release.sizeBytes > 0 && downloaded > release.sizeBytes) {
            emit(
              const UpdateDownloadFailed(UpdateErrorReason.integrityMismatch),
            );
            return;
          }
          try {
            sink.add(chunk);
          } on FileSystemException {
            emit(const UpdateDownloadFailed(UpdateErrorReason.storageError));
            return;
          }
          hashInput.add(chunk);

          final now = _clock();
          if (downloaded - lastEmitBytes >= _progressMinBytes ||
              now.difference(lastEmitTime) >= _progressMinInterval) {
            emit(
              UpdateDownloadProgress(
                downloadedBytes: downloaded,
                totalBytes: reportedTotal,
              ),
            );
            lastEmitBytes = downloaded;
            lastEmitTime = now;
            emittedAny = true;
          }
        }

        if (cancelled) return;
        try {
          await sink.flush();
          await sink.close();
          sink = null;
        } on FileSystemException {
          emit(const UpdateDownloadFailed(UpdateErrorReason.storageError));
          return;
        }

        hashInput.close();
        final actualHash = digestSink.digest.toString().toLowerCase();
        final sizeOk =
            release.sizeBytes <= 0 || downloaded == release.sizeBytes;
        final hashOk = actualHash == release.sha256.toLowerCase();
        if (!sizeOk || !hashOk) {
          emit(const UpdateDownloadFailed(UpdateErrorReason.integrityMismatch));
          return;
        }

        final finalTotal = reportedTotal > 0 ? reportedTotal : downloaded;
        if (!emittedAny || downloaded != lastEmitBytes) {
          emit(
            UpdateDownloadProgress(
              downloadedBytes: downloaded,
              totalBytes: finalTotal,
            ),
          );
        }

        try {
          _promotePartToFinal(partFile, finalFile);
          promoted = true;
        } on FileSystemException {
          emit(const UpdateDownloadFailed(UpdateErrorReason.storageError));
          return;
        }

        _cleanupOtherPackages(cacheDir, keepFileName: safeName);
        emit(UpdateDownloadReady(filePath: finalFile.path, release: release));
      } on FileSystemException {
        emit(const UpdateDownloadFailed(UpdateErrorReason.storageError));
      } on Object {
        if (!cancelled) {
          emit(
            const UpdateDownloadFailed(UpdateErrorReason.networkUnreachable),
          );
        }
      } finally {
        if (sink != null) {
          try {
            await sink.close();
          } on Object {
            // 取消或异常关闭流失败时不掩盖主错误。
          }
        }
        activeClient?.close(force: true);
        activeClient = null;
        if (!promoted && partFile != null) {
          _deleteQuietly(partFile);
        }
        if (!controller.isClosed) {
          await controller.close();
        }
      }
    }());

    return controller.stream;
  }

  @override
  Future<void> sweepStalePackages() async {
    if (!isEnabled) return;
    try {
      final cacheDir = await _installer.resolveUpdateCacheDir();
      if (cacheDir == null || !cacheDir.existsSync()) return;
      final expiry = _clock().subtract(_stalePackageTtl);
      final freshPackages = <File>[];
      for (final entity in cacheDir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last.toLowerCase();
        if (name.endsWith(_partSuffix)) {
          _deleteQuietly(entity);
        } else if (name.endsWith('.apk') || name.endsWith('.exe')) {
          final modified = entity.lastModifiedSync();
          if (!modified.isAfter(expiry)) {
            _deleteQuietly(entity);
          } else {
            freshPackages.add(entity);
          }
        }
      }
      if (freshPackages.length > 1) {
        freshPackages.sort(
          (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
        );
        for (var i = 1; i < freshPackages.length; i++) {
          _deleteQuietly(freshPackages[i]);
        }
      }
    } on Object {
      // 缓存清理失败不影响正常启动与观看。
    }
  }

  Future<bool> _isValidCachedPackage(
    File file,
    AppUpdateRelease release,
  ) async {
    try {
      if (release.sizeBytes > 0 && file.lengthSync() != release.sizeBytes) {
        return false;
      }
      final digest = await sha256.bind(file.openRead()).first;
      return digest.toString().toLowerCase() == release.sha256.toLowerCase();
    } on Object {
      return false;
    }
  }

  void _promotePartToFinal(File partFile, File finalFile) {
    if (finalFile.existsSync()) {
      finalFile.deleteSync();
    }
    try {
      partFile.renameSync(finalFile.path);
    } on FileSystemException {
      partFile.copySync(finalFile.path);
      _deleteQuietly(partFile);
    }
    _touchQuietly(finalFile);
  }

  void _cleanupOtherPackages(
    Directory cacheDir, {
    required String keepFileName,
  }) {
    try {
      for (final entity in cacheDir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name == keepFileName) continue;
        final lower = name.toLowerCase();
        if (lower.endsWith('.apk') ||
            lower.endsWith('.exe') ||
            lower.endsWith(_partSuffix)) {
          _deleteQuietly(entity);
        }
      }
    } on Object {
      // 清理旧包失败不影响本次安装。
    }
  }

  void _touchQuietly(File file) {
    try {
      file.setLastModifiedSync(_clock());
    } on Object {
      // 忽略文件系统不支持修改时间的情况。
    }
  }

  void _deleteQuietly(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } on Object {
      // 忽略临时文件删除失败。
    }
  }
}

final class _SingleDigestSink implements Sink<Digest> {
  Digest? _digest;

  Digest get digest => _digest!;

  @override
  void add(Digest data) => _digest = data;

  @override
  void close() {}
}
