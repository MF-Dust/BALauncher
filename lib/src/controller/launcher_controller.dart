import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:window_manager/window_manager.dart';

import '../models/launcher_models.dart';
import '../services/download_service.dart';
import '../services/game_service.dart';
import '../services/launcher_api.dart';
import '../services/log_service.dart';
import '../services/proton_service.dart';
import '../services/proxy_service.dart';
import '../services/settings_store.dart';
import '../services/update_service.dart';
import '../utils/version_utils.dart';

class LauncherController extends ChangeNotifier {
  LauncherController({
    required SettingsStore settings,
    required ProxyService proxyService,
    required LauncherApi api,
    required GameService gameService,
    required DownloadService downloadService,
    required ProtonService protonService,
    required UpdateService updateService,
    LogService? logger,
  }) : _settings = settings,
       _proxyService = proxyService,
       _api = api,
       _gameService = gameService,
       _downloadService = downloadService,
       _protonService = protonService,
       _updateService = updateService,
       _logger = logger;

  final SettingsStore _settings;
  final ProxyService _proxyService;
  final LauncherApi _api;
  final GameService _gameService;
  final DownloadService _downloadService;
  final ProtonService _protonService;
  final UpdateService _updateService;
  final LogService? _logger;

  LauncherView view = LauncherView.menu;
  DownloadTask task = const DownloadTask();
  DownloadProgress downloadProgress = const DownloadProgress();
  InstallProgress installProgress = const InstallProgress();
  LauncherDialogRequest? dialogRequest;
  LauncherUpdateInfo launcherUpdate = const LauncherUpdateInfo();
  ProtonTask protonTask = const ProtonTask();
  LauncherErrorKind lastError = LauncherErrorKind.none;
  ProxyMode proxyMode = ProxyMode.direct;
  CdnSource cdnSource = CdnSource.localized;
  bool reduceEffects = false;
  ProtonProvider protonProvider = ProtonProvider.dwproton;
  String clientVersion = '';
  String gameVersion = '';
  String latestGameVersion = '';
  String latestGameFilePath = '';
  String gameSize = '--';
  String gamePath = '';
  String freeSpace = '--';
  String backgroundImage = '';
  String statusMessage = '';
  bool initializing = true;
  bool updateConfigured = false;
  bool uninstalling = false;
  bool aboutEnabled = false;
  String aboutCopyright = '';
  String aboutPrivacy = '';
  String aboutProtocol = '';
  List<BannerItem> banners = const [];
  List<NewsCategory> newsCategories = const [];
  List<SocialLink> socialLinks = const [];
  SupportContact supportContact = const SupportContact();
  List<ProtonRelease> protonReleases = const [];
  List<ProtonInstall> protonInstalls = const [];
  bool bannerLoop = false;
  Duration bannerInterval = const Duration(seconds: 5);
  String selectedNewsCategory = '';
  String selectedProtonId = '';
  String protonLocalPath = '';
  String protonPrefixPath = '';
  bool umuAvailable = false;
  String umuPath = 'umu-run';
  var _dialogId = 0;
  var _lastDownloadRepair = false;
  var _downloadPauseRequested = false;

  bool get hasGame => gameVersion.isNotEmpty;
  bool get gameUpdateAvailable =>
      hasGame &&
      latestGameVersion.isNotEmpty &&
      versionCompare(gameVersion, latestGameVersion) < 0;
  bool get protonSupported => _protonService.supported;
  bool get busy =>
      initializing ||
      task.active ||
      protonTask.active ||
      view == LauncherView.progress;

  Future<void> initialize() async {
    initializing = true;
    notifyListeners();
    proxyMode = _settings.proxyMode;
    cdnSource = _settings.cdnSource;
    reduceEffects = _settings.reduceEffects;
    _api.setCdnSource(cdnSource);
    await _proxyService.setMode(proxyMode);
    await _gameService.recoverGamesFolder();
    final info = await PackageInfo.fromPlatform();
    clientVersion = info.version;
    gamePath = _settings.downloadPath;
    if (gamePath.isEmpty) {
      gamePath = _gameService.defaultDownloadPath();
    }
    updateConfigured = _updateService.configured;
    final savedTask = _settings.downloadTask;
    task = savedTask ?? const DownloadTask();

    await Future.wait([
      refreshFreeSpace(),
      _loadProtonState(),
      _loadClientInfo(),
      _loadGameInfoAndState(),
      _loadLauncherContent(),
    ]);

    initializing = false;
    notifyListeners();

    if (savedTask != null &&
        savedTask.version.isNotEmpty &&
        savedTask.basis.isNotEmpty &&
        savedTask.path.isNotEmpty &&
        savedTask.state != DownloadState.paused &&
        _sameTaskAsLatest(savedTask)) {
      gamePath = savedTask.path;
      task = const DownloadTask();
      unawaited(startDownload(repair: savedTask.repair));
    } else if (savedTask != null && !_sameTaskAsLatest(savedTask)) {
      await _settings.clearDownloadTask();
      task = const DownloadTask();
    }
    notifyListeners();
  }

  Future<void> _loadProtonState() async {
    protonLocalPath = _settings.protonLocalPath;
    selectedProtonId = _settings.protonSelectedId;
    if (!protonSupported) return;
    protonPrefixPath = _settings.protonPrefixPath;
    if (protonPrefixPath.isEmpty) {
      protonPrefixPath = await _protonService.defaultPrefixPath();
    }
    protonInstalls = await _protonService.installedProtons();
    final umu = await _protonService.detectUmu();
    umuAvailable = umu.available;
    umuPath = umu.path;
    final selectedExists = _protonInstallForId(selectedProtonId) != null;
    if (!selectedExists && protonInstalls.isNotEmpty) {
      selectedProtonId = protonInstalls.first.id;
      await _settings.setProtonSelectedId(selectedProtonId);
    }
  }

  Future<void> _loadLauncherContent() async {
    try {
      final content = parseLauncherContent(await _api.requestBannerAndNews());
      banners = content.banners;
      newsCategories = content.newsCategories;
      bannerLoop = content.bannerLoop;
      bannerInterval = content.bannerInterval;
      selectedNewsCategory = newsCategories.isEmpty
          ? ''
          : newsCategories.first.label;
    } catch (error, stackTrace) {
      await _logger?.error('launcher content', error, stackTrace);
      banners = const [];
      newsCategories = const [];
      selectedNewsCategory = '';
    }
    try {
      final media = parseMediaInfo(await _api.requestMedia());
      socialLinks = media.links;
      supportContact = media.support;
    } catch (error, stackTrace) {
      await _logger?.error('media content', error, stackTrace);
      socialLinks = const [];
      supportContact = const SupportContact();
    }
  }

  Future<void> _loadClientInfo() async {
    try {
      final info = await _api.requestClientInfo();
      aboutEnabled = info.configOpen;
      aboutCopyright = info.copyright;
      aboutPrivacy = info.privacyPolicy;
      aboutProtocol = info.userAgreement;
      if (info.backgroundImageUrl.isNotEmpty) {
        final cached = _settings.getCachedImage(info.backgroundImageCrc);
        if (cached != null && cached.isNotEmpty) {
          backgroundImage = cached;
        } else {
          final base64 = await _api.requestImageBase64(info.backgroundImageUrl);
          if (base64.isNotEmpty) {
            backgroundImage = base64;
            if (info.backgroundImageCrc.isNotEmpty) {
              await _settings.setCachedImage(info.backgroundImageCrc, base64);
            }
          }
        }
      }
      if (info.notice.shouldShow) {
        _queueDialog(
          title: '公告',
          content: info.notice.content,
          style: LauncherDialogStyle.notice,
          confirmText: info.notice.exitLauncherOpen ? '我已知晓，退出启动器' : '我已知晓',
          confirmAction: info.notice.exitLauncherOpen
              ? LauncherDialogAction.exitLauncher
              : LauncherDialogAction.none,
          closeable: false,
          notify: false,
        );
      }
    } catch (error, stackTrace) {
      await _logger?.error('client info', error, stackTrace);
      backgroundImage = '';
    }
  }

  Future<void> _loadGameInfoAndState() async {
    try {
      final gameInfo = await _api.requestGameInfo();
      gameSize = gameInfo.decompressionSize;
      latestGameVersion = gameInfo.latestVersion;
      latestGameFilePath = gameInfo.latestFilePath;
      final resolved = _gameService.resolveGameDirectory(gamePath);
      if (resolved != null) gamePath = resolved;
      final config = _gameService.checkGame(gamePath);
      if (config.isValid) {
        gameVersion = config.version;
        view = LauncherView.control;
        if (versionCompare(config.version, gameInfo.lowestVersion) < 0) {
          _queueNeedUpdate(notify: false);
        }
      } else {
        gameVersion = '';
        view = LauncherView.menu;
      }
    } catch (error, stackTrace) {
      await _logger?.error('game info', error, stackTrace);
      final resolved = _gameService.resolveGameDirectory(gamePath);
      if (resolved != null) gamePath = resolved;
      final config = _gameService.checkGame(gamePath);
      gameVersion = config.version;
      view = config.isValid ? LauncherView.control : LauncherView.menu;
      _queueError(LauncherErrorKind.network, notify: false);
    }
  }

  Future<void> refreshFreeSpace() async {
    freeSpace = await _gameService.diskFreeSpace(gamePath);
    notifyListeners();
  }

  Future<bool> chooseInstallPath({bool fillSuffix = true}) async {
    final selected = await _gameService.chooseInstallPath(
      gamePath,
      fillSuffix: fillSuffix,
    );
    if (selected == null) return false;
    gamePath = selected;
    final resolved = _gameService.resolveGameDirectory(gamePath);
    final config = resolved == null
        ? GameConfig.empty()
        : _gameService.checkGame(resolved);
    if (config.isValid) {
      gamePath = resolved!;
      gameVersion = config.version;
      view = LauncherView.control;
      await _gameService.loadClickCodeFile(gamePath);
      await refreshGameUpdateState();
    } else {
      gameVersion = '';
      view = LauncherView.menu;
    }
    await _settings.setDownloadPath(gamePath);
    await refreshFreeSpace();
    notifyListeners();
    return true;
  }

  Future<bool> selectInstalledGame() async {
    final selected = await _gameService.chooseInstallPath(
      gamePath,
      fillSuffix: false,
    );
    if (selected == null) return false;
    final resolved = _gameService.resolveGameDirectory(selected) ?? selected;
    final config = _gameService.checkGame(resolved);
    if (!config.isValid) {
      _queueError(LauncherErrorKind.noGame, notify: false);
      notifyListeners();
      return false;
    }
    gamePath = resolved;
    gameVersion = config.version;
    view = LauncherView.control;
    await _settings.setDownloadPath(gamePath);
    await _gameService.loadClickCodeFile(gamePath);
    await refreshGameUpdateState();
    notifyListeners();
    return true;
  }

  Future<void> startDownload({required bool repair}) async {
    if (task.active) return;
    _downloadPauseRequested = false;
    final previousGameVersion = gameVersion;
    _lastDownloadRepair = repair;
    task = const DownloadTask(state: DownloadState.loading);
    installProgress = const InstallProgress(
      stage: ProgressStage.updateTips,
      progress: 0,
    );
    view = LauncherView.progress;
    notifyListeners();
    try {
      final gameInfo = await _api.requestGameInfo();
      if (!gameInfo.isValid) {
        task = const DownloadTask();
        _queueError(LauncherErrorKind.manifest, notify: false);
        notifyListeners();
        return;
      }
      latestGameVersion = gameInfo.latestVersion;
      latestGameFilePath = gameInfo.latestFilePath;
      if (gamePath.isEmpty) {
        gamePath = _gameService.defaultDownloadPath();
      }
      await Directory(gamePath).create(recursive: true);
      if (_downloadPauseRequested) {
        task = DownloadTask(
          state: DownloadState.paused,
          repair: repair,
          version: gameInfo.latestVersion,
          basis: gameInfo.latestFilePath,
          path: gamePath,
          gameExeName: gameInfo.startExeName,
          gameParams: gameInfo.startParams,
        );
        await _settings.setDownloadTask(task);
        await _settings.setDownloadPath(gamePath);
        view = LauncherView.download;
        notifyListeners();
        return;
      }
      task = DownloadTask(
        state: DownloadState.downloading,
        repair: repair,
        version: gameInfo.latestVersion,
        basis: gameInfo.latestFilePath,
        path: gamePath,
        gameExeName: gameInfo.startExeName,
        gameParams: gameInfo.startParams,
      );
      await _settings.setDownloadTask(task);
      await _settings.setDownloadPath(gamePath);
      view = LauncherView.download;
      notifyListeners();
      final success = await _downloadService.start(
        dirPath: gamePath,
        version: gameInfo.latestVersion,
        basis: gameInfo.latestFilePath,
        gameName: gameInfo.startExeName,
        gameParams: gameInfo.startParams,
        repair: repair,
        onDownloadProgress: (progress) {
          downloadProgress = progress;
          task = task.copyWith(lastProgress: progress.progress);
          _settings.setDownloadTask(task);
          view = LauncherView.download;
          notifyListeners();
        },
        onInstallProgress: (progress) {
          installProgress = progress;
          view = progress.stage == ProgressStage.done
              ? LauncherView.control
              : LauncherView.progress;
          notifyListeners();
        },
      );
      if (success) {
        await _settings.clearDownloadTask();
        task = const DownloadTask();
        final config = _gameService.checkGame(gamePath);
        gameVersion = config.version.isEmpty
            ? gameInfo.latestVersion
            : config.version;
        view = LauncherView.control;
      } else {
        _queueError(LauncherErrorKind.downloadFailed, notify: false);
        await _settings.clearDownloadTask();
        task = const DownloadTask();
        gameVersion = previousGameVersion;
        view = previousGameVersion.isNotEmpty
            ? LauncherView.control
            : LauncherView.menu;
      }
    } on DownloadAborted {
      task = task.copyWith(state: DownloadState.paused);
      await _settings.setDownloadTask(task);
      view = LauncherView.download;
    } on DownloadFailure catch (error) {
      await _logger?.error('download', error);
      _queueError(error.kind, notify: false);
      await _settings.clearDownloadTask();
      task = const DownloadTask();
      gameVersion = previousGameVersion;
      view = previousGameVersion.isNotEmpty
          ? LauncherView.control
          : LauncherView.menu;
    } catch (error, stackTrace) {
      await _logger?.error('download', error, stackTrace);
      _queueError(LauncherErrorKind.downloadFailed, notify: false);
      await _settings.clearDownloadTask();
      task = const DownloadTask();
      gameVersion = previousGameVersion;
      view = previousGameVersion.isNotEmpty
          ? LauncherView.control
          : LauncherView.menu;
    }
    notifyListeners();
  }

  Future<void> pauseDownload() async {
    _downloadPauseRequested = true;
    _downloadService.stop();
    task = task.copyWith(state: DownloadState.paused);
    await _settings.setDownloadTask(task);
    notifyListeners();
  }

  Future<void> resumeDownload() async {
    final saved = _settings.downloadTask;
    if (saved == null) return;
    gamePath = saved.path.isEmpty ? gamePath : saved.path;
    task = const DownloadTask();
    await startDownload(repair: saved.repair);
  }

  Future<void> startGame() async {
    final resolved = _gameService.resolveGameDirectory(gamePath);
    if (resolved != null) gamePath = resolved;
    final config = _gameService.checkGame(gamePath);
    if (!config.isValid) {
      view = LauncherView.menu;
      _queueError(LauncherErrorKind.noGame, notify: false);
      notifyListeners();
      return;
    }
    try {
      final info = await _api.requestGameInfo();
      latestGameVersion = info.latestVersion;
      latestGameFilePath = info.latestFilePath;
      if (versionCompare(config.version, info.lowestVersion) < 0) {
        _queueNeedUpdate();
        return;
      }
    } catch (error, stackTrace) {
      await _logger?.error('start game update check', error, stackTrace);
    }
    final proton = protonSupported ? await _protonLaunchConfig() : null;
    if (protonSupported && proton == null) {
      _queueError(LauncherErrorKind.protonUnavailable, notify: false);
      notifyListeners();
      return;
    }
    final result = await _gameService.startGame(
      config,
      gamePath,
      proton: proton,
    );
    switch (result) {
      case GameStartResult.started:
        await _logger?.info('start game', gamePath);
        try {
          await windowManager.minimize();
        } catch (_) {}
      case GameStartResult.damaged:
        _queueDialog(
          title: '提示',
          content: '游戏文件已损坏，请先尝试快速修复。',
          confirmText: '快速修复',
          cancelText: '取消',
          confirmAction: LauncherDialogAction.quickRepair,
          closeable: false,
        );
      case GameStartResult.missing:
        _queueError(LauncherErrorKind.noGame, notify: false);
        view = LauncherView.menu;
      case GameStartResult.failed:
        _queueError(LauncherErrorKind.system, notify: false);
    }
    notifyListeners();
  }

  Future<void> uninstall() async {
    uninstalling = true;
    view = LauncherView.progress;
    installProgress = const InstallProgress(
      stage: ProgressStage.installGame,
      progress: 0,
    );
    notifyListeners();
    final ok = await _gameService.uninstall(
      gamePath,
      onProgress: (progress) {
        installProgress = InstallProgress(
          stage: ProgressStage.installGame,
          progress: progress,
        );
        notifyListeners();
      },
    );
    uninstalling = false;
    if (ok == UninstallResult.success) {
      await _settings.clearDownloadPath();
      gameVersion = '';
      view = LauncherView.menu;
      _queueDialog(
        title: '提示',
        content: '游戏已卸载。',
        confirmText: '确认',
        notify: false,
      );
    } else {
      _queueError(
        ok == UninstallResult.gameRunning
            ? LauncherErrorKind.uninstallRunning
            : LauncherErrorKind.uninstallFailed,
        notify: false,
      );
      view = hasGame ? LauncherView.control : LauncherView.menu;
    }
    notifyListeners();
  }

  Future<void> setProxyMode(ProxyMode mode) async {
    proxyMode = mode;
    await _settings.setProxyMode(mode);
    await _proxyService.setMode(mode);
    notifyListeners();
  }

  Future<void> setCdnSource(CdnSource source) async {
    cdnSource = source;
    await _settings.setCdnSource(source);
    _api.setCdnSource(source);
    notifyListeners();
  }

  Future<void> setReduceEffects(bool value) async {
    reduceEffects = value;
    await _settings.setReduceEffects(value);
    notifyListeners();
  }

  Future<void> setCloseChoice(String value) async {
    await _settings.setCloseChoice(value);
    notifyListeners();
  }

  String get closeChoice => _settings.closeChoice;

  Future<void> refreshProtonReleases(ProtonProvider provider) async {
    if (provider == ProtonProvider.local) {
      protonProvider = provider;
      protonReleases = const [];
      notifyListeners();
      return;
    }
    if (!protonSupported) {
      _queueError(LauncherErrorKind.protonUnavailable);
      return;
    }
    protonProvider = provider;
    protonTask = ProtonTask(
      state: ProtonTaskState.refreshing,
      message: '正在获取 Proton 版本列表',
    );
    notifyListeners();
    try {
      protonReleases = await _protonService.fetchReleases(provider);
      protonTask = const ProtonTask();
    } catch (error, stackTrace) {
      await _logger?.error('proton releases', error, stackTrace);
      protonTask = const ProtonTask(state: ProtonTaskState.failed);
      _queueError(LauncherErrorKind.protonDownloadFailed, notify: false);
    }
    notifyListeners();
  }

  Future<void> installProton(ProtonRelease release) async {
    if (!protonSupported || protonTask.active) return;
    protonTask = ProtonTask(
      state: ProtonTaskState.downloading,
      releaseId: release.id,
      displayName: release.displayName,
      message: '正在下载 Proton',
    );
    notifyListeners();
    try {
      final install = await _protonService.installRelease(
        release,
        onProgress: (task) {
          protonTask = task;
          notifyListeners();
        },
      );
      protonInstalls = await _protonService.installedProtons();
      selectedProtonId = install.id;
      await _settings.setProtonSelectedId(selectedProtonId);
      protonTask = const ProtonTask(
        state: ProtonTaskState.done,
        progress: 100,
        message: 'Proton 已安装',
      );
    } on ProtonAborted {
      protonTask = const ProtonTask();
    } on ProtonFailure catch (error) {
      await _logger?.error('proton install', error);
      protonTask = const ProtonTask(state: ProtonTaskState.failed);
      _queueError(error.kind, notify: false);
    } catch (error, stackTrace) {
      await _logger?.error('proton install', error, stackTrace);
      protonTask = const ProtonTask(state: ProtonTaskState.failed);
      _queueError(LauncherErrorKind.protonExtractFailed, notify: false);
    }
    notifyListeners();
  }

  Future<void> removeProton(ProtonInstall install) async {
    if (install.local || protonTask.active) return;
    await _protonService.removeInstall(install);
    protonInstalls = await _protonService.installedProtons();
    if (selectedProtonId == install.id) {
      selectedProtonId = protonInstalls.isEmpty ? '' : protonInstalls.first.id;
      if (selectedProtonId.isEmpty) {
        await _settings.clearProtonSelectedId();
      } else {
        await _settings.setProtonSelectedId(selectedProtonId);
      }
    }
    notifyListeners();
  }

  Future<void> selectProton(String id) async {
    selectedProtonId = id;
    await _settings.setProtonSelectedId(id);
    notifyListeners();
  }

  Future<void> chooseLocalProton() async {
    if (!protonSupported) return;
    final selected = await _protonService.chooseDirectory(protonLocalPath);
    if (selected == null || selected.isEmpty) return;
    if (!_protonService.isValidProtonPath(selected)) {
      _queueError(LauncherErrorKind.protonUnavailable);
      return;
    }
    protonLocalPath = selected;
    selectedProtonId = ProtonInstall.local(selected).id;
    await _settings.setProtonLocalPath(selected);
    await _settings.setProtonSelectedId(selectedProtonId);
    notifyListeners();
  }

  Future<void> chooseProtonPrefix() async {
    if (!protonSupported) return;
    final selected = await _protonService.chooseDirectory(protonPrefixPath);
    if (selected == null || selected.isEmpty) return;
    protonPrefixPath = selected;
    await _settings.setProtonPrefixPath(selected);
    notifyListeners();
  }

  Future<void> cancelProtonInstall() async {
    if (!protonTask.active) return;
    _protonService.cancelInstall();
    protonTask = const ProtonTask();
    notifyListeners();
  }

  Future<void> openOfficialWebsite() => _gameService.openOfficialWebsite();

  Future<void> openExternalUrl(String url) => _gameService.openExternalUrl(url);

  void selectNewsCategory(String label) {
    selectedNewsCategory = label;
    notifyListeners();
  }

  Future<void> checkLauncherUpdate() async {
    launcherUpdate = launcherUpdate.copyWith(
      state: LauncherUpdateState.checking,
    );
    notifyListeners();
    final checked = await _updateService.checkForUpdates();
    if (!checked) {
      launcherUpdate = launcherUpdate.copyWith(
        state: LauncherUpdateState.unavailable,
      );
      _queueError(LauncherErrorKind.launcherUpdateUnavailable);
    } else {
      launcherUpdate = launcherUpdate.copyWith(state: LauncherUpdateState.idle);
      notifyListeners();
    }
  }

  Future<void> refreshGameUpdateState() async {
    try {
      final info = await _api.requestGameInfo();
      latestGameVersion = info.latestVersion;
      latestGameFilePath = info.latestFilePath;
      gameSize = info.decompressionSize;
      notifyListeners();
    } catch (error, stackTrace) {
      await _logger?.error('refresh game update', error, stackTrace);
    }
  }

  Future<void> handleDialogAction(LauncherDialogAction action) async {
    switch (action) {
      case LauncherDialogAction.none:
      case LauncherDialogAction.cancel:
      case LauncherDialogAction.exitLauncher:
        return;
      case LauncherDialogAction.retryDownload:
        await startDownload(repair: _lastDownloadRepair);
      case LauncherDialogAction.updateGame:
      case LauncherDialogAction.quickRepair:
        await startDownload(repair: false);
    }
  }

  void clearStatusMessage() {
    statusMessage = '';
    notifyListeners();
  }

  Future<ProtonLaunchConfig?> _protonLaunchConfig() async {
    final install = _protonInstallForId(selectedProtonId);
    if (install == null) return null;
    if (protonPrefixPath.isEmpty) {
      protonPrefixPath = await _protonService.defaultPrefixPath();
      await _settings.setProtonPrefixPath(protonPrefixPath);
    }
    final umu = await _protonService.detectUmu();
    umuAvailable = umu.available;
    umuPath = umu.path;
    return ProtonLaunchConfig(
      protonPath: install.path,
      prefixPath: protonPrefixPath,
      useUmu: umu.available,
      umuPath: umu.path,
    );
  }

  ProtonInstall? _protonInstallForId(String id) {
    if (id.isEmpty) return null;
    for (final install in protonInstalls) {
      if (install.id == id) return install;
    }
    if (protonLocalPath.isNotEmpty) {
      final local = ProtonInstall.local(protonLocalPath);
      if (local.id == id && _protonService.isValidProtonPath(protonLocalPath)) {
        return local;
      }
    }
    return null;
  }

  bool _sameTaskAsLatest(DownloadTask savedTask) {
    if (latestGameVersion.isEmpty || latestGameFilePath.isEmpty) return true;
    return savedTask.version.toLowerCase() == latestGameVersion.toLowerCase() &&
        savedTask.basis.toLowerCase() == latestGameFilePath.toLowerCase();
  }

  void _queueNeedUpdate({bool notify = true}) {
    _queueDialog(
      title: '提示',
      content: '启动游戏前需要先更新。',
      confirmText: '更新',
      cancelText: '取消',
      confirmAction: LauncherDialogAction.updateGame,
      cancelAction: LauncherDialogAction.exitLauncher,
      closeable: false,
      notify: notify,
    );
  }

  void _queueError(LauncherErrorKind kind, {bool notify = true}) {
    lastError = kind;
    switch (kind) {
      case LauncherErrorKind.noSpace:
        _queueDialog(
          title: '提示',
          content: '磁盘空间不足，请清理目标磁盘后重试。',
          confirmText: '确认',
          closeable: false,
          notify: notify,
        );
      case LauncherErrorKind.network:
      case LauncherErrorKind.downloadFailed:
        _queueDialog(
          title: '提示',
          content: '网络错误，请检查网络设置后重试。',
          confirmText: '重试',
          cancelText: '取消',
          confirmAction: LauncherDialogAction.retryDownload,
          closeable: false,
          notify: notify,
        );
      case LauncherErrorKind.manifest:
        _queueDialog(
          title: '提示',
          content: '请求游戏更新资源失败。',
          confirmText: '重试',
          cancelText: '取消',
          confirmAction: LauncherDialogAction.retryDownload,
          closeable: false,
          notify: notify,
        );
      case LauncherErrorKind.noGame:
        _queueDialog(
          title: '提示',
          content: '未找到游戏文件，请检查选择的路径。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.uninstallRunning:
        _queueDialog(
          title: '提示',
          content: '游戏正在运行，卸载失败。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.launcherUpdateUnavailable:
        _queueDialog(
          title: '提示',
          content: '暂未配置启动器更新源。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.protonUnavailable:
        _queueDialog(
          title: '提示',
          content: '请先在设置中安装或选择可用的 Proton。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.protonDownloadFailed:
        _queueDialog(
          title: '提示',
          content: 'Proton 下载失败，请检查网络后重试。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.protonChecksumFailed:
        _queueDialog(
          title: '提示',
          content: 'Proton 校验失败，请重新下载。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.protonExtractFailed:
        _queueDialog(
          title: '提示',
          content: 'Proton 安装失败，请确认系统已安装 tar 并重试。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.umuUnavailable:
        _queueDialog(
          title: '提示',
          content: '未检测到 umu-run，将使用直接 Proton 启动。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.system:
      case LauncherErrorKind.uninstallFailed:
        _queueDialog(
          title: '提示',
          content: '系统错误，请检查文件权限后重试。',
          confirmText: '确认',
          notify: notify,
        );
      case LauncherErrorKind.none:
      case LauncherErrorKind.damaged:
      case LauncherErrorKind.updateRequired:
        break;
    }
  }

  void _queueDialog({
    required String title,
    required String content,
    LauncherDialogStyle style = LauncherDialogStyle.message,
    String confirmText = '确认',
    String? cancelText,
    LauncherDialogAction confirmAction = LauncherDialogAction.none,
    LauncherDialogAction cancelAction = LauncherDialogAction.cancel,
    LauncherDialogAction closeAction = LauncherDialogAction.cancel,
    bool closeable = true,
    String highlightContent = '',
    bool notify = true,
  }) {
    statusMessage = content;
    dialogRequest = LauncherDialogRequest(
      id: ++_dialogId,
      title: title,
      content: content,
      style: style,
      confirmText: confirmText,
      cancelText: cancelText,
      confirmAction: confirmAction,
      cancelAction: cancelAction,
      closeAction: closeAction,
      closeable: closeable,
      highlightContent: highlightContent,
    );
    if (notify) notifyListeners();
  }
}
