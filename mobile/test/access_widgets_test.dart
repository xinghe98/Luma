// 登录设备组件测试覆盖永久会话、过期状态、撤销回调与撤销中进度态。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/models/api_access.dart';
import 'package:luma/features/settings/access/access_widgets.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  testWidgets('永久会话显示为长期有效并支持撤销回调', (tester) async {
    var revoked = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: Scaffold(
          body: LoginSessionTile(
            session: LoginSession(
              id: 'session-1',
              userId: 'user-1',
              name: '测试设备',
              expiresAt: null,
              revokedAt: null,
              createdAt: DateTime.utc(2026, 7, 25),
            ),
            revoking: false,
            onRevoke: () => revoked = true,
          ),
        ),
      ),
    );

    expect(find.byType(LumaTile), findsOneWidget);
    expect(find.text('测试设备'), findsOneWidget);
    expect(find.text('长期有效'), findsOneWidget);

    await tester.tap(find.byTooltip('撤销设备'));
    await tester.pump();
    expect(revoked, isTrue);
  });

  testWidgets('撤销中隐藏撤销按钮并展示进度环', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark(),
        home: Scaffold(
          body: LoginSessionTile(
            session: LoginSession(
              id: 'session-2',
              userId: 'user-1',
              name: '旧手机',
              expiresAt: DateTime.utc(2020, 1, 1),
              revokedAt: null,
              createdAt: DateTime.utc(2019, 12, 1),
            ),
            revoking: true,
            onRevoke: null,
          ),
        ),
      ),
    );

    expect(find.text('已过期'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('撤销设备'), findsNothing);
  });
}
