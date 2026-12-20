// 设计系统规范守卫测试：锁死单调四层表面阶梯、柔和暖阴影边界、主操作对比度，
// 以及去 Flutter 化迁移期间的裸 Material 组件与旧术语白名单（逐阶段收窄至清零）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';

/// 迁移过渡期允许暂留裸 Material 组件的普通端业务文件（P4 完成已彻底清零）。
const _materialTransitionAllowlist = <String>{};

/// 迁移过渡期允许暂留旧术语的文件（P4 完成已彻底清零）。
const _terminologyTransitionAllowlist = <String>{};

final _rawMaterialPattern = RegExp(
  r'\b(FilledButton|OutlinedButton|TextButton|ChoiceChip|FilterChip|ActionChip|ListTile|MaterialBanner|PopupMenuButton|AppBar)\b',
);

final _forbiddenTermPattern = RegExp(r'(影音库|图片库|加入喜欢|媒体详情)');

void main() {
  group('LumaSurfaces & LumaElevation tokens', () {
    test('浅色与深色表面阶梯严格单调且满足对比度护栏', () {
      for (final entry in <String, ThemeData Function()>{
        'light': LumaTheme.light,
        'dark': LumaTheme.dark,
      }.entries) {
        final theme = entry.value();
        final s = theme.extension<LumaSurfaces>()!;
        final e = theme.extension<LumaElevation>()!;

        // 浅色和深色均满足 sunken < canvas < surface < raised 亮度单调递增。
        expect(
          s.sunken.computeLuminance(),
          lessThan(s.canvas.computeLuminance()),
          reason: '${entry.key}: sunken < canvas',
        );
        expect(
          s.canvas.computeLuminance(),
          lessThan(s.surface.computeLuminance()),
          reason: '${entry.key}: canvas < surface',
        );
        expect(
          s.surface.computeLuminance(),
          lessThan(s.raised.computeLuminance()),
          reason: '${entry.key}: surface < raised',
        );
        if (s.isDark) {
          expect(
            s.railCanvas.computeLuminance(),
            lessThan(s.canvas.computeLuminance()),
            reason: '深色侧栏外壳必须比主面板更沉以建立分离感',
          );
          expect(e.control, isEmpty);
          expect(e.card, isEmpty);
          expect(e.float, isEmpty);
        } else {
          expect(e.control, isNotEmpty);
          for (final shadow in e.control) {
            expect(shadow.blurRadius, lessThanOrEqualTo(4));
            expect(shadow.spreadRadius, 0);
          }
          expect(e.card, isNotEmpty);
          expect(e.float, isNotEmpty);
          for (final shadow in [...e.card, ...e.float]) {
            expect(shadow.blurRadius, lessThanOrEqualTo(24));
            expect(shadow.spreadRadius, 0);
          }
        }
        expect(s.controlBorder.a, greaterThan(0));
        expect(LumaLayout.buttonHeight, LumaLayout.iconButtonSize);

        // 主 CTA 按钮文字对比度 >= 7.0，强调文字 >= 4.5。
        expect(
          _contrastRatio(s.onPrimaryCta, s.primaryCta),
          greaterThanOrEqualTo(7.0),
          reason: '${entry.key}: primaryCta contrast',
        );
        expect(
          _contrastRatio(s.accentText, s.canvas),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key}: accentText on canvas',
        );
        expect(
          _contrastRatio(s.accentText, s.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key}: accentText on surface',
        );
      }
    });

    test('晨光强调色全站同源，浅色画布保持中性画廊色温', () {
      expect(LumaColors.darkAccent, LumaColors.brandAmber);
      expect(LumaColors.lightAccent, LumaColors.brandAmber);
      expect(LumaColors.darkPrimaryCta, LumaColors.brandAmber);
      expect(LumaSurfaces.light.playIconOnPrimaryCta, LumaColors.brandAmber);

      // 浅色画廊表面与侧栏底色保持中性低色偏（RGB 通道极差不超过 4）。
      for (final surface in [
        LumaColors.lightRailCanvas,
        LumaColors.lightSunken,
        LumaColors.lightSurface,
        LumaColors.lightSurfaceContainer,
      ]) {
        final channels = [
          (surface.r * 255).round(),
          (surface.g * 255).round(),
          (surface.b * 255).round(),
        ];
        channels.sort();
        expect(
          channels.last - channels.first,
          lessThanOrEqualTo(4),
          reason: '$surface 应保持清透画廊中性灰而非泛黄纸底',
        );
      }
    });
  });

  group('去 Flutter 化与术语规范守卫', () {
    test('features 下新增或已迁移文件不得引入裸 Material 控件', () {
      final root = Directory('lib/features');
      expect(root.existsSync(), isTrue);
      final unexpected = <String>[];
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final rel = entity.path.replaceAll('\\', '/');
        if (rel.contains('/tv_') || rel.startsWith('lib/features/player/')) {
          continue;
        }
        final content = entity.readAsStringSync();
        if (_rawMaterialPattern.hasMatch(content) &&
            !_materialTransitionAllowlist.contains(rel)) {
          unexpected.add(rel);
        }
      }
      expect(
        unexpected,
        isEmpty,
        reason: '以下普通端文件直接使用了裸 Material 控件，请改用 shared/ui/ 下的 Luma* 原语',
      );
    });

    test('features 下不得新增禁用旧术语', () {
      final root = Directory('lib/features');
      final unexpected = <String>[];
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final rel = entity.path.replaceAll('\\', '/');
        if (rel.contains('/tv_') || rel.startsWith('lib/features/player/')) {
          continue;
        }
        final content = entity.readAsStringSync();
        if (_forbiddenTermPattern.hasMatch(content) &&
            !_terminologyTransitionAllowlist.contains(rel)) {
          unexpected.add(rel);
        }
      }
      expect(
        unexpected,
        isEmpty,
        reason: '检测到旧术语（影音库/图片库/加入喜欢/媒体详情），请统一改用 DESIGN.md 词表',
      );
    });
  });
}

double _contrastRatio(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + 0.05) / (darker + 0.05);
}
