// 连接页与 VMess 代理弹层重构单测：验证手机/宽屏深浅主题结构、URL 粘贴拆分、
// 密码显隐与校验焦点、LumaBanner 状态反馈，以及 LumaGroup 代理入口与隔离删除流程。
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/proxy/proxy_profile_store.dart';
import 'package:luma/data/proxy/proxy_route.dart';
import 'package:luma/data/proxy/vmess_proxy_controller.dart';
import 'package:luma/data/proxy/vmess_proxy_profile.dart';
import 'package:luma/data/proxy/xray_bridge.dart';
import 'package:luma/data/services/connection_service.dart';
import 'package:luma/features/connection/connection_page.dart';
import 'package:luma/features/connection/widgets/connection_notice.dart';
import 'package:luma/features/connection/widgets/vmess_proxy_control.dart';
import 'package:luma/shared/branding/brand_mark.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  for (final (name, size, brightness, expectHorizontalHostPort) in [
    ('320px 浅色', const Size(320, 640), Brightness.light, false),
    ('手机浅色', const Size(390, 844), Brightness.light, false),
    ('手机深色', const Size(390, 844), Brightness.dark, false),
    ('Windows 最小窗口浅色', const Size(960, 640), Brightness.light, true),
    ('宽屏深色', const Size(1280, 800), Brightness.dark, true),
  ]) {
    testWidgets('$name 连接页采用无顶栏单卡画布、柔和传输提示与响应式字段排版', (tester) async {
      _viewport(tester, size);
      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        connectionService: _StubConnectionService(),
      );
      addTearDown(dependencies.dispose);

      await _pumpPage(tester, dependencies, brightness: brightness);

      expect(tester.takeException(), isNull);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(VmessProxyTile), findsNothing);

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      final context = tester.element(find.byType(ConnectionPage));
      expect(scaffold.backgroundColor, context.lumaSurfaces.canvas);

      // 品牌不变量：56dp 横版 Logo + 左对齐标题。
      expect(tester.getSize(find.byType(BrandMark)).height, 56);
      expect(find.text('连接你的轻影服务器'), findsOneWidget);
      expect(find.text('在可信的家庭网络中，连接并浏览自己的影像。'), findsOneWidget);

      // 表单收入唯一一张有界居中的 LumaSurface 卡片。
      final surfaceFinder = find.byType(LumaSurface);
      expect(surfaceFinder, findsOneWidget);
      final cardRect = tester.getRect(surfaceFinder);
      expect(cardRect.width, lessThanOrEqualTo(LumaLayout.formMaxWidth + 0.01));
      expect((cardRect.center.dx - size.width / 2).abs(), lessThan(1.0));

      // 主机与端口按宽度自动切换 3:2 横排或纵向堆叠。
      final hostRect = tester.getRect(_lumaField('服务器地址'));
      final portRect = tester.getRect(_lumaField('端口'));
      if (expectHorizontalHostPort) {
        expect((hostRect.top - portRect.top).abs(), lessThan(2.0));
        expect(hostRect.right, lessThan(portRect.left));
        expect(hostRect.width, greaterThan(portRect.width));
      } else {
        expect(portRect.top, greaterThanOrEqualTo(hostRect.bottom));
      }

      // HTTP 说明不再使用错误红，配柔和 lock_open 图标。
      final httpCopy = find.textContaining('当前服务器使用 HTTP');
      expect(httpCopy, findsOneWidget);
      expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
      expect(
        tester.widget<Text>(httpCopy).style?.color,
        context.lumaSurfaces.muted,
      );
      expect(
        tester.widget<Text>(httpCopy).style?.color,
        isNot(Theme.of(context).colorScheme.error),
      );

      // 主按钮为 L 档：手机端铺满表单卡片，宽屏视觉体收束至 actionMaxWidth 并水平居中于卡片。
      final connectFinder = find.widgetWithText(LumaButton, '立即连接');
      expect(connectFinder, findsOneWidget);
      final connectVisualRect = tester.getRect(
        find.descendant(
          of: connectFinder,
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(tester.getSize(connectFinder).height, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      expect(connectVisualRect.height, closeTo(LumaLayout.buttonHeightLarge, 0.5));
      if (size.width < LumaLayout.actionWidthBreakpoint) {
        expect(connectVisualRect.width, greaterThan(cardRect.width - 64));
      } else {
        expect(connectVisualRect.width, closeTo(LumaLayout.actionMaxWidth, 0.5));
        expect(
          (connectVisualRect.center.dx - cardRect.center.dx).abs(),
          lessThan(1.0),
        );
      }
    });
  }

  testWidgets('密码字段支持显隐切换；粘贴完整 URL 提交时自动拆分并支持字段校验聚焦', (tester) async {
    _viewport(tester, const Size(1280, 800));
    final service = _StubConnectionService();
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: service,
    );
    addTearDown(dependencies.dispose);

    await _pumpPage(tester, dependencies, brightness: Brightness.light);

    // 空地址提交触发字段校验并把焦点拉回服务器地址，不发起网络请求。
    await tester.tap(find.widgetWithText(LumaButton, '立即连接'));
    await tester.pump();
    expect(find.text('请输入服务器地址'), findsOneWidget);
    expect(_innerTextField(tester, '服务器地址').focusNode!.hasFocus, isTrue);
    expect(service.calls, isEmpty);

    // 端口越界触发端口校验并聚焦端口输入框。
    await tester.enterText(_innerFieldFinder('服务器地址'), 'media.home.lan');
    await tester.enterText(_innerFieldFinder('端口'), '99999');
    await tester.tap(find.widgetWithText(LumaButton, '立即连接'));
    await tester.pump();
    expect(find.text('端口范围为 1–65535'), findsOneWidget);
    expect(_innerTextField(tester, '端口').focusNode!.hasFocus, isTrue);
    expect(service.calls, isEmpty);

    // 密码默认密文，点按可见性按钮可在明文与密文间切换。
    expect(_innerTextField(tester, '密码').obscureText, isTrue);
    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    expect(_innerTextField(tester, '密码').obscureText, isFalse);
    await tester.tap(find.byTooltip('隐藏密码'));
    await tester.pump();
    expect(_innerTextField(tester, '密码').obscureText, isTrue);

    // 粘贴完整 URL 后通过键盘 Done 提交，自动拆回主机与端口并发起连接。
    await tester.enterText(
      _innerFieldFinder('服务器地址'),
      'http://media.home.lan:9090',
    );
    await tester.enterText(_innerFieldFinder('端口'), '8080');
    await tester.enterText(_innerFieldFinder('用户名'), 'alice');
    await tester.enterText(_innerFieldFinder('密码'), 'secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(_innerTextField(tester, '服务器地址').controller!.text, 'media.home.lan');
    expect(_innerTextField(tester, '端口').controller!.text, '9090');
    expect(service.calls, hasLength(1));
    expect(service.calls.single.address, 'http://media.home.lan:9090');
    expect(service.calls.single.credentials.username, 'alice');
    expect(service.calls.single.credentials.password, 'secret');
  });

  testWidgets('连接失败与成功以 LumaBanner 呈现并保留无障碍 liveRegion', (tester) async {
    _viewport(tester, const Size(1280, 800));
    final service = _StubConnectionService(
      nextResult: ConnectionResult.unauthorized,
    );
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: service,
    );
    addTearDown(dependencies.dispose);

    await _pumpPage(tester, dependencies, brightness: Brightness.dark);

    await tester.enterText(_innerFieldFinder('服务器地址'), '192.168.1.10');
    await tester.enterText(_innerFieldFinder('用户名'), 'alice');
    await tester.enterText(_innerFieldFinder('密码'), 'wrong');
    await tester.tap(find.widgetWithText(LumaButton, '立即连接'));
    await tester.pumpAndSettle();

    final noticeFinder = find.byType(ConnectionNotice);
    expect(noticeFinder, findsOneWidget);
    final errorBanner = tester.widget<LumaBanner>(
      find.descendant(of: noticeFinder, matching: find.byType(LumaBanner)),
    );
    expect(errorBanner.tone, LumaBannerTone.error);
    expect(errorBanner.title, '用户名或密码错误，或账号已停用');
    expect(
      tester
          .widget<Semantics>(
            find
                .descendant(of: noticeFinder, matching: find.byType(Semantics))
                .first,
          )
          .properties
          .liveRegion,
      isTrue,
    );
    // 状态横幅独立落在表单卡片下方，不与 LumaSurface 嵌套叠卡。
    expect(
      find.ancestor(of: noticeFinder, matching: find.byType(LumaSurface)),
      findsNothing,
    );

    // 切换为成功响应，验证成功横幅展示（等待切换动画完成，仍早于 500ms 成功停留）。
    service.nextResult = ConnectionResult.success;
    await tester.tap(find.widgetWithText(LumaButton, '立即连接'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final successBanner = tester.widget<LumaBanner>(
      find.descendant(of: noticeFinder, matching: find.byType(LumaBanner)),
    );
    expect(successBanner.tone, LumaBannerTone.info);
    expect(successBanner.icon, Icons.check_circle_outline_rounded);
    expect(successBanner.title, '连接成功，正在同步媒体库');

    // 等连接成功延迟与 mock 加载结束，避免残留未触发计时器。
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 700));
  });

  testWidgets('代理入口行支持 Escape 关闭、启停同步与隔离确认删除流程', (tester) async {
    _viewport(tester, const Size(1280, 800));
    final proxy = _createProxyController();
    await proxy.load();
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: _StubConnectionService(),
      proxyController: proxy,
    );
    addTearDown(dependencies.dispose);

    await _pumpPage(tester, dependencies, brightness: Brightness.light);

    // 代理入口在表单卡片下方以 LumaGroup + VmessProxyTile 呈现。
    final formCardRect = tester.getRect(find.byType(LumaSurface).first);
    final groupFinder = find.byType(LumaGroup);
    expect(groupFinder, findsOneWidget);
    expect(
      tester.getRect(groupFinder).top,
      greaterThanOrEqualTo(formCardRect.bottom),
    );
    final tileFinder = find.widgetWithText(LumaTile, '网络与代理');
    expect(tileFinder, findsOneWidget);
    expect(find.text('未启用'), findsOneWidget);
    expect(tester.widget<LumaTile>(tileFinder).iconAccent, isFalse);

    // 打开弹层后按 Escape 干净退出。
    await tester.tap(tileFinder);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsOneWidget);
    expect(find.text('连接代理'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('连接代理'), findsNothing);
    expect(find.byKey(const ValueKey('luma-sheet-dialog')), findsNothing);

    // 重新打开导入并启动，验证入口状态与安全提示同步切换。
    await tester.tap(tileFinder);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('luma-sheet-dialog')),
        matching: find.byType(TextField),
      ),
      'vmess://redesign-node',
    );
    // 宽屏弹窗操作按钮为紧凑合身宽度，不拉满整个弹窗。
    final saveButtonFinder = find.widgetWithText(LumaButton, '保存并启动');
    final saveButton = tester.widget<LumaButton>(saveButtonFinder);
    expect(saveButton.expand, isFalse);
    expect(saveButton.size, LumaButtonSize.medium);
    await tester.tap(saveButtonFinder);
    await tester.pumpAndSettle();

    expect(find.text('代理已开 · 家庭节点'), findsOneWidget);
    expect(tester.widget<LumaTile>(tileFinder).iconAccent, isTrue);
    expect(find.textContaining('通过 VMess 通道发送'), findsOneWidget);

    // 关闭代理后，通过底部独立破坏性「删除」按钮经确认弹层删除配置。
    await tester.tap(tileFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(LumaButton, '关闭代理'));
    await tester.pumpAndSettle();
    expect(find.text('已保存的代理'), findsOneWidget);

    final deleteButton = find.widgetWithText(LumaButton, '删除');
    expect(
      tester.widget<LumaButton>(deleteButton).variant,
      LumaButtonVariant.destructive,
    );
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(find.text('删除代理配置？'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('luma-sheet-dialog')).last,
        matching: find.text('删除'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('连接代理'), findsOneWidget);
    expect(proxy.profile, isNull);
  });
}

void _viewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpPage(
  WidgetTester tester,
  AppDependencies dependencies, {
  required Brightness brightness,
}) async {
  await tester.pumpWidget(
    AppScope(
      dependencies: dependencies,
      child: MaterialApp(
        theme: brightness == Brightness.dark
            ? LumaTheme.dark()
            : LumaTheme.light(),
        home: const ConnectionPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _lumaField(String label) => find.byWidgetPredicate(
  (widget) => widget is LumaTextField && widget.label == label,
);

Finder _innerFieldFinder(String label) =>
    find.descendant(of: _lumaField(label), matching: find.byType(TextField));

TextField _innerTextField(WidgetTester tester, String label) =>
    tester.widget<TextField>(_innerFieldFinder(label));

VmessProxyController _createProxyController() {
  final bridge = XrayBridge(rawInvoker: _stubNativeInvoke);
  return VmessProxyController(
    store: _MemoryProxyStore(),
    parser: VmessProfileParser(bridge),
    bridge: bridge,
    route: ProxyRoute(),
    portProbe: (_) async => true,
  );
}

Future<String> _stubNativeInvoke(String requestJson) async {
  final request = jsonDecode(requestJson) as Map<String, Object?>;
  return switch (request['method']) {
    'convertShareLinksToXrayJson' => jsonEncode({
      'success': true,
      'data': {
        'outbounds': [
          {
            'protocol': 'vmess',
            'sendThrough': '家庭节点',
            'settings': {'address': 'private.example'},
          },
        ],
      },
      'error': '',
    }),
    'getFreePorts' => jsonEncode({
      'success': true,
      'data': {
        'ports': [32123],
      },
      'error': '',
    }),
    'getXrayState' => jsonEncode({
      'success': true,
      'data': {'running': true},
      'error': '',
    }),
    _ => jsonEncode({'success': true, 'data': {}, 'error': ''}),
  };
}

final class _MemoryProxyStore implements ProxyProfileStore {
  VmessProxyProfile? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<VmessProxyProfile?> read() async => value;

  @override
  Future<void> write(VmessProxyProfile profile) async => value = profile;
}

final class _StubConnectionService implements ConnectionService {
  _StubConnectionService({this.nextResult = ConnectionResult.unreachable});

  ConnectionResult nextResult;
  final calls = <({String address, LoginCredentials credentials})>[];

  @override
  ServerProfile? connectedProfile;

  @override
  Future<ConnectionResult> login(
    String address,
    LoginCredentials credentials,
  ) async {
    calls.add((address: address, credentials: credentials));
    if (nextResult == ConnectionResult.success) {
      connectedProfile = ServerProfile(
        name: Uri.tryParse(address)?.host ?? 'server',
        address: address,
        token: 'token',
        hostName: Uri.tryParse(address)?.host ?? 'server',
      );
    }
    return nextResult;
  }

  @override
  Future<ConnectionResult> restore(String address, String sessionToken) async =>
      ConnectionResult.unauthorized;

  @override
  Future<void> disconnect() async => connectedProfile = null;
}
