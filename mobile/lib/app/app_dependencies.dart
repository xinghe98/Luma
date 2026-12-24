import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/api/api_client.dart';
import '../data/api/api_session.dart';
import '../data/api/api_session_interceptor.dart';
import '../data/repositories/access_repository.dart';
import '../data/repositories/api_access_repository.dart';
import '../data/repositories/api_media_repository.dart';
import '../data/repositories/api_catalog_repository.dart';
import '../data/repositories/api_scan_repository.dart';
import '../data/repositories/api_image_upload_repository.dart';
import '../data/repositories/api_source_repository.dart';
import '../data/repositories/media_repository.dart';
import '../data/repositories/catalog_repository.dart';
import '../data/repositories/image_upload_repository.dart';
import '../data/repositories/source_repository.dart';
import '../data/proxy/loopback_media_relay.dart';
import '../data/proxy/proxy_profile_store.dart';
import '../data/proxy/proxy_route.dart';
import '../data/proxy/vmess_proxy_controller.dart';
import '../data/proxy/vmess_proxy_profile.dart';
import '../data/proxy/xray_bridge.dart';
import '../data/services/api_connection_service.dart';
import '../data/services/connection_service.dart';
import '../data/storage/credential_store.dart';
import '../data/storage/secure_credential_store.dart';
import '../data/storage/secure_server_alias_store.dart';
import '../data/storage/server_alias_store.dart';
import '../data/storage/secure_upload_target_store.dart';
import '../data/storage/theme_preference_store.dart';
import '../data/storage/connection_form_store.dart';
import '../data/storage/desktop_preference_store.dart';
import '../data/storage/secure_connection_form_store.dart';
import '../data/storage/secure_desktop_preference_store.dart';
import '../data/storage/secure_theme_preference_store.dart';
import '../data/storage/upload_target_store.dart';
import '../data/update/app_update_models.dart';
import '../data/update/lan_update_config.dart';
import '../data/update/lan_update_installer.dart';
import '../features/search/search_request.dart';
import '../features/connection/connection_controller.dart';
import '../features/catalog/catalog_store.dart';
import '../features/player/player_session_controller.dart';
import '../features/shell/media_branch_prewarmer.dart';
import '../features/update/update_controller.dart';
import '../features/uploads/image_upload_controller.dart';
import '../features/uploads/local_image_picker.dart';
import 'app_device_profile.dart';
import 'controllers/media_controller.dart';
import 'controllers/session_controller.dart';
import 'controllers/settings_controller.dart';
import 'desktop_shell_bridge.dart';

class AppDependencies {
  AppDependencies({
    required MediaRepository mediaRepository,
    required ConnectionService connectionService,
    this.deviceProfile = AppDeviceProfile.standard,
    ApiSession? apiSession,
    SettingsController? settingsController,
    ThemePreferenceStore? themeStore,
    DesktopPreferenceStore? desktopStore,
    DesktopShellBridge? desktopShell,
    Dio? dio,
    CredentialStore? credentialStore,
    ConnectionFormStore? connectionFormStore,
    ServerAliasStore? aliasStore,
    CatalogRepository? catalogRepository,
    SourceRepository? sourceRepository,
    AccessRepository? accessRepository,
    ImageUploadRepository? imageUploadRepository,
    UploadTargetStore? uploadTargetStore,
    LocalImagePicker? localImagePicker,
    VmessProxyController? proxyController,
    this.proxyRoute,
    ProxyHttpOverrides? proxyOverrides,
    this.mediaRelay,
    MediaRequestRouter? mediaRequestRouter,
    UpdateController? updateController,
  }) : desktopShell = desktopShell ?? const NoOpDesktopShellBridge(),
       media = MediaController(mediaRepository),
       session = SessionController(),
       settings =
           settingsController ??
           SettingsController(
             themeStore: themeStore,
             desktopStore: desktopStore,
             supportsDesktopShell:
                 !deviceProfile.isTelevision &&
                 (desktopShell?.isSupported ?? false),
             initialThemeMode: deviceProfile.isTelevision
                 ? ThemeMode.dark
                 : ThemeMode.system,
           ),
       apiSession = apiSession ?? ApiSession(),
       catalog = CatalogStore(
         catalogRepository ?? const EmptyCatalogRepository(),
       ),
       access = accessRepository ?? const UnavailableAccessRepository(),
       sources = sourceRepository,
       proxy = proxyController,
       update =
           updateController ??
           UpdateController(
             updater: const NoOpAppUpdatePort(),
             installer: const NoOpAppUpdateInstaller(),
           ),
       _imageUploadRepository = imageUploadRepository,
       _uploadTargetStore = uploadTargetStore,
       _localImagePicker = localImagePicker,
       _proxyOverrides = proxyOverrides,
       _mediaRequestRouter =
           mediaRequestRouter ?? mediaRelay ?? const DirectMediaRequestRouter(),
       _connectionService = connectionService,
       _credentialStore = credentialStore,
       _connectionFormStore = connectionFormStore,
       _aliasStore = aliasStore,
       _dio = dio {
    mediaBranchPrewarmer = MediaBranchPrewarmer(
      media: media,
      catalog: catalog,
      session: this.apiSession,
    );
    playerSession = PlayerSessionController(
      media: media,
      apiSession: this.apiSession,
      onCatalogInvalidated: catalog.invalidate,
      mediaRequestRouter: _mediaRequestRouter,
      preferDirectHardwareDecoding: deviceProfile.isTelevision,
      desktopShell: this.desktopShell,
    );
    connection = ConnectionController(
      connectionService: connectionService,
      sessionController: session,
      mediaController: media,
      isProxyActive: () => proxy?.isActive ?? false,
      onConnected: () async {
        // TV 不展示管理界面，连接后不再恢复扫描轮询；观看数据加载照旧。
        if (deviceProfile.isTelevision) return;
        final server = session.server;
        if (server != null && server.can('scans.manage')) {
          await settings.restoreScan(
            onComplete: () {
              catalog.invalidateAll();
              unawaited(media.refresh());
            },
          );
        }
      },
    );
  }

  /// 按当前运行平台与设备形态装配生产依赖；不支持内置代理的平台将跳过代理控制器装配。
  static AppDependencies create({
    AppDeviceProfile deviceProfile = AppDeviceProfile.standard,
  }) {
    const apiPrefix = String.fromEnvironment(
      'LUMA_API_PREFIX',
      defaultValue: ApiClient.defaultApiPrefix,
    );
    const secureStorage = FlutterSecureStorage();
    final proxyRoute = ProxyRoute();
    final proxyOverrides = ProxyHttpOverrides(proxyRoute)..install();
    final proxySupported = XrayBridge.isCurrentPlatformSupported;
    VmessProxyController? proxyController;
    if (proxySupported) {
      final xrayBridge = XrayBridge();
      proxyController = VmessProxyController(
        store: SecureProxyProfileStore(secureStorage),
        parser: VmessProfileParser(xrayBridge),
        bridge: xrayBridge,
        route: proxyRoute,
      );
    }
    final apiSession = ApiSession();
    final mediaRelay = LoopbackMediaRelay(
      createHttpClient: () => proxyOverrides.newClient(),
      authorizationHeadersFor: apiSession.authorizationHeadersFor,
    );
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 10),
      ),
    )..interceptors.add(ApiSessionInterceptor(apiSession));
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => proxyOverrides.newClient(),
    );
    final client = ApiClient(dio, apiPrefix: apiPrefix);
    final credentials = SecureCredentialStore(secureStorage);
    final connectionForms = SecureConnectionFormStore(secureStorage);
    final aliases = SecureServerAliasStore(secureStorage);
    final sources = ApiSourceRepository(client);
    final connectionService = ApiConnectionService(
      client: client,
      apiSession: apiSession,
      credentialStore: credentials,
      aliasStore: aliases,
      sourceRepository: sources,
      activeProxyProfileId: () => proxyController?.activeProfileId,
    );
    const updateInstaller = PlatformAppUpdateInstaller();
    final desktopShell = deviceProfile.isTelevision
        ? const NoOpDesktopShellBridge()
        : MethodChannelDesktopShellBridge();
    final updateController = UpdateController(
      updater: createLanUpdater(
        deviceProfile: deviceProfile,
        installer: updateInstaller,
        httpClientFactory: () => proxyOverrides.newClient(),
      ),
      installer: updateInstaller,
    );
    return AppDependencies(
      mediaRepository: ApiMediaRepository(client, sources),
      connectionService: connectionService,
      deviceProfile: deviceProfile,
      apiSession: apiSession,
      desktopShell: desktopShell,
      settingsController: SettingsController(
        scanRepository: ApiScanRepository(client, sources),
        sourceRepository: sources,
        themeStore: SecureThemePreferenceStore(secureStorage),
        desktopStore: SecureDesktopPreferenceStore(secureStorage),
        supportsDesktopShell:
            !deviceProfile.isTelevision && desktopShell.isSupported,
        initialThemeMode: deviceProfile.isTelevision
            ? ThemeMode.dark
            : ThemeMode.system,
      ),
      dio: dio,
      credentialStore: credentials,
      connectionFormStore: connectionForms,
      aliasStore: aliases,
      catalogRepository: ApiCatalogRepository(client),
      sourceRepository: sources,
      accessRepository: ApiAccessRepository(client),
      imageUploadRepository: ApiImageUploadRepository(client),
      uploadTargetStore: SecureUploadTargetStore(secureStorage),
      localImagePicker: const NativeLocalImagePicker(),
      proxyController: proxyController,
      proxyRoute: proxyRoute,
      proxyOverrides: proxyOverrides,
      mediaRelay: mediaRelay,
      updateController: updateController,
    );
  }

  /// 生产入口在构建依赖前解析设备形态，保证首帧就按正确呈现装配。
  static Future<AppDependencies> production() async {
    final deviceProfile = await resolveAppDeviceProfile();
    final dependencies = create(deviceProfile: deviceProfile);
    await dependencies.initialize();
    await dependencies.restoreSession();
    return dependencies;
  }

  final MediaController media;
  final SessionController session;
  final SettingsController settings;

  /// 启动时解析一次的设备形态；呈现与输入分支只读取，不再各自探测平台。
  final AppDeviceProfile deviceProfile;

  /// Windows 桌面托盘、关闭拦截与原生独立小窗桥接；非桌面端与默认测试为空操作实现。
  final DesktopShellBridge desktopShell;
  final ApiSession apiSession;
  late final PlayerSessionController playerSession;
  final CatalogStore catalog;
  late final MediaBranchPrewarmer mediaBranchPrewarmer;
  final AccessRepository access;
  final SourceRepository? sources;
  final ImageUploadRepository? _imageUploadRepository;
  final UploadTargetStore? _uploadTargetStore;
  final LocalImagePicker? _localImagePicker;
  final ConnectionService _connectionService;
  final CredentialStore? _credentialStore;
  final ConnectionFormStore? _connectionFormStore;
  final ServerAliasStore? _aliasStore;
  final Dio? _dio;
  final VmessProxyController? proxy;
  final ProxyRoute? proxyRoute;
  final ProxyHttpOverrides? _proxyOverrides;
  final LoopbackMediaRelay? mediaRelay;
  final MediaRequestRouter _mediaRequestRouter;
  late final ConnectionController connection;

  /// 内网 OTA 更新控制器；未配置更新源时为禁用态空操作。
  final UpdateController update;

  /// 恢复旧会话期间禁止新的连接尝试，避免两个请求改写同一 ApiSession。
  final ValueNotifier<bool> restoring = ValueNotifier(false);

  /// 跨页面发起搜索的一次性请求；搜索页消费后置回 null。
  final ValueNotifier<SearchRequest?> searchRequest = ValueNotifier(null);
  int _restoreOperation = 0;
  bool _disposed = false;
  StoredCredentials? _pendingProxyRestore;

  /// 依赖容器是否已释放；主要供宿主生命周期与测试断言使用。
  bool get isDisposed => _disposed;

  bool get canConfigureProxy =>
      !_disposed &&
      session.server == null &&
      !connection.isLoading &&
      !restoring.value;

  /// 读取上次成功连接的 IP / 端口 / 用户名；失败时返回 null，不阻塞连接页。
  Future<SavedConnectionForm?> loadSavedConnectionForm() async {
    if (_disposed) return null;
    final store = _connectionFormStore;
    if (store == null) return null;
    try {
      return await store.read();
    } on Object {
      return null;
    }
  }

  /// 登录成功后记忆表单字段；密码永不写入。写入失败静默忽略。
  Future<void> rememberConnectionForm(SavedConnectionForm form) async {
    if (_disposed) return;
    final store = _connectionFormStore;
    if (store == null) return;
    try {
      await store.write(form);
    } on Object {
      // 表单记忆失败不影响已建立的会话。
    }
  }

  Future<void> initialize() async {
    if (_disposed) return;
    await mediaRelay?.start();
    if (_disposed) return;
    await proxy?.load();
  }

  /// 尝试恢复保存的会话；读取或连接失败时返回 false，销毁后不再发布状态。
  Future<bool> restoreSession() async {
    if (_disposed) return false;
    final store = _credentialStore;
    if (store == null) return false;
    final operation = ++_restoreOperation;
    if (!_disposed) restoring.value = true;
    try {
      final saved = await store.read();
      if (_disposed ||
          operation != _restoreOperation ||
          saved == null ||
          saved.sessionToken == null) {
        return false;
      }
      if (saved.proxyProfileId != null) {
        final controller = proxy;
        if (controller == null ||
            controller.activeProfileId != saved.proxyProfileId) {
          _pendingProxyRestore = saved;
          return false;
        }
      }
      _pendingProxyRestore = null;
      final restored = await connection.restore(
        saved.origin,
        saved.sessionToken!,
      );
      return !_disposed && operation == _restoreOperation && restored;
    } on Object {
      return false;
    } finally {
      if (!_disposed && operation == _restoreOperation) restoring.value = false;
    }
  }

  Future<bool> startProxy() async {
    if (!canConfigureProxy) return false;
    final controller = proxy;
    if (controller == null) return false;
    await controller.start();
    if (_disposed || !controller.isActive) return false;
    final pending = _pendingProxyRestore;
    if (pending == null ||
        pending.proxyProfileId != controller.activeProfileId ||
        pending.sessionToken == null) {
      return true;
    }
    restoring.value = true;
    try {
      final restored = await connection.restore(
        pending.origin,
        pending.sessionToken!,
      );
      if (!_disposed && restored) _pendingProxyRestore = null;
      return !_disposed && restored;
    } finally {
      if (!_disposed) restoring.value = false;
    }
  }

  Future<void> stopProxy() async {
    if (!canConfigureProxy) return;
    await proxy?.stop();
  }

  Future<void> importProxyProfile(String clipboardText) async {
    if (!canConfigureProxy) return;
    final controller = proxy;
    if (controller == null) return;
    final previousId = controller.profile?.id;
    await controller.importFromClipboard(clipboardText);
    if (controller.profile?.id != previousId) _pendingProxyRestore = null;
  }

  Future<void> deleteProxyProfile() async {
    if (!canConfigureProxy) return;
    await proxy?.deleteProfile();
    _pendingProxyRestore = null;
  }

  /// 结束当前服务器会话并清空所有会话级缓存；销毁期间会安全停止。
  Future<void> disconnect() async {
    if (_disposed) return;
    _restoreOperation++;
    restoring.value = false;
    await playerSession.close(invalidateCatalog: false);
    if (_disposed) return;

    Object? disconnectError;
    StackTrace? disconnectStack;
    try {
      await _connectionService.disconnect();
    } on Object catch (error, stackTrace) {
      disconnectError = error;
      disconnectStack = stackTrace;
    } finally {
      if (!_disposed) {
        session.disconnect();
        mediaRelay?.revokeAll();
        mediaBranchPrewarmer.reset();
        media.clear();
        catalog.clear();
        final imageCache = PaintingBinding.instance.imageCache;
        imageCache.clear();
        imageCache.clearLiveImages();
        if (sources case SessionResettableSourceRepository resettable) {
          resettable.clearSessionCache();
        }
        settings.resetConnection();
        connection.reset();
      }
    }
    if (disconnectError != null) {
      Error.throwWithStackTrace(disconnectError, disconnectStack!);
    }
  }

  /// 保存当前服务器的本地别名；容器销毁后忽略尚未完成的写入结果。
  Future<void> updateServerAlias(String value) async {
    if (_disposed) return;
    final server = session.server;
    final store = _aliasStore;
    if (server == null || store == null) return;
    final alias = value.trim();
    if (alias.isEmpty) {
      await store.clear(server.address);
      if (_disposed) return;
      session.rename(server.hostName);
    } else {
      await store.write(server.address, alias);
      if (_disposed) return;
      session.rename(alias);
    }
  }

  /// 为当前登录身份构建上传会话控制器。
  /// 依赖缺失、未登录或服务端未报告 user.id 时返回 null；
  /// 记忆 key 严格绑定 `服务器地址|userId`，拒绝匿名共享身份。
  ImageUploadController? createImageUploadController() {
    if (_disposed) return null;
    final server = session.server;
    final uploads = _imageUploadRepository;
    final targets = _uploadTargetStore;
    final picker = _localImagePicker;
    final sourceRepository = sources;
    final userId = server?.userId;
    if (server == null ||
        userId == null ||
        userId.isEmpty ||
        uploads == null ||
        targets == null ||
        picker == null ||
        sourceRepository == null) {
      return null;
    }
    return ImageUploadController(
      sources: sourceRepository,
      uploads: uploads,
      picker: picker,
      targets: targets,
      identityKey: '${server.address}|$userId',
      apiEpochProvider: () => apiSession.epoch,
    );
  }

  /// 释放应用级控制器、共享 store 与生产环境网络客户端。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _restoreOperation++;
    _proxyOverrides?.restore();
    proxyRoute?.deactivate();
    mediaRelay?.revokeAll();
    unawaited(mediaRelay?.close());
    final proxyController = proxy;
    if (proxyController != null) unawaited(proxyController.disposeProxy());
    playerSession.dispose();
    desktopShell.dispose();
    connection.dispose();
    mediaBranchPrewarmer.dispose();
    media.dispose();
    session.dispose();
    settings.dispose();
    update.dispose();
    catalog.dispose();
    restoring.dispose();
    searchRequest.dispose();
    _dio?.close(force: true);
  }
}
