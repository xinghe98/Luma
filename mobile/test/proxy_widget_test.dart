import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_dependencies.dart';
import 'package:luma/app/app_scope.dart';
import 'package:luma/app/controllers/media_controller.dart';
import 'package:luma/app/controllers/session_controller.dart';
import 'package:luma/core/theme.dart';
import 'package:luma/data/mock/mock_media_repository.dart';
import 'package:luma/data/models/server_profile.dart';
import 'package:luma/data/proxy/proxy_profile_store.dart';
import 'package:luma/data/proxy/proxy_route.dart';
import 'package:luma/data/proxy/vmess_proxy_controller.dart';
import 'package:luma/data/proxy/vmess_proxy_profile.dart';
import 'package:luma/data/proxy/xray_bridge.dart';
import 'package:luma/data/services/connection_service.dart';
import 'package:luma/data/storage/connection_form_store.dart';

import 'package:luma/features/connection/connection_controller.dart';
import 'package:luma/features/connection/connection_page.dart';
import 'package:luma/features/connection/widgets/connection_form.dart';
import 'package:luma/features/connection/widgets/vmess_proxy_control.dart';
import 'package:luma/shared/ui/luma_ui.dart';

void main() {
  testWidgets(
    'app bar opens dialog; link field imports without rendering secrets',
    (tester) async {
      final controller = _controller(_WidgetNative());
      await controller.load();
      await _pumpAction(tester, controller);

      expect(find.text('代理'), findsOneWidget);
      await tester.tap(find.text('代理'));
      await tester.pumpAndSettle();

      expect(find.text('连接代理'), findsOneWidget);
      expect(find.byType(LumaTextField), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'vmess://sensitive-uuid');
      await tester.tap(find.widgetWithText(LumaButton, '保存并启动'));
      await tester.pumpAndSettle();

      // 启动成功后弹层关闭，操作钮显示已开。
      expect(find.text('连接代理'), findsNothing);
      expect(find.text('代理已开'), findsOneWidget);
      expect(find.textContaining('sensitive-uuid'), findsNothing);
      await controller.disposeProxy();
    },
  );

  testWidgets('dialog start/stop labels track busy and active phases', (
    tester,
  ) async {
    final native = _WidgetNative();
    final controller = _controller(native);
    await controller.load();
    await controller.importFromClipboard('vmess://fixture');
    await _pumpAction(tester, controller);

    await tester.tap(find.text('代理'));
    await tester.pumpAndSettle();
    expect(find.text('已保存的代理'), findsOneWidget);
    expect(find.text('家庭节点'), findsOneWidget);
    expect(find.textContaining('已保存，可直接启动'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    native.runGate = Completer<void>();
    await tester.tap(find.widgetWithText(LumaButton, '启动代理'));
    await tester.pump();
    expect(find.text('启动中…'), findsOneWidget);

    native.runGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('已保存的代理'), findsNothing);
    expect(find.text('代理已开'), findsOneWidget);

    await tester.tap(find.text('代理已开'));
    await tester.pumpAndSettle();
    expect(find.text('代理运行中'), findsOneWidget);
    expect(find.text('运行中'), findsWidgets);

    native.stopGate = Completer<void>();
    await tester.tap(find.widgetWithText(LumaButton, '关闭代理'));
    await tester.pump();
    expect(find.text('关闭中…'), findsOneWidget);
    native.stopGate!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('已保存，可直接启动'), findsOneWidget);
    expect(find.text('代理'), findsOneWidget);
    await controller.disposeProxy();
  });

  testWidgets('failure remains recoverable and redacts native details', (
    tester,
  ) async {
    final controller = _controller(_WidgetNative(failRun: true));
    await controller.load();
    await controller.importFromClipboard('vmess://fixture');
    await controller.start();
    await _pumpAction(tester, controller);

    await tester.tap(find.text('代理'));
    await tester.pumpAndSettle();

    expect(find.text(VmessProxyController.failureMessage), findsOneWidget);
    expect(find.text('重新启动'), findsOneWidget);
    expect(find.textContaining('native secret'), findsNothing);
    expect(find.textContaining('sensitive'), findsNothing);
    await controller.disposeProxy();
  });

  testWidgets('saved proxy dialog exposes replace without forcing paste', (
    tester,
  ) async {
    final controller = _controller(_WidgetNative());
    await controller.load();
    await controller.importFromClipboard('vmess://fixture');
    await _pumpAction(tester, controller);

    await tester.tap(find.text('代理'));
    await tester.pumpAndSettle();
    expect(find.text('已保存的代理'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('更换节点'));
    await tester.pumpAndSettle();
    expect(find.text('更换代理节点'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('新的 VMess 链接'), findsOneWidget);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.text('已保存的代理'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await controller.disposeProxy();
  });

  testWidgets(
    'saved proxy sheet isolates destructive delete below safe actions',
    (tester) async {
      // 窄屏底部抽屉：主 CTA 置顶全宽；次级安全操作并排在中层；删除单独隔离在底部。
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _controller(_WidgetNative());
      await controller.load();
      await controller.importFromClipboard('vmess://fixture');
      await _pumpAction(tester, controller);

      await tester.tap(find.text('代理'));
      await tester.pumpAndSettle();

      final startFinder = find.widgetWithText(LumaButton, '启动代理');
      final replaceFinder = find.widgetWithText(LumaButton, '更换节点');
      final cancelFinder = find.widgetWithText(LumaButton, '取消');
      final deleteFinder = find.widgetWithText(LumaButton, '删除');
      final start = tester.getCenter(startFinder);
      final replace = tester.getCenter(replaceFinder);
      final cancel = tester.getCenter(cancelFinder);
      final delete = tester.getCenter(deleteFinder);
      final startSize = tester.getSize(startFinder);

      expect(start.dy, lessThan(replace.dy));
      expect((replace.dy - cancel.dy).abs(), lessThan(12));
      expect(delete.dy, greaterThan(replace.dy));
      expect(
        tester.widget<LumaButton>(deleteFinder).variant,
        LumaButtonVariant.destructive,
      );
      expect(startSize.height, greaterThanOrEqualTo(LumaLayout.minTapTarget));
      expect(startSize.width, greaterThan(200));
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('可直接启动'), findsOneWidget);
      await controller.disposeProxy();
    },
  );

  testWidgets(
    'saved proxy wide dialog lays out compact medium buttons with delete on left',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _controller(_WidgetNative());
      await controller.load();
      await controller.importFromClipboard('vmess://fixture');
      await _pumpAction(tester, controller);

      await tester.tap(find.text('代理'));
      await tester.pumpAndSettle();

      final startFinder = find.widgetWithText(LumaButton, '启动代理');
      final replaceFinder = find.widgetWithText(LumaButton, '更换节点');
      final cancelFinder = find.widgetWithText(LumaButton, '取消');
      final deleteFinder = find.widgetWithText(LumaButton, '删除');

      for (final finder in [startFinder, replaceFinder, cancelFinder, deleteFinder]) {
        final button = tester.widget<LumaButton>(finder);
        expect(button.expand, isFalse);
        expect(button.size, LumaButtonSize.medium);
      }
      final deleteCenter = tester.getCenter(deleteFinder);
      final cancelCenter = tester.getCenter(cancelFinder);
      final replaceCenter = tester.getCenter(replaceFinder);
      final startCenter = tester.getCenter(startFinder);
      expect(deleteCenter.dx, lessThan(cancelCenter.dx));
      expect(cancelCenter.dx, lessThan(replaceCenter.dx));
      expect(replaceCenter.dx, lessThan(startCenter.dx));
      expect(
        tester.widget<LumaButton>(deleteFinder).variant,
        LumaButtonVariant.destructive,
      );
      expect(tester.takeException(), isNull);
      await controller.disposeProxy();
    },
  );

  testWidgets(
    'replace flow submits new link instead of restarting old profile',
    (tester) async {
      final store = _MemoryProxyProfileStore();
      final native = _WidgetNative();
      final bridge = XrayBridge(rawInvoker: native.invoke);
      final controller = VmessProxyController(
        store: store,
        parser: VmessProfileParser(bridge),
        bridge: bridge,
        route: ProxyRoute(),
        portProbe: (_) async => true,
      );
      await controller.load();
      await controller.importFromClipboard('vmess://old-node');
      final oldId = controller.profile!.id;
      await _pumpAction(tester, controller);

      await tester.tap(find.text('代理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('更换节点'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'vmess://new-node');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('代理已开'), findsOneWidget);
      expect(controller.profile?.id, isNot(oldId));
      expect(store.value?.shareLink, 'vmess://new-node');
      expect(find.textContaining('new-node'), findsNothing);
      await controller.disposeProxy();
    },
  );

  testWidgets('stop failure status is not labeled as start failure', (
    tester,
  ) async {
    final native = _WidgetNative(failStop: true);
    final controller = _controller(native);
    await controller.load();
    await controller.importFromClipboard('vmess://fixture');
    await controller.start();
    await controller.stop();
    await _pumpAction(tester, controller);

    await tester.tap(find.text('代理'));
    await tester.pumpAndSettle();

    expect(find.text(VmessProxyController.stopFailureMessage), findsOneWidget);
    expect(find.text('关闭失败 · 可重试'), findsOneWidget);
    expect(find.text('重试关闭'), findsOneWidget);
    expect(find.text('启动失败 · 可重试'), findsNothing);
    await controller.disposeProxy();
  });

  testWidgets('connection page restores saved host port username', (
    tester,
  ) async {
    final formStore = _MemoryConnectionFormStore(
      const SavedConnectionForm(
        host: '192.168.1.20',
        port: '8096',
        username: 'alice',
      ),
    );
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: _UnavailableConnectionService(),
      connectionFormStore: formStore,
    );
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: AppScope(
          dependencies: dependencies,
          child: const ConnectionPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, '192.168.1.20'), findsOneWidget);
    expect(find.widgetWithText(TextField, '8096'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'alice'), findsOneWidget);
  });

  testWidgets('successful login remembers connection form fields', (
    tester,
  ) async {
    final formStore = _MemoryConnectionFormStore();
    final service = _RememberingConnectionService();
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: service,
      connectionFormStore: formStore,
    );
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: AppScope(
          dependencies: dependencies,
          child: const ConnectionPage(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), '10.0.0.8');
    await tester.enterText(find.byType(TextField).at(1), '8080');
    await tester.enterText(find.byType(TextField).at(2), 'bob');
    await tester.enterText(find.byType(TextField).at(3), 'secret');
    await tester.ensureVisible(find.widgetWithText(LumaButton, '立即连接'));
    await tester.tap(find.widgetWithText(LumaButton, '立即连接'));
    // connect 含 500ms 成功停留；mock 媒体库还有 650ms 加载。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 700));

    expect(formStore.value?.host, '10.0.0.8');
    expect(formStore.value?.port, '8080');
    expect(formStore.value?.username, 'bob');
  });

  testWidgets('connection form switches direct and VMess security copy', (
    tester,
  ) async {
    final connection = ConnectionController(
      connectionService: _UnavailableConnectionService(),
      sessionController: SessionController(),
      mediaController: MediaController(MockMediaRepository()),
      successDelay: Duration.zero,
    );
    final textControllers = List.generate(4, (_) => TextEditingController());
    addTearDown(() {
      connection.dispose();
      for (final controller in textControllers) {
        controller.dispose();
      }
    });

    await tester.pumpWidget(
      _formApp(connection, textControllers, proxied: false),
    );
    final directCopy = find.textContaining('可信局域网内传输');
    expect(directCopy, findsOneWidget);
    expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
    final directContext = tester.element(directCopy);
    expect(
      tester.widget<Text>(directCopy).style?.color,
      isNot(Theme.of(directContext).colorScheme.error),
    );
    expect(
      tester.widget<Text>(directCopy).style?.color,
      directContext.lumaSurfaces.muted,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).autofocus,
      isFalse,
    );

    await tester.pumpWidget(
      _formApp(connection, textControllers, proxied: true),
    );
    expect(find.textContaining('通过 VMess 通道发送'), findsOneWidget);
    expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
  });

  testWidgets('connection page disables proxy tile while login is pending', (
    tester,
  ) async {
    final service = _PendingConnectionService();
    final proxy = _controller(_WidgetNative());
    await proxy.load();
    final dependencies = AppDependencies(
      mediaRepository: MockMediaRepository(),
      connectionService: service,
      proxyController: proxy,
    );
    addTearDown(dependencies.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.light(),
        home: AppScope(
          dependencies: dependencies,
          child: const ConnectionPage(),
        ),
      ),
    );
    expect(find.byType(AppBar), findsNothing);
    final proxyTile = find.widgetWithText(LumaTile, '网络与代理');
    expect(proxyTile, findsOneWidget);
    expect(find.text('未启用'), findsOneWidget);
    expect(tester.widget<LumaTile>(proxyTile).enabled, isTrue);
    expect(tester.widget<LumaTile>(proxyTile).onTap, isNotNull);

    await tester.enterText(find.byType(TextField).first, 'private.example');
    await tester.ensureVisible(find.widgetWithText(LumaButton, '立即连接'));
    await tester.tap(find.widgetWithText(LumaButton, '立即连接'));
    await tester.pump();
    expect(tester.widget<LumaTile>(proxyTile).enabled, isFalse);
    expect(tester.widget<LumaTile>(proxyTile).onTap, isNull);

    service.loginCompleter.complete(ConnectionResult.unreachable);
    await tester.pumpAndSettle();
    expect(tester.widget<LumaTile>(proxyTile).enabled, isTrue);
    expect(tester.widget<LumaTile>(proxyTile).onTap, isNotNull);
  });

  for (final (label, size, theme, expectBottomSheet) in [
    ('手机浅色', const Size(390, 844), LumaTheme.light(), true),
    ('宽屏深色', const Size(1280, 800), LumaTheme.dark(), false),
  ]) {
    testWidgets('$label 连接页代理入口行可打开自适应弹层并同步激活状态', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final proxy = _controller(_WidgetNative());
      await proxy.load();
      await proxy.importFromClipboard('vmess://fixture');
      final dependencies = AppDependencies(
        mediaRepository: MockMediaRepository(),
        connectionService: _UnavailableConnectionService(),
        proxyController: proxy,
      );
      addTearDown(dependencies.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: AppScope(
            dependencies: dependencies,
            child: const ConnectionPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tileFinder = find.widgetWithText(LumaTile, '网络与代理');
      expect(tileFinder, findsOneWidget);
      expect(find.text('未启用'), findsOneWidget);
      await tester.ensureVisible(tileFinder);
      await tester.tap(tileFinder);
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          ValueKey(
            expectBottomSheet ? 'luma-sheet-bottom' : 'luma-sheet-dialog',
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(LumaButton, '启动代理'));
      await tester.pumpAndSettle();

      expect(find.text('代理已开 · 家庭节点'), findsOneWidget);
      expect(tester.widget<LumaTile>(tileFinder).iconAccent, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _pumpAction(WidgetTester tester, VmessProxyController controller) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          actions: [
            VmessProxyAppBarAction(
              controller: controller,
              enabled: true,
              onStart: () async {
                await controller.start();
                return controller.isActive;
              },
              onStop: controller.stop,
              onImport: controller.importFromClipboard,
              onDelete: controller.deleteProfile,
            ),
          ],
        ),
        body: const SizedBox.shrink(),
      ),
    ),
  );
}

Widget _formApp(
  ConnectionController connection,
  List<TextEditingController> controllers, {
  required bool proxied,
}) {
  return MaterialApp(
    home: Scaffold(
      body: ConnectionForm(
        controller: connection,
        hostController: controllers[0],
        portController: controllers[1],
        usernameController: controllers[2],
        passwordController: controllers[3],
        proxied: proxied,
        enabled: true,
        onConnect: () {},
      ),
    ),
  );
}

VmessProxyController _controller(_WidgetNative native) {
  final bridge = XrayBridge(rawInvoker: native.invoke);
  return VmessProxyController(
    store: _MemoryProxyProfileStore(),
    parser: VmessProfileParser(bridge),
    bridge: bridge,
    route: ProxyRoute(),
    portProbe: (_) async => true,
  );
}

final class _WidgetNative {
  _WidgetNative({this.failRun = false, this.failStop = false});

  final bool failRun;
  final bool failStop;
  Completer<void>? runGate;
  Completer<void>? stopGate;

  Future<String> invoke(String requestJson) async {
    final request = jsonDecode(requestJson) as Map<String, Object?>;
    final method = request['method'];
    if (method == 'convertShareLinksToXrayJson') {
      return jsonEncode({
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
      });
    }
    if (method == 'getFreePorts') {
      return jsonEncode({
        'success': true,
        'data': {
          'ports': [32123],
        },
        'error': '',
      });
    }
    if (method == 'getXrayState') {
      return jsonEncode({
        'success': true,
        'data': {'running': true},
        'error': '',
      });
    }
    if (method == 'runXrayFromJson') {
      if (runGate != null) await runGate!.future;
      if (failRun) {
        return jsonEncode({
          'success': false,
          'data': null,
          'error': 'native secret',
        });
      }
      return jsonEncode({'success': true, 'data': {}, 'error': ''});
    }
    if (method == 'stopXray') {
      if (stopGate != null) await stopGate!.future;
      if (failStop) {
        return jsonEncode({
          'success': false,
          'data': null,
          'error': 'native stop secret',
        });
      }
      return jsonEncode({'success': true, 'data': {}, 'error': ''});
    }
    return jsonEncode({'success': true, 'data': {}, 'error': ''});
  }
}

final class _MemoryProxyProfileStore implements ProxyProfileStore {
  VmessProxyProfile? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<VmessProxyProfile?> read() async => value;

  @override
  Future<void> write(VmessProxyProfile profile) async => value = profile;
}

final class _UnavailableConnectionService implements ConnectionService {
  @override
  ServerProfile? get connectedProfile => null;

  @override
  Future<ConnectionResult> login(
    String address,
    LoginCredentials credentials,
  ) async => ConnectionResult.unreachable;

  @override
  Future<ConnectionResult> restore(String address, String sessionToken) async =>
      ConnectionResult.unauthorized;

  @override
  Future<void> disconnect() async {}
}

final class _PendingConnectionService implements ConnectionService {
  final Completer<ConnectionResult> loginCompleter =
      Completer<ConnectionResult>();

  @override
  ServerProfile? get connectedProfile => null;

  @override
  Future<ConnectionResult> login(
    String address,
    LoginCredentials credentials,
  ) async => loginCompleter.future;

  @override
  Future<ConnectionResult> restore(String address, String sessionToken) async =>
      ConnectionResult.unauthorized;

  @override
  Future<void> disconnect() async {}
}

final class _MemoryConnectionFormStore implements ConnectionFormStore {
  _MemoryConnectionFormStore([this.value]);

  SavedConnectionForm? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<SavedConnectionForm?> read() async => value;

  @override
  Future<void> write(SavedConnectionForm form) async => value = form;
}

final class _RememberingConnectionService implements ConnectionService {
  @override
  ServerProfile? connectedProfile;

  @override
  Future<ConnectionResult> login(
    String address,
    LoginCredentials credentials,
  ) async {
    connectedProfile = ServerProfile(
      name: 'remembered',
      address: address.trim(),
      token: 'token',
      hostName: Uri.tryParse(address)?.host ?? 'host',
    );
    return ConnectionResult.success;
  }

  @override
  Future<ConnectionResult> restore(String address, String sessionToken) async =>
      ConnectionResult.unauthorized;

  @override
  Future<void> disconnect() async => connectedProfile = null;
}
