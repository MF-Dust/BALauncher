import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:window_manager/window_manager.dart';

import '../models/launcher_models.dart';
import '../services/download_service.dart';
import '../services/game_service.dart';
import '../services/launcher_api.dart';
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
  }) : _settings = settings,
       _proxyService = proxyService,
       _api = api,
       _gameService = gameService,
       _downloadService = downloadService,
       _updateService = updateService;

  final SettingsStore _settings;
  final ProxyService _proxyService;
  final LauncherApi _api;
  final GameService _gameService;
  final DownloadService _downloadService;
  final UpdateService _updateService;

  LauncherView view = LauncherView.menu;
  DownloadTask task = const DownloadTask();
  DownloadProgress downloadProgress = const DownloadProgress();
  InstallProgress installProgress = const InstallProgress();
  ProxyMode proxyMode = ProxyMode.direct;
  String clientVersion = '';
  String gameVersion = '';
  String gameSize = '--';
  String gamePath = '';
  String freeSpace = '--';
  String backgroundImage = '';
  String statusMessage = '';
  bool initializing = true;
  bool updateConfigured = false;
  bool aboutEnabled = false;
  String aboutCopyright = '';
  String aboutPrivacy = '';
  String aboutProtocol = '';
  List<BannerItem> banners = const [];
  List<NewsCategory> newsCategories = const [];
  List<SocialLink> socialLinks = const [];
  String selectedNewsCategory = '';

  bool get hasGame => gameVersion.isNotEmpty;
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
    task = _settings.downloadTask ?? const DownloadTask();

    await Future.wait([
      refreshFreeSpace(),
      _loadClientInfo(),
      _loadGameInfoAndState(),
      _loadLauncherContent(),
    ]);
    if (task.version.isNotEmpty &&
        task.basis.isNotEmpty &&
        task.path.isNotEmpty &&
        task.state != DownloadState.paused) {
      startDownload(repair: task.repair);
    }
    initializing = false;
    notifyListeners();
  }

  Future<void> _loadLauncherContent() async {
    try {
      final data = await _api.requestBannerAndNews();
      banners = parseBannerItems(data);
      newsCategories = parseNewsCategories(data);
      selectedNewsCategory = newsCategories.isEmpty
          ? ''
          : newsCategories.first.label;
    } catch (_) {
      banners = const [];
      newsCategories = const [];
      selectedNewsCategory = '';
    }
    try {
      socialLinks = parseSocialLinks(await _api.requestMedia());
    } catch (_) {
      socialLinks = const [];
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
      if (info.noticeOpen && info.noticeContent.isNotEmpty) {
        statusMessage = info.noticeContent;
      }
    } catch (_) {
      backgroundImage = '';
    }
  }

  Future<void> _loadGameInfoAndState() async {
    try {
      final gameInfo = await _api.requestGameInfo();
      gameSize = gameInfo.decompressionSize;
      final resolved = _gameService.resolveGameDirectory(gamePath);
      if (resolved != null) gamePath = resolved;
      final config = _gameService.checkGame(gamePath);
      if (config.isValid) {
        gameVersion = config.version;
        view = LauncherView.control;
        if (versionCompare(config.version, gameInfo.lowestVersion) < 0) {
          statusMessage = 'A new version of the game has been detected.';
        }
      } else {
        gameVersion = '';
        view = LauncherView.menu;
      }
    } catch (_) {
      final resolved = _gameService.resolveGameDirectory(gamePath);
      if (resolved != null) gamePath = resolved;
      final config = _gameService.checkGame(gamePath);
      gameVersion = config.version;
      view = config.isValid ? LauncherView.control : LauncherView.menu;
      statusMessage =
          'Failed to initialize online resources. Check network settings.';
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
      statusMessage = 'Unable to find the game files at the selected path.';
      notifyListeners();
      return false;
    }
    gamePath = resolved;
    gameVersion = config.version;
    view = LauncherView.control;
    await _settings.setDownloadPath(gamePath);
    await _gameService.loadClickCodeFile(gamePath);
    notifyListeners();
    return true;
  }

  Future<void> startDownload({required bool repair}) async {
    if (task.active) return;
    try {
      final gameInfo = await _api.requestGameInfo();
      if (!gameInfo.isValid) {
        statusMessage = 'Failed to request game update information.';
        notifyListeners();
        return;
      }
      await Directory(gamePath).create(recursive: true);
      gameVersion = gameInfo.latestVersion;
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
        gameVersion = config.version;
        view = LauncherView.control;
      } else {
        statusMessage =
            'Download failed. Please check the network and try again.';
        await _settings.clearDownloadTask();
        task = const DownloadTask();
        view = LauncherView.menu;
      }
    } on DownloadAborted {
      task = task.copyWith(state: DownloadState.paused);
      await _settings.setDownloadTask(task);
      view = LauncherView.download;
    } catch (error) {
      statusMessage = 'Download failed: $error';
      await _settings.clearDownloadTask();
      task = const DownloadTask();
      view = LauncherView.menu;
    }
    notifyListeners();
  }

  Future<void> pauseDownload() async {
    _downloadService.stop();
    task = task.copyWith(state: DownloadState.paused);
    await _settings.setDownloadTask(task);
    notifyListeners();
  }

  Future<void> resumeDownload() async {
    final saved = _settings.downloadTask;
    if (saved == null) return;
    task = saved.copyWith(state: DownloadState.downloading);
    await _settings.setDownloadTask(task);
    startDownload(repair: task.repair);
  }

  Future<void> startGame() async {
    final resolved = _gameService.resolveGameDirectory(gamePath);
    if (resolved != null) gamePath = resolved;
    final config = _gameService.checkGame(gamePath);
    if (!config.isValid) {
      view = LauncherView.menu;
      notifyListeners();
      return;
    }
    try {
      final info = await _api.requestGameInfo();
      if (versionCompare(config.version, info.lowestVersion) < 0) {
        statusMessage = 'A game update is required before launch.';
        notifyListeners();
        await startDownload(repair: false);
        return;
      }
    } catch (_) {}
    final result = await _gameService.startGame(config, gamePath);
    switch (result) {
      case GameStartResult.started:
        await windowManager.minimize();
      case GameStartResult.damaged:
        statusMessage =
            'Game files are damaged. Run repair to redownload them.';
      case GameStartResult.missing:
        statusMessage = 'Game executable is missing.';
        view = LauncherView.menu;
      case GameStartResult.failed:
        statusMessage = 'Failed to start the game.';
    }
    notifyListeners();
  }

  Future<void> uninstall() async {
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
    if (ok) {
      await _settings.clearDownloadPath();
      gameVersion = '';
      view = LauncherView.menu;
      statusMessage = 'Game uninstalled.';
    } else {
      statusMessage =
          'Uninstallation failed. Check that the game is not running.';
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

  Future<void> setCloseChoice(String value) => _settings.setCloseChoice(value);
  String get closeChoice => _settings.closeChoice;

  Future<void> openOfficialWebsite() => _gameService.openOfficialWebsite();

  Future<void> openExternalUrl(String url) => _gameService.openExternalUrl(url);

  void selectNewsCategory(String label) {
    selectedNewsCategory = label;
    notifyListeners();
  }

  Future<void> checkLauncherUpdate() async {
    final checked = await _updateService.checkForUpdates();
    if (!checked) {
      statusMessage = 'Launcher update feed is not configured yet.';
      notifyListeners();
    }
  }

  void clearStatusMessage() {
    statusMessage = '';
    notifyListeners();
  }
}
