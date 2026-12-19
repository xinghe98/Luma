// 原生图片选择适配器：为上传控制器提供文件元信息与可重开读取流，不在选图阶段加载完整图片到内存。
// iOS 拉起系统「照片」相册（PHPicker）并按兼容模式由 PhotoKit 自动转码 HEIC/HEIF 为 JPEG；
// Android、Windows 及其他平台按服务端支持的扩展名白名单拉起系统文件多选器。

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// 服务端接受的图片扩展名集合（与扫描器一致）。
const kUploadImageExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'bmp',
};

/// 单张待上传本地图片；只持路径与元信息，字节经 [openRead] 流式提供。
final class LocalImage {
  /// 保存本地文件引用；调用方在上传或预览需要时才读取内容。
  const LocalImage({
    required this.path,
    required this.filename,
    required this.contentLength,
    required this.openRead,
  });

  /// 本地路径，仅用于缩略图与去重；上传时不发送路径。
  final String path;

  /// 不含目录的原始文件名，作为 multipart filename 属性。
  final String filename;

  /// 文件字节数；控制器会提示空文件和超过上传上限的项目。
  final int contentLength;

  /// 打开读取流；每次调用返回新的流，由调用方负责消费或取消。
  final Stream<List<int>> Function() openRead;
}

/// 拉起系统多选图片对话框的抽象；返回 null 表示用户取消。
/// 超限项仍返回，由 controller 标记 RejectedImage 给用户提示。
abstract interface class LocalImagePicker {
  /// 打开原生选择器；用户取消返回 null。
  Future<List<LocalImage>?> pick();
}

/// 单文件上传上限：服务端硬性 64 MiB。
const kUploadMaxBytes = 64 * 1024 * 1024;

/// 底层文件/相册多选调用签名；默认对接 [FilePicker.pickFiles]，测试可注入桩实现校验各平台参数。
typedef FilePickerInvoker =
    Future<List<PlatformFile>> Function({
      String? dialogTitle,
      required FileType type,
      List<String>? allowedExtensions,
      required DarwinOptions darwinOptions,
    });

/// 跨平台原生多选图片适配器。
///
/// iOS 走 `FileType.image` 与 [DarwinAssetRepresentationMode.compatible]，通过系统
/// 「照片」相册（PHPicker）选图并自动输出兼容 JPEG；Android、Windows 与其他平台
/// 按 [kUploadImageExtensions] 扩展名白名单多选（Android 返回缓存副本本地路径）。
final class NativeLocalImagePicker implements LocalImagePicker {
  /// 构建无状态选择器，不请求全盘读取权限。
  ///
  /// [pickFiles] 与 [platform] 为可选测试注入项；生产环境保持默认无参构造，
  /// 按 [defaultTargetPlatform] 自动选择原生调用参数。
  const NativeLocalImagePicker({
    FilePickerInvoker? pickFiles,
    TargetPlatform? platform,
  }) : _pickFiles = pickFiles,
       _platform = platform;

  final FilePickerInvoker? _pickFiles;
  final TargetPlatform? _platform;

  /// 多选支持的图片；取消返回 null，系统读取失败交给控制器提示。
  @override
  Future<List<LocalImage>?> pick() async {
    final targetPlatform = _platform ?? defaultTargetPlatform;
    final invoker = _pickFiles ?? FilePicker.pickFiles;
    final selected = targetPlatform == TargetPlatform.iOS
        ? await invoker(
            dialogTitle: '选择上传图片',
            type: FileType.image,
            darwinOptions: const DarwinOptions(
              assetRepresentationMode: DarwinAssetRepresentationMode.compatible,
            ),
          )
        : await invoker(
            dialogTitle: '选择上传图片',
            type: FileType.custom,
            allowedExtensions: kUploadImageExtensions.toList(growable: false),
            darwinOptions: const DarwinOptions(),
          );
    if (selected.isEmpty) return null;
    return [for (final file in selected) _localImage(file)];
  }

  LocalImage _localImage(PlatformFile selected) {
    final path = selected.path;
    if (path == null || path.isEmpty) {
      throw FileSystemException('无法读取所选图片：${selected.name}');
    }
    final file = File(path);
    return LocalImage(
      path: path,
      filename: selected.name,
      contentLength: selected.lengthSync() ?? 0,
      openRead: file.openRead,
    );
  }
}
