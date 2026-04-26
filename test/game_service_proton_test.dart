import 'dart:io';

import 'package:balauncher/src/constants.dart';
import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/game_service.dart';
import 'package:balauncher/src/services/host_platform.dart';
import 'package:balauncher/src/services/launcher_api.dart';
import 'package:balauncher/src/services/manifest_service.dart';
import 'package:balauncher/src/services/process_service.dart';
import 'package:balauncher/src/services/proxy_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('windows startGame keeps direct executable launch', () async {
    final temp = _gameDir();
    final process = _RecordingProcessService();
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final service = _service(
      platform: const _FakeHostPlatform(isWindows: true),
      process: process,
    );

    final result = await service.startGame(
      const GameConfig(name: 'BlueArchive', version: '1.0.0'),
      temp.path,
    );

    expect(result, GameStartResult.started);
    expect(
      process.starts.single.executable,
      p.join(temp.path, 'BlueArchive.exe'),
    );
    expect(process.starts.single.arguments, isEmpty);
  });

  test('linux startGame prefers umu launch config', () async {
    final temp = _gameDir();
    final proton = _protonDir();
    final process = _RecordingProcessService();
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
      if (proton.existsSync()) proton.deleteSync(recursive: true);
    });
    final service = _service(
      platform: const _FakeHostPlatform(isLinux: true),
      process: process,
    );

    final result = await service.startGame(
      const GameConfig(name: 'BlueArchive', version: '1.0.0'),
      temp.path,
      proton: ProtonLaunchConfig(
        protonPath: proton.path,
        prefixPath: p.join(temp.path, 'prefix'),
        useUmu: true,
        umuPath: '/usr/bin/umu-run',
      ),
    );

    expect(result, GameStartResult.started);
    expect(process.starts.single.executable, '/usr/bin/umu-run');
    expect(
      process.starts.single.arguments.first,
      p.join(temp.path, 'BlueArchive.exe'),
    );
    expect(process.starts.single.environment?['GAMEID'], 'umu-bluearchive-jp');
    expect(process.starts.single.environment?['PROTONPATH'], proton.path);
  });

  test('linux startGame falls back to direct proton command', () async {
    final temp = _gameDir();
    final proton = _protonDir();
    final process = _RecordingProcessService();
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
      if (proton.existsSync()) proton.deleteSync(recursive: true);
    });
    final service = _service(
      platform: const _FakeHostPlatform(isLinux: true),
      process: process,
    );

    final result = await service.startGame(
      const GameConfig(name: 'BlueArchive', version: '1.0.0'),
      temp.path,
      proton: ProtonLaunchConfig(
        protonPath: proton.path,
        prefixPath: p.join(temp.path, 'prefix'),
        useUmu: false,
      ),
    );

    expect(result, GameStartResult.started);
    expect(process.starts.single.executable, p.join(proton.path, 'proton'));
    expect(process.starts.single.arguments.first, 'waitforexitandrun');
    expect(
      process.starts.single.environment?['STEAM_COMPAT_DATA_PATH'],
      p.join(temp.path, 'prefix'),
    );
  });
}

GameService _service({
  required HostPlatform platform,
  required ProcessService process,
}) {
  return GameService(
    api: LauncherApi(ProxyService()),
    manifestService: ManifestService(),
    platform: platform,
    process: process,
  );
}

Directory _gameDir() {
  final temp = Directory.systemTemp.createTempSync('balauncher_game_');
  File(p.join(temp.path, 'BlueArchive.exe')).writeAsBytesSync([]);
  File(p.join(temp.path, manifestFileName)).writeAsStringSync('{}');
  return temp;
}

Directory _protonDir() {
  final temp = Directory.systemTemp.createTempSync('balauncher_proton_');
  File(p.join(temp.path, 'proton')).writeAsStringSync('#!/bin/sh');
  return temp;
}

class _FakeHostPlatform extends HostPlatform {
  const _FakeHostPlatform({this.isLinux = false, this.isWindows = false});

  @override
  final bool isLinux;

  @override
  final bool isWindows;
}

class _RecordingProcessService extends ProcessService {
  final starts = <_StartCall>[];

  @override
  Future<void> startDetached(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    starts.add(
      _StartCall(
        executable: executable,
        arguments: arguments,
        workingDirectory: workingDirectory,
        environment: environment,
      ),
    );
  }
}

class _StartCall {
  const _StartCall({
    required this.executable,
    required this.arguments,
    required this.workingDirectory,
    required this.environment,
  });

  final String executable;
  final List<String> arguments;
  final String? workingDirectory;
  final Map<String, String>? environment;
}
