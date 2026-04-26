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
    required UpdateService updateService,
    LogService? logger,
  }) : _settings = settings,
       _proxyService = proxyService,
       _api = api,
       _gameService = gameService,
       _downloadService = downloadService,
       _updateService = updateService,
       _logger = logger;

  final SettingsStore _settings;
  final ProxyService _proxyService;
  final LauncherApi _api;
  final GameService _gameService;
  final DownloadService _downloadService;
  final UpdateService _updateService;
  final LogService? _logger;

  LauncherView view = LauncherView.menu;
  DownloadTask task = const DownloadTask();
  DownloadProgress downloadProgress = const DownloadProgress();
  InstallProgress installProgress = const InstallProgress();
  LauncherDialogRequest? dialogRequest;
  LauncherUpdateInfo launcherUpdate = const LauncherUpdateInfo();
  LauncherErrorKind lastError = LauncherErrorKind.none;
  ProxyMode proxyMode = ProxyMode.direct;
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
  bool bannerLoop = false;
  Duration bannerInterval = const Duration(seconds: 5);
  String selectedNewsCategory = '';
  var _dialogId = 0;
  var _lastDownloadRepair = false;
  var _downloadPauseRequested = false;

  bool get hasGame => gameVersion.isNotEmpty;
  bool get gameUpdateAvailable =>
      hasGame &&
      latestGameVersion.isNotEmpty &&
      versionCompare(gameVersion, latestGameVersion) < 0;
  bool get busy => initializing || task.active || view == LauncherView.progress;

  Future<void> initialize() async {
    initializing = true;
    notifyListeners();
    proxyMode = _settings.proxyMode;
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
          title: 'Announcement',
          content: info.notice.content,
          style: LauncherDialogStyle.notice,
          confirmText: info.notice.exitLauncherOpen
              ? 'I acknowledge. Exit the launcher.'
              : 'I acknowledge',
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
    final result = await _gameService.startGame(config, gamePath);
    switch (result) {
      case GameStartResult.started:
        await _logger?.info('start game', gamePath);
        await windowManager.minimize();
      case GameStartResult.damaged:
        _queueDialog(
          title: 'Reminder',
          content:
              'Game files are damaged. Try a quick repair before launching.',
          confirmText: 'Quick Repair',
          cancelText: 'Cancel',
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
        title: 'Reminder',
        content: 'Game uninstalled.',
        confirmText: 'Confirm',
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

  Future<void> setCloseChoice(String value) async {
    await _settings.setCloseChoice(value);
    notifyListeners();
  }

  String get closeChoice => _settings.closeChoice;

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

  bool _sameTaskAsLatest(DownloadTask savedTask) {
    if (latestGameVersion.isEmpty || latestGameFilePath.isEmpty) return true;
    return savedTask.version.toLowerCase() == latestGameVersion.toLowerCase() &&
        savedTask.basis.toLowerCase() == latestGameFilePath.toLowerCase();
  }

  void _queueNeedUpdate({bool notify = true}) {
    _queueDialog(
      title: 'Reminder',
      content: 'A game update is required before launch.',
      confirmText: 'Update',
      cancelText: 'Cancel',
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
          title: 'Reminder',
          content:
              'There is not enough disk space. Clean up the target drive and try again.',
          confirmText: 'Confirm',
          closeable: false,
          notify: notify,
        );
      case LauncherErrorKind.network:
      case LauncherErrorKind.downloadFailed:
        _queueDialog(
          title: 'Reminder',
          content: 'Network error. Please check your network settings.',
          confirmText: 'Retry',
          cancelText: 'Cancel',
          confirmAction: LauncherDialogAction.retryDownload,
          closeable: false,
          notify: notify,
        );
      case LauncherErrorKind.manifest:
        _queueDialog(
          title: 'Reminder',
          content: 'Failed to request game update resources.',
          confirmText: 'Retry',
          cancelText: 'Cancel',
          confirmAction: LauncherDialogAction.retryDownload,
          closeable: false,
          notify: notify,
        );
      case LauncherErrorKind.noGame:
        _queueDialog(
          title: 'Reminder',
          content:
              'Unable to find the game files. Please check the selected path.',
          confirmText: 'Confirm',
          notify: notify,
        );
      case LauncherErrorKind.uninstallRunning:
        _queueDialog(
          title: 'Reminder',
          content: 'Uninstallation failed because the game is running.',
          confirmText: 'Confirm',
          notify: notify,
        );
      case LauncherErrorKind.launcherUpdateUnavailable:
        _queueDialog(
          title: 'Reminder',
          content: 'Launcher update feed is not configured yet.',
          confirmText: 'Confirm',
          notify: notify,
        );
      case LauncherErrorKind.system:
      case LauncherErrorKind.uninstallFailed:
        _queueDialog(
          title: 'Reminder',
          content: 'System error. Check file permissions and try again.',
          confirmText: 'Confirm',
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
    String confirmText = 'Confirm',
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
