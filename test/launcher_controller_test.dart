import 'dart:io';

import 'package:balauncher/src/constants.dart';
import 'package:balauncher/src/controller/launcher_controller.dart';
import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/download_service.dart';
import 'package:balauncher/src/services/game_service.dart';
import 'package:balauncher/src/services/launcher_api.dart';
import 'package:balauncher/src/services/manifest_service.dart';
import 'package:balauncher/src/services/proton_service.dart';
import 'package:balauncher/src/services/proxy_service.dart';
import 'package:balauncher/src/services/settings_store.dart';
import 'package:balauncher/src/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('startGame queues required update dialog before launch', () async {
    final fixture = await _ControllerFixture.create(
      gameConfig: const GameConfig(
        tag: gameTag,
        version: '1.0.0',
        name: 'BlueArchive',
      ),
      gameInfo: _gameInfo(latest: '2.0.0', lowest: '2.0.0'),
    );

    fixture.controller
      ..gamePath = fixture.temp.path
      ..gameVersion = '1.0.0'
      ..view = LauncherView.control;

    await fixture.controller.startGame();

    expect(fixture.gameService.startCalls, 0);
    expect(
      fixture.controller.dialogRequest?.confirmAction,
      LauncherDialogAction.updateGame,
    );
    expect(
      fixture.controller.dialogRequest?.cancelAction,
      LauncherDialogAction.exitLauncher,
    );
  });

  test('startGame queues quick repair when local files are damaged', () async {
    final fixture = await _ControllerFixture.create(
      gameConfig: const GameConfig(
        tag: gameTag,
        version: '2.0.0',
        name: 'BlueArchive',
      ),
      gameInfo: _gameInfo(latest: '2.0.0', lowest: '1.0.0'),
      startResult: GameStartResult.damaged,
    );

    fixture.controller
      ..gamePath = fixture.temp.path
      ..gameVersion = '2.0.0'
      ..view = LauncherView.control;

    await fixture.controller.startGame();

    expect(
      fixture.controller.dialogRequest?.confirmAction,
      LauncherDialogAction.quickRepair,
    );

    await fixture.controller.handleDialogAction(
      LauncherDialogAction.quickRepair,
    );

    expect(fixture.downloadService.startCalls, 1);
    expect(fixture.downloadService.lastRepair, isFalse);
  });

  test(
    'uninstall reports running game without clearing installed state',
    () async {
      final fixture = await _ControllerFixture.create(
        uninstallResult: UninstallResult.gameRunning,
      );

      fixture.controller
        ..gamePath = fixture.temp.path
        ..gameVersion = '1.0.0'
        ..view = LauncherView.control;

      await fixture.controller.uninstall();

      expect(fixture.controller.uninstalling, isFalse);
      expect(fixture.controller.lastError, LauncherErrorKind.uninstallRunning);
      expect(fixture.controller.gameVersion, '1.0.0');
      expect(fixture.controller.view, LauncherView.control);
    },
  );

  test('uninstall success clears game state and saved path', () async {
    final fixture = await _ControllerFixture.create(
      uninstallResult: UninstallResult.success,
    );
    await fixture.settings.setDownloadPath(fixture.temp.path);

    fixture.controller
      ..gamePath = fixture.temp.path
      ..gameVersion = '1.0.0'
      ..view = LauncherView.control;

    await fixture.controller.uninstall();

    expect(fixture.controller.gameVersion, isEmpty);
    expect(fixture.controller.view, LauncherView.menu);
    expect(fixture.controller.dialogRequest?.content, '游戏已卸载。');
    expect(fixture.settings.downloadPath, isEmpty);
  });

  test('pauseDownload stops service and persists paused task', () async {
    final fixture = await _ControllerFixture.create();
    fixture.controller.task = const DownloadTask(
      state: DownloadState.downloading,
      version: '1.0.0',
      basis: 'game.zip',
      path: r'C:\Games\BlueArchive_JP',
    );

    await fixture.controller.pauseDownload();

    expect(fixture.downloadService.stopCalls, 1);
    expect(fixture.controller.task.state, DownloadState.paused);
    expect(fixture.settings.downloadTask?.state, DownloadState.paused);
  });

  test('pauseDownload during loading saves a resumable task', () async {
    final fixture = await _ControllerFixture.create(
      gameInfoDelay: const Duration(milliseconds: 30),
    );
    fixture.controller.gamePath = fixture.temp.path;

    final download = fixture.controller.startDownload(repair: false);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    await fixture.controller.pauseDownload();
    await download;

    expect(fixture.downloadService.startCalls, 0);
    expect(fixture.controller.task.state, DownloadState.paused);
    expect(fixture.controller.task.version, '1.0.0');
    expect(fixture.settings.downloadTask?.state, DownloadState.paused);
  });

  test('download failure keeps missing game in menu state', () async {
    final fixture = await _ControllerFixture.create(
      downloadFailure: const DownloadFailure(
        LauncherErrorKind.network,
        'network failed',
      ),
    );

    fixture.controller
      ..gamePath = fixture.temp.path
      ..gameVersion = ''
      ..view = LauncherView.menu;

    await fixture.controller.startDownload(repair: false);

    expect(fixture.controller.gameVersion, isEmpty);
    expect(fixture.controller.view, LauncherView.menu);
    expect(fixture.controller.lastError, LauncherErrorKind.network);
  });

  test('launcher update unavailable is surfaced as a dialog error', () async {
    final fixture = await _ControllerFixture.create(updateCheckResult: false);

    await fixture.controller.checkLauncherUpdate();

    expect(
      fixture.controller.launcherUpdate.state,
      LauncherUpdateState.unavailable,
    );
    expect(
      fixture.controller.lastError,
      LauncherErrorKind.launcherUpdateUnavailable,
    );
  });

  test('linux startGame requires a selected proton', () async {
    final fixture = await _ControllerFixture.create(
      protonService: _FakeProtonService(supported: true),
    );
    fixture.controller
      ..gamePath = fixture.temp.path
      ..gameVersion = '1.0.0'
      ..view = LauncherView.control;

    await fixture.controller.startGame();

    expect(fixture.gameService.startCalls, 0);
    expect(fixture.controller.lastError, LauncherErrorKind.protonUnavailable);
  });

  test('linux startGame passes selected proton launch config', () async {
    final protonService = _FakeProtonService(supported: true, umu: true);
    final fixture = await _ControllerFixture.create(
      protonService: protonService,
    );
    fixture.controller
      ..gamePath = fixture.temp.path
      ..gameVersion = '1.0.0'
      ..view = LauncherView.control
      ..protonPrefixPath = p.join(fixture.temp.path, 'prefix')
      ..protonInstalls = [
        ProtonInstall(
          id: 'protonGe:GE-Proton-Test',
          provider: ProtonProvider.protonGe,
          version: 'GE-Proton-Test',
          displayName: 'GE-Proton-Test',
          path: p.join(fixture.temp.path, 'GE-Proton-Test'),
        ),
      ]
      ..selectedProtonId = 'protonGe:GE-Proton-Test';

    await fixture.controller.startGame();

    expect(fixture.gameService.startCalls, 1);
    expect(fixture.gameService.lastProton?.useUmu, isTrue);
    expect(
      fixture.gameService.lastProton?.prefixPath,
      p.join(fixture.temp.path, 'prefix'),
    );
  });

  test('cancelProtonInstall stops proton service', () async {
    final protonService = _FakeProtonService(supported: true);
    final fixture = await _ControllerFixture.create(
      protonService: protonService,
    );
    fixture.controller.protonTask = const ProtonTask(
      state: ProtonTaskState.downloading,
    );

    await fixture.controller.cancelProtonInstall();

    expect(protonService.cancelCalls, 1);
    expect(fixture.controller.protonTask.active, isFalse);
  });
}

GameInfo _gameInfo({String latest = '1.0.0', String lowest = '1.0.0'}) {
  return GameInfo(
    latestVersion: latest,
    latestFilePath: 'game.zip',
    lowestVersion: lowest,
    startExeName: 'BlueArchive',
    startParams: const [],
    decompressionSize: '1GB',
  );
}

class _ControllerFixture {
  _ControllerFixture({
    required this.temp,
    required this.settings,
    required this.gameService,
    required this.downloadService,
    required this.controller,
  });

  final Directory temp;
  final SettingsStore settings;
  final _FakeGameService gameService;
  final _FakeDownloadService downloadService;
  final LauncherController controller;

  static Future<_ControllerFixture> create({
    GameConfig gameConfig = const GameConfig(
      tag: gameTag,
      version: '1.0.0',
      name: 'BlueArchive',
    ),
    GameInfo? gameInfo,
    GameStartResult startResult = GameStartResult.started,
    UninstallResult uninstallResult = UninstallResult.success,
    Object? downloadFailure,
    bool updateCheckResult = true,
    Duration gameInfoDelay = Duration.zero,
    ProtonService? protonService,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final temp = Directory.systemTemp.createTempSync('balauncher_controller_');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    final api = _FakeLauncherApi(
      gameInfo: gameInfo ?? _gameInfo(),
      delay: gameInfoDelay,
    );
    final settings = await SettingsStore.create();
    final proxyService = ProxyService();
    final gameService = _FakeGameService(
      config: gameConfig,
      startResult: startResult,
      uninstallResult: uninstallResult,
    );
    final downloadService = _FakeDownloadService(failure: downloadFailure);
    final updateService = _FakeUpdateService(result: updateCheckResult);
    final controller = LauncherController(
      settings: settings,
      proxyService: proxyService,
      api: api,
      gameService: gameService,
      downloadService: downloadService,
      protonService: protonService ?? ProtonService(rootDirectory: temp),
      updateService: updateService,
    );

    return _ControllerFixture(
      temp: temp,
      settings: settings,
      gameService: gameService,
      downloadService: downloadService,
      controller: controller,
    );
  }
}

class _FakeLauncherApi extends LauncherApi {
  _FakeLauncherApi({required this.gameInfo, this.delay = Duration.zero})
    : super(ProxyService());

  final GameInfo gameInfo;
  final Duration delay;

  @override
  Future<GameInfo> requestGameInfo() async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    return gameInfo;
  }
}

class _FakeGameService extends GameService {
  _FakeGameService({
    required this.config,
    required this.startResult,
    required this.uninstallResult,
  }) : super(
         api: _FakeLauncherApi(gameInfo: _gameInfo()),
         manifestService: ManifestService(),
       );

  final GameConfig config;
  final GameStartResult startResult;
  final UninstallResult uninstallResult;
  var startCalls = 0;
  ProtonLaunchConfig? lastProton;

  @override
  String? resolveGameDirectory(String value) => value.isEmpty ? null : value;

  @override
  GameConfig checkGame(String gamePath) => config;

  @override
  Future<GameStartResult> startGame(
    GameConfig config,
    String gamePath, {
    ProtonLaunchConfig? proton,
  }) async {
    startCalls++;
    lastProton = proton;
    return startResult;
  }

  @override
  Future<UninstallResult> uninstall(
    String gamePath, {
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(100);
    return uninstallResult;
  }

  @override
  String defaultDownloadPath() => Directory.systemTemp.path;

  @override
  Future<String> diskFreeSpace(String path) async => '1GB';
}

class _FakeDownloadService extends DownloadService {
  _FakeDownloadService({this.failure})
    : super(
        api: _FakeLauncherApi(gameInfo: _gameInfo()),
        manifestService: ManifestService(),
      );

  final Object? failure;
  var startCalls = 0;
  var stopCalls = 0;
  bool? lastRepair;

  @override
  Future<bool> start({
    required String dirPath,
    required String version,
    required String basis,
    required String gameName,
    required List<String> gameParams,
    required bool repair,
    required void Function(DownloadProgress progress) onDownloadProgress,
    required void Function(InstallProgress progress) onInstallProgress,
  }) async {
    startCalls++;
    lastRepair = repair;
    final error = failure;
    if (error != null) throw error;
    onDownloadProgress(const DownloadProgress(progress: 100));
    onInstallProgress(
      const InstallProgress(stage: ProgressStage.done, progress: 100),
    );
    return true;
  }

  @override
  void stop() {
    stopCalls++;
  }
}

class _FakeProtonService extends ProtonService {
  _FakeProtonService({required this.supported, this.umu = false});

  @override
  final bool supported;

  final bool umu;
  var cancelCalls = 0;

  @override
  Future<UmuStatus> detectUmu() async {
    return UmuStatus(
      available: umu,
      path: umu ? '/usr/bin/umu-run' : 'umu-run',
    );
  }

  @override
  bool isValidProtonPath(String value) => value.isNotEmpty;

  @override
  Future<String> defaultPrefixPath() async => '/tmp/balauncher-prefix';

  @override
  void cancelInstall() {
    cancelCalls++;
  }
}

class _FakeUpdateService extends UpdateService {
  _FakeUpdateService({required this.result});

  final bool result;

  @override
  bool get configured => result;

  @override
  Future<bool> checkForUpdates() async => result;
}
