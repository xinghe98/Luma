// 上传目标来源选择器：使用 LumaGroup 与 LumaTile 呈现当前目录，
// 点击弹出 showLumaChoiceSheet（窄屏底部抽屉、宽屏居中弹窗），只负责选择一个已启用来源。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_source.dart';
import '../../../shared/ui/luma_ui.dart';

/// 展示已选来源并提供修改入口；[enabled] 为 false 时不允许打开选择。
/// 未选择时显示提示文案；已选时显示来源名，列表中标记最近一次成功写入的来源。
class UploadSourceSelector extends StatelessWidget {
  const UploadSourceSelector({
    super.key,
    required this.sources,
    required this.selectedSourceId,
    required this.onSelected,
    this.enabled = true,
    this.lastUsedSourceId,
  });

  /// 当前会话可上传的来源列表；只应包含已启用项。
  final List<Source> sources;
  final String? selectedSourceId;
  final ValueChanged<String> onSelected;

  /// 是否允许打开选择；上传进行中或列表加载中置 false。
  final bool enabled;

  /// 该身份最近一次成功写入的来源 id，用于在列表中标记「上次使用」。
  final String? lastUsedSourceId;

  /// 打开自适应选择弹层；返回用户确认的来源 id 或 null（取消）。
  Future<void> _openPicker(BuildContext context) async {
    final picked = await showLumaChoiceSheet<String>(
      context,
      title: '保存到媒体源',
      supportingText: '图片会保存到所选来源的根目录。',
      selectedValue: selectedSourceId,
      choices: [
        for (final source in sources)
          LumaChoiceOption<String>(
            value: source.id,
            label: source.name,
            icon: Icons.photo_library_outlined,
            description: source.id == lastUsedSourceId ? '上次使用' : null,
          ),
      ],
    );
    if (picked != null && context.mounted) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _resolveSelected();
    final canOpen = enabled && sources.isNotEmpty;
    return LumaGroup(
      children: [
        LumaTile(
          icon: Icons.drive_folder_upload_outlined,
          iconAccent: selected != null,
          title: selected?.name ?? '选择保存位置',
          subtitle: '保存到',
          trailingValue: selected != null && selected.id == lastUsedSourceId
              ? '上次使用'
              : null,
          showChevron: true,
          enabled: canOpen,
          onTap: canOpen ? () => _openPicker(context) : null,
        ),
      ],
    );
  }

  Source? _resolveSelected() {
    final id = selectedSourceId;
    if (id == null) return null;
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }
}

/// 与本页一致的轻影圆角表面容器；迁移至 [LumaSurface] 以遵循无描边表面阶梯。
class SurfaceContainer extends StatelessWidget {
  const SurfaceContainer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      LumaSurface(radius: LumaRadii.card, padding: EdgeInsets.zero, child: child);
}
